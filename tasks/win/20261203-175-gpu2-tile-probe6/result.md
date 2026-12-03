# 卡 175 结果
- HEAD e32dffa6f7c743165147c52b1016e1641cfc4a13；PDS 2022.2-SP6.1 build 138931；PG2L200H-6 FBB676。
- 复现：工程目录执行 pds_shell.exe -file run_tile.tcl -work_dir G:/orca/p175/EdRV32-FPGA/gpu2_tile -project_name gpu2_tile。
- 5种IP从卡174复制IDF重新生成，均0错误0告警；模块/端口/位宽/深度/读寄存配置核对一致；ROM相对路径HEX初始化。
- 综合IP实例数（16x32/32x32/64x32/sdp36/p18）：112/17/34/16/1；按snr内部IP实例行计数。
## 时序
- 已布通，最终未布通0；布局后WNS +0.112 ns、TNS 0；无比特流，未上板。
- Slow WNS/TNS/WHS/THS：-0.515/-1.988/0.143/0.000 ns。
- Fast WNS/TNS/WHS/THS：2.223/0.000/0.100/0.000 ns。
- 原生估算频率152.0681 MHz，未满足165 MHz；卡174为160.6942 MHz、WNS -0.162 ns。
- Slow前200条setup按起点模块：u_tile/u_tex 91；u_tile/u_shade 49；u_tile/u_vram 41；u_tile/u_front 8；u_tile/u_setup 5；u_tile/u_output 3；probe stimulus/observe 2；u_tile/u_fetch 1。
- 最差5条setup（起点→终点；裕量ns；级数）：
- u_tile/u_front/sel0_r[0][1]/opit_0_L6QL5_perm/CLK → u_tile/u_setup/p1_ep_r[0][8]/opit_0_AQ_perm/CIN；-0.515；9。
- u_tile/u_front/sel0_r[0][1]/opit_0_L6QL5_perm/CLK → u_tile/u_setup/p1_ep_r[0][4]/opit_0_AQ_perm/CIN；-0.415；8。
- u_tile/u_front/sel0_r[0][1]/opit_0_L6QL5_perm/CLK → u_tile/u_setup/N1769_4.fsub_0/gateop_perm/I0；-0.358；7。
- u_tile/u_tex/u_addr/a1_t0_r[2]/opit_0_AQ_perm/CLK → u_tile/u_tex/u_addr/u_row_a/u_apm/gopapm/X[1]；-0.164；9。
- u_tile/u_vram/g_lane[2].u_lane/read_r[11]/opit_0_32X2DL6QL5Q/CLK → u_tile/u_front/u_rect/span_r[24]/opit_0_L6Q_perm/CE；-0.136；8。
## 资源
- 总map LUT/FF/APM/DRM/分布式RAM：28076/25003/47/18/2882；卡174为25101/22438/46/17.5/2834。
- Use of CLMA                       | 8028      | 30075         | 27                 ；Use of CLMS                       | 2764      | 9875          | 28                 ；Number of unique control sets : 196。
- 完整T LUT/FF：27633/23008；卡174完整T LUT/FF 24658/20443；探针激励/观察 LUT443、FF1995。

|实例|本卡map LUT/FF/APM/DRM|卡174同口径|
|---|---|---|
|u_tile/u_fetch|687/1140/1/0|683/1133/1/0|
|u_tile/u_vram|387/768/0/0|387/768/0/0|
|u_tile/u_front|1999/852/0/0.5|913/253/0/0|
|u_tile/u_geom|1740/1335/6/0.5|1740/1335/6/0.5|
|u_tile/u_setup|7975/5136/18/0|8022/5090/18/0|
|u_tile/u_shade|7953/7795/4/1|7101/6668/4/1|
|u_tile/u_tex|6006/5111/18/16|5218/4327/17/16|
|u_tile/u_output|880/863/0/0|587/861/0/0|
|u_tile/u_front/u_rect|959/584/0/0.5|新增|
|u_tile/u_setup/u_na|353/160/0/0|366/151/0/0|
|u_tile/u_setup/u_nb|457/223/0/0|453/200/0/0|
|u_tile/u_setup/u_nc|393/187/0/0|414/185/0/0|
|u_tile/u_setup/u_plus|1023/624/0/0|1049/613/0/0|
|u_tile/u_setup/u_c1|685/181/0/0|681/181/0/0|
|u_tile/u_setup/u_c2|681/181/0/0|685/181/0/0|
|u_tile/u_setup/u_offset|1235/734/3/0|1235/734/3/0|
|u_tile/u_shade/u_raster|707/422/0/0|687/414/0/0|
|u_tile/u_shade/u_rect_gen|740/1074/0/0|新增|
|u_tile/u_shade/u_persp|1159/1081/4/0.5|1154/1081/4/0.5|
|u_tile/u_shade/u_lod|1164/884/0/0.5|1162/884/0/0.5|
|u_tile/u_tex/u_level|18/0/0/0|19/0/0/0|
|u_tile/u_tex/u_addr|1977/1136/2/0|1371/868/1/0|
|u_tile/u_tex/u_tags|1414/1178/0/0|1415/1174/0/0|
|u_tile/u_tex/u_data|1834/1277/0/16|1829/1260/0/16|
|u_tile/u_tex/u_filter|455/985/16/0|406/650/16/0|
- 子模块包含于父模块；完整层次与每模块最差裕量见resource_hier.txt、module_worst.txt。
## 各阶段用时
- project 0.000s；ip_generate 33.000s；compile 19.000s；synthesize 114.000s；dev_map 29.000s；pnr 484.000s；report_timing 61.000s。
## 问题与偏离
- 开工G盘剩余63.29 GB、同时PDS工程0；未改RTL、约束、流程脚本、包装模块；未重跑。
- 首阶段前Flow-0048/0163及空E:已照录；正式阶段无E:错误；布局WNS已ask报告，协调者确认继续。
- fold_o/rst_n_i未约束原生警告保留；setup/hold跨Slow/Fast排序，模块分组仅Slow前200/2000条；无表示未进入样本。
- 提取脚本适配路径，补充模块分类与时间戳解析；原生报告复制到reports保留。
- 工程中间文件和提取脚本删除被自动审批拒绝：rejected: blocked by policy；未换方式重试，保留待处理。
- git worktree remove 返回 failed to delete G:/orca/p175/EdRV32-Competition-2026: Permission denied；为补记失败恢复该worktree，未递归删除检出。
## 本地路径
- 工程 G:/orca/p175/EdRV32-FPGA/gpu2_tile；驱动run_tile.tcl/run_tile.ps1；日志run_tile.log。
- 原生报告 reports/device_map/*.dmr、reports/place_route/*.prr及*.rtr、reports/synthesize/*.snr及控制集、reports/report_timing/*.rtr。
