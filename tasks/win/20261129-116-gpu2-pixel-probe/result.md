# 卡 116 结果
- HEAD：`c3a9b56f737dcdd1860f5b0a64ae6c64f81d8bb1`。
- PDS 2022.2-SP6.1 build 138931；PG2L200H-6 FBB676；clk_i 4.545 ns；无 IP 生成、无位流、未上板。
- 命令：`pds_shell.exe -file run_pixel.tcl -work_dir G:/orca/EdRV32-FPGA/gpu2_pixel -project_name gpu2_pixel`。PowerShell 逐行加时间戳写 run_pixel.log。
## 时序
- 布通：是；最终第 22 轮未布通 0；220 MHz 约束未满足。
- Slow：WNS -0.707 ns；TNS -23.822 ns；WHS 0.195 ns；THS 0.000 ns。
- Fast：WNS 1.285 ns；TNS 0.000 ns；WHS 0.130 ns；THS 0.000 ns。
- 原生 Estimated Frequency 190.4037 MHz；Estimated Period 5.2520 ns。
- 最差 5 条 setup（起点、终点、裕量、级数、类型）：
Startpoint	Endpoint	Slack(ns)	Logic Levels	Path Type
g_lane[0].stim0_r[25]/opit_0_inv/CLK	g_lane[0].u_blend/g_channel[1].u_destination_product/u_apm/gopapm/Y[2]	-0.707	3	max (slow corner)
g_lane[0].stim0_r[25]/opit_0_inv/CLK	g_lane[0].u_blend/g_channel[1].u_source_product/u_apm/gopapm/Y[4]	-0.672	3	max (slow corner)
g_lane[0].stim0_r[25]/opit_0_inv/CLK	g_lane[0].u_blend/g_channel[2].u_destination_product/u_apm/gopapm/Y[6]	-0.650	3	max (slow corner)
g_lane[0].stim0_r[25]/opit_0_inv/CLK	g_lane[0].u_blend/g_channel[1].u_source_product/u_apm/gopapm/Y[2]	-0.643	3	max (slow corner)
g_lane[0].stim0_r[25]/opit_0_inv/CLK	g_lane[0].u_blend/g_channel[2].u_destination_product/u_apm/gopapm/Y[1]	-0.628	3	max (slow corner)
## 资源
- 原生 map：LUT 4329（3%）；FF 3559（2%）；APM 32（5%）；DRM 0（0%）；分布式 RAM 0（0%）；IO 3（1%）；GPLL/PPLL 0。
- 原生 P&R：CLMA 1242（5%）；CLMS 381（4%）；综合控制集 38。

| lane | 模块 | LUT | FF | APM | DRM |
|---|---|---:|---:|---:|---:|
| 0 | u_env | 1124 | 675 | 4 | 0 |
| 0 | u_fog | 83 | 149 | 4 | 0 |
| 0 | u_blend | 709 | 500 | 8 | 0 |
| 0 | u_tests | 108 | 0 | 0 | 0 |
| 1 | u_env | 1158 | 675 | 4 | 0 |
| 1 | u_fog | 83 | 149 | 4 | 0 |
| 1 | u_blend | 709 | 500 | 8 | 0 |
| 1 | u_tests | 108 | 0 | 0 | 0 |

- 每 lane coverage 包含在 fog 中，独立资源未取得；u_logic 和顶层激励/观察逻辑未单列，独立资源未取得；未用减法推算。
## 各阶段用时
- project 0.003 s；compile 3.392 s；synthesize 20.661 s；dev_map 11.258 s；pnr 88.593 s；report_timing 18.751 s。
## 问题与偏离
- 启动时首个 EDRV32_STAGE 之前出现以下原文：
```
2026-11-29T23:40:24.4377673+08:00 E: Flow-0057: Input file ends with .v not supported when there is no specified synthesize tool.
2026-11-29T23:40:24.4388083+08:00 E: Flow-0163: Failed to parse file "G:/orca/EdRV32-FPGA/gpu2_pixel/run_pixel.tcl" at line 3. Check if the command options or arguments are valid.
```
- 同一进程随后正常完成全部阶段；没有重跑或修改 RTL、约束、仓库脚本；最终核查发现启动错误后已 ask，协调者允许记录错误后交付。
- 协调者要求的有效性依据均成立：日志有 `edrv32: added 9 sources` 和 `top edrv32_fpga_probe_gpu2_pixel_top`；六个阶段都有 BEGIN/END；APM 32、DRM 0。
- 原生警告包含 `Loop was found during constant probe.` 及 fold_o/rst_n_i 未约束；保持原约束。
- 卡 115 extract.py 仅更改输入/输出路径和顶层路径；从 Slow/Fast 各 200 条 setup/hold 候选按裕量选最差 setup 200、setup 明细 20、hold 20。
- 报告初次写入受 PowerShell 标准输入编码影响，已更正 UTF-8 内容。
- 清理按协调者答复：保留工程原生报告、日志和 run_pixel.tcl/run_pixel.ps1；删除临时 extract.py/report.py；用户视频 QQ20261129-192115.mp4 保留；切回 main 后确认已跟踪文件干净。
## 本地路径
- 工程：`G:/orca/EdRV32-FPGA/gpu2_pixel/`；完整日志 `run_pixel.log`。
- 原生报告（相对工程目录）：`report_timing/edrv32_fpga_probe_gpu2_pixel_top.rtr`、`device_map/edrv32_fpga_probe_gpu2_pixel_top.dmr`、`place_route/edrv32_fpga_probe_gpu2_pixel_top.prr`、`synthesize/edrv32_fpga_probe_gpu2_pixel_top_controlsets.txt`。
- 完整原生报告、工程及日志未提交。
