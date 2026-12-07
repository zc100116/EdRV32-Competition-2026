# 卡 177 结果
- HEAD 73ebb6930b0f799e522aab9a3ec1cd0e39bb42f0；PDS 2022.2-SP6.1 build138931；PG2L200H-6 FBB676。
- 复现：工程目录运行 pds_shell.exe -file run_tile.tcl -work_dir G:/orca/p177/EdRV32-FPGA/gpu2_tile -project_name gpu2_tile。
- 5种IDF从卡176复制重新生成，均0错误0告警，生成端口逐种核对一致；ROM相对文件名、HEX初始化。
- 综合IP实例数（16x32/32x32/64x32/data36/p18）：112/16/36/16/1。
## 时序
- 已布通，迭代54未布通0；布局WNS +0.118 ns/TNS 0；无比特流、未上板。
- Slow WNS/TNS/WHS/THS：0.034/0.000/0.101/0.000 ns；Fast：2.434/0.000/0.100/0.000 ns。
- 原生估算165.9200 MHz；满足165 MHz，未达到WNS≥+0.3 ns目标；Slow前2000条<+0.3 ns共41条。
- Slow前200起点：u_tile/u_tex 60；u_tile/u_front 44；u_tile/u_geom 40；u_tile/u_shade 25；u_tile/u_setup 21；u_tile/u_output 8；probe stimulus/observe 1；u_tile/u_fetch 1。
- 最差5条setup（起点→终点；裕量ns；级数）：
- u_tile/u_front/attr_f2_r[4]/opit_0_L6Q_perm/CLK → u_tile/u_setup/p1_ep_r[2][8]/opit_0_AQ_perm/CIN；0.034；7。
- u_tile/u_front/attr_f0_r[3]/opit_0_L6Q_perm/CLK → u_tile/u_setup/p1_ep_r[0][8]/opit_0_AQ_perm/CIN；0.067；7。
- u_tile/u_front/attr_f1_r[3]/opit_0_L6Q_perm/CLK → u_tile/u_setup/p1_ep_r[1][8]/opit_0_AQ_perm/CIN；0.094；7。
- u_tile/u_setup/u_c2/s1_shift_r[2]/opit_0_L6Q_perm/CLK → u_tile/u_setup/u_c2/s2_tie_r/opit_0_L6Q_perm/I4；0.129；6。
- u_tile/u_front/attr_f2_r[4]/opit_0_L6Q_perm/CLK → u_tile/u_setup/p1_ep_r[2][4]/opit_0_AQ_perm/CIN；0.132；6。
## 资源
- 总map LUT/FF/APM/DRM/分布式RAM：29422/27078/47/17/2924；完整T 28979/25083；探针443/1995。
- Use of CLMA                       | 8375      | 30075         | 28；Use of CLMS                       | 2868      | 9875          | 30；控制集 285。
- 卡176完整T 28563/24836，166.2787 MHz，WNS +0.047 ns；本卡LUT +416、FF +247。
- slack_hist（<0、0～0.1、0.1～0.2、0.2～0.3、0.3～0.5、≥0.5 ns）：0/3/7/31/221/1738。

|实例|本卡map LUT/FF/APM/DRM|卡176同口径|
|---|---|---|
|u_tile/u_fetch|694/1141/1/0|697/1141/1/0|
|u_tile/u_vram|387/768/0/0|387/768/0/0|
|u_tile/u_front|2101/1034/0/0|1717/983/0/0|
|u_tile/u_geom|2672/1733/6/0.5|2683/1733/6/0.5|
|u_tile/u_setup|7850/5136/18/0|7866/5136/18/0|
|u_tile/u_shade|8397/8457/4/0.5|8319/8376/4/0.5|
|u_tile/u_tex|5931/5875/18/16|5943/5760/18/16|
|u_tile/u_output|941/931/0/0|945/931/0/0|
|u_tile/u_front/u_rect|992/625/0/0|995/625/0/0|
|u_tile/u_setup/u_na|357/160/0/0|357/160/0/0|
|u_tile/u_setup/u_nb|459/223/0/0|460/223/0/0|
|u_tile/u_setup/u_nc|400/187/0/0|403/187/0/0|
|u_tile/u_setup/u_plus|1042/624/0/0|1055/624/0/0|
|u_tile/u_setup/u_c1|682/181/0/0|682/181/0/0|
|u_tile/u_setup/u_c2|683/181/0/0|682/181/0/0|
|u_tile/u_setup/u_offset|1237/734/3/0|1237/734/3/0|
|u_tile/u_shade/u_raster|1026/581/0/0|958/512/0/0|
|u_tile/u_shade/u_rect_gen|747/1077/0/0|745/1077/0/0|
|u_tile/u_shade/u_persp|1159/1081/4/0.5|1160/1081/4/0.5|
|u_tile/u_shade/u_lod|1161/894/0/0|1160/894/0/0|
|u_tile/u_tex/u_level|22/0/0/0|22/0/0/0|
|u_tile/u_tex/u_addr|1919/1469/2/0|1926/1469/2/0|
|u_tile/u_tex/u_tags|1412/1289/0/0|1412/1174/0/0|
|u_tile/u_tex/u_data|1826/1596/0/16|1829/1597/0/16|
|u_tile/u_tex/u_filter|456/985/16/0|456/985/16/0|
- 子实例含于父实例；完整map层次见resource_hier.txt，按起点分组的最差裕量见module_worst.txt。
## 各阶段用时
- project 2026-12-07T17:29:40.851057+00:00 0.003；ip_generate 2026-12-07T17:29:40.854064+00:00 29.999；compile 2026-12-07T17:30:10.852598+00:00 22.759；synthesize 2026-12-07T17:30:33.612050+00:00 113.821；dev_map 2026-12-07T17:32:27.432690+00:00 29.552；pnr 2026-12-07T17:32:56.984299+00:00 448.444；report_timing 2026-12-07T17:40:25.428632+00:00 57.194
## 问题与偏离
- 开工G盘剩余60.96 GB，同时PDS工程0；未改RTL/约束/脚本/包装模块，未重跑。
- 首阶段前Flow-0048/0163和空E:按已知预解析问题照录；正式阶段无E:；fold_o/rst_n_i未约束警告保留。
- 布局后WNS已ask；协调者停止未回复，依卡继续完成；未自行重跑。
- setup/hold前200和前20跨Slow/Fast排序；2000条与模块/分桶均Slow；提取时修正本地UTF-8读取。
- 卡115提取脚本复制适配路径，分组与分桶沿用卡176口径。
- 收尾：工程中间文件删除被自动审批拒绝（rejected: blocked by policy），按卡照录、未换方式删除；已ask，留待手工清理；卡176未动。
## 本地路径
- 工程 G:/orca/p177/EdRV32-FPGA/gpu2_tile；驱动run_tile.tcl/launch.ps1；日志run_tile.log。
- 原生报告 reports/device_map、reports/place_route、reports/report_timing、reports/synthesize；完整文件未入库。
