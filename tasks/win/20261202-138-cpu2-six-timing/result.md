# 卡 138 结果

- HEAD：3e701ee5091b7160dbf4e1126097df5ce594e6fe；PDS 2022.2-SP6.1，PG2L200H-6 FBB676；165 MHz（6.061 ns）；同一提交、默认布局种子，各一次，先W1三项全部结束后再运行W2三项。
- 六工程IP均来自卡137 w1n，仅复制IDF及初始化文件（含cache_dirty），无新IP；10种模块名、端口、位宽、深度、读延迟核对一致；data64保持18K，dirty为512×16、2位字节写使能、一拍同步读。
## 汇总表

工程 | 布局WNS(ps) | WNS/TNS(ns) | setup违例端点 | WHS慢/快(ns) | 估算MHz | 核LUT/FF | 总LUT/FF | DRM/APM | CLMA/CLMS | 控制集
---|---|---|---|---|---|---|---|---|---|---
w1n | 800 | 0.167/0.000 | 0 | 0.141/0.100 | 169.6641 | 6736/4645 | 6936/5491 | 24/4 | 1988/645 | 107
w1f | 565 | -0.076/-0.245 | 7 | 0.131/0.100 | 162.9461 | 8711/5684 | 8911/6530 | 24/6 | 2439/844 | 121
w1d | 648 | 0.204/0.000 | 0 | 0.101/0.102 | 170.7359 | 11885/7576 | 12087/8422 | 24/9 | 3384/1057 | 131
w2n | 140 | -0.629/-23.273 | 138 | 0.140/0.100 | 149.4768 | 8547/5196 | 8779/6042 | 25/4 | 2464/838 | 114
w2f | 507 | 0.096/0.000 | 0 | 0.139/0.100 | 167.6446 | 10476/6241 | 10707/7087 | 25/6 | 3026/891 | 129
w2d | 152 | -0.155/-1.510 | 22 | 0.102/0.100 | 160.8752 | 13667/8133 | 13901/8979 | 25/9 | 3822/1262 | 139

- 核/总DRM、APM相同；THS及hold违例端点见timing_summary.txt。
## 每工程最差5条setup

路径省略核前缀：NONE为u_core/，F/FD为u_probe/u_core/；每条给出起点→终点、裕量(ns)、逻辑级数。

- w1n #1：u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k_inv/CLKB → g_single.u_backend/N1544_13[2]/gateop_perm/I4；0.167；2级
- w1n #2：g_single.u_backend/em_res_r[24]/opit_0/CLK → g_single.u_backend/mw_res_r[3]/opit_0_L6Q_perm/I5；0.175；7级
- w1n #3：g_single.u_backend/de_sel_m1_r/opit_0_inv_L6Q_perm/CLK → g_single.u_backend/redir_valid_r/opit_0_inv/D；0.184；8级
- w1n #4：g_single.u_ib/head_instr_r[10]/opit_0_L6Q_perm/CLK → g_single.u_backend/de_op1_r[15]/opit_0_L6Q_perm/CE；0.225；5级
- w1n #5：g_single.u_backend/de_sel_m1_r/opit_0_inv_L6Q_perm/CLK → u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k_inv/CEB；0.285；6级
- w1f #1：g_single.u_ib/head_instr_r[30]/opit_0_L7Q_perm/CLK → u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k_inv/ADB[11]；-0.076；9级
- w1f #2：g_single.u_ib/head_instr_r[30]/opit_0_L7Q_perm/CLK → u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k_inv/CEB；-0.071；10级
- w1f #3：g_single.u_ib/head_instr_r[30]/opit_0_L7Q_perm/CLK → u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k_inv/ADB[13]；-0.032；10级
- w1f #4：u_frontend/f1_pc_r[3]/opit_0_L6Q_perm/CLK → u_frontend/u_tage/u_base0/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_base/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/ADB[5]；-0.027；4级
- w1f #5：g_single.u_ib/head_instr_r[30]/opit_0_L7Q_perm/CLK → u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k_inv/ADB[8]；-0.025；9级
- w1d #1：g_single.u_backend/g_fpu.u_fpu/u_arith/u_product/u_tail/u_apm/gopapm/CLK → g_single.u_backend/g_fpu.u_fpu/u_arith/t2_shift_r[0]/opit_0_L6Q_perm/I3；0.204；5级
- w1d #2：g_single.u_backend/g_fpu.u_fpu/u_arith/u_product/u_tail/u_apm/gopapm/CLK → g_single.u_backend/g_fpu.u_fpu/u_arith/t2_shift_r[6]/opit_0_L6Q_perm/I5；0.211；5级
- w1d #3：g_single.u_backend/redir_valid_r/opit_0_inv_L6QL5Q1_perm/CLK → g_single.u_backend/g_fpu.u_fpu/g_double.u_arith64/t1_value_r[159]/opit_0_L6Q_perm/I4；0.223；8级
- w1d #4：g_single.u_ib/head_instr_r[4]/opit_0_L7Q_perm/CLK → u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k/ADB[13]；0.224；8级
- w1d #5：g_single.u_backend/g_fpu.u_fpu/u_arith/u_product/u_tail/u_apm/gopapm/CLK → g_single.u_backend/g_fpu.u_fpu/u_arith/t2_shift_r[3]/opit_0_L6Q_perm/I5；0.237；5级
- w2n #1：g_dual.u_ib/h1_r[19]/opit_0_L6Q_perm/CLK → u_dcache/g_way[1].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_tag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/ADB[12]；-0.629；8级
- w2n #2：g_dual.u_ib/h1_r[19]/opit_0_L6Q_perm/CLK → u_dcache/g_way[1].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_tag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/ADB[11]；-0.559；8级
- w2n #3：g_dual.u_ib/h1_r[19]/opit_0_L6Q_perm/CLK → u_dcache/g_way[1].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_tag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/ADB[13]；-0.545；8级
- w2n #4：g_dual.u_ib/h1_r[19]/opit_0_L6Q_perm/CLK → u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k/ADB[12]；-0.524；8级
- w2n #5：g_dual.u_ib/h1_r[19]/opit_0_L6Q_perm/CLK → u_dcache/g_way[1].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_tag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/ADB[7]；-0.469；7级
- w2f #1：g_dual.u_ib/h0_r[19]/opit_0_L6Q_perm/CLK → u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/ADB[7]；0.096；7级
- w2f #2：g_dual.u_backend/em0_fwd_r[10]/opit_0_L6Q_perm/CLK → g_dual.u_backend/em0_res_r[24]/opit_0/D；0.101；8级
- w2f #3：g_dual.u_ib/h0_r[19]/opit_0_L6Q_perm/CLK → g_dual.u_backend/de0_eaddr_r[31]/opit_0_AQ_perm/CIN；0.102；5级
- w2f #4：g_dual.u_ib/h0_r[19]/opit_0_L6Q_perm/CLK → u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k/ADB[9]；0.102；8级
- w2f #5：g_dual.u_backend/redir_valid_r/opit_0_inv_L6Q_perm/CLK → g_dual.u_backend/g_fpu.u_fpu/wait_r/opit_0_inv_L6Q_perm/I4；0.105；8级
- w2d #1：g_dual.u_backend/rf_bank_r[21]/opit_0_inv_L6Q_perm/CLK → u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k_inv/ADB[13]；-0.155；8级
- w2d #2：g_dual.u_backend/rf_bank_r[21]/opit_0_inv_L6Q_perm/CLK → u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k_inv/ADB[13]；-0.143；8级
- w2d #3：g_dual.u_backend/rf_bank_r[21]/opit_0_inv_L6Q_perm/CLK → u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k_inv/CEB；-0.141；8级
- w2d #4：g_dual.u_backend/rf_bank_r[21]/opit_0_inv_L6Q_perm/CLK → u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k_inv/ADB[8]；-0.139；7级
- w2d #5：g_dual.u_backend/rf_bank_r[21]/opit_0_inv_L6Q_perm/CLK → u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k/CEB；-0.095；8级
## paths.txt四类路径

每格为最差裕量(ns) / 逻辑级数，起终点原文见各工程paths.txt。
工程 | 1 sq_full/count起点 | 2 em_exc/aexc终点 | 3 提前load到D$RAM | 4 de0/1_sel1/2起点
---|---|---|---|---
w1n | 不在最差 200 条 | 0.367 / 6级 | 不在最差 200 条 | 不在最差 200 条
w1f | 0.177 / 5级 | 不在最差 200 条 | 不在最差 200 条 | 不在最差 200 条
w1d | 不在最差 200 条 | 不在最差 200 条 | 不在最差 200 条 | 不在最差 200 条
w2n | 不在最差 200 条 | 0.011 / 9级 | -0.629 / 8级 | 不在最差 200 条
w2f | 不在最差 200 条 | 0.178 / 6级 | 不在最差 200 条 | 0.197 / 10级
w2d | 不在最差 200 条 | 0.175 / 6级 | -0.155 / 8级 | 0.129 / 7级
## 与卡137对比

工程 | WNS 137→138(ns) | 核LUT/FF 137→138
---|---|---
w1n | 0.228 → 0.167 | 6783/4644 → 6736/4645
w1f | 0.055 → -0.076 | 8697/5684 → 8711/5684
w1d | 0.171 → 0.204 | 11896/7575 → 11885/7576
w2n | -0.018 → -0.629 | 8498/5194 → 8547/5196
w2f | -0.034 → 0.096 | 10440/6239 → 10476/6241
w2d | -0.173 → -0.155 | 13652/8131 → 13667/8133
## 问题与偏离

- 六工程均完成pnr和report_timing；已知Flow-0048（RF IDF不受支持）及Flow-0163（驱动第4行）后继续完成，原文见各工程run.log；时序是否达标以汇总表为准；NONE核的原生层次为u_core，F/FD为u_probe/u_core，与任务卡的统一层次描述不同，未改RTL。
## 本地路径

- worktree：G:/orca/p138/EdRV32-Competition-2026；六个工程为G:/orca/p138/EdRV32-FPGA/下同名目录，均保留；驱动为各工程run.tcl，启动脚本为run.ps1。
- 原生完整报告在各工程report_timing/*.rtr、device_map/*.dmr、place_route/*.prr、synthesize/*controlsets.txt；完整日志run_full.log。
