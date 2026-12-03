# C07 三角形/矩形 T 候选：165 MHz 物理闭合

## 条件与结论

RTL `4f593b86161dbeeac3803fa5281bdb60923daa9b`，下发 `d7ef99aed`，
结果 `0d3637cf4`（集成 `f6499cfcc`），报告耗时修正 `a3c99eb37`。
PDS2022.2-SP6.1 build138931，PG2L200H-6 FBB676，6.061ns，固定
`flow_probe_gpu2.tcl`、duplication FALSE，无bitstream，单次运行。
原生报告为All Constraints Met；本次探针通过165MHz，不代表上板或整个GPU验收。

| 指标 | C03-B | C05 | C06 | C07 |
|---|---:|---:|---:|---:|
| Estimated Frequency MHz | 161.3424 | 164.2576 | 162.2060 | **168.5488** |
| Slow setup WNS/TNS ns | −0.137/−0.473 | −0.027/−0.027 | −0.104/−0.115 | **+0.128/0** |
| Slow负端点 | 10 | 1 | 2 | **0** |
| map LUT/FF | 27662/23851 | 27153/24393 | 27417/24409 | **27660/24399** |
| post-PNR LUT/FF | 31429/23851 | 30916/24393 | 31206/24409 | **31414/24399** |

C07其他角：Slow hold +0.121/0ns，Fast setup +2.484/0ns，Fast hold +0.099/0ns。
分布RAM2882、APM47、DRM18，均未增加。CLMA为23761 LUT/16290 FF/8047 cells，
CLMS为7653 LUT/8109 FF/2608 cells。

相对C05：map +507 LUT/+6 FF，PNR +498/+6；相对完整矩形C03-B：map −2 LUT、
PNR −15 LUT、FF +548。Yosys代理+30 LUT/+6 FF不能替代以上实际映射成本。
各模块map相对C05：front +24/+1、setup +141/0、shade +108/+5、tex +133/−1；
tex_addr RTL未改仍变化+127 LUT，故不能将全设计增量全部归因于修改语句。

## 路径族证据

以下为Slow前2000条内实际最差路径，窗口外未出现项不声称具体裕量。

| 族 | C06 | C07 |
|---|---:|---:|
| front/VRAM→p1_ep | −0.104ns/8级 | +0.128ns/7级 |
| setup common→q1_shift | +0.036ns/9级 | +0.356ns/11级 |
| plane地址→plane RAM | +0.097ns/4级 | +0.138ns/2级 |
| shade插值CE | +0.059ns/4级 | +0.327ns/3级 |
| tex ready→坐标RAM | +0.422ns/5级 | +0.484ns/4级 |

级数与slack分别记录，不能以单纯级数变化替代物理收益。C07最差p1_ep路径
logic1.557ns、route3.968ns；lane_sel路径网fanout96、延迟1.620ns。
共享plane_addr每位map扇出770，q_row780，tex advance1346；说明共享分发
仍有物理成本，但本次所有受约束路径通过，未据此自动启动复制开关实验。
p1_mag及p1→p2_shift未进入前2000，不能从缺失推断它们的确切裕量。
原生45组拥塞plot/net-info由任务artifacts保留位置/读数，不作未经证实的因果归类。

## 功能范围和性能

同日C07 perf报告：setup3000图元/13354属性（含24组边界）和独立整包检查通过。
三角形三个变体24242/14295/14295拍、首片元268拍；矩形8880像素9327拍，
暖cache首片元143/142拍；与C05相同。稳态三角形单/双纹理1792对分别3584/7168拍，
矩形NEAREST/LINEAR分别1792/3584拍。相对C03-B，矩形混合包多46拍约0.50%，
三角形多2–4拍，已在C05阶段记录，C07未再增加。

此版本覆盖三角形和矩形T路径。setup单元支持点/线数学输入，不等于端到端点线
已接通：front仅区分矩形与其他图元，geom仍为三角形，output覆盖仍为255。
点线和后续G/P集成尚未完成，不能以本次165MHz通过替代这些功能。

## 复现与原始证据

任务卡和精简原文位于 `tasks/win/20261203-c07-gpu2-codex-exponents/`；
完整原生报告在 `G:/orca/gpu2-codex-c07/EdRV32-FPGA/gpu2_tile`。
命令 `pds_shell.exe -file run_tile.tcl -work_dir G:/orca/gpu2-codex-c07/EdRV32-FPGA/gpu2_tile -project_name gpu2_tile`，
Tcl/IP配置见任务卡。compile18s、synthesize1m58s、map31s、PNR7m33s、
report45s，共11m05s，来自stages.log并经Windows worker原始日志核实。
本轮无RTL再修改、无需重跑已通过回归；采用理由见joint-optimization设计记录。
