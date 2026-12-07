# 卡 176 结果
- HEAD 5d306db0493e1c079f29f688d78db1b4f739598d；PDS 2022.2-SP6.1 build138931；PG2L200H-6 FBB676。
- 复现：工程目录执行 pds_shell.exe -file run_tile.tcl -work_dir G:/orca/p176/EdRV32-FPGA/gpu2_tile -project_name gpu2_tile。
- 5种IP重新生成均0错误0告警；4种复制175 IDF核对模块/端口/位宽/深度一致，ROM相对路径HEX初始化。
- 综合内部IP实例数（16x32/32x32/64x32/data36/p18）：112/16/36/16/1。
- 新RAM：wr_data[35:0], wr_addr[9:0], wr_en, wr_clk, wr_rst, rd_data[35:0](out), rd_addr[9:0], rd_clk, rd_clk_en, rd_rst；其余为in。
- 新RAM IDF仅改模块名与OUTPUT_REG=true；生成OUTPUT_REG=1/RD_OCE_EN=0/FAB_REG=0/RD_CLK_EN=1，每实例1 DRM；端口符合创建说明。
## 时序
- 已布通，最终未布通0；布局WNS +0.410 ns/TNS 0；无比特流、未上板。
- Slow WNS/TNS/WHS/THS：0.047/0.000/0.139/0.000 ns；Fast：2.471/0.000/0.100/0.000 ns。
- 原生估算166.2787 MHz，满足165 MHz；未达到WNS≥+0.3 ns余量目标；Slow前2000条中<+0.3 ns共78条。
- Slow前200起点模块：u_tile/u_tex 134；u_tile/u_front 27；u_tile/u_setup 22；u_tile/u_shade 9；probe stimulus/observe 6；u_tile/u_geom 2。
- 最差5条setup（起点→终点；slack ns；级数）：
- u_tile/u_tex/u_tags/reserved_r[6]/opit_0_inv_AQ_perm/CLK → u_tile/u_shade/u_uword/u_ip/u_ipm_distributed_sdpram_ip_lutram_gpu2_tile_64x32/mem_doreg[29]/opit_0_64X1DQ/RADDR[1]；0.047；6。
- u_tile/u_front/sel0_r[2]/opit_0_L6Q_perm/CLK → u_tile/u_front/attr_f2_r[13]/opit_0_L6Q_perm/I1；0.064；1。
- u_tile/u_tex/u_tags/reserved_r[6]/opit_0_inv_AQ_perm/CLK → u_tile/u_shade/u_uword/u_ip/u_ipm_distributed_sdpram_ip_lutram_gpu2_tile_64x32/mem_doreg[28]/opit_0_64X1DQ/RADDR[2]；0.087；6。
- u_tile/u_tex/u_tags/reserved_r[6]/opit_0_inv_AQ_perm/CLK → u_tile/u_tex/u_tags/g_bank[3].u_tag/g_part[3].u_part/read_r[26]/opit_0_64X1DQ/WE；0.099；5。
- u_tile/u_tex/u_tags/reserved_r[6]/opit_0_inv_AQ_perm/CLK → u_tile/u_tex/u_tags/g_bank[3].u_tag/g_part[2].u_part/read_r[22]/opit_0_64X1DQ/WE；0.103；5。
## 资源
- 总map LUT/FF/APM/DRM/分布式RAM：29006/26831/47/17/2924；完整T 28563/24836；探针443/1995。
- Use of CLMA                       | 8152      | 30075         | 28；Use of CLMS                       | 2834      | 9875          | 29；控制集 285。
- 卡175完整T 27633/23008、152.0681 MHz、WNS -0.515 ns；本卡完整T LUT +930、FF +1828。
- slack_hist分桶（<0、0～0.1、0.1～0.2、0.2～0.3、0.3～0.5、≥0.5 ns）：0/4/26/48/398/1524。

|实例|本卡map LUT/FF/APM/DRM|卡175同口径|
|---|---|---|
|u_tile/u_fetch|697/1141/1/0|687/1140/1/0|
|u_tile/u_vram|387/768/0/0|387/768/0/0|
|u_tile/u_front|1717/983/0/0|1999/852/0/0.5|
|u_tile/u_geom|2683/1733/6/0.5|1740/1335/6/0.5|
|u_tile/u_setup|7866/5136/18/0|7975/5136/18/0|
|u_tile/u_shade|8319/8376/4/0.5|7953/7795/4/1|
|u_tile/u_tex|5943/5760/18/16|6006/5111/18/16|
|u_tile/u_output|945/931/0/0|880/863/0/0|
|u_tile/u_front/u_rect|995/625/0/0|959/584/0/0.5|
|u_tile/u_setup/u_na|357/160/0/0|353/160/0/0|
|u_tile/u_setup/u_nb|460/223/0/0|457/223/0/0|
|u_tile/u_setup/u_nc|403/187/0/0|393/187/0/0|
|u_tile/u_setup/u_plus|1055/624/0/0|1023/624/0/0|
|u_tile/u_setup/u_c1|682/181/0/0|685/181/0/0|
|u_tile/u_setup/u_c2|682/181/0/0|681/181/0/0|
|u_tile/u_setup/u_offset|1237/734/3/0|1235/734/3/0|
|u_tile/u_shade/u_raster|958/512/0/0|707/422/0/0|
|u_tile/u_shade/u_rect_gen|745/1077/0/0|740/1074/0/0|
|u_tile/u_shade/u_persp|1160/1081/4/0.5|1159/1081/4/0.5|
|u_tile/u_shade/u_lod|1160/894/0/0|1164/884/0/0.5|
|u_tile/u_tex/u_level|22/0/0/0|18/0/0/0|
|u_tile/u_tex/u_addr|1926/1469/2/0|1977/1136/2/0|
|u_tile/u_tex/u_tags|1412/1174/0/0|1414/1178/0/0|
|u_tile/u_tex/u_data|1829/1597/0/16|1834/1277/0/16|
|u_tile/u_tex/u_filter|456/985/16/0|455/985/16/0|
- 子模块包含于父模块；完整map层次见resource_hier.txt，一级与卡175相同子模块分组裕量见module_worst.txt。
## 各阶段用时
- project 2026-12-07T17:08:35+00:00 0.000；ip_generate 2026-12-07T17:08:35+00:00 30.000；compile 2026-12-07T17:09:05+00:00 22.000；synthesize 2026-12-07T17:09:27+00:00 110.000；dev_map 2026-12-07T17:11:17+00:00 28.000；pnr 2026-12-07T17:11:45+00:00 426.000；report_timing 2026-12-07T17:18:51+00:00 56.000
## 问题与偏离
- 开工G盘剩余54.73 GB、同时PDS工程0；未改RTL/约束/流程脚本/包装模块，未重跑。
- 首阶段前Flow-0048/0163及空E:照录；正式阶段无E:。fold_o/rst_n_i未约束警告保留。
- 布局WNS已ask，依任务卡不等回复继续；setup/hold前200与前20跨Slow/Fast排序，2000与分组仅Slow。
- map APM实测47（估算46）；不推算替代原生值。
- p175远端结果分支已确认、worktree remove成功；删除p175目录被自动策略拒绝 blocked by policy，协调者指示留给用户手工删除。
- 提取脚本从卡115复制适配路径/时间戳，补充Slow分组/分桶；未取得字段未推断。
## 本地路径
- 工程 G:/orca/p176/EdRV32-FPGA/gpu2_tile；驱动run_tile.tcl/launch.ps1；日志run_tile.log。
- 完整原生报告：reports/device_map/*.dmr、reports/place_route/*.prr及*.rtr、reports/synthesize/*.snr及控制集、reports/report_timing/*.rtr。
