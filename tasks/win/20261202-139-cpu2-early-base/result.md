# 卡 139 结果

- HEAD：45dd7ad74f5963ab9d52ce981c85306f2d390a09；PDS 2022.2-SP6.1，PG2L200H-6 FBB676；165 MHz（6.061 ns）；同一提交、默认布局种子，各一次，先W1三项全部结束后再运行W2三项。
- 六工程IP均来自卡138 w1n，仅复制IDF及初始化文件（含cache_dirty），无新IP；10种模块名、端口、位宽、深度、读延迟核对一致；data64保持18K，dirty为512×16、2位字节写使能、一拍同步读。
## 汇总表

工程 | 布局WNS(ps) | WNS/TNS(ns) | setup违例端点 | WHS慢/快(ns) | 估算MHz | 核LUT/FF | 总LUT/FF | DRM/APM | CLMA/CLMS | 控制集
---|---|---|---|---|---|---|---|---|---|---
w1n | 871 | 0.273/0.000 | 0 | 0.139/0.100 | 172.7713 | 6741/4645 | 6941/5491 | 24/4 | 1995/656 | 107
w1f | 910 | 0.196/0.000 | 0 | 0.143/0.100 | 170.5030 | 8654/5684 | 8853/6530 | 24/6 | 2538/752 | 121
w1d | 814 | 0.129/0.000 | 0 | 0.140/0.101 | 168.5772 | 11959/7576 | 12161/8422 | 24/9 | 3379/1100 | 131
w2n | 777 | 0.086/0.000 | 0 | 0.105/0.100 | 167.3640 | 8858/5206 | 9090/6052 | 25/4 | 2633/782 | 114
w2f | 697 | 0.012/0.000 | 0 | 0.144/0.101 | 165.3166 | 10706/6251 | 10937/7097 | 25/6 | 3189/883 | 129
w2d | 529 | 0.032/0.000 | 0 | 0.110/0.100 | 165.8650 | 13755/8143 | 13988/8989 | 25/9 | 3865/1271 | 139

- 核/总DRM、APM相同；THS及hold违例端点见timing_summary.txt。
## 每工程最差5条setup

路径省略核前缀：NONE为u_core/，F/FD为u_probe/u_core/；每条给出起点→终点、裕量(ns)、逻辑级数。

- w1n #1：g_single.u_backend/de_valid_r/opit_0_inv_L5Q_perm/CLK → g_single.u_backend/de_op1_r[29]/opit_0_L6Q_perm/CE；0.273；7级
- w1n #2：g_single.u_backend/de_op1_r[18]/opit_0_L6Q_perm/CLK → g_single.u_backend/em_res_r[24]/opit_0/D；0.299；5级
- w1n #3：g_single.u_backend/de_valid_r/opit_0_inv_L5Q_perm/CLK → g_single.u_backend/de_op1_r[2]/opit_0_L6Q_perm/CE；0.323；7级
- w1n #4：g_single.u_backend/de_valid_r/opit_0_inv_L5Q_perm/CLK → g_single.u_backend/de_op2_r[2]/opit_0_L6Q_perm/CE；0.340；7级
- w1n #5：g_single.u_backend/de_valid_r/opit_0_inv_L5Q_perm/CLK → g_single.u_ib/head_instr_r[7]/opit_0_L7Q_perm/M；0.344；7级
- w1f #1：g_single.u_ib/head_instr_r[7]/opit_0_L6Q_perm/CLK → g_single.u_backend/de_op2_r[20]/opit_0_L6Q_perm/CE；0.196；6级
- w1f #2：g_single.u_ib/head_instr_r[7]/opit_0_L6Q_perm/CLK → g_single.u_backend/de_op2_r[15]/opit_0_L6Q_perm/CE；0.202；6级
- w1f #3：g_single.u_ib/head_instr_r[7]/opit_0_L6Q_perm/CLK → g_single.u_backend/de_op2_r[19]/opit_0_L6Q_perm/CE；0.213；6级
- w1f #4：g_single.u_ib/head_instr_r[7]/opit_0_L6Q_perm/CLK → g_single.u_backend/de_op2_r[22]/opit_0_L6Q_perm/CE；0.223；6级
- w1f #5：g_single.u_ib/head_instr_r[7]/opit_0_L6Q_perm/CLK → g_single.u_backend/de_op2_r[12]/opit_0_L6Q_perm/CE；0.242；6级
- w1d #1：g_single.u_backend/de_sel_w1_r/opit_0_inv_L6Q_perm/CLK → g_single.u_ib/head_instr_r[7]/opit_0_L7Q_perm/CE；0.129；5级
- w1d #2：g_single.u_backend/de_sel_w1_r/opit_0_inv_L6Q_perm/CLK → g_single.u_ib/head_instr_r[10]/opit_0_L7Q_perm/CE；0.144；5级
- w1d #3：g_single.u_backend/de_sel_w1_r/opit_0_inv_L6Q_perm/CLK → g_single.u_ib/head_bp_r[111]/opit_0_L7Q_perm/CE；0.171；5级
- w1d #4：u_frontend/f1_pc_r[4]/opit_0_L6Q_perm/CLK → u_icache/u_lru/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_lru/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/ADB[13]；0.171；6级
- w1d #5：g_single.u_backend/redir_valid_r/opit_0_inv_L6QL5Q1_perm/CLK → g_single.u_backend/u_csr/instret_r[61]/opit_0_inv_AQ_perm/CE；0.172；5级
- w2n #1：g_dual.u_backend/late_rd_r[3]/opit_0/CLK → g_dual.u_backend/de0_op2_r[20]/opit_0_L6Q_perm/CE；0.086；5级
- w2n #2：g_dual.u_backend/em1_rd_r[1]/opit_0/CLK → g_dual.u_backend/de1_op2_r[11]/opit_0_L6Q_perm/I3；0.146；5级
- w2n #3：g_dual.u_ib/h1_valid_r/opit_0_inv_L6Q_perm/CLK → g_dual.u_backend/de0_op2_r[10]/opit_0_L6Q_perm/I4；0.164；4级
- w2n #4：g_dual.u_backend/em1_rd_r[1]/opit_0/CLK → g_dual.u_backend/de1_op2_r[17]/opit_0_L6Q_perm/I3；0.190；5级
- w2n #5：u_frontend/f2_data_r[63]/opit_0_L6QL5Q_perm/CLK → g_dual.u_backend/d0_rs1_r[3]/opit_0_L6Q_perm/I2；0.198；7级
- w2f #1：g_dual.u_backend/mw0_res_r[0]/opit_0_L6Q_perm/CLK → g_dual.u_backend/em1_res_r[31]/opit_0/D；0.012；7级
- w2f #2：g_dual.u_ib/h1_r[32]/opit_0_L6Q_perm/CLK → g_dual.u_backend/de0_op2_r[25]/opit_0_L6Q_perm/I5；0.073；4级
- w2f #3：u_frontend/f2_data_r[4]/opit_0_L6QL5Q_perm/CLK → g_dual.u_backend/d0_rs1_r[0]/opit_0_L6Q_perm/I4；0.103；7级
- w2f #4：g_dual.u_backend/mw1_valid_r/opit_0_inv_L6Q_perm/CLK → g_dual.u_backend/redir_pc_r[26]/opit_0_L6Q_perm/I0；0.113；8级
- w2f #5：u_frontend/f2_data_r[4]/opit_0_L6QL5Q_perm/CLK → g_dual.u_backend/d0_epick_r[1]/opit_0_L6Q_perm/I4；0.125；7级
- w2d #1：g_dual.u_backend/de1_rd_r[1]/opit_0_L6QL5Q_perm/CLK → g_dual.u_backend/g_fpu.u_fpu/m_a_r[7]/opit_0_L6Q_perm/I1；0.032；6级
- w2d #2：g_dual.u_backend/de0_instr_r[20]/opit_0_L6Q_perm/CLK → g_dual.u_backend/g_fpu.u_fpu/m_b_r[25]/opit_0_L6Q_perm/I1；0.062；5级
- w2d #3：g_dual.u_backend/redir_valid_r/opit_0_inv_L6Q_perm/CLK → g_dual.u_backend/g_fpu.u_fpu/g_double.u_arith64/t1_value_r[162]/opit_0_L6Q_perm/I4；0.110；9级
- w2d #4：g_dual.u_ib/h0_r[2]/opit_0_L6Q_perm/CLK → g_dual.u_backend/de1_sel1_r_reg[0]/opit_0_inv_L6Q_perm/I0；0.113；7级
- w2d #5：g_dual.u_backend/d0_rs1_r[1]/opit_0_L6Q_perm/CLK → u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k_inv/CEB；0.119；5级
## paths.txt四类路径

每格为最差裕量(ns) / 逻辑级数；下表为第1类（仅ADB/CEB），按六种起点分别列出；逐级明细见各工程paths.txt。
工程 | h0_r | h1_r | head_instr_r | rf_bank_r | d0_epick_r | d0_rs1_r
---|---|---|---|---|---|---
w1n | 不在最差 200 条 | 不在最差 200 条 | 0.517 / 6级 | 不在最差 200 条 | 不在最差 200 条 | 不在最差 200 条
w1f | 不在最差 200 条 | 不在最差 200 条 | 0.576 / 6级 | 不在最差 200 条 | 不在最差 200 条 | 不在最差 200 条
w1d | 不在最差 200 条 | 不在最差 200 条 | 不在最差 200 条 | 不在最差 200 条 | 不在最差 200 条 | 不在最差 200 条
w2n | 不在最差 200 条 | 不在最差 200 条 | 不在最差 200 条 | 不在最差 200 条 | 不在最差 200 条 | 不在最差 200 条
w2f | 不在最差 200 条 | 不在最差 200 条 | 不在最差 200 条 | 不在最差 200 条 | 0.253 / 4级 | 0.314 / 5级
w2d | 不在最差 200 条 | 0.338 / 4级 | 不在最差 200 条 | 不在最差 200 条 | 不在最差 200 条 | 0.119 / 5级

工程 | 2 d0_epick/rs1终点 | 3 IB meta/h终点 | 4 de0/1_sel1/2起点
---|---|---|---
w1n | 不在最差 200 条 | 不在最差 200 条 | 不在最差 200 条
w1f | 不在最差 200 条 | 不在最差 200 条 | 不在最差 200 条
w1d | 不在最差 200 条 | 不在最差 200 条 | 不在最差 200 条
w2n | 0.198 / 7级 | 0.430 / 5级 | 0.251 / 5级
w2f | 0.103 / 7级 | 0.255 / 6级 | 0.235 / 6级
w2d | 0.175 / 8级 | 0.336 / 6级 | 0.191 / 7级
## 与卡138对比

工程 | WNS 138→139(ns) | 核LUT/FF 138→139
---|---|---
w1n | 0.167 → 0.273 | 6736/4645 → 6741/4645
w1f | -0.076 → 0.196 | 8711/5684 → 8654/5684
w1d | 0.204 → 0.129 | 11885/7576 → 11959/7576
w2n | -0.629 → 0.086 | 8547/5196 → 8858/5206
w2f | 0.096 → 0.012 | 10476/6241 → 10706/6251
w2d | -0.155 → 0.032 | 13667/8133 → 13755/8143
## 问题与偏离

- 六工程均完成pnr和report_timing；已知Flow-0048（RF IDF不受支持）及Flow-0163（驱动第4行）后继续完成，原文见各工程run.log；六配置时序均通过、setup违例端点均为0；NONE核的原生层次为u_core，F/FD为u_probe/u_core，与任务卡的统一层次描述不同，未改RTL。
## 本地路径

- worktree：G:/orca/p139/EdRV32-Competition-2026；六个工程为G:/orca/p139/EdRV32-FPGA/下同名目录，均保留；驱动为各工程run.tcl，启动脚本为run.ps1。
- 原生完整报告在各工程report_timing/*.rtr、device_map/*.dmr、place_route/*.prr、synthesize/*controlsets.txt；完整日志run_full.log。
