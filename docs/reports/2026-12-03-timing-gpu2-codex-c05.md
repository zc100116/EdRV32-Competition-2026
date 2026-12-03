# C05 完整 T 物理测量

RTL `14081c66c453a5a2de8c71460f1789adfb947dcc`，下发提交 `9da4fd3a8`；
结果 `d54d0c6eb`，本分支集成 `28b97cb26`。工具 PDS 2022.2-SP6.1 build138931，
PG2L200H-6 FBB676，时钟6.061ns，固定 `flow_probe_gpu2.tcl`、duplication FALSE，
未生成bitstream。C03-B使用相同功能范围和固定流程。

| 指标 | C03-B | C05 |
|---|---:|---:|
| 原生Estimated Frequency | 161.3424 MHz | 164.2576 MHz |
| Slow setup WNS/TNS | −0.137/−0.473 ns | −0.027/−0.027 ns |
| Slow负端点数 | 10 | 1 |
| Slow hold WHS/THS | +0.113/0 ns | +0.137/0 ns |
| Fast setup WNS/TNS | +2.360/0 ns | +2.350/0 ns |
| Fast hold WHS/THS | +0.100/0 ns | +0.100/0 ns |
| map LUT/FF | 27662/23851 | 27153/24393 |
| post-PNR LUT/FF | 31429/23851 | 30916/24393 |

C05 map减少509 LUT、post-PNR减少513 LUT，FF增加542；分布RAM2882、
APM47、DRM18不变。CLMA为23059 LUT/16062 FF/7881 cells，CLMS为
7857 LUT/8331 FF/2694 cells。165MHz未通过，不能将−0.027ns舍入成时序闭合。

Slow前2000条内，最差为tex的trilinear状态经ready返回shade的坐标RAM读地址，
6级、logic1.203ns、route4.423ns、skew−0.265ns。同族多条路径仍接近零裕量。
front lane→setup p1_ep为+0.111ns/8级，rect pair_valid端点为+0.194ns/9级，
raster out_mask端点为+0.603ns/4级，tex A1p入站为+0.512ns/4级。
直接A1p→A2/APM未进入窗口，这不提供该族窗口外的确切裕量。

原生路由记录迭代2为37226 unrouted/257432 overused，迭代44为0/0；
这些只说明工具记录及最终合法性，不足以判定某条路径由拥塞导致。

功能与周期见同日 `perf-gpu2-codex-c05` 报告：稳态目标保持；矩形混合包
9281→9327拍（+0.50%），三角形总周期增加2–4拍。物理结果与这些成本一起评价，
后续结构决策见 `docs/design/2026-12-03-gpu2-codex-joint-optimization.md` C06节。

完整报告在Windows `G:/orca/gpu2-codex-c05/EdRV32-FPGA/gpu2_tile`；
精简原文和实际命令位于 `tasks/win/20261203-c05-gpu2-codex-pipeline/`。
固定命令为 `pds_shell.exe -file run_tile.tcl -work_dir
G:/orca/gpu2-codex-c05/EdRV32-FPGA/gpu2_tile -project_name gpu2_tile`；
任务卡列出完整Tcl/IP设置。compile至report_timing共9分20秒。
