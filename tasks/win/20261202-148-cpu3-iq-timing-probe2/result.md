# 卡 148 结果
- worktree HEAD：7fc0c0aa01487cf5007cf0e5e5ca0cb58e27de9c；分支 win/20261202-148-cpu3-iq-timing-probe2。
- PDS 2022.2-SP6.1 build 138931；PG2L200H-6 FBB676；6.061 ns（165 MHz目标）；默认种子、一次运行、无比特流。
- 15种IP的.idf和初始化.dat复制自 G:/orca/p147/EdRV32-FPGA/w3/ipcore，由本卡ip_generate重新生成，全部0错误0警告。
- 生成模块名、端口、位宽、深度、读延迟与卡147一致；包装rtl/tech与卡147无差异，核对见 artifacts/ip_check.txt。
- 各IP实例数与卡147完全相同：
- ip_lutram_cpu2_btb: 2；ip_lutram_cpu2_rf: 78；ip_lutram_cpu3_flag: 240；ip_lutram_cpu3_word6: 177；ip_ram_cpu2_base: 4；ip_ram_cpu2_base_train: 1；ip_ram_cpu2_cache_data64: 2；ip_ram_cpu2_cache_dtag: 4；ip_ram_cpu2_cache_lru: 2；ip_ram_cpu2_cache_tag: 2；ip_ram_cpu2_tage: 8；ip_ram_cpu2_tage_train: 2；ip_ram_cpu3_btb: 2；ip_ram_cpu3_icache_data128: 2；ip_ram_cpu3_itab: 1。

## 汇总
布局后WNS | WNS | TNS | 违例端点 | WHS slow/fast | 估算频率 | u_core LUT/FF | 总数LUT/FF | DRM/APM | 分布式RAM | CLMA/CLMS | 控制集
---|---|---|---|---|---|---|---|---|---|---|---
-0.691 | -1.177 | -815.674 | 2996 | 0.139/0.100 | 138.1597 MHz | 18507/8508 | 18732/9354 | 30.5/4 | 1988 (6%) | 5276 (18%)/1962 (20%) | 433
- 时间单位ns；slow/fast THS均0.000、hold违例均0；fast setup WNS=1.836、TNS=0.000。
- 详细布局后WNS=-0.677，布局结束/布线前=-0.691；general iteration56首次未布通0，最终iteration56未布通0；退出码0。
- 21:57:15开始，22:09:54完成；未满足165 MHz；较卡147 WNS改善0.544 ns，TNS由-3054.560改善至-815.674。
- 核LUT比约18.7K估算略低，FF符合约8.5K；u_iq 4168/1822，比约4.3K LUT略低、FF接近约1.83K。
- 总LUT/FF取device_map原文（12%/3%）；DRM/APM为8%/1%；PNR占用和device_map逻辑资源分别保留原文。

## 最差10条setup（起点→终点，ns，级数）
- u_core/u_rob/walk_r/opit_0_inv_L5Q_perm/CLK | u_core/u_fetch/u_tage/fold_i_r[16]/opit_0_inv_L6Q_perm/I1 | -1.177 | 7
- u_core/u_rob/walk_r/opit_0_inv_L5Q_perm/CLK | u_core/u_fetch/u_tage/fold_i_r[17]/opit_0_inv_L6Q_perm/I0 | -1.092 | 7
- u_core/u_iq/g_int[7].reqa_r/opit_0_inv_L6Q_perm/CLK | u_core/u_iq/g_int[17].reqa_r/opit_0_inv_L6Q_perm/I1 | -0.992 | 8
- u_core/u_rob/walk_r/opit_0_inv_L5Q_perm/CLK | u_core/u_exec/ex0_a_r[28]/opit_0_L6Q_perm/I2 | -0.949 | 6
- u_core/u_rob/walk_r/opit_0_inv_L5Q_perm/CLK | u_core/u_fetch/u_tage/fold_i_r[13]/opit_0_inv_L6Q_perm/I1 | -0.948 | 7
- u_core/u_rob/walk_r/opit_0_inv_L5Q_perm/CLK | u_core/u_rename/g_map[31].map_r[2]/opit_0_inv_L6Q_perm/CE | -0.945 | 7
- u_core/u_iq/rr2_data_o[32]/opit_0_L6Q_perm/CLK | u_core/u_exec/ex2_a_r[31:0]_1[2]/opit_0_inv_L6Q_perm/I0 | -0.928 | 3
- u_core/u_rob/walk_r/opit_0_inv_L5Q_perm/CLK | u_core/u_rename/g_map[31].map_r[1]/opit_0_inv_L6Q_perm/CE | -0.915 | 7
- u_core/u_rob/walk_r/opit_0_inv_L5Q_perm/CLK | u_core/u_fetch/u_tage/fold_i_r[15]/opit_0_inv_L6Q_perm/I1 | -0.913 | 7
- u_core/u_iq/rr2_data_o[33]/opit_0_L6Q_perm/CLK | u_core/u_exec/ex2_a_r[31:0]_1[5]/opit_0_inv_L6Q_perm/I0 | -0.901 | 3

## 第7节路径类别（与卡147对比）
类别 | 卡147最差裕量 | 本卡最差裕量
---|---|---
ex0_rob/ex_br_rob 起点 | -1.721 | 不在最差200条
整数reqa→mark | -1.552 | 不在最差200条
整数reqa→reqa | -1.465 | -0.992
整数reqa→wait/woke | -1.222 | -0.758
reqa→RR载荷 | -1.379 | -0.624
访存队列 | -1.414 | -0.652
dp_pd→map | -1.330 | 不在最差200条
s_instr→map | -1.224 | -0.662
head→map | -1.205 | 不在最差200条
- 其他最差20条含ROB walk→TAGE折叠历史/执行操作数/映射表、RR载荷→执行操作数等；逐级明细见setup_top20_detail.txt。
- 最差200条按起点模块（条数/最差ns）：u_align: 1/-0.662；u_cache_ctrl: 0/不在最差200条；u_csr: 0/不在最差200条；u_dcache: 14/-0.781；u_exec: 0/不在最差200条；u_fetch: 0/不在最差200条；u_icache: 0/不在最差200条；u_iq: 53/-0.992；u_lsu: 10/-0.822；u_prf: 0/不在最差200条；u_rename: 47/-0.880；u_rob: 75/-1.177。

## 按模块LUT/FF（u_core下一级，与卡147对比）
模块 | 卡147 LUT/FF | 本卡 LUT/FF
---|---|---
u_align | 1432/617 | 1317/617
u_cache_ctrl | 55/166 | 55/166
u_csr | 700/357 | 698/357
u_dcache | 771/700 | 776/700
u_exec | 3290/1362 | 3300/1362
u_fetch | 1658/1047 | 1700/1047
u_icache | 142/256 | 140/256
u_iq | 4285/1726 | 4168/1822
u_lsu | 1939/1321 | 1922/1321
u_prf | 1052/0 | 1030/0
u_rename | 2796/739 | 2812/739
u_rob | 534/121 | 542/121
u_core | 18702/8412 | 18507/8508
- u_iq比卡147减少117 LUT、增加96 FF；u_lsu资源不变；核减少195 LUT、增加96 FF，DRM/APM不变。

## 问题与偏离
- 未修改RTL、约束或流程脚本，未重跑；edrv32: repo指向本卡worktree。Flow-0048/Flow-0163为已知豁免，其余无阶段错误。
- 原生逐级表含实例/引脚、增量延迟、扇出；独立单元类型字段未取得。层次资源保留详细device_map全部深度，覆盖u_core下一级和二级。
- RTL核级仿真由协调者另行核对。

## 本地路径
- Worktree：G:/orca/p148/EdRV32-Competition-2026；工程：G:/orca/p148/EdRV32-FPGA/w3，均保留。
- 工程run.tcl设置edrv32_project_dir和edrv32_ip_dir并source本卡flow_probe_cpu3_core.tcl；run.ps1后台执行pds_shell.exe，每行时间戳写run_full.log。
- 原生报告：report_timing/*.rtr、device_map/*.dmr、place_route/*.prr、synthesize/*controlsets.txt；提取脚本G:/orca/p148/extract.py。

