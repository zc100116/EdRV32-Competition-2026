# 卡 180 结果
- HEAD 0821390d2b1b7e2e208216a0e3dfdf6feabddecf；PDS 2022.2-SP6.1 build138931；PG2L200H-6 FBB676。
- 复现：工程目录运行 pds_shell.exe -file run_tile.tcl -work_dir G:/orca/p180/EdRV32-FPGA/gpu2_tile -project_name gpu2_tile。
- 5种IDF从卡179复制重新生成，均0错误0告警；包装源哈希逐种相同，端口一致；ROM相对文件名、HEX初始化。
- 综合IP实例数（16x32/32x32/64x32/data36/p18）：112/16/36/16/1。
## 时序
- 已布通，迭代51未布通0；布局后WNS +0.543 ns/TNS 0；无比特流、未上板。
- Slow WNS/TNS/WHS/THS：0.066/0.000/0.108/0.000 ns；Fast：2.087/0.000/0.066/0.000 ns。
- 原生估算166.8057 MHz，满足165 MHz，未达到WNS≥+0.3 ns目标；Slow前2000条<+0.3 ns共90条。
- Slow前200起点：u_tile/u_shade	124；u_tile/u_output	36；u_tile/u_setup	12；u_tile/u_fetch	9；u_tile/u_front	9；u_tile/u_tex	5；u_tile/u_vram	3；u_tile/u_geom	2。
- 最差5条setup（起点→终点；裕量ns；级数）：
- u_tile/u_fetch/job_target_w_r[7]/opit_0/CLK → u_tile/u_fetch/N439/gopapm/X[6]；0.066；2。
- u_tile/u_shade/ib_r[3]/opit_0_inv_L6Q_perm/CLK → u_tile/u_shade/g_job[2].u_job/u_ip/u_ipm_distributed_sdpram_ip_lutram_gpu2_tile_16x32/mem_doreg[21]/opit_0_32X2DL6QL5Q/RADDR[0]；0.075；4。
- u_tile/u_shade/ib_r[3]/opit_0_inv_L6Q_perm/CLK → u_tile/u_shade/g_job[2].u_job/u_ip/u_ipm_distributed_sdpram_ip_lutram_gpu2_tile_16x32/mem_doreg[29]/opit_0_32X2DL6QL5Q/RADDR[0]；0.096；4。
- u_tile/u_shade/u_rect_gen/t_hi1_r[24]/opit_0_AQ_perm/CLK → u_tile/u_shade/u_rect_gen/slot1_r[144]/opit_0/D；0.096；5。
- u_tile/u_shade/ib_r[3]/opit_0_inv_L6Q_perm/CLK → u_tile/u_shade/g_job[7].u_job/u_ip/u_ipm_distributed_sdpram_ip_lutram_gpu2_tile_16x32/mem_doreg[3]/opit_0_32X2DL6QL5Q/RADDR[1]；0.102；4。
## 资源
- 总map LUT/FF/APM/DRM/分布式RAM：29453/27985/47/17/2924；完整T 29010/25990；探针443/1995。
- CLMA 8419/30075 (28%)；CLMS 2898/9875 (30%)；控制集290。
- 卡179：29416 LUT/27984 FF，166.0854 MHz，WNS +0.040 ns；本卡LUT +37、FF +1。
- slack_hist（<0、0～0.1、0.1～0.2、0.2～0.3、0.3～0.5、≥0.5 ns）：0/4/19/67/327/1583。

|实例|本卡map LUT/FF/APM/DRM|卡179同口径|
|---|---|---|
|u_tile/u_fetch|695/1141/1/0|700/1141/1/0|
|u_tile/u_vram|387/768/0/0|387/768/0/0|
|u_tile/u_front|1819/1036/0/0|1824/1035/0/0|
|u_tile/u_geom|2642/1785/6/0.5|2606/1785/6/0.5|
|u_tile/u_setup|7650/5149/18/0|7665/5148/18/0|
|u_tile/u_shade|8799/9090/4/0.5|8831/9091/4/0.5|
|u_tile/u_tex|6043/6082/18/16|6011/6082/18/16|
|u_tile/u_output|969/931/0/0|941/931/0/0|
|u_tile/u_front/u_rect|990/625/0/0|994/625/0/0|
|u_tile/u_setup/u_na|364/160/0/0|369/160/0/0|
|u_tile/u_setup/u_nb|481/223/0/0|455/223/0/0|
|u_tile/u_setup/u_nc|405/187/0/0|403/187/0/0|
|u_tile/u_setup/u_plus|977/624/0/0|994/624/0/0|
|u_tile/u_setup/u_c1|676/187/0/0|675/187/0/0|
|u_tile/u_setup/u_c2|683/188/0/0|683/187/0/0|
|u_tile/u_setup/u_offset|1229/734/3/0|1236/734/3/0|
|u_tile/u_shade/u_raster|1028/581/0/0|1026/581/0/0|
|u_tile/u_shade/u_rect_gen|745/1077/0/0|744/1077/0/0|
|u_tile/u_shade/u_persp|1100/1081/4/0.5|1158/1081/4/0.5|
|u_tile/u_shade/u_lod|1190/894/0/0|1163/894/0/0|
|u_tile/u_tex/u_level|26/0/0/0|22/0/0/0|
|u_tile/u_tex/u_addr|1945/1469/2/0|1925/1469/2/0|
|u_tile/u_tex/u_tags|1493/1497/0/0|1488/1496/0/0|
|u_tile/u_tex/u_data|1827/1596/0/16|1827/1596/0/16|
|u_tile/u_tex/u_filter|455/985/16/0|455/985/16/0|
- 子实例含于父实例；完整map层次见resource_hier.txt；模块最差裕量见module_worst.txt。
## 各阶段用时
- project 2026-12-07T18:28:53+00:00 0.000；ip_generate 2026-12-07T18:28:53+00:00 27.000；compile 2026-12-07T18:29:20+00:00 20.000；synthesize 2026-12-07T18:29:40+00:00 103.000；dev_map 2026-12-07T18:31:23+00:00 25.000；pnr 2026-12-07T18:31:48+00:00 443.000；report_timing 2026-12-07T18:39:11+00:00 47.000
## 问题与偏离
- 开工G盘剩余55.54 GiB，同时PDS工程0；未改RTL/约束/流程脚本/包装模块，未重跑。
- 首阶段前Flow-0048/0163及空E:已知预解析问题照录；正式阶段无E:；fold_o/rst_n_i未约束警告保留。
- 布局WNS已ask，协调者停止未答；按卡不等回复继续。
- setup/hold前200和前20跨Slow/Fast排序；2000条与模块分组/分桶仅Slow。
- 卡115提取脚本沿用卡179路径适配版本，分组沿用卡175；未加额外检查。
- 收尾：worktree remove和工程中间文件清理，保留ipcore、驱动、run_tile.log与reports；工程中间文件清理被自动审批拒绝（rejected: blocked by policy），照录且未换方式删除，留待用户手工清理。
## 本地路径
- 工程 G:/orca/p180/EdRV32-FPGA/gpu2_tile；驱动run_tile.tcl/launch.ps1；日志run_tile.log。
- 原生报告 reports/device_map、reports/place_route、reports/report_timing、reports/synthesize；完整文件未入库。

