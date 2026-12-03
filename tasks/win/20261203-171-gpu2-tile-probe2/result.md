# 卡 171 结果
- HEAD c3b9edd2b43b5dbefd8d617690ce1028ddc33df2；PDS 2022.2-SP6.1 build 138931；PG2L200H-6 FBB676。
- 复现：工程目录运行 pds_shell.exe -file run_tile.tcl -work_dir G:/orca/p171/EdRV32-FPGA/gpu2_tile -project_name gpu2_tile。
- 5种IP均从卡170复制IDF并重新生成；模块/端口/位宽/深度/读寄存配置核对一致；ROM使用相对路径HEX初始化。
- 各IP综合实例数：未取得（优化后map层次不能直接等同源码实例数）；源码16x32/32x32/64x32/sdp36/p18为112/17/35/16/1。
## 时序
- 已布通，最终未布通0；布局后WNS -1.406 ns；无比特流，未上板。
- Slow WNS/TNS/WHS/THS：-1.566/-474.207/0.128/0.000 ns。
- Fast WNS/TNS/WHS/THS：1.676/0.000/0.100/0.000 ns。
- 估算频率131.1132 MHz，未满足165 MHz；卡170为102.4800 MHz。
- 前200条setup按起点模块：u_tile/u_setup 119；u_tile/u_shade 77；u_tile/u_tex 4；其他0（第三名并列）。
- 最差5条setup：起点 → 终点；裕量ns；级数。
- u_tile/u_shade/u_lod/final_r[19]/opit_0_L6QL5Q_perm/CLK → u_tile/u_shade/u_lod/lod_r[6]/opit_0_L6Q_perm/I0；-1.566；13。
- u_tile/u_shade/u_lod/final_r[19]/opit_0_L6QL5Q_perm/CLK → u_tile/u_shade/u_lod/lod_r[5]/opit_0_L6Q_perm/I2；-1.492；16。
- u_tile/u_shade/u_lod/final_r[19]/opit_0_L6QL5Q_perm/CLK → u_tile/u_shade/u_lod/lod_r[1]/opit_0_L6Q_perm/I2；-1.455；16。
- u_tile/u_shade/u_lod/final_r[19]/opit_0_L6QL5Q_perm/CLK → u_tile/u_shade/u_lod/lod_r[11]/opit_0_L6Q_perm/I1；-1.380；16。
- u_tile/u_shade/u_lod/final_r[19]/opit_0_L6QL5Q_perm/CLK → u_tile/u_shade/u_lod/lod_r[3]/opit_0_L6Q_perm/I1；-1.373；16。
## 资源
- 总map LUT/FF/APM/DRM/分布式RAM：24729/21614/46/17/2834；CLMA 7201/30075（24%）；CLMS 2586/9875（27%）。
- 控制集：182；完整T map LUT 24585（卡170为24693）；探针激励/观察144 LUT、1408 FF。
|实例|本卡map LUT/FF/APM/DRM|卡170同口径|
|---|---|---|
|u_tile/u_fetch|682/1120/1/0|680/1120/1/0|
|u_tile/u_vram|387/768/0/0|387/768/0/0|
|u_tile/u_front|537/240/0/0|536/240/0/0|
|u_tile/u_geom|1726/1335/6/0.5|1921/1179/6/0.5|
|u_tile/u_setup|8268/5037/18/0|8170/5037/18/0|
|u_tile/u_shade|7194/6549/4/0.5|7151/6549/4/0.5|
|u_tile/u_tex|5209/4288/17/16|5272/4223/17/16|
|u_tile/u_output|576/861/0/0|570/861/0/0|
|u_tile/u_setup/u_c1|683/181/0/0|681/181/0/0|
|u_tile/u_setup/u_c2|684/181/0/0|684/181/0/0|
|u_tile/u_setup/u_na|379/154/0/0|372/154/0/0|
|u_tile/u_setup/u_nb|473/199/0/0|466/199/0/0|
|u_tile/u_setup/u_nc|419/185/0/0|402/185/0/0|
|u_tile/u_setup/u_offset|1232/734/3/0|1232/734/3/0|
|u_tile/u_setup/u_plus|931/552/0/0|918/552/0/0|
|u_tile/u_shade/u_lod|1301/813/0/0|1261/813/0/0|
|u_tile/u_shade/u_persp|1135/1078/4/0.5|1133/1078/4/0.5|
|u_tile/u_shade/u_raster|688/414/0/0|687/414/0/0|
|u_tile/u_tex/u_addr|1361/847/1/0|1422/782/1/0|
|u_tile/u_tex/u_data|1826/1258/0/16|1826/1258/0/16|
|u_tile/u_tex/u_filter|405/650/16/0|405/650/16/0|
|u_tile/u_tex/u_level|19/0/0/0|19/0/0/0|
|u_tile/u_tex/u_tags|1421/1174/0/0|1422/1174/0/0|
- 子模块包含在父模块中；0.5 DRM为原生共享资源归属。
## 各阶段用时
- project: 0s；ip_generate: 26s；compile: 16s；synthesize: 84s；dev_map: 23s；pnr: 378s；report_timing: 34s。
## 问题与偏离
- 开工PDS工程0；预解析Flow-0048/0163照录，正式主流程无后续E:；未改RTL、约束、脚本和包装模块。
- 追加只读2000条报告失败：Flow-0011 PnR design DB file is not found；显式指定prr.db后DB-0049 ADIF file not recognized、DB-0016、FileSystem-0003。
- 协调者批准不再尝试；module_worst.txt仅按Slow前200条分组，无表示未进入该样本，不能认定模块全部路径均无违例。
- 原生rst_n_i/fold_o未约束警告保留；布局后WNS已通过ask报告。
## 本地路径
- 工程 G:/orca/p171/EdRV32-FPGA/gpu2_tile；驱动run_tile.tcl/run_tile.ps1，日志run_tile.log。
- 完整原生报告 reports/device_map/*.dmr、reports/place_route/*.prr、reports/synthesize/*.snr及控制集、reports/report_timing/*.rtr。
- 工程中间文件清理被自动审批拒绝：rejected: blocked by policy；未换方式重试，中间目录仍在。
