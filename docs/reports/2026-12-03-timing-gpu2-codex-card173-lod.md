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

已实施整改（`5337f66c4`）：利用现有 P_IDLE 接收作业、P_FIRST 生成 ar_addr 的两个寄存边界，
在接收时保存 tile_index 和 bin_base，在 P_FIRST 加基址。可把最后一级加法移到
已有地址输出级，保持请求发出周期；数据寄存器约增加 12 位（保留完整 32 位基址）。
未新增状态或改变请求发出周期。仿真已通过，尚未验证其 PDS 结果；探针和约束未改。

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

## fetch 修改后的验证与资源估算

`5337f66c4` 在 sim-vm `/tmp/gpu2-codex-fetch` 运行同一 package 命令，三变体
均 PASS。片元数、首片元 268 拍、总周期 24238/14293/14293、稳态单纹理
3584 拍和双纹理 7168 拍、listAR/texAR 均与仅修复 LOD 的版本相同。
Verilator T 顶层 lint 和 fetch 风格检查为 0 告警。

Yosys 0.67+94（7defa5186-dirty）同条件
`synth -flatten -noabc; abc -lut 6; opt_clean; stat`，存储包装为
blackbox，未对改动模块中的运算强制映射 APM。输入旧版为 `3a95a8731`，新版为
`5337f66c4`。此处是逻辑代理估算，不是 PDS 占用：LOD log8 在 Yosys 中按逻辑
映射，PDS 则会映射 ROM；fetch 的乘法映射也不同，不能把绝对数与 PDS 混用。

| 模块 | 旧 LUT | 新 LUT | 差值 | 旧 FF | 新 FF | 差值 |
|---|---:|---:|---:|---:|---:|---:|
| fetch | 596 | 587 | −9 | 654 | 666 | +12 |
| LOD | 1456 | 1510 | +54 | 1022 | 895 | −127 |
| 两处合计 | 2052 | 2097 | +45 | 1676 | 1561 | −115 |

fetch RAM 包装数仍为 19。原始统计在 `build/codex173/` 的
`baseline-fetch-repro.txt`、`baseline-lod-repro.txt`、
`fixed-fetch-repro.txt`、`fixed-lod-repro.txt`；
仿真日志为 `fetch-test.log` 和 `fetch-package.log`。

复现估算：在这两个版本的独立源码目录分别运行 C01 的
`bash tasks/win/20261203-c01-gpu2-codex-timing/src/estimate.sh`，旧版本需要先复制
本卡 `src/`（仅估算驱动和 RAM blackbox，不改被测 RTL）。输出为
`build/codex173/estimate/`。该驱动只读 fetch、LOD 及直接依赖。初次先读 T 全源码
再删除无关模块的估算为 fetch 587→588、LOD 1466→1498 LUT；整理复现驱动后，
ABC 映射数随读取上下文略变，因此旧/新版本都重新用同一固定驱动测量，以上表为准。
两次 FF 差值相同；LUT 差值仅几十个，不能替代 PDS 的真实映射。

卡 173 的 T 本体实测 24667 LUT、20516 FF、46 APM、17.5 DRM，较微架构
T 预算 20500 LUT 高 4167（20.3%）；本轮两个小修改不足以消除该缺口。
总探针另含激励/观察电路，为 24811 LUT、21924 FF。当前不能宣布面积目标已满足，
也不能用 Yosys 差值宣布新版时序已通过。C01 复测范围仅是本报告已验证的修改。
