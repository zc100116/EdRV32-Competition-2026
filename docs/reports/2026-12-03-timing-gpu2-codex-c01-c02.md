# GPU2 Codex C01/C02 同条件测量

## 条件与复现

被测 RTL：C01 `5337f66c4`（下发 `ac56de1ff`），C02 `0f68a3a19`
（下发 `67f9d4072`）。PDS 2022.2-SP6.1 build 138931，PG2L200H-6 FBB676，
同一探针 `edrv32_fpga_probe_gpu2_tile_top`，6.061 ns（约 165 MHz）约束。
执行对应 `tasks/win/20261203-c01-gpu2-codex-timing/task.md` 和
`tasks/win/20261203-c02-gpu2-codex-encode/task.md`，固定
`fpga/scripts/flow_probe_gpu2.tcl`；未生成 bitstream，未上板。

结果分别来自 Windows 分支提交 `15e27f62e`、`8f2871d6e`。原生报告在
`G:/orca/gpu2-codex-c01/EdRV32-FPGA/gpu2_tile` 和同结构的 `gpu2-codex-c02`。
精简证据随两张任务卡放在 `artifacts/`；C01 的 fetch 分类、C02 的 setup 资源
和关注路径经原始表核对后修正，以下使用修正值。

## 时序、资源与周期

| 指标 | C01 | C02 | C02−C01 |
|---|---:|---:|---:|
| Slow setup WNS / TNS（ns） | −0.194 / −0.300 | −0.057 / −0.103 | +0.137 / +0.197 |
| Slow failing endpoints | 3 | 2 | −1 |
| Slow hold WHS / THS（ns） | +0.122 / 0 | +0.140 / 0 | +0.018 / 0 |
| Fast setup WNS / TNS（ns） | +2.389 / 0 | +2.272 / 0 | −0.117 / 0 |
| Fast hold WHS / THS（ns） | +0.100 / 0 | +0.100 / 0 | 0 / 0 |
| 原生 Estimated Frequency（MHz） | 159.8721 | 163.4521 | +3.5800 |
| 探针 LUT / FF | 24938 / 21796 | 25011 / 21784 | +73 / −12 |
| T 本体 LUT / FF | 24787 / 20380 | 24867 / 20376 | +80 / −4 |
| 分布式 RAM / APM / DRM | 2834 / 46 / 17.5 | 2834 / 46 / 17.5 | 0 |
| CLMA / CLMS sites | 7211 / 2573 | 7364 / 2354 | +153 / −219 |
| setup LUT / FF | 8149 / 5099 | 8221 / 5087 | +72 / −12 |
| perspective LUT / FF | 1166 / 1078 | 1166 / 1078 | 0 / 0 |
| LOD LUT / FF | 1188 / 884 | 1189 / 884 | +1 / 0 |
| 1792 对单纹理三角形稳态（拍） | 3584 | 3584 | 0 |
| 1792 对双纹理三角形稳态（拍） | 7168 | 7168 | 0 |

CLMA/CLMS 为 P&R site 数，LUT/FF 为 map 汇总，二者口径不能混加。
两次均未达到 165 MHz。模块数的小幅变化也出现在未改 RTL 的模块中；不把所有
差值都归因于分组编码本身。C02 的 perspective 结构改写未产生模块资源变化。

功能/周期证据来自 sim-vm：50000 组 perspective、3000 图元/13354 属性 setup、
三个既有 package 变体均 PASS；命令为对应单元 runner 和
`python3 verif/block/gpu2_tile/package/run.py`。日志在本工作区
`build/codex173/c02/`，原始构建在 sim-vm `/tmp/gpu2-codex-fetch`。
Yosys 条件与复现见 C02 卡 `src/estimate.sh`，两个改动模块合计估算 +11 LUT/−9 FF，
只作为代理估算，不能替代本表 PDS 数值。

## 路径范围与剩余问题

- C01 三个负端点均为 VRAM 到 setup `p1_ep`，最差 −0.194 ns。
  C02 `p1_ep` 最差 +0.023 ns、8 级，来自 VRAM `g_lane[1].read_r[9]`。
- C02 两个负端点为 `u_setup/u_m2_hi` APM 到 `n_mag_r[65]` / `[59]`，
  −0.057 / −0.046 ns、均 12 级。最差路径 logic 2.259 ns、route 3.367 ns、
  skew −0.185 ns；APM 输出到首个逻辑节点的布线为 2.071 ns。
- C02 normalization 的 `u_na/s1_length_r[1]` 到 `exp_r[8]` 为 +0.012 ns、
  19 级；虽已满足本次约束，余量很小。
- C02 perspective 入站最差 +0.164 ns、7 级；`s2` 位长端点未进入 slow 前
  2000 条，不给出该确切端点的裕量。
- C01 输入到 fetch `tile_index`、寄存 `bin_base/tile_index` 到 `ar_addr`
  两条确切路径均未进入 slow 前 2000 条；+0.543 ns 是 RAM 列表到 `ar_addr`
  的路径，不能称作首地址加法裕量。C01 在所报范围内无 fetch 负路径。

以上模块路径结论只适用于原生 slow setup top-2000 的返回范围，不代表所有端点。
设计采用及下一步结构选择见 `../design/2026-12-03-gpu2-codex-joint-optimization.md`。
