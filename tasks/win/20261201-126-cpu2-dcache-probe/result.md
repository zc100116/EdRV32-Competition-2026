# 卡 126 结果
- HEAD：43a00df66fd3f26c0ac5cb220984a411ad9527c3；被测 RTL 最后提交 95f67d338。
- PDS 2022.2-SP6.1 build 138931；PG2L200H-6 FBB676；FPU=NONE；clk_i 周期 6.061 ns；W2/W1 分别设 edrv32_probe 2/1。
- 两工程分别复制卡 125 的 10 种 IDF 和初始化文件，未修改参数；重新生成后按 fpga/ip/<名>.md 核对模块名、端口、位宽、深度、读延迟均吻合。RF 32×32、BTB 64×59 组合读；base 2048×2、base_train 4096×2、tage/tage_train 512×16、tag 512×19、dtag 512×20、lru 512×1、data64 2048×64 同步一拍读，关闭输出寄存器，DRM 开读时钟使能，data64 开 8 位 byte enable；参数和端口见各套 ip_ports_options.txt。
- W2 RF 8、dtag 4；W1 RF 2、dtag 2，与任务卡一致，原生层次证据见各套 ip_instances.txt。

## W2
- 已成功布通并完成 report_timing，未生成比特流；未满足本次 165 MHz 约束。

| 时序/资源指标 | 原生数值 |
|---|---:|
| WNS ns | -0.445 |
| TNS ns | -5.569 |
| WHS slow ns | 0.141 |
| WHS fast ns | 0.100 |
| THS slow ns | 0.000 |
| THS fast ns | 0.000 |
| Frequency MHz | 153.7043 |
| LUT | 9223 |
| FF | 6187 |
| DRM | 24.5 |
| APM | 4 |
| Distributed RAM | 363 |
| IO | 4 |
| CLMA | 2583 |
| CLMS | 891 |
| control sets | 113 |
| setup failing endpoints | 61 |
| hold slow failing endpoints | 0 |
| hold fast failing endpoints | 0 |

| 资源 | u_core | 总数（含探针） |
|---|---:|---:|
| LUT | 8990 | 9223 |
| FF | 5341 | 6187 |
| Distributed RAM | 363 | 363 |
| APM | 4 | 4 |
| DRM | 24.5 | 24.5 |
| CLMA | 未取得 | 2583 |
| CLMS | 未取得 | 891 |

资源使用率与可用数见 resource_summary.txt；GPLL/PPLL 均 0。u_core 的 CLMA/CLMS 原生值未取得，不能用总数代替；CLM 总数来自 P&R，控制集来自综合报告，详细 map 未取得对应总数，见 clm.txt。
按 u_core 比较整核目标：8990 LUT ≤ 14000、5341 FF ≤ 7000、24.5 DRM ≤ 34、APM 4，均满足。

最差 10 条 setup：

| # | 起点 → 终点 | 裕量 ns | 逻辑级数 |
|---|---|---:|---:|
| 1 | `u_core/g_dual.u_backend/de0_op2_r[27]/opit_0_L6Q_perm/CLK` → `u_core/g_dual.u_backend/redir_pc_r[31]/opit_0_AQ_perm/I3` | -0.445 | 6 |
| 2 | `u_core/g_dual.u_backend/de0_sel1_r_reg[0]/opit_0_inv_AQ_perm/CLK` → `u_core/g_dual.u_backend/em0_valid_r/opit_0_inv_L6Q_perm/I3` | -0.416 | 8 |
| 3 | `u_core/g_dual.u_ib/h1_valid_r/opit_0_inv_AQ_perm/CLK` → `u_core/u_dcache/lk_addr_r[30]/opit_0_L6Q_perm/I3` | -0.393 | 7 |
| 4 | `u_core/g_dual.u_backend/de0_sel1_r_reg[0]/opit_0_inv_AQ_perm/CLK` → `u_core/g_dual.u_backend/em1_valid_r/opit_0_inv_L6Q_perm/I5` | -0.380 | 8 |
| 5 | `u_core/g_dual.u_backend/de0_sel1_r_reg[0]/opit_0_inv_AQ_perm/CLK` → `u_core/g_dual.u_backend/div_squash_r/opit_0_inv_L6Q_perm/I5` | -0.373 | 8 |
| 6 | `u_core/g_dual.u_ib/h1_valid_r/opit_0_inv_AQ_perm/CLK` → `u_core/u_dcache/lk_addr_r[29]/opit_0_L6Q_perm/I3` | -0.330 | 7 |
| 7 | `u_core/g_dual.u_ib/h1_valid_r/opit_0_inv_AQ_perm/CLK` → `u_core/u_dcache/lk_addr_r[28]/opit_0_L6Q_perm/I3` | -0.308 | 7 |
| 8 | `u_core/g_dual.u_ib/h1_valid_r/opit_0_inv_AQ_perm/CLK` → `u_core/u_dcache/lk_addr_r[31]/opit_0_L6Q_perm/I5` | -0.267 | 8 |
| 9 | `u_core/g_dual.u_backend/de0_sel1_r_reg[0]/opit_0_inv_AQ_perm/CLK` → `u_core/g_dual.u_backend/redir_valid_r/opit_0_inv_L6Q_perm/I3` | -0.256 | 8 |
| 10 | `u_core/g_dual.u_ib/h1_valid_r/opit_0_inv_AQ_perm/CLK` → `u_core/u_dcache/lk_addr_r[27]/opit_0_L6Q_perm/I5` | -0.209 | 7 |

最差 200 条分组共 60 类，条数合计 200；这是对原生路径的计数统计。去掉 /opit_.../引脚及末级寄存器位号，保留数组、模块、RAM 实例索引；非寄存器端点保留原生实例名，不推断逻辑寄存器。原生 pin 名仍见 setup_top200.txt。

| 起点 → 终点（去位号） | 条数 | 最差裕量 ns |
|---|---:|---:|
| `u_core/g_dual.u_backend/de0_op2_r` → `u_core/g_dual.u_backend/redir_pc_r` | 8 | -0.445 |
| `u_core/g_dual.u_backend/de0_sel1_r_reg` → `u_core/g_dual.u_backend/em0_valid_r` | 1 | -0.416 |
| `u_core/g_dual.u_ib/h1_valid_r` → `u_core/u_dcache/lk_addr_r` | 7 | -0.393 |
| `u_core/g_dual.u_backend/de0_sel1_r_reg` → `u_core/g_dual.u_backend/em1_valid_r` | 1 | -0.380 |
| `u_core/g_dual.u_backend/de0_sel1_r_reg` → `u_core/g_dual.u_backend/div_squash_r` | 1 | -0.373 |
| `u_core/g_dual.u_backend/de0_sel1_r_reg` → `u_core/g_dual.u_backend/redir_valid_r` | 1 | -0.256 |
| `u_core/g_dual.u_backend/de0_op2_r` → `u_core/g_dual.u_backend/bpu_mispredict_r` | 1 | -0.186 |
| `u_core/g_dual.u_backend/de0_op2_r` → `u_core/g_dual.u_backend/em_tval_r` | 24 | -0.161 |
| `u_core/g_dual.u_backend/de0_sel1_r_reg` → `u_core/g_dual.u_backend/em0_done_r` | 1 | -0.118 |
| `u_core/g_dual.u_backend/de0_sel1_r_reg` → `u_core/g_dual.u_backend/em0_res_r` | 7 | -0.065 |
| `u_core/g_dual.u_backend/de0_op2_r` → `u_core/g_dual.u_backend/em_cause_r` | 3 | -0.058 |
| `u_core/g_dual.u_backend/em1_valid_r` → `u_core/g_dual.u_ib/fifo_r_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_0/ram32x2d` | 1 | -0.056 |
| `u_core/u_dcache/maint_active_r` → `u_core/g_dual.u_backend/u_csr/hpm_count_r[3]` | 11 | -0.055 |
| `u_core/u_dcache/maint_active_r` → `u_core/g_dual.u_backend/u_csr/hpm_count_r[2]` | 2 | -0.053 |
| `u_core/g_dual.u_ib/h0_r` → `u_core/g_dual.u_backend/de1_op2_r` | 15 | -0.052 |
| `u_core/g_dual.u_backend/de0_sel1_r_reg` → `u_core/u_dcache/e_fresh_r` | 1 | -0.052 |
| `u_core/u_dcache/g_way[0].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dtag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` → `u_core/u_dcache/victim_tag_r` | 6 | -0.046 |
| `u_core/g_dual.u_ib/h1_valid_r` → `u_core/u_dcache/u_lru/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_lru/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` | 4 | -0.044 |
| `u_core/u_dcache/maint_active_r` → `u_core/g_dual.u_backend/u_csr/hpm_count_r[1]` | 6 | -0.042 |
| `u_core/g_dual.u_backend/em1_valid_r` → `u_core/g_dual.u_ib/meta0_r` | 13 | -0.041 |
| `u_core/g_dual.u_backend/de0_op2_r` → `u_core/g_dual.u_backend/em1_valid_r` | 1 | -0.036 |
| `u_core/g_dual.u_ib/h0_r` → `u_core/g_dual.u_backend/de1_op1_r` | 5 | -0.028 |
| `u_core/g_dual.u_ib/h0_r` → `u_core/g_dual.u_backend/de0_op2_r` | 10 | -0.022 |
| `u_core/g_dual.u_ib/h1_valid_r` → `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k` | 5 | -0.019 |
| `u_core/g_dual.u_backend/de0_op2_r` → `u_core/g_dual.u_backend/div_squash_r` | 1 | -0.012 |
| `u_core/g_dual.u_ib/h1_valid_r` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` | 5 | -0.009 |
| `u_core/g_dual.u_backend/de0_op2_r` → `u_core/g_dual.u_backend/em0_valid_r` | 1 | -0.008 |
| `u_core/g_dual.u_backend/em1_valid_r` → `u_core/g_dual.u_ib/fifo_r_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_0/ram32x2d` | 1 | -0.008 |
| `u_core/g_dual.u_backend/em1_valid_r` → `u_core/g_dual.u_ib/fifo_r_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_0/ram32x2d` | 1 | -0.008 |
| `u_core/u_dcache/g_way[1].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dtag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` → `u_core/g_dual.u_backend/em0_res_r` | 2 | 0.002 |
| `u_core/g_dual.u_backend/de0_op2_r` → `u_core/g_dual.u_backend/redir_valid_r` | 1 | 0.003 |
| `u_core/g_dual.u_backend/em0_done_r` → `u_core/g_dual.u_backend/de1_op1_r` | 3 | 0.014 |
| `u_core/u_dcache/maint_active_r` → `u_core/g_dual.u_backend/u_csr/instret_r` | 2 | 0.014 |
| `u_core/g_dual.u_ib/h1_valid_r` → `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k` | 2 | 0.015 |
| `u_core/g_dual.u_ib/h1_valid_r` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k` | 5 | 0.019 |
| `u_core/g_dual.u_backend/de0_sel1_r_reg` → `u_core/u_dcache/m_conflict_r` | 1 | 0.034 |
| `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k` → `u_core/g_dual.u_backend/em0_res_r` | 3 | 0.042 |
| `u_core/u_dcache/g_way[0].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dtag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` → `u_core/u_dcache/fsm_rd_addr_r` | 9 | 0.043 |
| `u_core/g_dual.u_backend/de1_sel1_r_reg` → `u_core/g_dual.u_backend/em1_res_r` | 1 | 0.058 |
| `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k_inv` → `u_core/g_dual.u_backend/em0_res_r` | 1 | 0.069 |
| `u_core/u_dcache/maint_active_r` → `u_core/g_dual.u_backend/u_csr/hpm_count_r[0]` | 1 | 0.070 |
| `u_core/g_dual.u_ib/h1_valid_r` → `u_core/g_dual.u_backend/de0_eaddr_r` | 1 | 0.074 |
| `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k_inv` → `u_core/g_dual.u_backend/em0_res_r` | 1 | 0.074 |
| `u_core/g_dual.u_backend/em1_wen_r` → `u_core/u_dcache/e_fresh_r` | 1 | 0.077 |
| `u_core/g_dual.u_ib/h1_valid_r` → `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k_inv` | 2 | 0.080 |
| `u_core/u_dcache/maint_active_r` → `u_core/g_dual.u_backend/u_csr/event_select_r[1]` | 2 | 0.081 |
| `u_core/u_frontend/f1_pc_r` → `u_core/u_frontend/ras_wa_data_r[31:0]_2` | 3 | 0.084 |
| `u_core/g_dual.u_backend/de1_op1_r` → `u_core/g_dual.u_backend/em1_res_r` | 1 | 0.087 |
| `u_core/u_frontend/ras_ptr_r` → `u_core/u_icache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` | 1 | 0.089 |
| `u_core/u_dcache/g_way[0].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dtag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` → `u_core/u_dcache/state_r_reg` | 1 | 0.092 |
| `u_core/g_dual.u_ib/h1_valid_r` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k` | 1 | 0.096 |
| `u_core/g_dual.u_backend/mw0_res_r` → `u_core/g_dual.u_backend/em1_res_r` | 3 | 0.098 |
| `u_core/g_dual.u_ib/h1_valid_r` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k_inv` | 1 | 0.098 |
| `u_core/u_frontend/ras_ptr_r` → `u_core/u_icache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k` | 1 | 0.099 |
| `u_core/g_dual.u_ib/h1_valid_r` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k_inv` | 1 | 0.100 |
| `u_core/g_dual.u_ib/h1_valid_r` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k` | 1 | 0.100 |
| `u_core/g_dual.u_backend/de0_sel2_r_reg` → `u_core/g_dual.u_backend/em0_res_r` | 1 | 0.106 |
| `u_core/g_dual.u_ib/h1_valid_r` → `u_core/u_dcache/g_way[0].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dtag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` | 1 | 0.107 |
| `u_core/g_dual.u_backend/u_mul/N22/gopapm` → `u_core/g_dual.u_backend/de1_op1_r` | 1 | 0.108 |
| `u_core/g_dual.u_ib/h0_r` → `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k_inv` | 1 | 0.108 |

阶段用时采用原生 Action Real time，IP 生成整体原生用时未取得，stages.tsv 保留全部 BEGIN/END 时间戳：

```text
2026-12-01T12:03:12.1613764+08:00 Action compile: Real time elapsed is 0h:0m:8s
2026-12-01T12:03:53.5117637+08:00 Action synthesize: Real time elapsed is 0h:0m:42s
2026-12-01T12:04:07.0814235+08:00 Action dev_map: Real time elapsed is 0h:0m:15s
2026-12-01T12:07:19.6154570+08:00 Action pnr: Real time elapsed is 0h:3m:13s
2026-12-01T12:07:41.1190421+08:00 Action report_timing: Real time elapsed is 0h:0m:21s
```

### 与卡 125 W2对比
原生摘录见 previous_comparison_source.txt；以下资源为顶层总数。

| 指标 | 上一基线 | 本卡 |
|---|---:|---:|
| WNS ns | -0.093 | -0.445 |
| TNS ns | -0.487 | -5.569 |
| WHS slow ns | 0.102 | 0.141 |
| WHS fast ns | 0.103 | 0.100 |
| THS slow ns | 0.000 | 0.000 |
| THS fast ns | 0.000 | 0.000 |
| Frequency MHz | 162.4959 | 153.7043 |
| LUT | 8956 | 9223 |
| FF | 6143 | 6187 |
| DRM | 23.5 | 24.5 |
| APM | 4 | 4 |
| Distributed RAM | 363 | 363 |
| IO | 4 | 4 |
| CLMA | 2517 | 2583 |
| CLMS | 866 | 891 |
| control sets | 110 | 113 |

## W1
- 已成功布通并完成 report_timing，未生成比特流；满足本次 6.061 ns 约束。

| 时序/资源指标 | 原生数值 |
|---|---:|
| WNS ns | 0.057 |
| TNS ns | 0.000 |
| WHS slow ns | 0.142 |
| WHS fast ns | 0.100 |
| THS slow ns | 0.000 |
| THS fast ns | 0.000 |
| Frequency MHz | 166.5556 |
| LUT | 7166 |
| FF | 5655 |
| DRM | 23.5 |
| APM | 4 |
| Distributed RAM | 264 |
| IO | 4 |
| CLMA | 2028 |
| CLMS | 688 |
| control sets | 106 |
| setup failing endpoints | 0 |
| hold slow failing endpoints | 0 |
| hold fast failing endpoints | 0 |

| 资源 | u_core | 总数（含探针） |
|---|---:|---:|
| LUT | 6965 | 7166 |
| FF | 4809 | 5655 |
| Distributed RAM | 264 | 264 |
| APM | 4 | 4 |
| DRM | 23.5 | 23.5 |
| CLMA | 未取得 | 2028 |
| CLMS | 未取得 | 688 |

资源使用率与可用数见 resource_summary.txt；GPLL/PPLL 均 0。u_core 的 CLMA/CLMS 原生值未取得，不能用总数代替；CLM 总数来自 P&R，控制集来自综合报告，详细 map 未取得对应总数，见 clm.txt。
按 u_core 比较整核目标：6965 LUT ≤ 9000、4809 FF ≤ 5000、23.5 DRM ≤ 30、APM 4，均满足；探针顶层总 FF 5655 包含输入输出寄存器。

最差 10 条 setup：

| # | 起点 → 终点 | 裕量 ns | 逻辑级数 |
|---|---|---:|---:|
| 1 | `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k_inv/CLKB` → `u_core/g_single.u_backend/em_res_r[31]/opit_0/D` | 0.057 | 5 |
| 2 | `u_core/g_single.u_backend/u_div/state_r_reg[5]/opit_0_inv_L6QL5Q_perm/CLK` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k_inv/ADB[10]` | 0.091 | 6 |
| 3 | `u_core/g_single.u_backend/de_imm_r[0]/opit_0_AQ_perm/CLK` → `u_core/g_single.u_backend/redir_pc_r[30]/opit_0_AQ_perm/CIN` | 0.093 | 9 |
| 4 | `u_core/g_single.u_backend/u_div/state_r_reg[5]/opit_0_inv_L6QL5Q_perm/CLK` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k_inv/CEB` | 0.107 | 7 |
| 5 | `u_core/g_single.u_backend/u_div/state_r_reg[5]/opit_0_inv_L6QL5Q_perm/CLK` → `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k_inv/ADB[10]` | 0.132 | 6 |
| 6 | `u_core/g_single.u_backend/mw_instr_r[30]/opit_0/CLK` → `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k/CEB` | 0.135 | 7 |
| 7 | `u_core/u_frontend/btb_valid_r[127]/opit_0_inv_L6Q_perm/CLK` → `u_core/u_icache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k_inv/ADB[9]` | 0.137 | 7 |
| 8 | `u_core/g_single.u_backend/mw_instr_r[30]/opit_0/CLK` → `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CEB` | 0.153 | 7 |
| 9 | `u_core/u_frontend/btb_valid_r[127]/opit_0_inv_L6Q_perm/CLK` → `u_core/u_icache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k/CEB` | 0.159 | 8 |
| 10 | `u_core/g_single.u_backend/em_fwd_r[15]/opit_0_L6Q_perm/CLK` → `u_core/g_single.u_backend/em_res_r[16]/opit_0/D` | 0.171 | 7 |

最差 200 条分组共 70 类，条数合计 200；这是对原生路径的计数统计。去掉 /opit_.../引脚及末级寄存器位号，保留数组、模块、RAM 实例索引；非寄存器端点保留原生实例名，不推断逻辑寄存器。原生 pin 名仍见 setup_top200.txt。

| 起点 → 终点（去位号） | 条数 | 最差裕量 ns |
|---|---:|---:|
| `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k_inv` → `u_core/g_single.u_backend/em_res_r` | 11 | 0.057 |
| `u_core/g_single.u_backend/u_div/state_r_reg` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k_inv` | 6 | 0.091 |
| `u_core/g_single.u_backend/de_imm_r` → `u_core/g_single.u_backend/redir_pc_r` | 4 | 0.093 |
| `u_core/g_single.u_backend/u_div/state_r_reg` → `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k_inv` | 6 | 0.132 |
| `u_core/g_single.u_backend/mw_instr_r` → `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k` | 1 | 0.135 |
| `u_core/u_frontend/btb_valid_r` → `u_core/u_icache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k_inv` | 3 | 0.137 |
| `u_core/g_single.u_backend/mw_instr_r` → `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` | 1 | 0.153 |
| `u_core/u_frontend/btb_valid_r` → `u_core/u_icache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k` | 5 | 0.159 |
| `u_core/g_single.u_backend/em_fwd_r` → `u_core/g_single.u_backend/em_res_r` | 2 | 0.171 |
| `u_core/u_frontend/btb_valid_r` → `u_core/u_frontend/u_tage/u_base1/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_base/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` | 7 | 0.180 |
| `u_core/u_frontend/btb_valid_r` → `u_core/u_frontend/u_tage/u_base0/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_base/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` | 5 | 0.184 |
| `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k_inv` → `u_core/g_single.u_backend/mw_res_r` | 9 | 0.204 |
| `u_core/g_single.u_backend/u_div/state_r_reg` → `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k_inv` | 2 | 0.217 |
| `u_core/u_frontend/btb_valid_r` → `u_core/u_icache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k_inv` | 4 | 0.217 |
| `u_core/g_single.u_backend/mw_instr_r` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` | 1 | 0.229 |
| `u_core/u_frontend/btb_valid_r` → `u_core/u_icache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k` | 4 | 0.232 |
| `u_core/g_single.u_backend/u_mul/N18/gopapm` → `u_core/g_single.u_backend/de_op1_r` | 1 | 0.234 |
| `u_core/g_single.u_backend/de_sel_w2_r` → `u_core/u_dcache/e_fresh_r` | 1 | 0.239 |
| `u_core/u_dcache/g_way[0].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dtag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` → `u_core/u_dcache/fsm_rd_addr_r` | 1 | 0.246 |
| `u_core/g_single.u_backend/u_div/state_r_reg` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k_inv` | 3 | 0.247 |
| `u_core/g_single.u_backend/u_div/state_r_reg` → `u_core/u_dcache/u_lru/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_lru/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` | 7 | 0.256 |
| `u_core/g_single.u_backend/de_sel_w2_r` → `u_core/g_single.u_backend/em_done_r` | 1 | 0.263 |
| `u_core/g_single.u_backend/u_div/state_r_reg` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` | 5 | 0.267 |
| `u_core/g_single.u_backend/de_sel_w2_r` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` | 1 | 0.269 |
| `u_core/g_single.u_backend/u_div/state_r_reg` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k_inv` | 1 | 0.271 |
| `u_core/u_frontend/btb_valid_r` → `u_core/u_icache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` | 1 | 0.273 |
| `u_core/g_single.u_ib/head_instr_r` → `u_core/g_single.u_ib/head_instr_r` | 7 | 0.275 |
| `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` → `u_core/g_single.u_backend/em_res_r` | 1 | 0.280 |
| `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k_inv` → `u_core/g_single.u_backend/em_res_r` | 1 | 0.283 |
| `u_core/g_single.u_backend/mw_instr_r` → `u_core/g_single.u_backend/u_csr/hpm_count_r[0]` | 4 | 0.286 |
| `u_core/u_frontend/btb_valid_r` → `u_core/u_frontend/u_tage/g_pred[1].u_bank0/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_tage/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` | 2 | 0.286 |
| `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k_inv` → `u_core/g_single.u_backend/em_fwd_r` | 3 | 0.297 |
| `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` → `u_core/g_single.u_backend/em_res_r` | 1 | 0.312 |
| `u_core/u_frontend/btb_valid_r` → `u_core/u_frontend/u_tage/g_pred[1].u_bank1/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_tage/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` | 4 | 0.312 |
| `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k_inv` → `u_core/g_single.u_backend/em_res_r` | 2 | 0.313 |
| `u_core/u_frontend/btb_valid_r` → `u_core/u_frontend/u_tage/g_pred[0].u_bank0/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_tage/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` | 1 | 0.313 |
| `u_core/u_frontend/btb_valid_r` → `u_core/u_icache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k_inv` | 1 | 0.314 |
| `u_core/u_frontend/btb_valid_r` → `u_core/u_frontend/u_tage/g_pred[0].u_bank1/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_tage/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` | 3 | 0.316 |
| `u_core/u_frontend/btb_valid_r` → `u_core/u_icache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k_inv` | 1 | 0.316 |
| `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k_inv` → `u_core/g_single.u_backend/em_res_r` | 1 | 0.317 |
| `u_core/u_frontend/btb_valid_r` → `u_core/u_icache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k` | 2 | 0.318 |
| `u_core/g_single.u_backend/mw_instr_r` → `u_core/u_dcache/req_addr_r` | 5 | 0.329 |
| `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k_inv` → `u_core/g_single.u_backend/em_res_r` | 1 | 0.332 |
| `u_core/g_single.u_backend/u_div/state_r_reg` → `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k_inv` | 2 | 0.338 |
| `u_core/g_single.u_backend/mw_instr_r` → `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k` | 1 | 0.338 |
| `u_core/g_single.u_ib/head_instr_r` → `u_core/g_single.u_ib/head_bp_r` | 20 | 0.348 |
| `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k_inv` → `u_core/g_single.u_backend/em_res_r` | 2 | 0.365 |
| `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k_inv` → `u_core/g_single.u_backend/mw_res_r` | 1 | 0.371 |
| `u_core/g_single.u_backend/de_sel_w2_r` → `u_core/u_dcache/u_lru/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_lru/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` | 1 | 0.379 |
| `u_core/g_single.u_backend/de_sel_w2_r` → `u_core/u_dcache/m_conflict_r` | 1 | 0.380 |
| `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k_inv` → `u_core/g_single.u_backend/mw_res_r` | 1 | 0.382 |
| `u_core/g_single.u_backend/mw_instr_r` → `u_core/g_single.u_backend/u_csr/hpm_count_r[1]` | 9 | 0.382 |
| `u_core/u_dcache/g_way[1].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dtag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` → `u_core/g_single.u_backend/em_res_r` | 1 | 0.385 |
| `u_core/u_frontend/ras_ptr_r` → `u_core/u_frontend/pc_r` | 3 | 0.388 |
| `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k_inv` → `u_core/g_single.u_backend/mw_res_r` | 1 | 0.389 |
| `u_core/u_dcache/g_way[0].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dtag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` → `u_core/u_dcache/victim_tag_r` | 4 | 0.390 |
| `u_core/u_dcache/g_way[0].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dtag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` → `u_core/u_dcache/rdata_r` | 2 | 0.391 |
| `u_core/g_single.u_backend/de_sel_w2_r` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k_inv` | 1 | 0.400 |
| `u_core/g_single.u_ib/head_instr_r` → `u_core/g_single.u_ib/head_pc_r` | 4 | 0.407 |
| `u_core/u_frontend/f1_pc_r` → `u_core/u_icache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k` | 1 | 0.411 |
| `u_core/g_single.u_backend/de_op1_r` → `u_core/g_single.u_backend/em_res_r` | 1 | 0.412 |
| `u_core/g_single.u_backend/em_fwd_r` → `u_core/g_single.u_backend/em_fwd_r` | 1 | 0.414 |
| `u_core/g_single.u_backend/de_sel_w2_r` → `u_core/g_single.u_backend/em_tval_r` | 1 | 0.414 |
| `u_core/g_single.u_backend/mw_instr_r` → `u_core/u_dcache/u_lru/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_lru/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` | 1 | 0.419 |
| `u_core/u_dcache/g_way[0].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dtag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` → `u_core/u_dcache/wb_maint_r` | 1 | 0.425 |
| `u_core/u_frontend/btb_valid_r` → `u_core/u_icache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k_inv` | 1 | 0.425 |
| `u_core/u_frontend/btb_valid_r` → `u_core/u_frontend/ras_wa_data_r[31:0]_2` | 2 | 0.426 |
| `u_core/g_single.u_backend/u_mul/N18/gopapm` → `u_core/g_single.u_backend/de_op2_r` | 1 | 0.431 |
| `u_core/g_single.u_backend/mw_instr_r` → `u_core/g_single.u_backend/em_pc_r` | 2 | 0.432 |
| `u_core/g_single.u_backend/de_sel_m1_r` → `u_core/g_single.u_backend/em_res_r` | 1 | 0.436 |

阶段用时采用原生 Action Real time，IP 生成整体原生用时未取得，stages.tsv 保留全部 BEGIN/END 时间戳：

```text
2026-12-01T12:03:11.9512908+08:00 Action compile: Real time elapsed is 0h:0m:7s
2026-12-01T12:03:43.2270064+08:00 Action synthesize: Real time elapsed is 0h:0m:32s
2026-12-01T12:03:56.3957632+08:00 Action dev_map: Real time elapsed is 0h:0m:14s
2026-12-01T12:06:27.7125699+08:00 Action pnr: Real time elapsed is 0h:2m:32s
2026-12-01T12:06:50.6727119+08:00 Action report_timing: Real time elapsed is 0h:0m:22s
```

### 与卡 123 第 5 轮 W1对比
原生摘录见 previous_comparison_source.txt；以下资源为顶层总数。

| 指标 | 上一基线 | 本卡 |
|---|---:|---:|
| WNS ns | 0.072 | 0.057 |
| TNS ns | 0.000 | 0.000 |
| WHS slow ns | 0.110 | 0.142 |
| WHS fast ns | 0.100 | 0.100 |
| THS slow ns | 0.000 | 0.000 |
| THS fast ns | 0.000 | 0.000 |
| Frequency MHz | 166.9728 | 166.5556 |
| LUT | 7081 | 7166 |
| FF | 5647 | 5655 |
| DRM | 23.5 | 23.5 |
| APM | 4 | 4 |
| Distributed RAM | 264 | 264 |
| IO | 4 | 4 |
| CLMA | 1926 | 2028 |
| CLMS | 701 | 688 |
| control sets | 103 | 106 |

## 与派卡前估算对比
Yosys 来自任务卡第 7 节，各行不含子模块；PDS backend/backend2 包含 ALU、CSR、DIV、MUL、PMA、RF，frontend 包含 tage/PMA。独占值未取得，以下直接并列原文口径，不减算独占资源。

| 模块 | W2 Yosys 本卡 LUT/FF | W2 PDS LUT/FF | W1 Yosys 本卡 LUT/FF | W1 PDS LUT/FF |
|---|---:|---:|---:|---:|
| backend/backend2 | 2926/1854 | 5732/2659 | 1962/1335 | 3805/2200 |
| alu（各） | 529/0 | 413/0；369/0 | — | 未取得 |
| csr | 1157/589 | 960/580 | 1157/589 | 1042/580 |
| csr_check | 20/0 | 8/0 | 20/0 | 18/0 |
| div | 716/384 | 622/385 | 716/384 | 623/385 |
| mul | 147/69 | 118/69 | 147/69 | 85/37 |
| cache_pma（各） | 16/0 | 7/0；4/0 | 16/0 | 3/0；4/0 |
| ib/ib2 | 708/425 | 492/421 | 457/365 | 449/361 |
| frontend | 1161/820 | 1305/1120 | 1133/818 | 1295/1107 |
| tage | 433/371 | 300/332 | 433/371 | 296/320 |
| dcache | 1933/840 | 1322/850 | 1839/840 | 1279/850 |
| icache | 209/124 | 83/130 | 209/124 | 83/130 |
| cache_ctrl | 164/166 | 56/161 | 164/166 | 54/161 |
| 合计估算 / PDS u_core | 10664/5642 | 8990/5341 | 8269/5061 | 6965/4809 |
| W1 打平合计 | — | 未测 | 7715/4698 | 未取得同口径值 |
W2：D$ 1322/850 对估算 1933/840，MUL 118/69 对估算147/69；新增 store tag 副本使 DRM 为24.5（任务卡预计24.5）。W1：D$1279/850 对1839/840，MUL85/37 对147/69；任务卡说明 W1 分模块估算含可被打平删除的低位乘法输出，不能把分模块估算直接当最终网表值。其他行见上表，包含关系不同的 backend/frontend 不作独占增减判断。

## 问题与偏离
- 两工程启动均有已知 Flow-0048/Flow-0163；按任务卡继续，随后10种IP生成均为0 error(s), 0 warning(s)，后续阶段全部完成，未自行停止或重跑。错误原文见各套 run.log。
- 布局 W2 原文 Worst slack is -439, TNS after placement is -13924；W1 原文 Worst slack is 192, TNS after placement is 0，均打印后继续。
- 原生 Timing-4087/4086 提示 obs_o、rst_n_i、stim_i 无 IO 时序约束，沿用探针原约束；编译警告及完整日志保留本地，未修改 RTL、约束、导入或流程脚本。
- 时序路径只取 sequential timing path，setup/hold 按原生裕量跨 slow/fast 排序；逐级明细保留实例/引脚、物理位置、增量延迟和net fanout，独立逻辑 cell type字段未取得，未推断。
- 无递归删除；worktree和两个工程均保留，未修改共享检出及卡115/123/124/125文件；完整原生报告仅留本地。

## 本地路径
- worktree：G:/orca/p126/EdRV32-Competition-2026。
- 工程：G:/orca/p126/EdRV32-FPGA/cpu2_core2、G:/orca/p126/EdRV32-FPGA/cpu2_core1。
- 驱动：各工程 run_core2.tcl / run_core1.tcl，设置 edrv32_probe 2 / 1；PDS bin加入PATH，以PowerShell后台运行，每行加ISO时间戳写入run_core2.log / run_core1.log。
- 命令：pds_shell.exe -file <工程>/run_coreN.tcl -work_dir <工程> -project_name cpu2_coreN（N分别为2、1）。
- 原生报告（相对各工程，N分别为2、1）：report_timing/edrv32_fpga_probe_cpu2_coreN_top.rtr；device_map/edrv32_fpga_probe_cpu2_coreN_top.dmr；place_route/edrv32_fpga_probe_cpu2_coreN_top.prr；synthesize/edrv32_fpga_probe_cpu2_coreN_top_controlsets.txt；日志为run_coreN.log、flow.log及各阶段run.log。
