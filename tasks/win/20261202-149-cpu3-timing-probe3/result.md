# 卡 149 结果
- worktree HEAD：e4ce077aca8b38692ef1b4f5530429aa2a752628；分支 win/20261202-149-cpu3-timing-probe3。
- PDS 2022.2-SP6.1 build 138931；PG2L200H-6 FBB676；6.061 ns（165 MHz目标）；默认种子，一次运行，无比特流。
- 15种IP的.idf和初始化.dat复制自 G:/orca/p148/EdRV32-FPGA/w3/ipcore，再由本卡ip_generate重新生成；全部0错误0警告。
- 模块名、端口、位宽/深度、OUT_REG读延迟配置与卡148一致；rtl/tech包装与卡148无差异；详见ip_check.txt。
- IP实例数与卡148完全相同：ip_lutram_cpu2_btb: 2；ip_lutram_cpu2_rf: 78；ip_lutram_cpu3_flag: 240；ip_lutram_cpu3_word6: 177；ip_ram_cpu2_base: 4；ip_ram_cpu2_base_train: 1；ip_ram_cpu2_cache_data64: 2；ip_ram_cpu2_cache_dtag: 4；ip_ram_cpu2_cache_lru: 2；ip_ram_cpu2_cache_tag: 2；ip_ram_cpu2_tage: 8；ip_ram_cpu2_tage_train: 2；ip_ram_cpu3_btb: 2；ip_ram_cpu3_icache_data128: 2；ip_ram_cpu3_itab: 1。
- 综合后walk_cp_r[0..4]为5个独立GTP_DFF_C（PAP_PRESERVE=TRUE），未合并；原文见walk_cp_registers.txt。

## 汇总
布局后WNS | WNS | TNS | 违例端点 | WHS slow/fast | 估算频率 | u_core LUT/FF | 总数LUT/FF | DRM/APM | 分布式RAM | CLMA/CLMS | 控制集
---|---|---|---|---|---|---|---|---|---|---|---
-0.860 | -1.054 | -936.197 | 3402 | 0.137/0.100 | 140.5481 MHz | 18563/8513 | 18788/9359 | 30.5/4 | 1988 (6%) | 5405 (18%)/1807 (19%) | 433
- 时间单位ns；slow/fast THS均0.000、hold违例均0；fast setup WNS=1.861、TNS=0.000。
- 总LUT/FF为device_map原文（12%/3%）；DRM/APM为8%/1%；PNR占用与device_map逻辑资源分别保留原文。
- 详细布局后WNS=-0.851，布局结束/布线前=-0.860；general iteration48首次未布通0，最终iteration51未布通0。
- 22:26:17启动，22:40:07结束；退出码0，未满足165 MHz。比卡148 WNS改善0.123 ns，TNS从-815.674变为-936.197，违例端点从2996增至3402。

## 最差10条setup（起点→终点，裕量ns，级数）
- u_core/u_rob/walk_cp_r[0]/opit_0_inv_L6QL5_perm/CLK | u_core/u_fetch/u_tage/fold_i_r[11]/opit_0_inv_L6Q_perm/I1 | -1.054 | 7
- u_core/u_iq/g_int[15].reqa_r/opit_0_inv_L6Q_perm/CLK | u_core/u_iq/g_int[6].reqa_r/opit_0_inv_L6Q_perm/I1 | -1.033 | 8
- u_core/u_iq/g_int[15].reqa_r/opit_0_inv_L6Q_perm/CLK | u_core/u_iq/g_int[10].reqa_r/opit_0_inv_L6Q_perm/I2 | -1.013 | 8
- u_core/u_rob/walk_cp_r[0]/opit_0_inv_L6QL5_perm/CLK | u_core/u_fetch/u_tage/fold_t_r[12]/opit_0_inv_L6Q_perm/I1 | -1.004 | 7
- u_core/u_iq/g_int[15].reqa_r/opit_0_inv_L6Q_perm/CLK | u_core/u_iq/g_int[5].reqa_r/opit_0_inv_L6Q_perm/I4 | -0.989 | 8
- u_core/u_iq/g_int[15].reqa_r/opit_0_inv_L6Q_perm/CLK | u_core/u_iq/g_int[4].reqa_r/opit_0_inv_L6Q_perm/I4 | -0.984 | 8
- u_core/u_iq/g_int[15].reqa_r/opit_0_inv_L6Q_perm/CLK | u_core/u_iq/g_int[2].reqa_r/opit_0_inv_L6Q_perm/I3 | -0.972 | 8
- u_core/u_iq/g_int[15].reqa_r/opit_0_inv_L6Q_perm/CLK | u_core/u_iq/g_int[10].reqa_r/opit_0_inv_L6Q_perm/I1 | -0.965 | 9
- u_core/u_iq/g_int[15].reqa_r/opit_0_inv_L6Q_perm/CLK | u_core/u_iq/g_int[11].reqa_r/opit_0_inv_L6Q_perm/I1 | -0.954 | 9
- u_core/u_iq/g_int[15].reqa_r/opit_0_inv_L6Q_perm/CLK | u_core/u_iq/g_int[5].reqa_r/opit_0_inv_L6Q_perm/I1 | -0.950 | 9

## 第7节路径类别（卡148→本卡，ns）
类别 | 卡148 | 本卡（最差200条）
---|---|---
walk/walk_cp→TAGE fold | -1.177 | -1.054
walk/walk_cp→rename map | -0.945 | 不在最差200条
walk/walk_cp→exec | -0.949 | 不在最差200条
整数reqa→reqa | -0.992 | -1.033
整数reqa→wait | -0.758 | -0.892
整数reqa→woke | -0.669 | -0.759
RR data→exec操作数 | -0.928 | 不在最差200条
rename dp_valid→map | -0.880 | -0.765
load cf_cause→exec | -0.822 | 不在最差200条
D$数据RAM→exec | -0.781 | -0.680
- 最差200条按起点模块：u_rob 26；u_iq 57；u_align 45；u_rename 65；u_lsu 2；u_dcache 2；u_fetch 2；u_exec 1；其余0。
- 类别2～5中出现的各子类最差路径、去位号后起终点组合不同的前10类最差路径均保留逐级原文于setup_class_detail.txt。

## 按模块LUT/FF（u_core下一级）
模块 | 卡148 LUT/FF | 本卡 LUT/FF
---|---|---
u_align | 1317/617 | 1325/617
u_cache_ctrl | 55/166 | 54/166
u_csr | 698/357 | 697/357
u_dcache | 776/700 | 764/700
u_exec | 3300/1362 | 3298/1362
u_fetch | 1700/1047 | 1805/1046
u_icache | 140/256 | 150/257
u_iq | 4168/1822 | 4141/1822
u_lsu | 1922/1321 | 1921/1321
u_prf | 1030/0 | 1028/0
u_rename | 2812/739 | 2800/739
u_rob | 542/121 | 534/126
u_core | 18507/8508 | 18563/8513
- 相比第7节估算（FF+5、LUT不变），核FF实增5符合，LUT实增56；其中u_fetch从1700增至1805。DRM/APM不变。

## 问题与偏离
- G盘worktree首次创建因空间不足失败，未启动PDS；授权清理被工具审批拒绝，未删除目录。经协调者授权改用D盘，PDS仅运行一次。
- 未修改RTL、约束或流程脚本；日志edrv32: repo为D:/orca/p149/EdRV32-Competition-2026；已知Flow-0048/Flow-0163两行豁免，其余无阶段错误。
- 原生逐级表含每级实例/引脚、增量延迟、扇出；独立单元类型字段未取得。resource_hier保留详细device_map全部层次，覆盖u_core下一、二级。
- RTL核级仿真由协调者另行核对；本卡只做PDS分析。

## 本地路径
- Worktree：D:/orca/p149/EdRV32-Competition-2026；工程：D:/orca/p149/EdRV32-FPGA/w3，均保留。
- 驱动：工程run.tcl、run.ps1；命令：pds_shell.exe -file D:/orca/p149/EdRV32-FPGA/w3/run.tcl -work_dir D:/orca/p149/EdRV32-FPGA/w3 -project_name w3。
- 原生报告：report_timing/*.rtr、device_map/*.dmr、place_route/*.prr、synthesize/*controlsets.txt；完整时间戳日志：工程run_full.log。
- 提取：python D:/orca/p149/extract_extra.py（调用D:/orca/p149/extract.py）。
