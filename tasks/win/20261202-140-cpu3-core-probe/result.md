# 卡 140 结果
- HEAD：a903f2f6a5f78dc12f45b1e8adf0dfa7424878ff；PDS 2022.2-SP6.1 build 138931，PG2L200H-6 FBB676，周期 6.061 ns，默认种子，一次，无比特流。
- 9 种 W2 IP 的 IDF/初始化文件来自 G:/orca/p130/EdRV32-FPGA/w2_s0/ipcore；data64 CAS_MODE=18K。
- 新 IP：参考 IP_Compiler_User_Guide、安装库 index.xml/模板，以 RF/cache_tag IDF 为基础创建 XML；word6=32×6、flag=32×1、BTB=256×47、itab=1024×32。
- 全部由原流程 ip_generate -i 生成（13 种均 0 errors/0 warnings）；模块名、端口、宽深、LUTRAM 异步读/DRM 一拍读、读使能保持、输出寄存器关闭与包装核对一致。
- IP 实例数（详细映射层次报告）：ip_lutram_cpu2_rf=56；ip_lutram_cpu3_flag=100；ip_lutram_cpu3_word6=80；ip_ram_cpu2_base=2；ip_ram_cpu2_base_train=1；ip_ram_cpu2_cache_data64=4；ip_ram_cpu2_cache_dtag=4；ip_ram_cpu2_cache_lru=2；ip_ram_cpu2_cache_tag=2；ip_ram_cpu2_tage=4；ip_ram_cpu2_tage_train=2；ip_ram_cpu3_btb=2；ip_ram_cpu3_itab=1。
## 汇总
布局后 WNS | WNS | TNS | 违例端点 | WHS slow/fast | 估算频率 | u_core LUT/FF | 总数 LUT/FF | DRM/APM | 分布式 RAM | CLMA/CLMS | 控制集
---|---|---|---|---|---|---|---|---|---|---|---
-0.340 ns | -0.784 ns | -194.075 ns | 1051 | 0.144/0.100 ns | 146.0920 MHz | 12610/6764 | 12832/7610 | 27.5/4 | 1187 (4%) | 3670 (13%)/1281 (13%) | 237
- 总数和 u_core 取 .dmr/.prr 层次表的 LUT/FF 原文；PNR CLMA/CLMS 子表口径另见 resource_summary，未混算。
- Slow/Fast THS 均 0.000 ns，hold 违例均 0；41 轮布线后未布通 0。PNR 原文实耗 4m6s；compile 到 report_timing 5m56s；全驱动 11:42:51—11:50:08。
## 最差 10 条 setup（起点→终点，裕量，级数）
- 下列起终点均相对 u_core；完整逐引脚名见 setup_top200.txt；BTB0= u_fetch/u_btb0/u_ip/.../gopdrm_18k/CLKB。
- BTB0 → u_fetch/ras_top_r[30]/opit_0_L6Q_perm/I3，-0.784 ns，12 级
- BTB0 → u_fetch/ras_top_r[25]/opit_0_L6Q_perm/I3，-0.730 ns，10 级
- u_iq/g_int[9].req1_r/opit_0_inv_L6Q_perm/CLK → u_iq/g_int[2].req1_r/opit_0_inv_L6Q_perm/I3，-0.730 ns，9 级
- u_rob/head_r[2]/opit_0_inv_L6QL5Q_perm/CLK → u_rename/g_map[15].map_r[0]/opit_0_inv_L6Q_perm/CE，-0.694 ns，9 级
- u_iq/g_int[9].req1_r/opit_0_inv_L6Q_perm/CLK → u_iq/g_int[3].req1_r/opit_0_inv_L6Q_perm/I2，-0.661 ns，9 级
- BTB0 → u_fetch/ras_top_r[31]/opit_0_L6Q_perm/I3，-0.654 ns，12 级
- u_iq/g_int[9].req1_r/opit_0_inv_L6Q_perm/CLK → u_iq/g_int[2].req0_r/opit_0_inv_L6Q_perm/I5，-0.626 ns，10 级
- u_iq/g_int[9].req1_r/opit_0_inv_L6Q_perm/CLK → u_iq/g_int[2].req1_r/opit_0_inv_L6Q_perm/I5，-0.626 ns，10 级
- u_rob/head_r[2]/opit_0_inv_L6QL5Q_perm/CLK → u_rename/g_map[2].map_r[4]/opit_0_inv_L6Q_perm/CE，-0.601 ns，9 级
- u_rob/head_r[2]/opit_0_inv_L6QL5Q_perm/CLK → u_rename/g_map[2].map_r[0]/opit_0_inv_L6Q_perm/CE，-0.598 ns，9 级
## 第 7 节的路径类别
- 1 IQ 唤醒/选择：-0.730 ns，req1_r[9]→req1_r[2]，9 级。
- 2 rename 内部：不在最差 200 条；ROB→rename 恢复另列第 7 类。
- 3 BTB/TAGE→PC 寄存器：不在最差 200 条；前端实际最差是 BTB0→ras_top_r[30]，-0.784 ns，12 级。
- 4 Align lane 选择：不在最差 200 条。
- 5 执行/旁路：ex1_b_r[1]→ex1_a_r[16]，经过 u_bypass，-0.500 ns，8 级；分支检查→重定向未识别到对应端点。
- 6 LSU M1 CAM/选择、M2→PRF、cf_addr_r→D$ LRU：不在最差 200 条对应起终点中；其他路径可经过 LSU 组合网，不能当作这些类别的独立端点。
- 7 ROB→rename：head_r[2]→g_map[15].map_r[0]/CE，-0.694 ns，9 级。
- 8 Cache RAM→后续寄存器：D$ tag RAM→u_exec/ex0_base_r[11]，-0.436 ns，6 级；I$ RAM 起点不在最差 200 条。
## 按模块的 LUT/FF（u_core 下一级），与第 7 节估算对比
模块 | PDS LUT/FF | Yosys LUT估算
---|---|---
u_align | 516/393 | 690
u_cache_ctrl | 54/166 | 与I$合估
u_csr | 692/348 | 880（含串行控制）
u_dcache | 786/699 | 1070
u_exec | 2752/1196 | 2740
u_fetch | 1368/867 | 约1480（前端）
u_icache | 76/130 | 约300（含cache控制）
u_iq | 2116/1035 | 3080
u_lsu | 1904/1260 | 2670
u_prf | 385/0 | 1260（含旁路）
u_rename | 1654/572 | 2170
u_rob | 259/98 | 400
- PDS/Yosys 映射口径不同，详细分布式 RAM 独立列在 resource_hier.txt；执行与 Yosys 接近，其他多低于粗估，不能据此推断性能变化。
## 问题与偏离
- 完成一次布局布线，165 MHz setup 未满足；未改 RTL、约束、流程脚本，未重跑。
- RF 实例 56，与预计 58 不同；其他三个新增 LUTRAM/BTB/itab 实例均符合预计；仅报告综合结果，不修改结构。
- 已知 Flow-0048/Flow-0163 两行出现后流程继续成功；其余无阶段错误。obs_o/rst_n_i/stim_i 未约束警告保留，结果只适用于内部 clk 域。
- 原生逐级报告提供位置、逻辑资源引脚、增量延迟和扇出；独立单元类型列未取得（资源名中保留 LUT6/gateop/DRM 类型线索），未猜测补列。
## 本地路径
- Worktree：G:/orca/p140/EdRV32-Competition-2026；工程：G:/orca/p140/EdRV32-FPGA/w3（保留）。
- 驱动 run.tcl/run.ps1；完整日志 run_full.log；原生时序 report_timing/edrv32_fpga_probe_cpu3_core_top.rtr；资源 device_map/*.dmr、place_route/*.prr、synthesize/*controlsets.txt。
- 命令：pds_shell.exe -file G:/orca/p140/EdRV32-FPGA/w3/run.tcl -work_dir G:/orca/p140/EdRV32-FPGA/w3 -project_name w3；提取脚本 G:/orca/p140/extract.py。
