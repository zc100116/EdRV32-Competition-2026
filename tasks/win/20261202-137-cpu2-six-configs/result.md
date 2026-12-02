# 卡 137 结果

- HEAD：59f690a1708ba003bdc73e98e97a977e996f0fcb；PDS 2022.2-SP6.1，PG2L200H-6 FBB676；165 MHz（6.061 ns）；同一提交、默认布局种子，各一次，先W1三项全部结束后再运行W2三项。
- IP来自卡135 w1d，仅复制IDF及初始化文件，未复制已删除的cache_dtag；10种IP模块名、端口、位宽、深度和读延迟核对一致。
- cache_dirty先在w1n生成并核对，再复制IDF到其余工程；从cache_tag仅改模块名、宽度16、WR_BYTE_EN=1及BE_WIDTH/RD_BE_WIDTH=2；地址9位、512×16，字节8位，同步读一拍，RD_CLK_EN=1、OUTPUT_REG=0。
- dirty端口：wr_clk/wr_en/wr_rst、wr_addr[8:0]、wr_data[15:0]、wr_byte_en[1:0]、rd_clk/rd_rst/rd_clk_en、rd_addr[8:0]、rd_data[15:0]；data64保持18K，APM直接实例化，无新乘法IP。
## 汇总表

工程 | 布局WNS(ps) | WNS/TNS(ns) | setup违例端点 | WHS慢/快(ns) | 估算MHz | 核LUT/FF | 总LUT/FF | DRM/APM | CLMA/CLMS | 控制集
---|---|---|---|---|---|---|---|---|---|---
w1n | 906 | 0.228/0.000 | 0 | 0.150/0.102 | 171.4384 | 6783/4644 | 6984/5490 | 24/4 | 1983/668 | 107
w1f | 702 | 0.055/0.000 | 0 | 0.137/0.100 | 166.5002 | 8697/5684 | 8895/6529 | 24/6 | 2487/859 | 121
w1d | 582 | 0.171/0.000 | 0 | 0.145/0.102 | 169.7793 | 11896/7575 | 12097/8421 | 24/9 | 3416/1034 | 131
w2n | 334 | -0.018/-0.032 | 2 | 0.142/0.102 | 164.5007 | 8498/5194 | 8730/6040 | 25/4 | 2524/746 | 114
w2f | 316 | -0.034/-0.048 | 2 | 0.107/0.101 | 164.0689 | 10440/6239 | 10671/7085 | 25/6 | 2988/990 | 129
w2d | 140 | -0.173/-1.131 | 16 | 0.145/0.100 | 160.4107 | 13652/8131 | 13886/8977 | 25/9 | 3825/1248 | 139

- 核/总DRM、APM相同；THS及hold违例端点见timing_summary.txt。
## 每工程最差5条setup

路径省略核前缀：NONE为u_core/，F/FD为u_probe/u_core/；每条给出起点→终点、裕量(ns)、逻辑级数。

- w1n #1：u_icache/g_way[1].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_tag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB → u_frontend/f2_data_r[59]/opit_0_L6QL5Q_perm/I0；0.228；3级
- w1n #2：g_single.u_backend/late_rd_r[3]/opit_0/CLK → u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k_inv/ADB[8]；0.312；6级
- w1n #3：u_frontend/ras_ptr_r[0]/opit_0_inv_L6Q_perm/CLK → u_icache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k_inv/ADB[12]；0.315；4级
- w1n #4：g_single.u_ib/head_instr_r[18]/opit_0_L6Q_perm/CLK → u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k_inv/CEB；0.331；4级
- w1n #5：g_single.u_backend/late_rd_r[3]/opit_0/CLK → u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k_inv/ADB[8]；0.332；6级
- w1f #1：g_single.u_ib/head_instr_r[3]/opit_0_L7Q_perm/CLK → u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k_inv/ADB[7]；0.055；6级
- w1f #2：g_single.u_backend/mw_mem_r/opit_0/CLK → g_single.u_backend/mw_res_r[8]/opit_0_L6Q_perm/CE；0.191；5级
- w1f #3：g_single.u_ib/head_instr_r[3]/opit_0_L7Q_perm/CLK → u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k/ADB[11]；0.200；7级
- w1f #4：g_single.u_backend/mw_mem_r/opit_0/CLK → g_single.u_backend/g_fpu.u_fpu/g_single.u_div/rem_r[18]/opit_0_L6Q_perm/CE；0.212；5级
- w1f #5：g_single.u_ib/head_instr_r[3]/opit_0_L7Q_perm/CLK → u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k/ADB[8]；0.217；7级
- w1d #1：u_dcache/sq_head_r[1]/opit_0_inv_L6QL5Q1_perm/CLK → u_dcache/u_dirty/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dirty/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/BEA[0]；0.171；3级
- w1d #2：u_dcache/sq_head_r[1]/opit_0_inv_L6QL5Q1_perm/CLK → u_dcache/u_dirty/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dirty/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/WEA；0.218；3级
- w1d #3：u_icache/g_way[1].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_tag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB → u_frontend/f2_data_r[45]/opit_0_L6QL5Q_perm/I3；0.221；3级
- w1d #4：g_single.u_backend/g_fpu.u_fpu/u_arith/u_product/u_tail/u_apm/gopapm/CLK → g_single.u_backend/g_fpu.u_fpu/u_arith/t1_value_r[72]/opit_0_L6Q_perm/I3；0.226；17级
- w1d #5：u_icache/g_way[1].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_tag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB → u_frontend/f2_data_r[37]/opit_0_L6QL5Q_perm/I2；0.248；3级
- w2n #1：g_dual.u_backend/rf_bank_r[29]/opit_0_inv_L6Q_perm/CLK → u_dcache/g_way[0].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_tag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/ADB[7]；-0.018；8级
- w2n #2：g_dual.u_backend/rf_bank_r[29]/opit_0_inv_L6Q_perm/CLK → u_dcache/g_way[0].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_tag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/ADB[10]；-0.014；8级
- w2n #3：g_dual.u_backend/rf_bank_r[29]/opit_0_inv_L6Q_perm/CLK → u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k_inv/ADB[11]；0.008；8级
- w2n #4：g_dual.u_backend/de1_sel1_r_reg[2]/opit_0_inv_L6Q_perm/CLK → g_dual.u_backend/em0_valid_r/opit_0_inv_L6Q_perm/I0；0.040；12级
- w2n #5：g_dual.u_backend/rf_bank_r[29]/opit_0_inv_L6Q_perm/CLK → u_dcache/g_way[0].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_tag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/ADB[6]；0.062；7级
- w2f #1：g_dual.u_backend/de1_sel2_r_reg[0]/opit_0_inv_L6Q_perm/CLK → g_dual.u_backend/em1_valid_r/opit_0_inv_L6Q_perm/I4；-0.034；12级
- w2f #2：g_dual.u_backend/de1_sel2_r_reg[0]/opit_0_inv_L6Q_perm/CLK → g_dual.u_backend/redir_valid_r/opit_0_inv_L6Q_perm/I1；-0.014；12级
- w2f #3：g_dual.u_backend/rf_bank_r[2]/opit_0_inv_L6Q_perm/CLK → u_dcache/g_way[1].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_tag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/ADB[13]；0.024；9级
- w2f #4：u_dcache/g_way[1].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_tag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB → g_dual.u_backend/em0_res_r[11]/opit_0/D；0.039；6级
- w2f #5：u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k_inv/CLKB → g_dual.u_backend/mw0_res_r[4]/opit_0_L6Q_perm/I5；0.054；3级
- w2d #1：g_dual.u_backend/de0_sel2_r_reg[2]/opit_0_inv_L6Q_perm/CLK → g_dual.u_backend/em0_exc_r/opit_0_L6Q_perm/I2；-0.173；9级
- w2d #2：u_dcache/sq_count_r[1]/opit_0_inv_L6QL5Q_perm/CLK → g_dual.u_backend/u_csr/instret_r[63]/opit_0_inv_AQ_perm/CE；-0.115；6级
- w2d #3：u_dcache/sq_count_r[1]/opit_0_inv_L6QL5Q_perm/CLK → g_dual.u_backend/u_csr/instret_r[59]/opit_0_inv_AQ_perm/CE；-0.108；6级
- w2d #4：u_dcache/sq_count_r[1]/opit_0_inv_L6QL5Q_perm/CLK → g_dual.u_backend/u_csr/instret_r[61]/opit_0_inv_AQ_perm/CE；-0.100；6级
- w2d #5：u_dcache/sq_count_r[1]/opit_0_inv_L6QL5Q_perm/CLK → g_dual.u_backend/u_csr/instret_r[53]/opit_0_inv_AQ_perm/CE；-0.091；6级
## setup_cache每工程最差3条

- w1n #1：u_icache/g_way[1].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_tag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB → u_frontend/f2_data_r[59]/opit_0_L6QL5Q_perm/I0；0.228；3级
- w1n #2：g_single.u_backend/late_rd_r[3]/opit_0/CLK → u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k_inv/ADB[8]；0.312；6级
- w1n #3：u_frontend/ras_ptr_r[0]/opit_0_inv_L6Q_perm/CLK → u_icache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k_inv/ADB[12]；0.315；4级
- w1f #1：g_single.u_ib/head_instr_r[3]/opit_0_L7Q_perm/CLK → u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k_inv/ADB[7]；0.055；6级
- w1f #2：g_single.u_ib/head_instr_r[3]/opit_0_L7Q_perm/CLK → u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k/ADB[11]；0.200；7级
- w1f #3：g_single.u_ib/head_instr_r[3]/opit_0_L7Q_perm/CLK → u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k/ADB[8]；0.217；7级
- w1d #1：u_dcache/sq_head_r[1]/opit_0_inv_L6QL5Q1_perm/CLK → u_dcache/u_dirty/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dirty/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/BEA[0]；0.171；3级
- w1d #2：u_dcache/sq_head_r[1]/opit_0_inv_L6QL5Q1_perm/CLK → u_dcache/u_dirty/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dirty/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/WEA；0.218；3级
- w1d #3：u_icache/g_way[1].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_tag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB → u_frontend/f2_data_r[45]/opit_0_L6QL5Q_perm/I3；0.221；3级
- w2n #1：g_dual.u_backend/rf_bank_r[29]/opit_0_inv_L6Q_perm/CLK → u_dcache/g_way[0].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_tag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/ADB[7]；-0.018；8级
- w2n #2：g_dual.u_backend/rf_bank_r[29]/opit_0_inv_L6Q_perm/CLK → u_dcache/g_way[0].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_tag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/ADB[10]；-0.014；8级
- w2n #3：g_dual.u_backend/rf_bank_r[29]/opit_0_inv_L6Q_perm/CLK → u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k_inv/ADB[11]；0.008；8级
- w2f #1：g_dual.u_backend/rf_bank_r[2]/opit_0_inv_L6Q_perm/CLK → u_dcache/g_way[1].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_tag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/ADB[13]；0.024；9级
- w2f #2：u_dcache/g_way[1].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_tag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB → g_dual.u_backend/em0_res_r[11]/opit_0/D；0.039；6级
- w2f #3：u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k_inv/CLKB → g_dual.u_backend/mw0_res_r[4]/opit_0_L6Q_perm/I5；0.054；3级
- w2d #1：u_dcache/sq_count_r[1]/opit_0_inv_L6QL5Q_perm/CLK → g_dual.u_backend/u_csr/instret_r[63]/opit_0_inv_AQ_perm/CE；-0.115；6级
- w2d #2：u_dcache/sq_count_r[1]/opit_0_inv_L6QL5Q_perm/CLK → g_dual.u_backend/u_csr/instret_r[59]/opit_0_inv_AQ_perm/CE；-0.108；6级
- w2d #3：u_dcache/sq_count_r[1]/opit_0_inv_L6QL5Q_perm/CLK → g_dual.u_backend/u_csr/instret_r[61]/opit_0_inv_AQ_perm/CE；-0.100；6级
## Cache资源与估算

PDS为含RAM子模块的层次资源，Yosys不含子模块；独占值未取得，不能直接相减；估算修改前→本卡：D$ W1 1975/806→2068/805，W2 2034/806→2073/805，I$ 197/124→204/125。

工程 | u_dcache LUT/FF/DRM | u_icache LUT/FF/DRM
---|---|---
w1n | 1306/815/10 | 82/131/9.5
w1f | 1287/815/10 | 91/132/9.5
w1d | 1298/815/10 | 82/131/9.5
w2n | 1331/815/11 | 104/131/9.5
w2f | 1298/815/11 | 94/132/9.5
w2d | 1301/815/11 | 94/131/9.5
## 问题与偏离

- 六工程均完成pnr和report_timing；已知Flow-0048（RF IDF不受支持）及Flow-0163（驱动第4行）后继续完成，原文见各工程run.log；时序是否达标以汇总表为准；NONE核的原生层次为u_core，F/FD为u_probe/u_core，与任务卡的统一层次描述不同，未改RTL。
## 本地路径

- worktree：G:/orca/p137/EdRV32-Competition-2026；六个工程为G:/orca/p137/EdRV32-FPGA/下同名目录，均保留；驱动为各工程run.tcl，启动脚本为run.ps1。
- 原生完整报告在各工程report_timing/*.rtr、device_map/*.dmr、place_route/*.prr、synthesize/*controlsets.txt；完整日志run_full.log；首次dirty生成日志G:/orca/p137/dirty_generate.log。
