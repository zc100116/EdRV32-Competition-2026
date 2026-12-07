# 卡 178 结果
- HEAD 11027876c5d69786c85002b6b56b3731b851c933；PDS 2022.2-SP6.1 build138931；PG2L200H-6 FBB676。
- 复现：工程目录运行 pds_shell.exe -file run_tile.tcl -work_dir G:/orca/p178/EdRV32-FPGA/gpu2_tile -project_name gpu2_tile。
- 5种IDF从卡177复制重新生成，均0错误0告警；生成包装源逐种比较一致；ROM相对文件名、HEX初始化。
- 综合IP实例数（16x32/32x32/64x32/data36/p18）：112/16/36/16/1。
## 时序
- 已布通，迭代48未布通0；布局WNS +0.275 ns/TNS 0；无比特流、未上板。
- Slow WNS/TNS/WHS/THS：0.134/0.000/0.135/0.000 ns；Fast：2.525/0.000/0.100/0.000 ns。
- 原生估算168.7194 MHz；满足165 MHz，未达到WNS≥+0.3 ns目标；Slow前2000条<+0.3 ns共35条。
- Slow前200起点：u_tile/u_tex 119；u_tile/u_shade 50；u_tile/u_setup 19；u_tile/u_geom 7；probe stimulus/observe 4；u_tile/u_fetch 1。
- 最差5条setup（起点→终点；裕量ns；级数）：
- u_tile/u_tex/u_tags/g_bank[1].u_tag/g_part[3].u_part/read_r[15]/opit_0_64X1DQ/CLK → u_tile/u_tex/u_tags/g_bank[1].u_tag/g_part[1].u_part/read_r[29]/opit_0_64X1DQ/WE；0.134；7。
- u_tile/u_setup/v_r[26]/opit_0_inv_L6QL5Q1_perm/CLK → u_tile/u_setup/u_plus/s1_q_r[6]/opit_0_L7Q_perm/B1；0.142；7。
- u_tile/u_tex/u_tags/g_bank[1].u_tag/g_part[3].u_part/read_r[15]/opit_0_64X1DQ/CLK → u_tile/u_tex/u_tags/g_bank[1].u_tag/g_part[3].u_part/read_r[24]/opit_0_64X1DQ/WE；0.153；7。
- u_tile/u_tex/u_tags/g_bank[1].u_tag/g_part[3].u_part/read_r[15]/opit_0_64X1DQ/CLK → u_tile/u_tex/u_tags/g_bank[1].u_tag/g_part[3].u_part/read_r[25]/opit_0_64X1DQ/WE；0.153；7。
- u_tile/u_shade/u_raster/clip_y1_r[1]/opit_0/CLK → u_tile/u_shade/u_raster/out_mask_r[2]/opit_0_AQ_perm/I3；0.177；6。
## 资源
- 总map LUT/FF/APM/DRM/分布式RAM：29364/27775/47/17/2924；完整T 28921/25780；探针443/1995。
- CLMA 8280/30075 (28%)；CLMS 2858/9875 (29%)；控制集287。
- 卡177完整T LUT/FF 28979/25083，165.9200 MHz，WNS +0.034 ns；本卡LUT -58、FF +697。
- slack_hist（<0、0～0.1、0.1～0.2、0.2～0.3、0.3～0.5、≥0.5 ns）：0/0/6/29/292/1673。

|实例|本卡map LUT/FF/APM/DRM|卡177同口径|
|---|---|---|
|u_tile/u_fetch|700/1141/1/0|694/1141/1/0|
|u_tile/u_vram|387/768/0/0|387/768/0/0|
|u_tile/u_front|1822/1035/0/0|2101/1034/0/0|
|u_tile/u_geom|2609/1785/6/0.5|2672/1733/6/0.5|
|u_tile/u_setup|7697/5145/18/0|7850/5136/18/0|
|u_tile/u_shade|8829/9091/4/0.5|8397/8457/4/0.5|
|u_tile/u_tex|5930/5876/18/16|5931/5875/18/16|
|u_tile/u_output|941/931/0/0|941/931/0/0|
|u_tile/u_front/u_rect|993/625/0/0|992/625/0/0|
|u_tile/u_setup/u_na|376/160/0/0|357/160/0/0|
|u_tile/u_setup/u_nb|455/223/0/0|459/223/0/0|
|u_tile/u_setup/u_nc|404/187/0/0|400/187/0/0|
|u_tile/u_setup/u_plus|1044/624/0/0|1042/624/0/0|
|u_tile/u_setup/u_c1|675/187/0/0|682/181/0/0|
|u_tile/u_setup/u_c2|683/187/0/0|683/181/0/0|
|u_tile/u_setup/u_offset|1236/734/3/0|1237/734/3/0|
|u_tile/u_shade/u_raster|1028/581/0/0|1026/581/0/0|
|u_tile/u_shade/u_rect_gen|743/1077/0/0|747/1077/0/0|
|u_tile/u_shade/u_persp|1157/1081/4/0.5|1159/1081/4/0.5|
|u_tile/u_shade/u_lod|1160/894/0/0|1161/894/0/0|
|u_tile/u_tex/u_level|22/0/0/0|22/0/0/0|
|u_tile/u_tex/u_addr|1917/1469/2/0|1919/1469/2/0|
|u_tile/u_tex/u_tags|1412/1290/0/0|1412/1289/0/0|
|u_tile/u_tex/u_data|1827/1596/0/16|1826/1596/0/16|
|u_tile/u_tex/u_filter|455/985/16/0|456/985/16/0|
- 子实例含于父实例；完整map层次见resource_hier.txt；起点分组最差裕量见module_worst.txt。
## 各阶段用时
- project 2026-12-07T17:51:53.003970+00:00 0.003；ip_generate 2026-12-07T17:51:53.006970+00:00 29.023；compile 2026-12-07T17:52:22.030016+00:00 21.991；synthesize 2026-12-07T17:52:44.020591+00:00 107.278；dev_map 2026-12-07T17:54:31.298117+00:00 27.001；pnr 2026-12-07T17:54:58.299601+00:00 379.729；report_timing 2026-12-07T18:01:18.028627+00:00 47.394
## 问题与偏离
- 开工G盘剩余60.50 GB，同时PDS工程0；未改RTL/约束/脚本/包装模块，未重跑。
- 首阶段前Flow-0048/0163和空E:按已知预解析问题照录；正式阶段无E:；fold_o/rst_n_i未约束警告保留。
- 布局WNS已ask；协调者停止未回复，按任务卡继续完成。
- setup/hold前200和前20跨Slow/Fast排序；2000条与模块/分桶均Slow。
- 卡115提取脚本沿用卡177路径适配版本；分组与分桶沿用卡177口径。
- 收尾：工程中间文件清理被自动审批拒绝（rejected: blocked by policy），照录且未换方式删除，留待手工清理；worktree remove；其他卡目录未动。
## 本地路径
- 工程 G:/orca/p178/EdRV32-FPGA/gpu2_tile；驱动run_tile.tcl/launch.ps1；日志run_tile.log。
- 原生报告 reports/device_map、reports/place_route、reports/report_timing、reports/synthesize；完整文件未入库。

