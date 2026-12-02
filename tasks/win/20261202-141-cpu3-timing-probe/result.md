# 卡 141 结果

- HEAD：187727030f021f9f5116c5c0f3623891f929fef0；PDS 2022.2-SP6.1 build 138931；PG2L200H-6 FBB676；6.061 ns，默认种子，一次，无比特流。
- 13 种 IP 的 IDF/初始化文件全部复制自 G:/orca/p140/EdRV32-FPGA/w3/ipcore，本轮无新 IP；原流程 ip_generate -i 重新生成。
- 模块名、端口、宽深、DRM 一拍读/读使能保持、LUTRAM 异步读及关闭输出寄存器与包装一致；BTB 深度配置警告见问题与偏离。
- 映射实例数：ip_lutram_cpu2_rf=56；ip_lutram_cpu3_flag=100；ip_lutram_cpu3_word6=78；ip_ram_cpu2_base=2；ip_ram_cpu2_base_train=1；ip_ram_cpu2_cache_data64=4；ip_ram_cpu2_cache_dtag=4；ip_ram_cpu2_cache_lru=2；ip_ram_cpu2_cache_tag=2；ip_ram_cpu2_tage=4；ip_ram_cpu2_tage_train=2；ip_ram_cpu3_btb=2；ip_ram_cpu3_itab=1。

## 汇总

布局后 WNS | WNS | TNS | 违例端点 | WHS slow/fast | 估算频率 | u_core LUT/FF | 总数 LUT/FF | DRM/APM | 分布式 RAM | CLMA/CLMS | 控制集
---|---|---|---|---|---|---|---|---|---|---|---
-0.258 ns | -0.413 ns | -24.550 ns | 254 | 0.139/0.100 ns | 154.4640 MHz | 12998/6890 | 13220/7736 | 27.5/4 | 1180 (3%) | 3802 (13%)/1281 (13%) | 237
- Slow/Fast THS 均 0.000 ns，hold 违例均 0；42 轮布线未布通 0；compile 至 report_timing 原文用时 5m41s。
- 总 LUT/FF 取原生层次总表；CLMA/CLMS 子表口径见 resource_summary，未混算。卡140 WNS/TNS/违例为 -0.784/-194.075/1051。

## 最差 10 条 setup（起点→终点，裕量，级数）

- 完整逐引脚起终点见 setup_top200.txt；下面 BTB1 指 u_core/u_fetch/u_btb1 的 DRM CLKB，I$ data/tag 指对应 RAM 的 ADB 引脚。
- BTB1 → I$ way0 data ADDR_LOOP[0].DATA_LOOP[0]/ADB[11]，-0.413 ns，5 级
- BTB1 → I$ way1 tag ADDR_LOOP[0].DATA_LOOP[0]/ADB[5]，-0.410 ns，5 级
- BTB1 → I$ way1 tag ADDR_LOOP[0].DATA_LOOP[0]/ADB[8]，-0.402 ns，5 级
- u_align/a_instr_o[30]/opit_0_L6Q_perm/CLK → u_csr/redir_pc_o[29]/opit_0_AQ_perm/CIN，-0.391 ns，10 级
- BTB1 → I$ way0 data ADDR_LOOP[1].DATA_LOOP[3]/ADB[11]，-0.375 ns，5 级
- BTB1 → I$ way1 data ADDR_LOOP[1].DATA_LOOP[1]/ADB[11]，-0.348 ns，5 级
- BTB1 → I$ way0 data ADDR_LOOP[1].DATA_LOOP[0]/ADB[6]，-0.336 ns，5 级
- BTB1 → I$ way1 tag ADDR_LOOP[0].DATA_LOOP[0]/ADB[12]，-0.318 ns，5 级
- BTB1 → I$ way0 data ADDR_LOOP[0].DATA_LOOP[0]/ADB[9]，-0.305 ns，5 级
- u_align/a_instr_o[30]/opit_0_L6Q_perm/CLK → u_csr/redir_pc_o[25]/opit_0_AQ_perm/CIN，-0.300 ns，9 级

## 第 7 节路径类别：本卡与卡 140 对比

- 裕量取最差 200 条对应起终点的最差值；完整类别和证据行见 path_categories.txt。
- BTB→ras_top：-0.784→-0.221 ns；BTB→u_ras 写使能：-0.521→不在最差 200 条。
- IQ req→req：-0.730→-0.101 ns；IQ→g_mem mark/block/req：-0.473→-0.269 ns。
- ROB head→rename 映射表：-0.694→不在最差 200 条；ROB head→instret：-0.562→不在最差 200 条。
- BTB→I$ data CEB：-0.550→-0.193 ns；BTB→I$ tag ADB：-0.435→-0.410 ns；本轮 data ADB 最差 -0.413 ns。
- ex1_b→ex1_a：-0.500→不在最差 200 条；D$ tag→ex0_base：-0.436→不在最差 200 条。
- 本轮最差20条其他类别：Align a_instr_o[30]→CSR redir_pc_o[29]，-0.391 ns，10级；exec ex0_rob_r[1]→D$ state_r_reg[1]/CE，-0.259 ns，7级。

## 按模块的 LUT/FF（u_core 下一级），与第 7 节估算对比

模块 | PDS LUT/FF | Yosys LUT估算
---|---|---
u_align | 557/393 | 690
u_cache_ctrl | 54/166 | 与I$合估
u_csr | 700/350 | 880（含串行）
u_dcache | 789/699 | 1070
u_exec | 2763/1196 | 2740
u_fetch | 1426/905 | 1480
u_icache | 76/131 | 约300（含cache控制）
u_iq | 2242/1119 | 3080
u_lsu | 1949/1260 | 2670
u_prf | 385/0 | 1260（含旁路）
u_rename | 1739/573 | 2170
u_rob | 268/98 | 400

## 问题与偏离

- 一次布局布线完成，165 MHz setup 未满足；未改 RTL、约束、流程或 IDF，未重跑。
- u_core 相比卡140为 12610/6764→12998/6890（LUT/FF），超出任务卡“相差200 LUT以内”预估；word6 实测78，预计80，其他预计实例数一致。未自行优化或改变结构。
- 编译警告原文（run_full.log 12:10:35.1165475）：
> W: [G:/orca/p141/EdRV32-FPGA/w3/ipcore/ip_ram_cpu3_btb/rtl/ipm2l_sdpram_v1_10_ip_ram_cpu3_btb.v(line number: 294)] IPSpecCheck: 04030101 ipm2l_flex_sdpram parameter setting error !!!: c_WR_ADDR_WIDTH must between 9-20 when DRM Resource is 18K (module instance : edrv32_fpga_probe_cpu3_core_top/u_core/u_fetch/u_btb0/u_ip/U_ipm2l_sdpram_ip_ram_cpu3_btb)
- 已 ask；协调者明确将此视为已知警告，允许继续，不改IDF：BTB深度256/地址8低于18K最小9位，说明后续由协调者修订。只查卡140 run_full.log 第1571行，11:44:14.1612229，存在同样警告（路径p140）。
- Flow-0048/Flow-0163 为任务卡允许的已知行；未遇到其他阶段错误。obs_o/rst_n_i/stim_i 未约束警告保留，仅报告内部时钟域。
- 逐级原文保留位置、实例/引脚、增量延迟和扇出；独立单元类型列未取得，未推算补列。

## 本地路径

- Worktree：G:/orca/p141/EdRV32-Competition-2026；工程：G:/orca/p141/EdRV32-FPGA/w3，均保留。
- 命令：pds_shell.exe -file G:/orca/p141/EdRV32-FPGA/w3/run.tcl -work_dir G:/orca/p141/EdRV32-FPGA/w3 -project_name w3；run.ps1逐行时间戳写run_full.log。
- 原生：report_timing/*.rtr、device_map/*.dmr、place_route/*.prr、synthesize/*controlsets.txt；提取 G:/orca/p141/extract.py、categories.py。
