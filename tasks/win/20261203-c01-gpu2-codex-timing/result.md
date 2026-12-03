# C01 结果

- 被测源码 HEAD：`ac56de1ff540652cea4018273c16d6b0df7d3f6a`；PDS Fabric Compiler 2022.2-SP6.1 build 138931；PG2L200H-6 FBB676；探针约束 `fpga/constraints/edrv32_fpga_probe_gpu2_tile_top.fdc`，165 MHz / 6.061 ns。
- 复现命令（cwd 为工程目录）：`& 'G:/Program/pango/PDS_2022.2-SP6.1/bin/pds_shell.exe' -file run_tile.tcl -work_dir G:/orca/gpu2-codex-c01/EdRV32-FPGA/gpu2_tile -project_name gpu2_tile`。流程依次完成 IP generate、compile、synthesize、dev_map、pnr、report_timing；无 bitstream。
- 五个 IP `.idf` 来源为卡 173 `G:/orca/p173/EdRV32-FPGA/gpu2_tile/ipcore/<ip>/<ip>.idf`，按原卡固定配置重新生成；ROM 初始化文件为 `gpu_recip_p18.dat`。资源报告计到 LUTRAM 2834、DRM 17.5、APM 46。

## 时序

- 慢角 setup WNS/TNS = −0.194/−0.300 ns（3 个 endpoint failing）；hold WHS/THS = +0.122/0 ns。快角 setup WNS/TNS = +2.389/0 ns；hold WHS/THS = +0.100/0 ns。route 完成，route slack −0.194 ns；place +0.114 ns。165 MHz setup 不满足。
- 最差五条 slow setup（起点 → 终点，slack，逻辑级数）：
  1. VRAM lane1 `read_r[3]` → setup `p1_ep_r[1][7]`：−0.194 ns，9级。
  2. VRAM lane1 `read_r[3]` → setup `p1_ep_r[1][3]`：−0.093 ns，8级。
  3. VRAM lane4 `read_r[3]` → setup `p1_ep_r[0][7]`：−0.013 ns，9级。
  4. tex addr `a0_info_r[0]` → tex addr row A APM `X[2]`：+0.022 ns，8级。
  5. VRAM lane17 `read_r[3]` → setup `p1_ep_r[2][7]`：+0.040 ns，9级。
- fetch 两段确切路径（输入到 `tile_index`、寄存 `bin_base/tile_index` 到 `ar_addr`）均未进入 slow setup 前2000条报告范围，不能据此得出正裕量。此前识别的三条 +0.543/+0.589/+0.592 ns 路径实际起点是 `g_block[4].u_hi` RAM 的 `mem_doreg[29]`，终点为 `ar_addr_r[16:17/15]`，归类为 fetch `ar_addr` 入站 RAM 列表路径，不代表基址加法路径。顶层负裕量仅三条 setup 路径，均为 VRAM 输入到 setup；在报告范围内未发现 fetch 负裕量。LOD 入站最差 +0.279 ns（12级），在报告范围内无负裕量；路径筛选口径见 `artifacts/module_worst.txt`。

## 资源

| 模块 | 本轮 LUT/FF/分布式RAM/APM/DRM | 卡173 LUT/FF/分布式RAM/APM/DRM |
|---|---:|---:|
| fetch | 679/1120/266/1/0 | 681/1120/266/1/0 |
| vram | 387/768/384/0/0 | 387/768/384/0/0 |
| front | 910/252/0/0/0 | 911/253/0/0 |
| geom | 1741/1335/0/6/0.5 | 1738/1335/0/6/0.5 |
| setup | 8149/5099/63/18/0 | 8097/5099/63/18/0 |
| shade（含 LOD） | 7113/6618/971/4/1 | 7079/6747/971/4/1 |
| tex | 5230/4326/1003/17/16 | 5196/4325/1003/17/16 |
| output | 578/862/147/0/0 | 571/861/147/0/0 |
| T 本体合计 | 24787/20380/2834/46/17.5 | 24667/20516/2834/46/17.5 |
| 探针总计 | LUT 24938，FF 21796，DRM 17.5，APM 46，分布式RAM 2834 | — |

P&R site 用量 CLMA 7211（LUT 21022、FF 13923），CLMS 2573（LUT 7496、FF 7873、分布式RAM 2834）。T 本体比预算估算 20500 LUT 高 4287（20.9%），FF 比 17700 多 2680；资源数字是实测，预算仍为估算。层次报告中的 `u_lod` 为 1188 LUT / 884 FF，`u_persp` 为 1166 LUT / 1078 FF。原生 Performance Summary Estimated Frequency 为 159.8721 MHz（requested 164.9893 MHz）；均直接摘自报告，不对缺项推算。逐层完整资源见 `artifacts/resource_hier.txt`，其包含全部二级运算子模块；汇总见 `artifacts/resource_summary.txt`、`artifacts/clm.txt`。

## 阶段用时、问题与原生报告路径

- PDS 日志阶段耗时：compile 14 s，synthesize 94 s，dev_map 26 s，pnr 428 s，report_timing 41 s；总计至 report_timing 603 s。无额外错误；有未约束 `fold_o`、`rst_n_i` 的 PDS 时序告警，保留原样。
- 原生完整报告及日志保留于 `G:/orca/gpu2-codex-c01/EdRV32-FPGA/gpu2_tile`；时序原文 `report_timing/edrv32_fpga_probe_gpu2_tile_top.rtr`，资源 `device_map/edrv32_fpga_probe_gpu2_tile_top.dmr`、P&R `place_route/edrv32_fpga_probe_gpu2_tile_top.prr`，运行日志 `run_tile.log`、`flow.log`。精简文件在本目录 `artifacts/`。

