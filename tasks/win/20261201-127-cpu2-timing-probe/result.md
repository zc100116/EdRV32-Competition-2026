# 卡 127 结果
- HEAD：caba2fb122efd2c1c4f701e72406e828dbdf6c3a；被测 RTL 最后提交 13ea71f77。
- PDS 2022.2-SP6.1 build 138931；PG2L200H-6 FBB676；FPU=NONE；clk_i 周期6.061 ns；W2/W1分别设置edrv32_probe 2/1。
- 两工程分别复制卡126对应工程的10种IDF与初始化文件，未改参数；按fpga/ip/<名>.md核对重新生成的模块名、端口、宽度、深度、读延迟均吻合。RF32×32、BTB64×59组合读；base2048×2、base_train4096×2、tage/tage_train512×16、tag512×19、dtag512×20、lru512×1、data64 2048×64同步一拍读；关闭输出寄存器，DRM开读时钟使能，data64开8位byte enable，参数/端口原文见各套ip_ports_options.txt。

## W2
- RF 8、dtag 4实例，与任务卡一致；原生层次证据见ip_instances.txt。
- 已成功布通并完成report_timing，未生成比特流；本次165 MHz约束未满足。

| 时序/资源指标 | 原生数值 |
|---|---:|
| WNS ns | -0.201 |
| TNS ns | -3.280 |
| WHS slow ns | 0.144 |
| WHS fast ns | 0.101 |
| THS slow ns | 0.000 |
| THS fast ns | 0.000 |
| Frequency MHz | 159.6934 |
| LUT | 9055 |
| FF | 6153 |
| DRM | 24.5 |
| APM | 4 |
| Distributed RAM | 363 |
| IO | 4 |
| CLMA | 2587 |
| CLMS | 750 |
| control sets | 113 |
| setup failing endpoints | 47 |
| hold slow failing endpoints | 0 |
| hold fast failing endpoints | 0 |

| 资源 | u_core | 总数（含探针） |
|---|---:|---:|
| LUT | 8823 | 9055 |
| FF | 5307 | 6153 |
| Distributed RAM | 363 | 363 |
| APM | 4 | 4 |
| DRM | 24.5 | 24.5 |
| CLMA | 未取得 | 2587 |
| CLMS | 未取得 | 750 |
资源使用率/可用数见resource_summary.txt，GPLL/PPLL均0；u_core的CLMA/CLMS未取得，不能以总数替代。CLM总数使用P&R原文，控制集使用综合原文，详细map未取得对应总数，见clm.txt。
按u_core比较资源目标，LUT/FF/DRM/APM均满足；W2目标为≤14k/≤7k/≤34/4，W1为≤9k/≤5k/≤30/4。

最差10条setup：

| # | 起点 → 终点 | 裕量 ns | 逻辑级数 |
|---|---|---:|---:|
| 1 | `u_core/g_dual.u_ib/h0_r[19]/opit_0_L6Q_perm/CLK` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k_inv/ADB[8]` | -0.201 | 9 |
| 2 | `u_core/g_dual.u_backend/u_div/rd_r[2]/opit_0/CLK` → `u_core/g_dual.u_backend/de0_sel2_r_reg[0]/opit_0_inv_L6Q_perm/I4` | -0.189 | 8 |
| 3 | `u_core/g_dual.u_ib/h0_r[19]/opit_0_L6Q_perm/CLK` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k_inv/ADB[13]` | -0.182 | 11 |
| 4 | `u_core/u_dcache/g_way[1].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dtag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB` → `u_core/g_dual.u_backend/em0_res_r[9]/opit_0/D` | -0.165 | 6 |
| 5 | `u_core/g_dual.u_ib/h0_r[19]/opit_0_L6Q_perm/CLK` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k_inv/CEB` | -0.158 | 11 |
| 6 | `u_core/g_dual.u_ib/h0_r[19]/opit_0_L6Q_perm/CLK` → `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k_inv/CEB` | -0.146 | 11 |
| 7 | `u_core/g_dual.u_ib/h0_r[19]/opit_0_L6Q_perm/CLK` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k_inv/CEB` | -0.136 | 11 |
| 8 | `u_core/g_dual.u_ib/h0_r[19]/opit_0_L6Q_perm/CLK` → `u_core/g_dual.u_backend/de0_eaddr_r[28]/opit_0_AQ_perm/CIN` | -0.130 | 10 |
| 9 | `u_core/g_dual.u_ib/h0_r[19]/opit_0_L6Q_perm/CLK` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k_inv/ADB[10]` | -0.130 | 10 |
| 10 | `u_core/g_dual.u_ib/h0_r[19]/opit_0_L6Q_perm/CLK` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k_inv/ADB[12]` | -0.126 | 10 |

最差200条分组共70类、合计200条。这是对原生路径的计数统计；去掉/opit_.../引脚与末级寄存器位号，保留数组/模块/RAM实例索引；非寄存器端点保留原生实例名，不推断逻辑寄存器。

| 起点 → 终点（去位号） | 条数 | 最差裕量 ns |
|---|---:|---:|
| `u_core/g_dual.u_ib/h0_r` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k_inv` | 11 | -0.201 |
| `u_core/g_dual.u_backend/u_div/rd_r` → `u_core/g_dual.u_backend/de0_sel2_r_reg` | 3 | -0.189 |
| `u_core/g_dual.u_ib/h0_r` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k_inv` | 8 | -0.182 |
| `u_core/u_dcache/g_way[1].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dtag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` → `u_core/g_dual.u_backend/em0_res_r` | 2 | -0.165 |
| `u_core/g_dual.u_ib/h0_r` → `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k_inv` | 7 | -0.146 |
| `u_core/g_dual.u_ib/h0_r` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k_inv` | 8 | -0.136 |
| `u_core/g_dual.u_ib/h0_r` → `u_core/g_dual.u_backend/de0_eaddr_r` | 5 | -0.130 |
| `u_core/g_dual.u_ib/h0_r` → `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k` | 6 | -0.101 |
| `u_core/g_dual.u_ib/h0_r` → `u_core/u_dcache/g_way[0].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dtag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` | 7 | -0.092 |
| `u_core/g_dual.u_ib/h0_r` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k_inv` | 7 | -0.082 |
| `u_core/g_dual.u_backend/de0_sel2_r_reg` → `u_core/g_dual.u_backend/em0_res_r` | 8 | -0.074 |
| `u_core/g_dual.u_ib/h0_r` → `u_core/u_dcache/u_lru/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_lru/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` | 4 | -0.073 |
| `u_core/g_dual.u_backend/em1_fwd_r` → `u_core/g_dual.u_backend/em0_res_r` | 2 | -0.050 |
| `u_core/g_dual.u_ib/h0_r` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k` | 7 | -0.048 |
| `u_core/g_dual.u_ib/h0_r` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k` | 4 | -0.046 |
| `u_core/g_dual.u_ib/h0_r` → `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k_inv` | 6 | -0.033 |
| `u_core/g_dual.u_backend/em0_fwd_r` → `u_core/g_dual.u_backend/em1_valid_r` | 2 | -0.025 |
| `u_core/g_dual.u_ib/h0_r` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` | 6 | -0.012 |
| `u_core/g_dual.u_backend/de0_sel2_r_reg` → `u_core/u_dcache/m_conflict_r` | 1 | -0.011 |
| `u_core/g_dual.u_ib/h0_r` → `u_core/g_dual.u_backend/N2671_15[25]/gateop_perm` | 1 | -0.010 |
| `u_core/g_dual.u_ib/h0_r` → `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k` | 3 | 0.000 |
| `u_core/g_dual.u_backend/mw0_valid_r` → `u_core/g_dual.u_backend/u_csr/hpm_count_r[1]` | 2 | 0.009 |
| `u_core/g_dual.u_ib/h0_r` → `u_core/g_dual.u_backend/de0_op1_r` | 1 | 0.012 |
| `u_core/g_dual.u_backend/em0_fwd_r` → `u_core/g_dual.u_backend/redir_pc_r` | 1 | 0.014 |
| `u_core/g_dual.u_backend/redir_valid_r` → `u_core/g_dual.u_backend/de0_op2_r` | 10 | 0.015 |
| `u_core/g_dual.u_backend/redir_valid_r` → `u_core/g_dual.u_backend/de1_op1_r` | 10 | 0.024 |
| `u_core/g_dual.u_backend/mw0_valid_r` → `u_core/g_dual.u_backend/u_csr/instret_r` | 6 | 0.025 |
| `u_core/g_dual.u_ib/h0_r` → `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` | 4 | 0.053 |
| `u_core/g_dual.u_ib/h0_r` → `u_core/u_dcache/g_way[1].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dtag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` | 3 | 0.055 |
| `u_core/u_dcache/g_way[0].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dtag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` → `u_core/u_dcache/rdata_r` | 4 | 0.076 |
| `u_core/u_dcache/g_way[1].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dtag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` → `u_core/g_dual.u_backend/em0_fwd_r` | 2 | 0.077 |
| `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k_inv` → `u_core/g_dual.u_backend/mw0_res_r` | 1 | 0.079 |
| `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k` → `u_core/g_dual.u_backend/mw0_res_r` | 1 | 0.081 |
| `u_core/g_dual.u_ib/h0_r` → `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k` | 2 | 0.081 |
| `u_core/g_dual.u_backend/mw0_valid_r` → `u_core/g_dual.u_backend/u_csr/hpm_count_r[0]` | 2 | 0.091 |
| `u_core/g_dual.u_backend/mw0_res_r` → `u_core/g_dual.u_backend/u_mul/N22/gopapm` | 1 | 0.092 |
| `u_core/g_dual.u_backend/u_mul/N22/gopapm` → `u_core/g_dual.u_backend/de0_op2_r` | 2 | 0.094 |
| `u_core/u_icache/g_way[0].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_tag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` → `u_core/u_frontend/f2_hit_r` | 1 | 0.097 |
| `u_core/g_dual.u_backend/u_mul/N15/gopapm` → `u_core/g_dual.u_backend/N2681_18_or[31]_5/gateop_perm` | 1 | 0.098 |
| `u_core/g_dual.u_backend/u_mul/N15/gopapm` → `u_core/g_dual.u_backend/u_rf0_a/u_ip/u_ipm_distributed_sdpram_ip_lutram_cpu2_rf/mem_15/ram32x2d` | 1 | 0.102 |
| `u_core/g_dual.u_ib/h0_r` → `u_core/g_dual.u_backend/N2671_15[15]/gateop_perm` | 1 | 0.106 |
| `u_core/g_dual.u_backend/em0_fwd_r` → `u_core/g_dual.u_backend/em1_res_r` | 1 | 0.107 |
| `u_core/g_dual.u_backend/u_mul/N15/gopapm` → `u_core/g_dual.u_backend/de1_op2_r` | 1 | 0.111 |
| `u_core/g_dual.u_backend/u_div/rd_r` → `u_core/g_dual.u_backend/de1_sel2_r_reg` | 1 | 0.111 |
| `u_core/g_dual.u_ib/h0_r` → `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k_inv` | 1 | 0.111 |
| `u_core/g_dual.u_ib/h0_r` → `u_core/g_dual.u_backend/N2671_15[26]/gateop_perm` | 1 | 0.113 |
| `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` → `u_core/g_dual.u_backend/mw0_res_r` | 1 | 0.115 |
| `u_core/g_dual.u_backend/mw0_res_r` → `u_core/g_dual.u_backend/u_mul/N15/gopapm` | 2 | 0.115 |
| `u_core/g_dual.u_backend/u_mul/N15/gopapm` → `u_core/g_dual.u_backend/u_rf1_c/u_ip/u_ipm_distributed_sdpram_ip_lutram_cpu2_rf/mem_15/ram32x2d` | 1 | 0.124 |
| `u_core/g_dual.u_ib/h1_r` → `u_core/g_dual.u_backend/de0_op2_r` | 1 | 0.125 |
| `u_core/g_dual.u_backend/redir_valid_r` → `u_core/g_dual.u_ib/meta0_r` | 4 | 0.126 |
| `u_core/u_frontend/f1_pc_r` → `u_core/u_frontend/ras_wa_data_r[31:0]_2` | 1 | 0.126 |
| `u_core/g_dual.u_backend/u_mul/N22/gopapm` → `u_core/g_dual.u_backend/de1_op2_r` | 1 | 0.127 |
| `u_core/g_dual.u_backend/u_mul/N15/gopapm` → `u_core/g_dual.u_backend/u_rf0_a/u_ip/u_ipm_distributed_sdpram_ip_lutram_cpu2_rf/mem_14/ram32x2d` | 1 | 0.130 |
| `u_core/g_dual.u_backend/redir_valid_r` → `u_core/g_dual.u_backend/N2681_18_or[4]_5/gateop_perm` | 1 | 0.132 |
| `u_core/g_dual.u_backend/de1_op1_r` → `u_core/g_dual.u_backend/em1_res_r` | 1 | 0.133 |
| `u_core/g_dual.u_ib/h0_r` → `u_core/g_dual.u_backend/N2671_15[24]/gateop_perm` | 1 | 0.134 |
| `u_core/g_dual.u_backend/u_mul/N15/gopapm` → `u_core/g_dual.u_backend/u_rf0_c/u_ip/u_ipm_distributed_sdpram_ip_lutram_cpu2_rf/mem_11/ram32x2d` | 1 | 0.136 |
| `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k_inv` → `u_core/g_dual.u_backend/em0_res_r` | 1 | 0.138 |
| `u_core/g_dual.u_backend/mw0_valid_r` → `u_core/g_dual.u_backend/redir_pc_r` | 1 | 0.142 |
| `u_core/g_dual.u_backend/redir_valid_r` → `u_core/g_dual.u_backend/u_csr/instret_r` | 1 | 0.146 |
| `u_core/g_dual.u_backend/u_mul/N15/gopapm` → `u_core/g_dual.u_backend/de0_op2_r` | 1 | 0.147 |
| `u_core/g_dual.u_backend/de0_sel2_r_reg` → `u_core/g_dual.u_backend/em0_fwd_r` | 1 | 0.147 |
| `u_core/g_dual.u_backend/redir_valid_r` → `u_core/g_dual.u_ib/meta1_r` | 4 | 0.149 |
| `u_core/g_dual.u_backend/de0_instr_r` → `u_core/g_dual.u_backend/em_tval_r` | 1 | 0.151 |
| `u_core/u_dcache/g_way[1].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dtag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` → `u_core/g_dual.u_backend/mw0_res_r` | 1 | 0.151 |
| `u_core/g_dual.u_ib/h0_r` → `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k_inv` | 1 | 0.154 |
| `u_core/g_dual.u_ib/h0_w_r` → `u_core/g_dual.u_backend/N1689.eq_12/gateop_perm` | 1 | 0.155 |
| `u_core/g_dual.u_backend/u_mul/N15/gopapm` → `u_core/g_dual.u_backend/N2681_18_or[14]_5/gateop_perm` | 1 | 0.155 |
| `u_core/g_dual.u_backend/mw0_valid_r` → `u_core/g_dual.u_backend/u_csr/hpm_count_r[3]` | 1 | 0.156 |

阶段用时为原生Action Real time，IP生成整体原生用时未取得，stages.tsv保留全部BEGIN/END时间戳：

```text
2026-12-01T12:35:57.8139884+08:00 Action compile: Real time elapsed is 0h:0m:8s
2026-12-01T12:36:36.7499421+08:00 Action synthesize: Real time elapsed is 0h:0m:39s
2026-12-01T12:36:49.8660111+08:00 Action dev_map: Real time elapsed is 0h:0m:13s
2026-12-01T12:40:22.3437768+08:00 Action pnr: Real time elapsed is 0h:3m:33s
2026-12-01T12:40:44.0824390+08:00 Action report_timing: Real time elapsed is 0h:0m:21s
```

### 与卡126对比
原生摘录见previous_comparison_source.txt，资源为顶层总数。

| 指标 | 卡126 | 本卡 |
|---|---:|---:|
| WNS ns | -0.445 | -0.201 |
| TNS ns | -5.569 | -3.280 |
| WHS slow ns | 0.141 | 0.144 |
| WHS fast ns | 0.100 | 0.101 |
| THS slow ns | 0.000 | 0.000 |
| THS fast ns | 0.000 | 0.000 |
| Frequency MHz | 153.7043 | 159.6934 |
| LUT | 9223 | 9055 |
| FF | 6187 | 6153 |
| DRM | 24.5 | 24.5 |
| APM | 4 | 4 |
| Distributed RAM | 363 | 363 |
| IO | 4 | 4 |
| CLMA | 2583 | 2587 |
| CLMS | 891 | 750 |
| control sets | 113 | 113 |
| setup failing endpoints | 61 | 47 |
| hold slow failing endpoints | 0 | 0 |
| hold fast failing endpoints | 0 | 0 |

## W1
- RF 2、dtag 2实例，与任务卡一致；原生层次证据见ip_instances.txt。
- 已成功布通并完成report_timing，未生成比特流；本次165 MHz约束未满足。

| 时序/资源指标 | 原生数值 |
|---|---:|
| WNS ns | -0.161 |
| TNS ns | -1.474 |
| WHS slow ns | 0.148 |
| WHS fast ns | 0.102 |
| THS slow ns | 0.000 |
| THS fast ns | 0.000 |
| Frequency MHz | 160.7200 |
| LUT | 7101 |
| FF | 5621 |
| DRM | 23.5 |
| APM | 4 |
| Distributed RAM | 264 |
| IO | 4 |
| CLMA | 1991 |
| CLMS | 696 |
| control sets | 106 |
| setup failing endpoints | 29 |
| hold slow failing endpoints | 0 |
| hold fast failing endpoints | 0 |

| 资源 | u_core | 总数（含探针） |
|---|---:|---:|
| LUT | 6899 | 7101 |
| FF | 4775 | 5621 |
| Distributed RAM | 264 | 264 |
| APM | 4 | 4 |
| DRM | 23.5 | 23.5 |
| CLMA | 未取得 | 1991 |
| CLMS | 未取得 | 696 |
资源使用率/可用数见resource_summary.txt，GPLL/PPLL均0；u_core的CLMA/CLMS未取得，不能以总数替代。CLM总数使用P&R原文，控制集使用综合原文，详细map未取得对应总数，见clm.txt。
按u_core比较资源目标，LUT/FF/DRM/APM均满足；W2目标为≤14k/≤7k/≤34/4，W1为≤9k/≤5k/≤30/4。

最差10条setup：

| # | 起点 → 终点 | 裕量 ns | 逻辑级数 |
|---|---|---:|---:|
| 1 | `u_core/g_single.u_backend/mw_instr_r[28]/opit_0/CLK` → `u_core/g_single.u_backend/de_eaddr_r[30]/opit_0_AQ_perm/CE` | -0.161 | 8 |
| 2 | `u_core/g_single.u_backend/mw_instr_r[28]/opit_0/CLK` → `u_core/g_single.u_backend/de_eaddr_r[18]/opit_0_AQ_perm/CE` | -0.149 | 8 |
| 3 | `u_core/g_single.u_backend/mw_instr_r[28]/opit_0/CLK` → `u_core/g_single.u_backend/de_eaddr_r[24]/opit_0_AQ_perm/CE` | -0.113 | 8 |
| 4 | `u_core/g_single.u_backend/mw_instr_r[28]/opit_0/CLK` → `u_core/g_single.u_backend/de_op2_r[5]/opit_0_L6Q_perm/CE` | -0.103 | 9 |
| 5 | `u_core/g_single.u_backend/mw_instr_r[28]/opit_0/CLK` → `u_core/g_single.u_backend/de_op2_r[8]/opit_0_L6Q_perm/CE` | -0.092 | 9 |
| 6 | `u_core/g_single.u_backend/mw_instr_r[28]/opit_0/CLK` → `u_core/g_single.u_backend/de_op2_r[6]/opit_0_L6Q_perm/CE` | -0.090 | 9 |
| 7 | `u_core/g_single.u_backend/mw_instr_r[28]/opit_0/CLK` → `u_core/g_single.u_backend/de_op2_r[28]/opit_0_L6Q_perm/CE` | -0.083 | 9 |
| 8 | `u_core/g_single.u_backend/mw_instr_r[28]/opit_0/CLK` → `u_core/g_single.u_backend/de_op2_r[19]/opit_0_L6Q_perm/CE` | -0.076 | 9 |
| 9 | `u_core/g_single.u_backend/mw_instr_r[28]/opit_0/CLK` → `u_core/g_single.u_backend/de_op2_r[3]/opit_0_L6Q_perm/CE` | -0.070 | 9 |
| 10 | `u_core/g_single.u_backend/mw_instr_r[28]/opit_0/CLK` → `u_core/g_single.u_backend/de_sel_m1_r/opit_0_inv_L6Q_perm/CE` | -0.063 | 8 |

最差200条分组共32类、合计200条。这是对原生路径的计数统计；去掉/opit_.../引脚与末级寄存器位号，保留数组/模块/RAM实例索引；非寄存器端点保留原生实例名，不推断逻辑寄存器。

| 起点 → 终点（去位号） | 条数 | 最差裕量 ns |
|---|---:|---:|
| `u_core/g_single.u_backend/mw_instr_r` → `u_core/g_single.u_backend/de_eaddr_r` | 11 | -0.161 |
| `u_core/g_single.u_backend/mw_instr_r` → `u_core/g_single.u_backend/de_op2_r` | 26 | -0.103 |
| `u_core/g_single.u_backend/mw_instr_r` → `u_core/g_single.u_backend/de_sel_m1_r` | 1 | -0.063 |
| `u_core/g_single.u_backend/mw_instr_r` → `u_core/g_single.u_backend/de_bp_r` | 21 | -0.055 |
| `u_core/g_single.u_backend/mw_instr_r` → `u_core/g_single.u_backend/de_pc_r` | 2 | -0.022 |
| `u_core/g_single.u_backend/mw_instr_r` → `u_core/g_single.u_ib/head_instr_r` | 11 | -0.022 |
| `u_core/g_single.u_backend/mw_instr_r` → `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k_inv` | 1 | -0.021 |
| `u_core/g_single.u_backend/mw_instr_r` → `u_core/g_single.u_backend/de_use_imm_r` | 1 | -0.019 |
| `u_core/g_single.u_backend/mw_instr_r` → `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k_inv` | 1 | -0.019 |
| `u_core/g_single.u_backend/mw_instr_r` → `u_core/g_single.u_backend/de_imm_r` | 13 | -0.015 |
| `u_core/g_single.u_backend/mw_instr_r` → `u_core/g_single.u_ib/head_bp_r` | 19 | -0.008 |
| `u_core/g_single.u_backend/mw_instr_r` → `u_core/g_single.u_backend/u_csr/cycle_r` | 6 | 0.005 |
| `u_core/g_single.u_backend/mw_instr_r` → `u_core/g_single.u_backend/u_csr/instret_r` | 12 | 0.006 |
| `u_core/g_single.u_backend/mw_instr_r` → `u_core/g_single.u_backend/de_op1_r` | 3 | 0.011 |
| `u_core/g_single.u_backend/mw_instr_r` → `u_core/g_single.u_backend/mw_sdata_r` | 1 | 0.016 |
| `u_core/g_single.u_backend/mw_instr_r` → `u_core/g_single.u_backend/mw_res_r` | 15 | 0.017 |
| `u_core/g_single.u_backend/mw_instr_r` → `u_core/g_single.u_backend/u_csr/mtvec_r` | 3 | 0.017 |
| `u_core/g_single.u_backend/mw_instr_r` → `u_core/g_single.u_backend/de_instr_r` | 8 | 0.050 |
| `u_core/g_single.u_backend/mw_instr_r` → `u_core/g_single.u_backend/u_csr/hpm_count_r[1]` | 2 | 0.053 |
| `u_core/g_single.u_backend/mw_instr_r` → `u_core/g_single.u_ib/next_grp_r` | 16 | 0.053 |
| `u_core/g_single.u_backend/mw_instr_r` → `u_core/g_single.u_ib/head_pc_r` | 5 | 0.060 |
| `u_core/g_single.u_backend/mw_instr_r` → `u_core/g_single.u_backend/de_sys_r` | 2 | 0.076 |
| `u_core/g_single.u_backend/mw_instr_r` → `u_core/g_single.u_backend/u_csr/hpm_count_r[3]` | 5 | 0.076 |
| `u_core/g_single.u_backend/mw_instr_r` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k_inv` | 1 | 0.079 |
| `u_core/g_single.u_backend/mw_instr_r` → `u_core/g_single.u_backend/de_alu_sel_r` | 2 | 0.082 |
| `u_core/g_single.u_backend/mw_instr_r` → `u_core/u_dcache/maint_last_r` | 6 | 0.086 |
| `u_core/g_single.u_backend/mw_instr_r` → `u_core/g_single.u_backend/de_pcx_r` | 1 | 0.099 |
| `u_core/g_single.u_backend/mw_instr_r` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k_inv` | 1 | 0.105 |
| `u_core/g_single.u_backend/mw_instr_r` → `u_core/g_single.u_backend/de_target_r` | 1 | 0.109 |
| `u_core/g_single.u_backend/mw_instr_r` → `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k_inv` | 1 | 0.114 |
| `u_core/g_single.u_backend/mw_instr_r` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k_inv` | 1 | 0.129 |
| `u_core/g_single.u_backend/mw_instr_r` → `u_core/g_single.u_backend/u_csr/hpm_count_r[0]` | 1 | 0.141 |

阶段用时为原生Action Real time，IP生成整体原生用时未取得，stages.tsv保留全部BEGIN/END时间戳：

```text
2026-12-01T12:35:56.7935002+08:00 Action compile: Real time elapsed is 0h:0m:7s
2026-12-01T12:36:26.6812065+08:00 Action synthesize: Real time elapsed is 0h:0m:30s
2026-12-01T12:36:39.7228437+08:00 Action dev_map: Real time elapsed is 0h:0m:13s
2026-12-01T12:39:08.1917984+08:00 Action pnr: Real time elapsed is 0h:2m:29s
2026-12-01T12:39:30.5543407+08:00 Action report_timing: Real time elapsed is 0h:0m:21s
```

### 与卡126对比
原生摘录见previous_comparison_source.txt，资源为顶层总数。

| 指标 | 卡126 | 本卡 |
|---|---:|---:|
| WNS ns | 0.057 | -0.161 |
| TNS ns | 0.000 | -1.474 |
| WHS slow ns | 0.142 | 0.148 |
| WHS fast ns | 0.100 | 0.102 |
| THS slow ns | 0.000 | 0.000 |
| THS fast ns | 0.000 | 0.000 |
| Frequency MHz | 166.5556 | 160.7200 |
| LUT | 7166 | 7101 |
| FF | 5655 | 5621 |
| DRM | 23.5 | 23.5 |
| APM | 4 | 4 |
| Distributed RAM | 264 | 264 |
| IO | 4 | 4 |
| CLMA | 2028 | 1991 |
| CLMS | 688 | 696 |
| control sets | 106 | 106 |
| setup failing endpoints | 0 | 29 |
| hold slow failing endpoints | 0 | 0 |
| hold fast failing endpoints | 0 | 0 |

## 卡126 W2路径类别在本卡的结果
只统计本卡W2最差200条，未出现写“不在最差200条”，不代表路径不存在或已满足时序；保留原生位级路径于setup_top200.txt。任务卡多终点行逐项展开；de0_sel1_r匹配原生de0_sel1_r_reg；tag RAM指D$ dtag，IB FIFO匹配IB下fifo实例，HPM匹配hpm_count_r。

| 起点类别 → 终点类别 | 最差200条中条数 | 最差裕量 ns |
|---|---:|---:|
| `de0_op2_r` → `redir_pc_r` | 0 | 不在最差 200 条 |
| `de0_op2_r` → `bpu_mispredict_r` | 0 | 不在最差 200 条 |
| `de0_op2_r` → `em_tval_r` | 0 | 不在最差 200 条 |
| `de0_op2_r` → `em_cause_r` | 0 | 不在最差 200 条 |
| `de0_sel1_r` → `em0_valid_r` | 0 | 不在最差 200 条 |
| `de0_sel1_r` → `em1_valid_r` | 0 | 不在最差 200 条 |
| `de0_sel1_r` → `div_squash_r` | 0 | 不在最差 200 条 |
| `de0_sel1_r` → `redir_valid_r` | 0 | 不在最差 200 条 |
| `de0_op2_r` → `em1_valid_r` | 0 | 不在最差 200 条 |
| `de0_op2_r` → `div_squash_r` | 0 | 不在最差 200 条 |
| `de0_op2_r` → `em0_valid_r` | 0 | 不在最差 200 条 |
| `h1_valid_r` → `lk_addr_r` | 0 | 不在最差 200 条 |
| `h1_valid_r` → `D$ LRU RAM` | 0 | 不在最差 200 条 |
| `h1_valid_r` → `D$ 数据 RAM` | 0 | 不在最差 200 条 |
| `de0_sel1_r` → `e_fresh_r` | 0 | 不在最差 200 条 |
| `tag RAM` → `victim_tag_r` | 0 | 不在最差 200 条 |
| `de0_sel1_r` → `em0_done_r` | 0 | 不在最差 200 条 |
| `de0_sel1_r` → `em0_res_r` | 0 | 不在最差 200 条 |
| `em1_valid_r` → `IB FIFO` | 0 | 不在最差 200 条 |
| `em1_valid_r` → `meta0_r` | 0 | 不在最差 200 条 |
| `maint_active_r` → `HPM计数器` | 0 | 不在最差 200 条 |
| `h0_r` → `de1_op2_r` | 0 | 不在最差 200 条 |
| `h0_r` → `de1_op1_r` | 0 | 不在最差 200 条 |
| `h0_r` → `de0_op2_r` | 0 | 不在最差 200 条 |

## 与派卡前估算对比
Yosys取任务卡第7节本卡列，各行不含子模块；PDS backend/backend2包含ALU、CSR、DIV、MUL、PMA、RF，frontend包含tage/PMA。独占值未取得，不通过减法推算；多个ALU/PMA实例按原生顺序分别列示。

| 模块 | W2 Yosys LUT/FF | W2 PDS LUT/FF | W1 Yosys LUT/FF | W1 PDS LUT/FF |
|---|---:|---:|---:|---:|
| backend/backend2 | 3016/1854 | 5663/2658 | 2049/1335 | 3773/2200 |
| alu（各） | 534/0 | 414/0；374/0 | — | 未取得 |
| csr | 1157/589 | 962/580 | 1157/589 | 1031/580 |
| csr_check | 20/0 | 6/0 | 20/0 | 18/0 |
| div | 716/384 | 622/385 | 716/384 | 623/385 |
| mul | 147/69 | 118/69 | 147/69 | 85/37 |
| cache_pma（各） | 16/0 | 5/0；4/0 | 16/0 | 5/0；4/0 |
| ib/ib2 | 708/425 | 487/421 | 457/365 | 452/361 |
| frontend | 1161/820 | 1278/1121 | 1133/818 | 1299/1107 |
| tage | 433/371 | 297/332 | 433/371 | 297/320 |
| dcache | 1851/806 | 1250/816 | 1805/806 | 1241/816 |
| icache | 209/124 | 89/130 | 209/124 | 79/130 |
| cache_ctrl | 164/166 | 56/161 | 164/166 | 55/161 |
| 合计估算 / PDS u_core | 10682/5608 | 8823/5307 | 8322/5027 | 6899/4775 |
| 打平估算 | 10098/5178 | 未取得同口径值 | 7698/4664 | 未取得同口径值 |
W1的MUL分模块估算包含可被打平删除的低位输出；本卡PDS原值见表。D$、CSR、IB、TAGE、I$等LUT低于各自估算；backend/frontend包含关系不同，不据此判断独占资源增减。所有资源目标按u_core比较。

## 问题与偏离
- 两工程启动均有已知Flow-0048/Flow-0163，按任务卡继续；随后10种IP生成均为0 error(s), 0 warning(s)，综合/布局布线/时序阶段全部完成，未自行停止或重跑，错误原文见各套run.log。
- 布局W2原文Worst slack is -50, TNS after placement is -1039；W1原文Worst slack is 112, TNS after placement is 0，均按任务卡打印并继续。
- 原生Timing-4087/4086提示obs_o、rst_n_i、stim_i无IO时序约束，沿用探针原约束；编译警告和完整日志本地保留，未修改RTL、约束、导入或流程脚本。
- 仅选sequential timing path，setup/hold按原生裕量跨slow/fast排序；明细保留实例/引脚、物理位置、增量延迟与net fanout，独立逻辑cell type字段未取得，未推断。
- worktree与两工程均保留；未递归删除，未修改共享检出及卡115/123/124/125/126文件；完整原生报告仅留本地。

## 本地路径
- worktree：G:/orca/p127/EdRV32-Competition-2026。
- W2工程：G:/orca/p127/EdRV32-FPGA/cpu2_core2；驱动run_core2.tcl设置edrv32_probe 2，PDS bin加入PATH，以PowerShell后台运行，每行加ISO时间戳写run_core2.log。
- W2命令：pds_shell.exe -file G:/orca/p127/EdRV32-FPGA/cpu2_core2/run_core2.tcl -work_dir G:/orca/p127/EdRV32-FPGA/cpu2_core2 -project_name cpu2_core2。
- G:/orca/p127/EdRV32-FPGA/cpu2_core2/report_timing/edrv32_fpga_probe_cpu2_core2_top.rtr
- G:/orca/p127/EdRV32-FPGA/cpu2_core2/device_map/edrv32_fpga_probe_cpu2_core2_top.dmr
- G:/orca/p127/EdRV32-FPGA/cpu2_core2/place_route/edrv32_fpga_probe_cpu2_core2_top.prr
- G:/orca/p127/EdRV32-FPGA/cpu2_core2/synthesize/edrv32_fpga_probe_cpu2_core2_top_controlsets.txt
- G:/orca/p127/EdRV32-FPGA/cpu2_core2/run_core2.log
- W1工程：G:/orca/p127/EdRV32-FPGA/cpu2_core1；驱动run_core1.tcl设置edrv32_probe 1，PDS bin加入PATH，以PowerShell后台运行，每行加ISO时间戳写run_core1.log。
- W1命令：pds_shell.exe -file G:/orca/p127/EdRV32-FPGA/cpu2_core1/run_core1.tcl -work_dir G:/orca/p127/EdRV32-FPGA/cpu2_core1 -project_name cpu2_core1。
- G:/orca/p127/EdRV32-FPGA/cpu2_core1/report_timing/edrv32_fpga_probe_cpu2_core1_top.rtr
- G:/orca/p127/EdRV32-FPGA/cpu2_core1/device_map/edrv32_fpga_probe_cpu2_core1_top.dmr
- G:/orca/p127/EdRV32-FPGA/cpu2_core1/place_route/edrv32_fpga_probe_cpu2_core1_top.prr
- G:/orca/p127/EdRV32-FPGA/cpu2_core1/synthesize/edrv32_fpga_probe_cpu2_core1_top_controlsets.txt
- G:/orca/p127/EdRV32-FPGA/cpu2_core1/run_core1.log

