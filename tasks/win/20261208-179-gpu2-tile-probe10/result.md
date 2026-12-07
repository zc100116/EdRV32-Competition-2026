# 卡 179 结果
- HEAD 1fbc8e6e8d8633799570d2e7502676e6e0aa2aba；PDS 2022.2-SP6.1 build138931；PG2L200H-6 FBB676。
- 复现：工程目录运行 pds_shell.exe -file run_tile.tcl -work_dir G:/orca/p179/EdRV32-FPGA/gpu2_tile -project_name gpu2_tile。
- 5种IDF从卡178复制重新生成，均0错误0告警；生成包装源逐种哈希一致；ROM相对文件名、HEX初始化。
- 综合IP实例数（16x32/32x32/64x32/data36/p18）：112/16/36/16/1。
## 时序
- 已布通，迭代40未布通0；布局WNS +0.447 ns/TNS 0；无比特流、未上板。
- Slow WNS/TNS/WHS/THS：0.040/0.000/0.138/0.000 ns；Fast：2.585/0.000/0.100/0.000 ns。
- 原生估算166.0854 MHz；满足165 MHz，未达到WNS≥+0.3 ns目标；Slow前2000条<+0.3 ns共16条。
- Slow前200起点：u_tile/u_setup 81；u_tile/u_shade 51；u_tile/u_tex 37；u_tile/u_geom 11；probe stimulus/observe 10；u_tile/u_output 7；u_tile/u_front 2；u_tile/u_fetch 1。
- 最差5条setup（起点→终点；裕量ns；级数）：
- u_tile/u_shade/u_persp/s2_mag_r[0][51]/opit_0_AQQ_perm/CLK → u_tile/u_shade/u_persp/s3_st_r[2]/opit_0_AQ_perm/RS；0.040；5。
- u_tile/u_shade/u_persp/s2_mag_r[0][51]/opit_0_AQQ_perm/CLK → u_tile/u_shade/u_persp/s3_st_r[14]/opit_0_AQ_perm/RS；0.046；5。
- u_tile/u_setup/u_plus/bypass_exp_r[1][1]/opit_0/CLK → u_tile/u_setup/q1_shift_r[1][12]/opit_0_AQ_perm/CIN；0.140；13。
- u_tile/u_setup/u_plus/bypass_exp_r[1][1]/opit_0/CLK → u_tile/u_setup/q1_shift_r[2][12]/opit_0_AQ_perm/CIN；0.140；13。
- u_tile/u_shade/u_persp/s2_mag_r[0][51]/opit_0_AQQ_perm/CLK → u_tile/u_shade/u_persp/s3_st_r[6]/opit_0_AQ_perm/RS；0.179；5。
## 资源
- 总map LUT/FF/APM/DRM/分布式RAM：29416/27984/47/17/2924；完整T 28973/25989；探针443/1995。
- CLMA 8501/30075 (29%)；CLMS 2809/9875 (29%)；控制集287。
- 卡178总LUT/FF 29364/27775，168.7194 MHz，WNS +0.134 ns；本卡LUT +52、FF +209。
- slack_hist（<0、0～0.1、0.1～0.2、0.2～0.3、0.3～0.5、≥0.5 ns）：0/2/3/11/82/1902。

|实例|本卡map LUT/FF/APM/DRM|卡178同口径|
|---|---|---|
|u_tile/u_fetch|700/1141/1/0|700/1141/1/0|
|u_tile/u_vram|387/768/0/0|387/768/0/0|
|u_tile/u_front|1824/1035/0/0|1822/1035/0/0|
|u_tile/u_geom|2606/1785/6/0.5|2609/1785/6/0.5|
|u_tile/u_setup|7665/5148/18/0|7697/5145/18/0|
|u_tile/u_shade|8831/9091/4/0.5|8829/9091/4/0.5|
|u_tile/u_tex|6011/6082/18/16|5930/5876/18/16|
|u_tile/u_output|941/931/0/0|941/931/0/0|
|u_tile/u_front/u_rect|994/625/0/0|993/625/0/0|
|u_tile/u_setup/u_na|369/160/0/0|376/160/0/0|
|u_tile/u_setup/u_nb|455/223/0/0|455/223/0/0|
|u_tile/u_setup/u_nc|403/187/0/0|404/187/0/0|
|u_tile/u_setup/u_plus|994/624/0/0|1044/624/0/0|
|u_tile/u_setup/u_c1|675/187/0/0|675/187/0/0|
|u_tile/u_setup/u_c2|683/187/0/0|683/187/0/0|
|u_tile/u_setup/u_offset|1236/734/3/0|1236/734/3/0|
|u_tile/u_shade/u_raster|1026/581/0/0|1028/581/0/0|
|u_tile/u_shade/u_rect_gen|744/1077/0/0|743/1077/0/0|
|u_tile/u_shade/u_persp|1158/1081/4/0.5|1157/1081/4/0.5|
|u_tile/u_shade/u_lod|1163/894/0/0|1160/894/0/0|
|u_tile/u_tex/u_level|22/0/0/0|22/0/0/0|
|u_tile/u_tex/u_addr|1925/1469/2/0|1917/1469/2/0|
|u_tile/u_tex/u_tags|1488/1496/0/0|1412/1290/0/0|
|u_tile/u_tex/u_data|1827/1596/0/16|1827/1596/0/16|
|u_tile/u_tex/u_filter|455/985/16/0|455/985/16/0|
- 子实例含于父实例；完整map层次见resource_hier.txt；起点分组最差裕量见module_worst.txt。
## 各阶段用时
- project 2026-12-07T18:13:43+00:00 0.000；ip_generate 2026-12-07T18:13:43+00:00 29.000；compile 2026-12-07T18:14:12+00:00 20.000；synthesize 2026-12-07T18:14:32+00:00 101.000；dev_map 2026-12-07T18:16:13+00:00 26.000；pnr 2026-12-07T18:16:39+00:00 351.000；report_timing 2026-12-07T18:22:30+00:00 48.000
## 问题与偏离
- 开工G盘剩余55.97 GB，同时PDS工程0；未改RTL/约束/流程脚本/包装模块，未重跑。
- 首阶段前Flow-0048/0163和空E:按已知预解析问题照录；正式阶段无E:；fold_o/rst_n_i未约束警告保留。
- 布局WNS已ask；协调者停止未回复，依任务卡继续完成。
- setup/hold前200和前20跨Slow/Fast排序；2000条与模块/分桶均Slow。
- 卡115提取脚本沿用卡178路径适配版本；分组与分桶沿用卡175口径。
- 收尾：worktree remove；工程中间文件清理命令被自动审批拒绝（rejected: blocked by policy），照录且未换方式删除，留待用户手工清理；其他卡目录未动。
## 本地路径
- 工程 G:/orca/p179/EdRV32-FPGA/gpu2_tile；驱动run_tile.tcl/launch.ps1；日志run_tile.log。
- 原生报告 reports/device_map、reports/place_route、reports/report_timing、reports/synthesize；完整文件未入库。

