# 卡 172 结果
- HEAD 116b402c47be45d03513a8ea93fa038aefaa3616；PDS 2022.2-SP6.1 build 138931；PG2L200H-6 FBB676。
- 复现：工程目录运行 pds_shell.exe -file run_tile.tcl -work_dir G:/orca/p172/EdRV32-FPGA/gpu2_tile -project_name gpu2_tile。
- 5种IP从卡171复制IDF并重新生成，均0错误0告警；模块/端口/位宽/深度/读寄存配置与说明一致；ROM相对路径HEX初始化。
- 综合层次IP实例数（16x32/32x32/64x32/sdp36/p18）：112/17/33/16/1；按snr生成IP内部实例行计数（优化后）。
## 时序
- 已布通，最终未布通0；布局后WNS -0.908 ns；无比特流，未上板。
- Slow WNS/TNS/WHS/THS：-0.607/-21.592/0.143/0.000 ns。
- Fast WNS/TNS/WHS/THS：1.802/0.000/0.100/0.000 ns。
- 原生估算频率149.9700 MHz，未满足165 MHz；卡171为131.1132 MHz。
- Slow前200条setup按起点模块：u_tile/u_shade 124；u_tile/u_tex 38；u_tile/u_front 12；u_tile/u_vram 12；u_tile/u_setup 8；probe stimulus/observe 6。
- 最差5条setup（起点→终点；裕量ns；逻辑级数）：
- u_tile/u_tex/u_addr/a0_info_r[0]/opit_0_srl/CLK → u_tile/u_tex/u_addr/a2_level_base_r[23]/opit_0_AQ_perm/CIN；-0.607；13。
- u_tile/u_tex/u_addr/a0_info_r[0]/opit_0_srl/CLK → u_tile/u_tex/u_addr/a2_level_base_r[19]/opit_0_AQ_perm/CIN；-0.518；12。
- u_tile/u_shade/u_lod/s1_valid_r/opit_0_inv_L6QL5Q1_perm/CLK → u_tile/u_shade/u_lod/g_delta[0].u_delta/s1_b_r[16]/opit_0_L6Q_perm/I2；-0.490；14。
- u_tile/u_shade/u_lod/s1_valid_r/opit_0_inv_L6QL5Q1_perm/CLK → u_tile/u_shade/u_lod/g_delta[0].u_delta/s1_b_r[18]/opit_0_L6Q_perm/I3；-0.479；14。
- g_stimulus[5].lfsr_r[4]/opit_0_inv_srl/CLK → u_tile/u_fetch/first_addr_r[30]/opit_0_AQ_perm/CIN；-0.470；8。
## 资源
- 总map LUT/FF/APM/DRM/分布式RAM：24577/21637/46/17.5/2834；CLMA 7237/30075（25%）；CLMS 2557/9875（26%）。
- Number of unique control sets : 183；完整T map LUT 24433（卡171 24585）；探针激励/观察144 LUT、1408 FF。
|实例|本卡map LUT/FF/APM/DRM|卡171同口径|
|---|---|---|
|u_tile/u_fetch|680/1120/1/0|682/1120/1/0|
|u_tile/u_vram|387/768/0/0|387/768/0/0|
|u_tile/u_front|537/241/0/0|537/240/0/0|
|u_tile/u_geom|1739/1335/6/0.5|1726/1335/6/0.5|
|u_tile/u_setup|8077/5052/18/0|8268/5037/18/0|
|u_tile/u_shade|7168/6556/4/1|7194/6549/4/0.5|
|u_tile/u_tex|5266/4289/17/16|5209/4288/17/16|
|u_tile/u_output|573/860/0/0|576/861/0/0|
|u_tile/u_setup/u_c1|683/181/0/0|683/181/0/0|
|u_tile/u_setup/u_c2|684/181/0/0|684/181/0/0|
|u_tile/u_setup/u_na|382/154/0/0|379/154/0/0|
|u_tile/u_setup/u_nb|470/199/0/0|473/199/0/0|
|u_tile/u_setup/u_nc|407/185/0/0|419/185/0/0|
|u_tile/u_setup/u_offset|1234/734/3/0|1232/734/3/0|
|u_tile/u_setup/u_plus|1049/565/0/0|931/552/0/0|
|u_tile/u_shade/u_lod|1267/821/0/0.5|1301/813/0/0|
|u_tile/u_shade/u_persp|1139/1078/4/0.5|1135/1078/4/0.5|
|u_tile/u_shade/u_raster|687/414/0/0|688/414/0/0|
|u_tile/u_tex/u_addr|1414/847/1/0|1361/847/1/0|
|u_tile/u_tex/u_data|1827/1259/0/16|1826/1258/0/16|
|u_tile/u_tex/u_filter|405/650/16/0|405/650/16/0|
|u_tile/u_tex/u_level|19/0/0/0|19/0/0/0|
|u_tile/u_tex/u_tags|1422/1174/0/0|1421/1174/0/0|
- 子模块包含在父模块中；0.5 DRM为原生报告资源归属，不取整；完整层次见resource_hier.txt。
## 各阶段用时
- project 0s；IP生成26s；compile 16s；synthesize 83s；dev_map 23s；pnr 333s；report_timing 42s。
## 问题与偏离
- 开工PDS工程0；预解析Flow-0048/0163照录，正式主流程无后续E:；未改RTL、约束、流程脚本或包装模块。
- 原生rst_n_i/fold_o未约束警告保留；布局后WNS已通过ask报告，协调者答复继续。
- setup/hold各Slow/Fast 2000条；前200与明细取跨corner最差值，模块分组仅Slow前200/2000条；无表示未进入样本。
- 提取脚本路径适配；日志时间戳先转ISO格式供原脚本解析。
- 工程中间文件与提取脚本清理被自动审批拒绝：rejected: blocked by policy；未换方式重试，目录保留。
## 本地路径
- 工程 G:/orca/p172/EdRV32-FPGA/gpu2_tile；驱动run_tile.tcl/run_tile.ps1，日志run_tile.log。
- 原生报告 reports/device_map/*.dmr、reports/place_route/*.prr、reports/synthesize/*.snr及控制集、reports/report_timing/*.rtr。

