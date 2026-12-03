# 卡 174 结果
- HEAD 1b3631ca0a76bc0f098e3014488b57f3d0ea9007；PDS 2022.2-SP6.1 build 138931；PG2L200H-6 FBB676。
- 复现：工程目录执行 pds_shell.exe -file run_tile.tcl -work_dir G:/orca/p174/EdRV32-FPGA/gpu2_tile -project_name gpu2_tile。
- 5种IP从卡173复制IDF重新生成，均0错误0告警；模块/端口/位宽/深度/读寄存配置核对一致；ROM相对路径HEX初始化。
- 综合IP实例数（16x32/32x32/64x32/sdp36/p18）：112/17/33/16/1；按snr内部IP实例行计数。
## 时序
- 已布通，最终未布通0；布局后WNS +0.166 ns、TNS 0；无比特流，未上板。
- Slow WNS/TNS/WHS/THS：-0.162/-0.352/0.116/0.000 ns。
- Fast WNS/TNS/WHS/THS：2.361/0.000/0.100/0.000 ns。
- 原生估算频率 160.6942 MHz，未满足165 MHz；卡173为127.0325 MHz、T内部最差 -0.244 ns。
- Slow前200条setup按起点模块：u_tile/u_tex 85；u_tile/u_shade 45；u_tile/u_setup 37；u_tile/u_output 17；u_tile/u_front 9；u_tile/u_geom 5；u_tile/u_fetch 1；probe stimulus/observe 1。
- 最差5条setup（起点→终点；裕量ns；级数）：
- u_tile/u_front/sel0_r[0]/opit_0_L6Q_perm/CLK → u_tile/u_setup/p1_ep_r[0][8]/opit_0_AQ_perm/CIN；-0.162；8。
- u_tile/u_front/sel1_r[1]/opit_0/CLK → u_tile/u_setup/p1_ep_r[1][8]/opit_0_AQ_perm/CIN；-0.067；8。
- u_tile/u_front/sel0_r[0]/opit_0_L6Q_perm/CLK → u_tile/u_setup/p1_ep_r[0][4]/opit_0_AQ_perm/CIN；-0.062；7。
- u_tile/u_front/sel2_r[1]/opit_0/CLK → u_tile/u_setup/p1_ep_r[2][8]/opit_0_AQ_perm/CIN；-0.029；9。
- u_tile/u_setup/u_nb/s1_mag_r[3]/opit_0/CLK → u_tile/u_setup/u_nb/exp_r[8]/opit_0_inv_AQ_perm/CIN；-0.026；17。
## 资源
- 总map LUT/FF/APM/DRM/分布式RAM：25101/22438/46/17.5/2834；卡173为24811/21924/46/17.5/2834。
- Use of CLMA                       | 7324      | 30075         | 25；Use of CLMS                       | 2552      | 9875          | 26；Number of unique control sets : 176。
- 完整T LUT/FF：24658/20443；卡173完整T LUT24667；探针激励/观察 LUT443、FF1995。

|实例|本卡map LUT/FF/APM/DRM|卡173同口径|
|---|---|---|
|u_tile/u_fetch|683/1133/1/0|681/1120/1/0|
|u_tile/u_vram|387/768/0/0|387/768/0/0|
|u_tile/u_front|913/253/0/0|911/253/0/0|
|u_tile/u_geom|1740/1335/6/0.5|1738/1335/6/0.5|
|u_tile/u_setup|8022/5090/18/0|8097/5099/18/0|
|u_tile/u_shade|7101/6668/4/1|7079/6747/4/1|
|u_tile/u_tex|5218/4327/17/16|5196/4325/17/16|
|u_tile/u_output|587/861/0/0|571/861/0/0|
|u_tile/u_setup/u_na|366/151/0/0|382/154/0/0|
|u_tile/u_setup/u_nb|453/200/0/0|482/199/0/0|
|u_tile/u_setup/u_nc|414/185/0/0|411/185/0/0|
|u_tile/u_setup/u_plus|1049/613/0/0|1047/612/0/0|
|u_tile/u_setup/u_c1|681/181/0/0|681/181/0/0|
|u_tile/u_setup/u_c2|685/181/0/0|681/181/0/0|
|u_tile/u_setup/u_offset|1235/734/3/0|1235/734/3/0|
|u_tile/u_shade/u_raster|687/414/0/0|687/414/0/0|
|u_tile/u_shade/u_persp|1154/1081/4/0.5|1145/1078/4/0.5|
|u_tile/u_shade/u_lod|1162/884/0/0.5|1177/1012/0/0.5|
|u_tile/u_tex/u_level|19/0/0/0|19/0/0/0|
|u_tile/u_tex/u_addr|1371/868/1/0|1351/868/1/0|
|u_tile/u_tex/u_tags|1415/1174/0/0|1416/1174/0/0|
|u_tile/u_tex/u_data|1829/1260/0/16|1827/1260/0/16|
|u_tile/u_tex/u_filter|406/650/16/0|405/649/16/0|
- 子模块包含于父模块；完整层次与每模块最差裕量见resource_hier.txt、module_worst.txt。
## 各阶段用时
- project 0.0s；ip_generate 33.0s；compile 16.0s；synthesize 103.0s；dev_map 29.0s；pnr 454.0s；report_timing 58.0s。
## 问题与偏离
- 开工G盘剩余71.16 GB、PDS工程0；未改RTL、约束、流程脚本、包装模块；未重跑。
- 首阶段前Flow-0048/0163及空E:已照录；正式阶段无E:错误；布局WNS已ask报告，协调者确认继续。
- fold_o/rst_n_i原生未约束警告保留；setup/hold跨Slow/Fast排序，模块分组仅Slow前200/2000条；无表示未进入样本。
- 提取脚本适配路径，补充模块分类与时间戳解析；原生报告复制到reports保留。
- 收尾：git worktree remove 返回 failed to delete / Permission denied；为补记失败恢复该worktree，未递归删除检出。
- 工程中间文件与提取脚本删除被自动审批拒绝：rejected: blocked by policy；未换方式重试，工程与worktree保留待处理。
## 本地路径
- 工程 G:/orca/p174/EdRV32-FPGA/gpu2_tile；驱动run_tile.tcl/run_tile.ps1；日志run_tile.log。
- 原生报告 reports/device_map/*.dmr、reports/place_route/*.prr及*.rtr、reports/synthesize/*.snr及控制集、reports/report_timing/*.rtr。

