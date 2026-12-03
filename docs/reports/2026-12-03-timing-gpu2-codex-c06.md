# C06 完整 T 固定物理测量

RTL `f54a1f8f81d013539874e4fede65829d4137a9f1`，下发 `3cfb72f93`，
结果 `80231288b`（本分支集成 `263b932ca`）。PDS2022.2-SP6.1 build138931，
PG2L200H-6 FBB676，6.061ns，`flow_probe_gpu2.tcl`固定参数、duplication FALSE。
只运行一次，未生成bitstream；功能/周期见同日C06 perf报告。

| 指标 | C05 | C06 |
|---|---:|---:|
| 原生Estimated Frequency | 164.2576 MHz | 162.2060 MHz |
| Slow setup WNS/TNS | −0.027/−0.027 ns | −0.104/−0.115 ns |
| Slow负端点 | 1 | 2 |
| Slow hold WHS/THS | +0.137/0 ns | +0.139/0 ns |
| Fast setup WNS/TNS | +2.350/0 ns | +2.259/0 ns |
| Fast hold WHS/THS | +0.100/0 ns | +0.099/0 ns |
| map LUT/FF | 27153/24393 | 27417/24409 |
| post-PNR LUT/FF | 30916/24393 | 31206/24409 |

map +264 LUT/+16 FF，PNR +290/+16；分布RAM2882/APM47/DRM18不变。
CLMA 22996 LUT/15873 FF/7911 cells，CLMS 8210 LUT/8536 FF/2810 cells。
层次差值并不限于修改模块：front +2/+1、setup +86/0、shade +43/+9、
tex +40/−1 LUT/FF；因此不把总量差全归于新增指针。

Slow前2000条中的实际最差族：

| 族 | C06最差slack / 级数 | 证据说明 |
|---|---|---|
| tex ready→shade坐标RAM | +0.422ns / 5 | C05 −0.027ns / 6 |
| shade job RAM读地址 | +0.363ns / 5 | 独立选择的实际路径 |
| output payload RAM读地址 | +0.308ns / 5 | C05 +0.328ns / 6 |
| front lane→setup p1_ep | −0.104ns / 8 | 两个负端点均在此族 |
| setup q1_shift | +0.036ns / 9 | 公共指数/移位计算 |
| shade控制→插值CE | +0.059ns / 4 | 起点pay_count |
| shade控制→plane RAM | +0.097ns / 4 | 起点pay_count |
| rect pair数据CE | +0.095ns / 6 | 起点texture tag reserved |

最差p1_ep路径logic1.421ns、route4.292ns、skew−0.286ns。三个后继指针的D反馈
未进入此窗口，原生报告其他组出现的reset→RS不能当作指针反馈证据。
实际map tex advance扇出1347、shade q_row780、plane_addr各位770；不同位不合计。
拥塞产物有43份plot/43份net-info，具体数据见任务artifacts，不能仅凭长布线归因。

compile至report_timing共11分28秒。原生工程/报告在
`G:/orca/gpu2-codex-c06/EdRV32-FPGA/gpu2_tile`；完整命令为
`pds_shell.exe -file run_tile.tcl -work_dir G:/orca/gpu2-codex-c06/EdRV32-FPGA/gpu2_tile -project_name gpu2_tile`。
精简原文、层次资源及整族路径为
`tasks/win/20261203-c06-gpu2-codex-readaddr/result.md` 和 `artifacts/`。
165MHz未通过。是否保留局部结构及下一候选见joint-optimization设计记录C07节。
