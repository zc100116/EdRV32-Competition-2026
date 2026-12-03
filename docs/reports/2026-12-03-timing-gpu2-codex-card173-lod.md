# 卡 173 路径定位与 LOD 恢复验证

## 条件与结论

- PDS 被测提交 `3a95a8731667648e288c83a6505f7078753aa666`，结果提交
  `10b4ac8aa12171ec89e69ac057188993cc28015e`，PDS 2022.2-SP6.1 build 138931，
  PG2L200H-6 FBB676，165 MHz（6.061 ns）。本次只读取已有报告，没有重跑 PDS。
- LOD 修复提交 `2cafb4520`：继承 Claude 在制修改，另将两个 always 块的循环变量
  分开；在现有 package 测试中把吞吐打印改为同时比较规格要求的周期数。
- 仿真在 `sim-vm` 的独立目录 `/tmp/gpu2-codex-173-lod-run` 执行，
  Verilator 5.051 devel rev v5.050-99-gf8fb1d664 (mod)、Python 3.8.16，编译 `-j 1`。
  传送 `3a95a8731` 的相关源码归档，只覆盖 LOD 和 package TB；未混入矩形在制修改。
- 数值与吞吐验证通过；新版 LOD 的 PDS 资源和时序尚未测量。

## 卡 173 最差路径

起点 `g_stimulus[5].lfsr_r[4]/opit_0_inv_srl/CLK`，终点
`u_tile/u_fetch/first_addr_r[30]/opit_0_AQ_perm/CIN`，Slow slack **−1.811 ns**。

RTL 对应 `edrv32_gpu2_tile_fetch.v` 的 `tiles_per_row_w`、`tile_index_w`、
`first_addr_r`：目标宽度向上取整为 tile 行宽，乘 tile_y 加 tile_x，再将索引左移
6 位加 bin_base。报告中存在组合 APM（2.923 ns）和后续地址进位链。
起点虽在探针，组合运算实际在 fetch 内部，不能按探针起点排除该路径。

同起终点在卡 172 已有违例：

| 数据 | 卡 172 | 卡 173 | 变化 |
|---|---:|---:|---:|
| Slack / ns | -0.470 | -1.811 | -1.341 |
| Logic / ns | 4.185 | 4.350 | +0.165 |
| Route / ns | 2.076 | 3.277 | +1.201 |
| Clock skew / ns | -0.104 | -0.079 | +0.025 |
| 逻辑级数 | 8 | 9 | +1 |

fetch 在两卡之间没有 RTL 修改。该路径报告显示恶化主要是布线增加，且最差分支
从 APM P[5] 改为 P[1]、经过更长的地址进位链；不能把全部变化归因于一项 RTL
修改。两卡起点仍同名且 tco 都为 0.260 ns，不能声称加 syn_srlstyle 已解决起点问题。

卡 173 Slow 前 200 路径中 27 条负裕量，前 19 条均为上述输入到 first_addr 路径族。
另外 8 条归为三组：VRAM→front 选择→setup 指数（最差 −0.244 ns），
perspective 幅值→位长（−0.202 ns），setup LUTRAM→plus48（−0.083 ns）。
`module_worst.txt` 按起点分组，所以 fetch 的 +0.174 ns 不包含外部进入 fetch 的路径。

后续整改候选：利用现有 P_IDLE 接收作业、P_FIRST 生成 ar_addr 的两个寄存边界，
在接收时保存 tile_index 和 bin_base，在 P_FIRST 加基址。可把最后一级加法移到
已有地址输出级，保持请求发出周期；数据寄存器约增加 12 位（保留完整 32 位基址）。
这是待实施方案，尚未验证其 PDS 结果；本次未改 fetch 或探针约束。

## LOD 验证

修复把操作数选择提前到输入捕获时完成，保留给减法器的寄存操作数；并行计算
running/max 两个候选的 span 字段，消除额外串行级。有效位同步缩短，仍按四个
邻居对取最大跨度。未增加 bank 数、旁路恢复机制或输入检查。

现有 shade 只有八个采样 bank，额外 LOD 延迟使满覆盖连续输入等 bank。
package 原来只打印 dense 周期数，因而数值通过不会报吞吐退化。新增比较只针对
已存在的预热满覆盖、输出无背压场景（规格 §7），没有新增测试场景。

| 检查 | 结果 |
|---|---|
| 原卡 173 RTL + 新吞吐判定 | 复现 FAIL：1792 对单纹理像素 3803 拍，期望 3584；首个变体即失败 |
| 修复版 LOD 默认 seed=1 | 30000 quads 与 Python 模型逐位一致，PASS |
| 修复版 package 三种变体 | 全 PASS；每种均执行四次中途停止 |
| 三种变体单纹理稳态 | 均为 1792 对 / 3584 拍，即 1 像素/拍 |
| 三种变体双纹理稳态 | 均为 1792 对 / 7168 拍，即 0.5 像素/拍 |
| 变体总周期 / 片元数 | 24238 / 4975；14293 / 4303；14293 / 4303 |
| T 顶层 Verilator lint / LOD 风格 | 0 告警 / 0 告警 |

复现修复版（提交 `2cafb4520`）：

```sh
python3 verif/unit/gpu2_tile_lod/run.py
python3 tools/regress.py full --path verif/block/gpu2_tile/package -j 1
verilator --lint-only -Wall -DSIM_MODE --top-module edrv32_gpu2_tile -F rtl/filelists/gpu2_tile.f
python3 tools/check/verilog_style.py rtl/gpu2/edrv32_gpu2_tile_lod.v
```

复现旧版失败：在独立的 `3a95a8731` 检出中，仅取 `2cafb4520` 的
`verif/block/gpu2_tile/package/tb.sv`，运行上述 package 命令，预期非零退出。

原始日志已收回本地 `build/codex173/`：`lod.log`、`baseline.log`、
`baseline-package.log`、`fixed.log`、`fixed-package.log`。
PDS 证据位于结果提交的 `tasks/win/20261203-173-gpu2-tile-probe4/artifacts/`，
其中 `setup_top20_detail.txt` 给出逐级延迟；卡 172 的对照来自
`origin/win/20261203-172-gpu2-tile-probe3` 同名产物。
