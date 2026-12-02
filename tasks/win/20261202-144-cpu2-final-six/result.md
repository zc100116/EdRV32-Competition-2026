# 卡 144 结果

- HEAD：78977389b3382ba9179eb0e4d31a0ae804f5d795；PDS 2022.2-SP6.1，PG2L200H-6 FBB676；165 MHz（6.061 ns）；同一提交、默认布局种子，各一次，先W1三项全部结束后再运行W2三项。
- 六工程IP均来自卡139 w1n，仅复制IDF及初始化文件（含cache_dirty），无新IP；10种模块名、端口、位宽、深度、读延迟核对一致；data64保持18K，dirty为512×16、2位字节写使能、一拍同步读。
## 汇总表

工程 | 布局WNS(ps) | WNS/TNS(ns) | setup违例端点 | WHS慢/快(ns) | 估算MHz | 核LUT/FF | 总LUT/FF | DRM/APM | CLMA/CLMS | 控制集
---|---|---|---|---|---|---|---|---|---|---
w1n | 667 | 0.016/0.000 | 0 | 0.144/0.100 | 165.4260 | 6824/4646 | 7025/5492 | 24/4 | 1971/645 | 107
w1f | 859 | 0.225/0.000 | 0 | 0.135/0.100 | 171.3502 | 8610/5685 | 8810/6531 | 24/6 | 2530/847 | 121
w1d | 630 | 0.171/0.000 | 0 | 0.137/0.100 | 169.7793 | 11953/7577 | 12155/8423 | 24/9 | 3367/1094 | 131
w2n | 753 | 0.168/0.000 | 0 | 0.139/0.100 | 169.6929 | 8715/5207 | 8946/6053 | 25/4 | 2477/876 | 114
w2f | 617 | 0.098/0.000 | 0 | 0.126/0.101 | 167.7008 | 10700/6252 | 10931/7098 | 25/6 | 3034/1030 | 129
w2d | 312 | 0.160/0.000 | 0 | 0.138/0.100 | 169.4628 | 13774/8144 | 14007/8990 | 25/9 | 3899/1282 | 139

- 核/总DRM、APM相同；THS及hold违例端点见timing_summary.txt。
## 每工程最差5条setup

路径省略核前缀：NONE为u_core/，F/FD为u_probe/u_core/；每条给出起点→终点、裕量(ns)、逻辑级数。

- w1n #1：u_frontend/ras_wa_idx_r[0]/opit_0_L5Q_perm/CLK → u_icache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k_inv/ADB[4]；0.016；5级
- w1n #2：u_dcache/g_way[1].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_tag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB → g_single.u_backend/em_res_r[12]/opit_0/D；0.246；4级
- w1n #3：u_frontend/ras_wa_idx_r[0]/opit_0_L5Q_perm/CLK → u_icache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/ADB[4]；0.256；5级
- w1n #4：u_frontend/ras_wa_idx_r[0]/opit_0_L5Q_perm/CLK → u_icache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k_inv/ADB[8]；0.262；6级
- w1n #5：g_single.u_ib/head_instr_r[13]/opit_0_L6Q_perm/CLK → g_single.u_backend/de_bp_r[81]/opit_0/CE；0.282；4级
- w1f #1：g_single.u_backend/mw_instr_r[28]/opit_0/CLK → g_single.u_backend/u_csr/hpm_count_r[0][54]/opit_0_inv_AQ_perm/CE；0.225；4级
- w1f #2：g_single.u_backend/u_mul/N18/gopapm/CLK → g_single.u_backend/de_op1_r[11]/opit_0_L6Q_perm/I0；0.268；9级
- w1f #3：g_single.u_backend/de_op1_r[1]/opit_0_L6Q_perm/CLK → g_single.u_backend/redir_pc_r[21]/opit_0_L6Q_perm/I0；0.309；12级
- w1f #4：u_frontend/ras_ptr_r[1]/opit_0_inv_L6QL5Q_perm/CLK → u_icache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k_inv/ADB[5]；0.311；5级
- w1f #5：u_dcache/g_way[1].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_tag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB → g_single.u_backend/em_res_r[8]/opit_0/D；0.312；5级
- w1d #1：u_dcache/g_way[1].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_tag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB → u_dcache/rdata_r[12]/opit_0_L6Q_perm/CE；0.171；3级
- w1d #2：u_dcache/g_way[1].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_tag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB → u_dcache/rdata_r[29]/opit_0_L6Q_perm/CE；0.171；3级
- w1d #3：u_dcache/g_way[1].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_tag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB → u_dcache/rdata_r[4]/opit_0_L7Q_perm/CE；0.198；3级
- w1d #4：u_dcache/g_way[1].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_tag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB → u_dcache/rdata_r[25]/opit_0_L6Q_perm/CE；0.198；3级
- w1d #5：u_dcache/g_way[1].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_tag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB → u_dcache/rdata_r[27]/opit_0_L6Q_perm/CE；0.198；3级
- w2n #1：g_dual.u_backend/de0_sel2_r_reg[3]/opit_0_inv_L7Q_perm/CLK → g_dual.u_backend/bpu_valid_r/opit_0_inv_L6Q_perm/I4；0.168；8级
- w2n #2：g_dual.u_backend/u_mul/N18/gopapm/CLK → g_dual.u_backend/N2901_39[25]/gateop_perm/I0；0.178；4级
- w2n #3：g_dual.u_backend/d0_rs1_r[0]/opit_0_L6Q_perm/CLK → u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k_inv/ADB[12]；0.181；5级
- w2n #4：g_dual.u_backend/u_mul/N18/gopapm/CLK → g_dual.u_backend/wb0_res_r[30]/opit_0_L6Q_perm/I2；0.184；5级
- w2n #5：g_dual.u_backend/rf_bank_r[5]/opit_0_inv_L6Q_perm/CLK → g_dual.u_backend/N2896_38[27]/gateop_perm/I3；0.189；4级
- w2f #1：g_dual.u_backend/mw0_res_r[1]/opit_0_L6Q_perm/CLK → g_dual.u_backend/em1_res_r[7]/opit_0/D；0.098；6级
- w2f #2：g_dual.u_backend/em0_fwd_r[18]/opit_0_L6Q_perm/CLK → g_dual.u_backend/em0_res_r[25]/opit_0/D；0.120；6级
- w2f #3：g_dual.u_backend/mw0_res_r[0]/opit_0_L6Q_perm/CLK → g_dual.u_backend/redir_valid_r/opit_0_inv_L6Q_perm/I5；0.133；12级
- w2f #4：g_dual.u_backend/mw0_res_r[13]/opit_0_L6Q_perm/CLK → g_dual.u_backend/em0_res_r[21]/opit_0/D；0.147；6级
- w2f #5：g_dual.u_backend/de0_sel2_r_reg[0]/opit_0_inv_L6Q_perm/CLK → g_dual.u_backend/em0_aexc_r/opit_0_L6Q_perm/I3；0.150；7级
- w2d #1：g_dual.u_backend/mw0_res_r[14]/opit_0_L6Q_perm/CLK → g_dual.u_backend/redir_valid_r/opit_0_inv_L6Q_perm/I3；0.160；7级
- w2d #2：u_frontend/f2_data_r[31]/opit_0_L6QL5Q_perm/CLK → g_dual.u_backend/d0_rs1_r[1]/opit_0_L6Q_perm/I3；0.161；7级
- w2d #3：g_dual.u_backend/redir_all_r/opit_0_inv_L6Q_perm/CLK → g_dual.u_backend/g_fpu.u_fpu/g_double.u_arith64/h1_mc_r[27]/opit_0/CE；0.164；4级
- w2d #4：g_dual.u_backend/redir_all_r/opit_0_inv_L6Q_perm/CLK → g_dual.u_backend/g_fpu.u_fpu/g_double.u_arith64/h1_mc_r[46]/opit_0/CE；0.164；4级
- w2d #5：g_dual.u_backend/g_fpu.u_fpu/u_arith/s3_valid_r/opit_0_inv_L6QL5Q_perm/CLK → g_dual.u_backend/g_fpu.u_fpu/wait_r/opit_0_inv_L6Q_perm/I0；0.165；5级
## paths.txt四类路径

每格为最差裕量(ns) / 逻辑级数；WE包含原语WEA/WEB；第1类按起点寄存器分别列出的最差路径原文见各工程paths.txt。
工程 | 1 D$RAM ADB/CEB/WE | 2 lru_upd/m_look终点 | 3 d0_epick/rs1终点 | 4 de0/1_sel1/2起点
---|---|---|---|---
w1n | 0.295 / 6级 | 不在最差 200 条 | 不在最差 200 条 | 不在最差 200 条
w1f | 0.341 / 5级 | 不在最差 200 条 | 不在最差 200 条 | 不在最差 200 条
w1d | 0.262 / 5级 | 不在最差 200 条 | 不在最差 200 条 | 不在最差 200 条
w2n | 0.181 / 5级 | 不在最差 200 条 | 0.285 / 5级 | 0.168 / 8级
w2f | 0.155 / 4级 | 不在最差 200 条 | 0.234 / 8级 | 0.150 / 7级
w2d | 0.171 / 5级 | 不在最差 200 条 | 0.161 / 7级 | 0.241 / 5级
## 与卡139对比

工程 | WNS 139→144(ns) | 核LUT/FF 139→144
---|---|---
w1n | 0.273 → 0.016 | 6741/4645 → 6824/4646
w1f | 0.196 → 0.225 | 8654/5684 → 8610/5685
w1d | 0.129 → 0.171 | 11959/7576 → 11953/7577
w2n | 0.086 → 0.168 | 8858/5206 → 8715/5207
w2f | 0.012 → 0.098 | 10706/6251 → 10700/6252
w2d | 0.032 → 0.160 | 13755/8143 → 13774/8144
## 问题与偏离

- 六工程均完成pnr和report_timing；已知Flow-0048（RF IDF不受支持）及Flow-0163（驱动第4行）后继续完成，原文见各工程run.log；六配置时序均通过、setup违例端点均为0；NONE核的原生层次为u_core，F/FD为u_probe/u_core，与任务卡的统一层次描述不同，未改RTL。
## 本地路径

- worktree：G:/orca/p144/EdRV32-Competition-2026；六个工程为G:/orca/p144/EdRV32-FPGA/下同名目录，均保留；驱动为各工程run.tcl，启动脚本为run.ps1。
- 原生完整报告在各工程report_timing/*.rtr、device_map/*.dmr、place_route/*.prr、synthesize/*controlsets.txt；完整日志run_full.log。
