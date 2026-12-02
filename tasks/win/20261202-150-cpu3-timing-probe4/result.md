# 卡 150 结果
- worktree HEAD：116f93a684129522a749b886dfc48b831f59df61；分支 win/20261202-150-cpu3-timing-probe4。
- PDS 2022.2-SP6.1 build 138931；PG2L200H-6 FBB676；6.061 ns；默认种子，一次运行，无比特流。
- IP来源：D:/orca/p149/EdRV32-FPGA/w3/ipcore；复制15个.idf、34个.dat后重新生成，全部0错误0警告。
- 15种IP模块名、端口、位宽/深度、输出寄存器/读延迟参数与149相同；rtl/tech包装逐文件相同，见ip_check.txt。
- IP实例数与149完全一致：ip_lutram_cpu2_btb: 2; ip_lutram_cpu2_rf: 78; ip_lutram_cpu3_flag: 240; ip_lutram_cpu3_word6: 177; ip_ram_cpu2_base: 4; ip_ram_cpu2_base_train: 1; ip_ram_cpu2_cache_data64: 2; ip_ram_cpu2_cache_dtag: 4; ip_ram_cpu2_cache_lru: 2; ip_ram_cpu2_cache_tag: 2; ip_ram_cpu2_tage: 8; ip_ram_cpu2_tage_train: 2; ip_ram_cpu3_btb: 2; ip_ram_cpu3_icache_data128: 2; ip_ram_cpu3_itab: 1.

## 汇总
布局后 WNS | WNS | TNS | 违例端点 | WHS slow/fast | 估算频率 | u_core LUT/FF | 总数 LUT/FF | DRM/APM | 分布式 RAM | CLMA/CLMS | 控制集
---|---|---|---|---|---|---|---|---|---|---|---
-1.367 | -1.547 | -2925.913 | 5352 | 0.112/0.100 | 131.4406 MHz | 18578/8513 | 18803/9359 | 30.5/4 | 1988 (6%) | 5200 (18%)/1874 (19%) | 433
- 时间单位ns；slow/fast THS均0.000、hold违例均0；fast setup WNS=1.526、TNS=0.000。
- LUT/FF占比12%/3%；DRM/APM占比8%/1%；资源原文分别保留device_map和PNR口径。
- 22:51:03启动，23:03:38完成，退出码0；general iteration48未布通0；未满足165 MHz。
- 相比149：WNS恶化0.493 ns；TNS从-936.197变为-2925.913；违例端点3402→5352。

## 最差10条setup（起点→终点，裕量ns，级数）
- u_core/u_rename/g_free[0].head_r[2]/opit_0_inv_AQ_perm/CLK | u_core/u_rename/g_map[5].map_r[3]/opit_0_inv_L6Q_perm/CE | -1.547 | 9
- u_core/u_rename/g_free[0].head_r[2]/opit_0_inv_AQ_perm/CLK | u_core/u_rename/g_map[5].map_r[6]/opit_0_inv_L6Q_perm/CE | -1.547 | 9
- u_core/u_iq/g_int[7].reqa_r/opit_0_inv_L6Q_perm/CLK | u_core/u_iq/g_int[13].reqa_r/opit_0_inv_L6Q_perm/I2 | -1.533 | 8
- u_core/u_rename/g_free[0].head_r[2]/opit_0_inv_AQ_perm/CLK | u_core/u_rename/g_map[5].map_r[2]/opit_0_inv_L6Q_perm/CE | -1.531 | 9
- u_core/u_rename/g_free[0].head_r[2]/opit_0_inv_AQ_perm/CLK | u_core/u_rename/g_map[5].map_r[7]/opit_0_inv_L6Q_perm/CE | -1.531 | 9
- u_core/u_rename/g_free[0].head_r[2]/opit_0_inv_AQ_perm/CLK | u_core/u_rename/g_map[5].map_r[1]/opit_0_inv_L6Q_perm/CE | -1.530 | 9
- u_core/u_rename/g_free[0].head_r[2]/opit_0_inv_AQ_perm/CLK | u_core/u_rename/g_map[5].map_r[4]/opit_0_inv_L6Q_perm/CE | -1.530 | 9
- u_core/u_rename/g_free[0].head_r[2]/opit_0_inv_AQ_perm/CLK | u_core/u_rename/g_map[5].map_r[0]/opit_0_inv_L6Q_perm/CE | -1.526 | 9
- u_core/u_rename/g_free[0].head_r[2]/opit_0_inv_AQ_perm/CLK | u_core/u_rename/g_map[5].map_r[5]/opit_0_inv_L6Q_perm/CE | -1.526 | 9
- u_core/u_iq/g_int[0].reqa_r/opit_0_inv_L6Q_perm/CLK | u_core/u_iq/g_int[9].reqa_r/opit_0_inv_L6Q_perm/I0 | -1.525 | 8

## 第7节路径类别（卡149→本卡，ns）
类别 | 卡149 | 本卡（最差200条）
---|---|---
walk_cp起点（149终点TAGE fold） | -1.054 | -1.478（终点IQ reqa）
整数reqa→reqa | -1.033 | -1.533
整数reqa→wait | -0.892 | -1.241
整数reqa→woke | -0.759 | -1.188
rename dp_valid→map | -0.765 | 不在最差200条
align instr→map | -0.919 | 不在最差200条
rename dp_valid→IQ载荷 | -0.880 | 不在最差200条
reqa→RR data | -0.819 | 不在最差200条
D$数据/标签RAM→exec | -0.680 | -1.372（标签RAM）
D$数据/标签RAM→ag_base | -0.687 | 不在最差200条
- 最差200条按起点模块：u_rename 119、u_iq 53、u_rob 26、u_dcache 2；其余0。
- 各出现子类别最差路径及去位号后起终点组合不同的前10类逐级明细见setup_class_detail.txt。

## 按模块LUT/FF（u_core下一级）
模块 | 卡149 LUT/FF | 本卡 LUT/FF
---|---|---
u_align | 1325/617 | 1327/617
u_cache_ctrl | 54/166 | 55/166
u_csr | 697/357 | 700/357
u_dcache | 764/700 | 771/700
u_exec | 3298/1362 | 3313/1362
u_fetch | 1805/1046 | 1717/1047
u_icache | 150/257 | 140/256
u_iq | 4141/1822 | 4198/1822
u_lsu | 1921/1321 | 1929/1321
u_prf | 1028/0 | 1030/0
u_rename | 2800/739 | 2805/739
u_rob | 534/126 | 546/126
u_core | 18563/8513 | 18578/8513
- 核LUT增加15、FF不变，符合第7节±50 LUT估算；DRM/APM不变。

## 问题与偏离
- 未修改RTL、约束、流程脚本；edrv32: repo指向G:/orca/p150/EdRV32-Competition-2026。
- 已知Flow-0048/Flow-0163豁免；无其他阶段错误，无低于-3ns的布局后WNS或30分钟停滞。
- 原生逐级表含实例/引脚、增量延迟、扇出；独立单元类型字段未取得。resource_hier保留完整详细层次，覆盖u_core下两级。
- 任务称spec v0.7，输入提交实际spec为v0.8；使用指定提交，未改动。
- RTL核级仿真由协调者另行核对。

## 本地路径
- 保留worktree：G:/orca/p150/EdRV32-Competition-2026；工程：G:/orca/p150/EdRV32-FPGA/w3。
- 驱动：工程run.tcl、run.ps1；命令：pds_shell.exe -file G:/orca/p150/EdRV32-FPGA/w3/run.tcl -work_dir G:/orca/p150/EdRV32-FPGA/w3 -project_name w3。
- 原生报告：report_timing/*.rtr、device_map/*.dmr、place_route/*.prr、synthesize/*controlsets.txt；完整时间戳日志：run_full.log。
- 提取：python -X utf8 G:/orca/p150/extract_extra.py；IP核对：G:/orca/p150/prepare.py。
