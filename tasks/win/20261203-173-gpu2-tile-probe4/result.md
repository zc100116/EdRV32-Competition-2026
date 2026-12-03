# 卡 173 结果
- HEAD 3a95a8731667648e288c83a6505f7078753aa666；PDS 2022.2-SP6.1 build 138931；PG2L200H-6 FBB676。
- 复现：工程目录下 pds_shell.exe -file run_tile.tcl -work_dir G:/orca/p173/EdRV32-FPGA/gpu2_tile -project_name gpu2_tile。
- 5种IP从卡172复制IDF重新生成，均0错误0告警；模块/端口/位宽/深度/读寄存配置一致；ROM相对路径HEX初始化。
- 综合IP实例数（16x32/32x32/64x32/sdp36/p18）：112/17/33/16/1；按snr的IP内部实例行计数（优化后）。
## 时序
- 已布通，迭代37最终未布通0；布局后WNS -1.226 ns、TNS -23.233 ns；无比特流，未上板。
- Slow WNS/TNS/WHS/THS：-1.811/-22.059/0.111/0.000 ns。
- Fast WNS/TNS/WHS/THS：0.978/0.000/0.100/0.000 ns。
- 原生估算频率127.0325 MHz，未满足165 MHz；卡172为149.9700 MHz。
- Slow前200条setup按起点模块：u_tile/u_shade 82；u_tile/u_setup 69；probe stimulus/observe 19；u_tile/u_tex 13；u_tile/u_vram 7；u_tile/u_front 6；u_tile/u_fetch 3；u_tile/u_output 1。
- 最差5条setup（起点→终点；裕量ns；逻辑级数）：
- g_stimulus[5].lfsr_r[4]/opit_0_inv_srl/CLK → u_tile/u_fetch/first_addr_r[30]/opit_0_AQ_perm/CIN；-1.811；9。
- g_stimulus[5].lfsr_r[4]/opit_0_inv_srl/CLK → u_tile/u_fetch/first_addr_r[26]/opit_0_AQ_perm/CIN；-1.722；8。
- g_stimulus[5].lfsr_r[4]/opit_0_inv_srl/CLK → u_tile/u_fetch/first_addr_r[22]/opit_0_AQ_perm/CIN；-1.633；7。
- g_stimulus[5].lfsr_r[4]/opit_0_inv_srl/CLK → u_tile/u_fetch/first_addr_r[18]/opit_0_AQ_perm/CIN；-1.544；6。
- g_stimulus[5].lfsr_r[4]/opit_0_inv_srl/CLK → u_tile/u_fetch/first_addr_r[14]/opit_0_AQ_perm/CIN；-1.456；5。
## 资源
- 总map LUT/FF/APM/DRM/分布式RAM：24811/21924/46/17.5/2834；CLMA 7345/30075（25%）；CLMS 2546/9875（26%）。
- 控制集 189；完整T map LUT 24667（卡172 24433）、FF 20516；探针激励/观察 144 LUT、1408 FF。

|实例|本卡map LUT/FF/APM/DRM|卡172同口径|
|---|---|---|
|u_tile/u_fetch|681/1120/1/0|680/1120/1/0|
|u_tile/u_vram|387/768/0/0|387/768/0/0|
|u_tile/u_front|911/253/0/0|537/241/0/0|
|u_tile/u_geom|1738/1335/6/0.5|1739/1335/6/0.5|
|u_tile/u_setup|8097/5099/18/0|8077/5052/18/0|
|u_tile/u_shade|7079/6747/4/1|7168/6556/4/1|
|u_tile/u_tex|5196/4325/17/16|5266/4289/17/16|
|u_tile/u_output|571/861/0/0|573/860/0/0|
|u_tile/u_setup/u_c1|681/181/0/0|683/181/0/0|
|u_tile/u_setup/u_c2|681/181/0/0|684/181/0/0|
|u_tile/u_setup/u_na|382/154/0/0|382/154/0/0|
|u_tile/u_setup/u_nb|482/199/0/0|470/199/0/0|
|u_tile/u_setup/u_nc|411/185/0/0|407/185/0/0|
|u_tile/u_setup/u_offset|1235/734/3/0|1234/734/3/0|
|u_tile/u_setup/u_plus|1047/612/0/0|1049/565/0/0|
|u_tile/u_shade/u_lod|1177/1012/0/0.5|1267/821/0/0.5|
|u_tile/u_shade/u_persp|1145/1078/4/0.5|1139/1078/4/0.5|
|u_tile/u_shade/u_raster|687/414/0/0|687/414/0/0|
|u_tile/u_tex/u_addr|1351/868/1/0|1414/847/1/0|
|u_tile/u_tex/u_data|1827/1260/0/16|1827/1259/0/16|
|u_tile/u_tex/u_filter|405/649/16/0|405/650/16/0|
|u_tile/u_tex/u_level|19/0/0/0|19/0/0/0|
|u_tile/u_tex/u_tags|1416/1174/0/0|1422/1174/0/0|
- 子模块含在父模块中；0.5 DRM保留原生归属；完整层次见resource_hier.txt。
## 各阶段用时
- project 0.0s；ip_generate 28.9s；compile 14.0s；synthesize 92.1s；dev_map 24.5s；pnr 360.1s；report_timing 46.6s。
## 问题与偏离
- 开工G盘剩余74.4 GB、PDS工程0；未改RTL、约束、流程脚本或包装模块；未自行重跑。
- 首个阶段前Flow-0048/0163及空E:为预解析原文，已照录；正式阶段无E:错误；布局WNS已ask报告，协调者确认继续。
- rst_n_i/fold_o等原生未约束警告保留；setup/hold跨Slow/Fast排序，模块分类仅Slow前200/2000条；无表示未进入样本。
- 原提取脚本仅适配路径，补充路径模块分组；原生报告复制至reports供清理后保留。
- 工程中间文件与提取脚本清理被自动审批拒绝：rejected: blocked by policy；未换方式重试，目录保留。
## 本地路径
- 工程 G:/orca/p173/EdRV32-FPGA/gpu2_tile；驱动run_tile.tcl/run_tile.ps1，日志run_tile.log。
- 原生报告 reports/device_map/*.dmr、reports/place_route/*.prr及*.rtr、reports/synthesize/*.snr及控制集、reports/report_timing/*.rtr。

