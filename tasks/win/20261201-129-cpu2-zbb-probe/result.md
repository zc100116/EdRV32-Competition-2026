# 卡 129 结果
- HEAD（两个worktree）：e07bfee097a6bf6318c6545c2200397d5d0c615f；正式RTL最后提交1390d23c0。
- PDS 2022.2-SP6.1 build138931；PG2L200H-6 FBB676；FPU=NONE；clk_i周期6.061 ns；W2/W1分别设置edrv32_probe 2/1。
- p129z为detached worktree，仅用本卡src覆盖以下4个RTL文件，不提交该worktree；git status --short：

```text
 M rtl/cpu2/edrv32_cpu2_alu.v
 M rtl/cpu2/edrv32_cpu2_backend.v
 M rtl/cpu2/edrv32_cpu2_backend2.v
 M rtl/cpu2/edrv32_cpu2_ib2.v
```
- 4个工程的10种IP分别从卡128同配置工程复制IDF与初始化文件，未改参数；生成后按fpga/ip/<名>.md核对模块名、端口、位宽、深度、读延迟均一致。RF32×32、BTB64×59组合读；base2048×2、base_train4096×2、tage/tage_train512×16、tag512×19、dtag512×20、lru512×1、data64 2048×64同步一拍读；关闭输出寄存器，DRM开读时钟使能，data64开8位byte enable；各套ip_ports_options.txt保留原文。
- 启动顺序：正式W2、Zbb W2、正式W1；首批工程完成释放空位后启动Zbb W1，同时最多3个，未停止或重跑PDS。

## 正式 W2
- RF 8、dtag 4实例，与任务卡一致，原生证据见ip_instances.txt。
- 已成功布通并完成report_timing，未生成比特流；未满足本次165 MHz约束。
- 布局后原文：`2026-12-01T13:53:14.7185780+08:00 Worst slack is 392, TNS after placement is 0.`

| 时序/资源指标 | 原生数值 |
|---|---:|
| WNS ns | -0.029 |
| TNS ns | -0.029 |
| WHS slow ns | 0.143 |
| WHS fast ns | 0.102 |
| THS slow ns | 0.000 |
| THS fast ns | 0.000 |
| Frequency MHz | 164.2036 |
| LUT | 8899 |
| FF | 6153 |
| DRM | 24.5 |
| APM | 4 |
| Distributed RAM | 363 |
| IO | 4 |
| CLMA | 2584 |
| CLMS | 787 |
| control sets | 113 |
| setup failing endpoints | 1 |
| hold slow failing endpoints | 0 |
| hold fast failing endpoints | 0 |

| 资源 | u_core | 总数（含探针） |
|---|---:|---:|
| LUT | 8665 | 8899 |
| FF | 5307 | 6153 |
| Distributed RAM | 363 | 363 |
| APM | 4 | 4 |
| DRM | 24.5 | 24.5 |
| CLMA | 未取得 | 2584 |
| CLMS | 未取得 | 787 |
按u_core比较资源目标（W2≤14k LUT/7k FF/34 DRM/4 APM；W1≤9k/5k/30/4），结果：均满足。
资源使用率/可用数见resource_summary.txt，GPLL/PPLL均0；u_core CLMA/CLMS未取得，不能以总数替代。CLM总数来自P&R，控制集来自综合，详细map未取得对应总数，见clm.txt。

最差10条setup：

| # | 起点 → 终点 | 裕量 ns | 逻辑级数 |
|---|---|---:|---:|
| 1 | `u_core/g_dual.u_backend/de0_sel1_r_reg[1]/opit_0_inv_L6Q_perm/CLK` → `u_core/g_dual.u_backend/em0_res_r[18]/opit_0/D` | -0.029 | 7 |
| 2 | `u_core/g_dual.u_backend/de1_sel2_r_reg[0]/opit_0_inv_L6Q_perm/CLK` → `u_core/g_dual.u_backend/em1_valid_r/opit_0_inv_L6Q_perm/I4` | 0.023 | 12 |
| 3 | `u_core/g_dual.u_backend/de1_sel2_r_reg[0]/opit_0_inv_L6Q_perm/CLK` → `u_core/g_dual.u_backend/em1_valid_r/opit_0_inv_L6Q_perm/I5` | 0.070 | 12 |
| 4 | `u_core/g_dual.u_ib/h1_r[17]/opit_0_L6Q_perm/CLK` → `u_core/g_dual.u_backend/de0_op1_r[5]/opit_0_L6Q_perm/I5` | 0.086 | 6 |
| 5 | `u_core/g_dual.u_ib/h1_r[17]/opit_0_L6Q_perm/CLK` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/ADB[8]` | 0.086 | 7 |
| 6 | `u_core/u_frontend/f1_pc_r[8]/opit_0_L6Q_perm/CLK` → `u_core/u_icache/g_way[1].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_tag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/ADB[11]` | 0.100 | 6 |
| 7 | `u_core/g_dual.u_backend/em0_fwd_r[13]/opit_0_L6Q_perm/CLK` → `u_core/g_dual.u_backend/em0_res_r[29]/opit_0/D` | 0.109 | 7 |
| 8 | `u_core/g_dual.u_backend/de0_sel1_r_reg[3]/opit_0_inv_L6Q_perm/CLK` → `u_core/g_dual.u_backend/em0_res_r[17]/opit_0/D` | 0.116 | 6 |
| 9 | `u_core/g_dual.u_ib/h1_r[17]/opit_0_L6Q_perm/CLK` → `u_core/g_dual.u_backend/de1_op1_r[22]/opit_0_L6Q_perm/I0` | 0.118 | 6 |
| 10 | `u_core/u_frontend/f1_pc_r[8]/opit_0_L6Q_perm/CLK` → `u_core/u_icache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k/ADB[4]` | 0.118 | 6 |

最差200条共65类，合计200条；下表只列最差10类，完整分组见setup_top200_groups.tsv。分组去/opit_.../引脚和末级寄存器位号，RAM仅写逻辑实例名（/u_ip之前的包装实例），保留模块/数组索引；非寄存器端点保留原生实例名，不推断逻辑寄存器。

| 起点 → 终点（去位号） | 条数 | 最差裕量 ns |
|---|---:|---:|
| `u_core/g_dual.u_backend/de0_sel1_r_reg` → `u_core/g_dual.u_backend/em0_res_r` | 4 | -0.029 |
| `u_core/g_dual.u_backend/de1_sel2_r_reg` → `u_core/g_dual.u_backend/em1_valid_r` | 2 | 0.023 |
| `u_core/g_dual.u_ib/h1_r` → `u_core/g_dual.u_backend/de0_op1_r` | 7 | 0.086 |
| `u_core/g_dual.u_ib/h1_r` → `u_core/u_dcache/g_way[1].u_data` | 18 | 0.086 |
| `u_core/u_frontend/f1_pc_r` → `u_core/u_icache/g_way[1].u_tag` | 2 | 0.100 |
| `u_core/g_dual.u_backend/em0_fwd_r` → `u_core/g_dual.u_backend/em0_res_r` | 1 | 0.109 |
| `u_core/g_dual.u_ib/h1_r` → `u_core/g_dual.u_backend/de1_op1_r` | 8 | 0.118 |
| `u_core/u_frontend/f1_pc_r` → `u_core/u_icache/g_way[0].u_data` | 6 | 0.118 |
| `u_core/g_dual.u_backend/rf_bank_r` → `u_core/g_dual.u_backend/de0_eaddr_r` | 3 | 0.135 |
| `u_core/g_dual.u_backend/de1_sel2_r_reg` → `u_core/g_dual.u_backend/em_tval_r` | 10 | 0.139 |

阶段用时采用原生Action Real time；IP生成整体用时未取得，stages.tsv保留全部BEGIN/END时间戳：

```text
2026-12-01T13:51:01.3250449+08:00 Action compile: Real time elapsed is 0h:0m:9s
2026-12-01T13:51:39.5793291+08:00 Action synthesize: Real time elapsed is 0h:0m:39s
2026-12-01T13:51:53.4472281+08:00 Action dev_map: Real time elapsed is 0h:0m:15s
2026-12-01T13:55:02.2029164+08:00 Action pnr: Real time elapsed is 0h:3m:10s
2026-12-01T13:55:25.2457855+08:00 Action report_timing: Real time elapsed is 0h:0m:22s
```

## Zbb W2
- RF 8、dtag 4实例，与任务卡一致，原生证据见ip_instances.txt。
- 已成功布通并完成report_timing，未生成比特流；未满足本次165 MHz约束。
- 布局后原文：`2026-12-01T13:53:23.7427762+08:00 Worst slack is 141, TNS after placement is 0.`

| 时序/资源指标 | 原生数值 |
|---|---:|
| WNS ns | -0.161 |
| TNS ns | -1.583 |
| WHS slow ns | 0.113 |
| WHS fast ns | 0.100 |
| THS slow ns | 0.000 |
| THS fast ns | 0.000 |
| Frequency MHz | 160.7200 |
| LUT | 9492 |
| FF | 6160 |
| DRM | 24.5 |
| APM | 4 |
| Distributed RAM | 363 |
| IO | 4 |
| CLMA | 2636 |
| CLMS | 924 |
| control sets | 113 |
| setup failing endpoints | 23 |
| hold slow failing endpoints | 0 |
| hold fast failing endpoints | 0 |

| 资源 | u_core | 总数（含探针） |
|---|---:|---:|
| LUT | 9257 | 9492 |
| FF | 5314 | 6160 |
| Distributed RAM | 363 | 363 |
| APM | 4 | 4 |
| DRM | 24.5 | 24.5 |
| CLMA | 未取得 | 2636 |
| CLMS | 未取得 | 924 |
按u_core比较资源目标（W2≤14k LUT/7k FF/34 DRM/4 APM；W1≤9k/5k/30/4），结果：均满足。
资源使用率/可用数见resource_summary.txt，GPLL/PPLL均0；u_core CLMA/CLMS未取得，不能以总数替代。CLM总数来自P&R，控制集来自综合，详细map未取得对应总数，见clm.txt。

最差10条setup：

| # | 起点 → 终点 | 裕量 ns | 逻辑级数 |
|---|---|---:|---:|
| 1 | `u_core/g_dual.u_backend/em1_rd_r[0]/opit_0/CLK` → `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k/CEB` | -0.161 | 9 |
| 2 | `u_core/g_dual.u_backend/mw1_valid_r/opit_0_inv_L6Q_perm/CLK` → `u_core/g_dual.u_backend/redir_pc_r[18]/opit_0_L6Q_perm/I1` | -0.158 | 8 |
| 3 | `u_core/g_dual.u_backend/em1_rd_r[0]/opit_0/CLK` → `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/ADB[13]` | -0.154 | 9 |
| 4 | `u_core/g_dual.u_backend/em1_rd_r[0]/opit_0/CLK` → `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CEB` | -0.137 | 9 |
| 5 | `u_core/g_dual.u_backend/mw1_valid_r/opit_0_inv_L6Q_perm/CLK` → `u_core/g_dual.u_backend/u_csr/hpm_count_r[2][63]/opit_0_inv_AQ_perm/CIN` | -0.122 | 13 |
| 6 | `u_core/g_dual.u_backend/em1_rd_r[0]/opit_0/CLK` → `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k/ADB[13]` | -0.117 | 9 |
| 7 | `u_core/g_dual.u_backend/em1_rd_r[0]/opit_0/CLK` → `u_core/g_dual.u_backend/de0_op1_r[2]/opit_0_L6Q_perm/I3` | -0.099 | 6 |
| 8 | `u_core/g_dual.u_backend/em1_rd_r[0]/opit_0/CLK` → `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/ADB[8]` | -0.068 | 8 |
| 9 | `u_core/g_dual.u_backend/em1_rd_r[0]/opit_0/CLK` → `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/ADB[6]` | -0.066 | 7 |
| 10 | `u_core/g_dual.u_backend/mw1_valid_r/opit_0_inv_L6Q_perm/CLK` → `u_core/g_dual.u_backend/u_csr/cycle_r[61]/opit_0_inv_AQ_perm/CIN` | -0.056 | 12 |

最差200条共45类，合计200条；下表只列最差10类，完整分组见setup_top200_groups.tsv。分组去/opit_.../引脚和末级寄存器位号，RAM仅写逻辑实例名（/u_ip之前的包装实例），保留模块/数组索引；非寄存器端点保留原生实例名，不推断逻辑寄存器。

| 起点 → 终点（去位号） | 条数 | 最差裕量 ns |
|---|---:|---:|
| `u_core/g_dual.u_backend/em1_rd_r` → `u_core/u_dcache/g_way[0].u_data` | 43 | -0.161 |
| `u_core/g_dual.u_backend/mw1_valid_r` → `u_core/g_dual.u_backend/redir_pc_r` | 7 | -0.158 |
| `u_core/g_dual.u_backend/mw1_valid_r` → `u_core/g_dual.u_backend/u_csr/hpm_count_r[2]` | 9 | -0.122 |
| `u_core/g_dual.u_backend/em1_rd_r` → `u_core/g_dual.u_backend/de0_op1_r` | 1 | -0.099 |
| `u_core/g_dual.u_backend/mw1_valid_r` → `u_core/g_dual.u_backend/u_csr/cycle_r` | 15 | -0.056 |
| `u_core/g_dual.u_backend/mw1_valid_r` → `u_core/g_dual.u_backend/u_csr/hpm_count_r[0]` | 5 | -0.050 |
| `u_core/g_dual.u_backend/em1_rd_r` → `u_core/u_dcache/g_way[1].u_data` | 20 | -0.044 |
| `u_core/g_dual.u_backend/de0_sel2_r_reg` → `u_core/g_dual.u_backend/em_tval_r` | 12 | -0.037 |
| `u_core/g_dual.u_backend/mw0_res_r` → `u_core/g_dual.u_backend/redir_pc_r` | 8 | -0.026 |
| `u_core/g_dual.u_ib/h0_r` → `u_core/g_dual.u_backend/de0_tval_r` | 4 | 0.029 |

u_zbb终点或中间节点路径：最差200条中4条，最差裕量0.065 ns；`u_core/g_dual.u_backend/em0_res_r[31]/opit_0/CLK` → `u_core/g_dual.u_backend/mw0_res_r[3]/opit_0_L6Q_perm/I4`，13级；明细见zbb_top200_paths.txt。

阶段用时采用原生Action Real time；IP生成整体用时未取得，stages.tsv保留全部BEGIN/END时间戳：

```text
2026-12-01T13:51:01.5117232+08:00 Action compile: Real time elapsed is 0h:0m:9s
2026-12-01T13:51:41.7126147+08:00 Action synthesize: Real time elapsed is 0h:0m:41s
2026-12-01T13:51:55.6541032+08:00 Action dev_map: Real time elapsed is 0h:0m:14s
2026-12-01T13:55:14.7361118+08:00 Action pnr: Real time elapsed is 0h:3m:19s
2026-12-01T13:55:38.1026106+08:00 Action report_timing: Real time elapsed is 0h:0m:23s
```

## 正式 W1
- RF 2、dtag 2实例，与任务卡一致，原生证据见ip_instances.txt。
- 已成功布通并完成report_timing，未生成比特流；满足本次6.061 ns约束。
- 布局后原文：`2026-12-01T13:52:55.8920003+08:00 Worst slack is 445, TNS after placement is 0.`

| 时序/资源指标 | 原生数值 |
|---|---:|
| WNS ns | 0.224 |
| TNS ns | 0.000 |
| WHS slow ns | 0.143 |
| WHS fast ns | 0.100 |
| THS slow ns | 0.000 |
| THS fast ns | 0.000 |
| Frequency MHz | 171.3209 |
| LUT | 7024 |
| FF | 5607 |
| DRM | 23.5 |
| APM | 4 |
| Distributed RAM | 264 |
| IO | 4 |
| CLMA | 2095 |
| CLMS | 589 |
| control sets | 106 |
| setup failing endpoints | 0 |
| hold slow failing endpoints | 0 |
| hold fast failing endpoints | 0 |

| 资源 | u_core | 总数（含探针） |
|---|---:|---:|
| LUT | 6822 | 7024 |
| FF | 4761 | 5607 |
| Distributed RAM | 264 | 264 |
| APM | 4 | 4 |
| DRM | 23.5 | 23.5 |
| CLMA | 未取得 | 2095 |
| CLMS | 未取得 | 589 |
按u_core比较资源目标（W2≤14k LUT/7k FF/34 DRM/4 APM；W1≤9k/5k/30/4），结果：均满足。
资源使用率/可用数见resource_summary.txt，GPLL/PPLL均0；u_core CLMA/CLMS未取得，不能以总数替代。CLM总数来自P&R，控制集来自综合，详细map未取得对应总数，见clm.txt。

最差10条setup：

| # | 起点 → 终点 | 裕量 ns | 逻辑级数 |
|---|---|---:|---:|
| 1 | `u_core/g_single.u_backend/de_sel_w1_r/opit_0_inv_L6Q_perm/CLK` → `u_core/g_single.u_backend/N1241_9[15]/gateop_perm/I4` | 0.224 | 11 |
| 2 | `u_core/g_single.u_backend/de_sel_w1_r/opit_0_inv_L6Q_perm/CLK` → `u_core/g_single.u_backend/N1241_9[11]/gateop_perm/I1` | 0.236 | 11 |
| 3 | `u_core/g_single.u_ib/head_instr_r[4]/opit_0_AQ_perm/CLK` → `u_core/g_single.u_ib/head_bp_r[72]/opit_0_L6Q_perm/CE` | 0.243 | 6 |
| 4 | `u_core/g_single.u_ib/head_instr_r[4]/opit_0_AQ_perm/CLK` → `u_core/g_single.u_backend/de_op2_r[26]/opit_0_L6Q_perm/CE` | 0.260 | 6 |
| 5 | `u_core/g_single.u_ib/head_instr_r[4]/opit_0_AQ_perm/CLK` → `u_core/g_single.u_ib/head_bp_r[95]/opit_0_L6Q_perm/CE` | 0.292 | 6 |
| 6 | `u_core/g_single.u_backend/mw_res_r[4]/opit_0_L6Q_perm/CLK` → `u_core/g_single.u_backend/em_exc_r/opit_0_L6Q_perm/I5` | 0.293 | 10 |
| 7 | `u_core/g_single.u_ib/head_instr_r[4]/opit_0_AQ_perm/CLK` → `u_core/g_single.u_ib/head_bp_r[54]/opit_0_L6Q_perm/CE` | 0.299 | 6 |
| 8 | `u_core/g_single.u_ib/head_instr_r[4]/opit_0_AQ_perm/CLK` → `u_core/g_single.u_ib/head_bp_r[48]/opit_0_L6Q_perm/CE` | 0.301 | 6 |
| 9 | `u_core/g_single.u_ib/head_instr_r[4]/opit_0_AQ_perm/CLK` → `u_core/g_single.u_ib/head_bp_r[56]/opit_0_L6Q_perm/CE` | 0.301 | 6 |
| 10 | `u_core/g_single.u_backend/de_sel_w1_r/opit_0_inv_L6Q_perm/CLK` → `u_core/g_single.u_backend/N1241_9[30]/gateop_perm/I4` | 0.310 | 11 |

最差200条共46类，合计200条；下表只列最差10类，完整分组见setup_top200_groups.tsv。分组去/opit_.../引脚和末级寄存器位号，RAM仅写逻辑实例名（/u_ip之前的包装实例），保留模块/数组索引；非寄存器端点保留原生实例名，不推断逻辑寄存器。

| 起点 → 终点（去位号） | 条数 | 最差裕量 ns |
|---|---:|---:|
| `u_core/g_single.u_backend/de_sel_w1_r` → `u_core/g_single.u_backend/N1241_9[15]/gateop_perm` | 1 | 0.224 |
| `u_core/g_single.u_backend/de_sel_w1_r` → `u_core/g_single.u_backend/N1241_9[11]/gateop_perm` | 1 | 0.236 |
| `u_core/g_single.u_ib/head_instr_r` → `u_core/g_single.u_ib/head_bp_r` | 74 | 0.243 |
| `u_core/g_single.u_ib/head_instr_r` → `u_core/g_single.u_backend/de_op2_r` | 12 | 0.260 |
| `u_core/g_single.u_backend/mw_res_r` → `u_core/g_single.u_backend/em_exc_r` | 2 | 0.293 |
| `u_core/g_single.u_backend/de_sel_w1_r` → `u_core/g_single.u_backend/N1241_9[30]/gateop_perm` | 1 | 0.310 |
| `u_core/g_single.u_ib/head_instr_r` → `u_core/u_dcache/g_way[1].u_data` | 5 | 0.317 |
| `u_core/g_single.u_backend/de_sel_w1_r` → `u_core/g_single.u_backend/N1241_9[3]/gateop_perm` | 1 | 0.323 |
| `u_core/g_single.u_ib/head_instr_r` → `u_core/u_dcache/g_way[0].u_data` | 4 | 0.336 |
| `u_core/g_single.u_backend/mw_exc_r` → `u_core/g_single.u_backend/u_csr/instret_r` | 13 | 0.348 |

阶段用时采用原生Action Real time；IP生成整体用时未取得，stages.tsv保留全部BEGIN/END时间戳：

```text
2026-12-01T13:51:00.5719221+08:00 Action compile: Real time elapsed is 0h:0m:8s
2026-12-01T13:51:32.4595912+08:00 Action synthesize: Real time elapsed is 0h:0m:33s
2026-12-01T13:51:46.0636137+08:00 Action dev_map: Real time elapsed is 0h:0m:15s
2026-12-01T13:54:27.8251119+08:00 Action pnr: Real time elapsed is 0h:2m:42s
2026-12-01T13:54:53.2529147+08:00 Action report_timing: Real time elapsed is 0h:0m:24s
```

## Zbb W1
- RF 2、dtag 2实例，与任务卡一致，原生证据见ip_instances.txt。
- 已成功布通并完成report_timing，未生成比特流；满足本次6.061 ns约束。
- 布局后原文：`2026-12-01T13:58:41.5153152+08:00 Worst slack is 303, TNS after placement is 0.`

| 时序/资源指标 | 原生数值 |
|---|---:|
| WNS ns | 0.153 |
| TNS ns | 0.000 |
| WHS slow ns | 0.135 |
| WHS fast ns | 0.100 |
| THS slow ns | 0.000 |
| THS fast ns | 0.000 |
| Frequency MHz | 169.2620 |
| LUT | 7479 |
| FF | 5611 |
| DRM | 23.5 |
| APM | 4 |
| Distributed RAM | 264 |
| IO | 4 |
| CLMA | 2137 |
| CLMS | 639 |
| control sets | 106 |
| setup failing endpoints | 0 |
| hold slow failing endpoints | 0 |
| hold fast failing endpoints | 0 |

| 资源 | u_core | 总数（含探针） |
|---|---:|---:|
| LUT | 7278 | 7479 |
| FF | 4765 | 5611 |
| Distributed RAM | 264 | 264 |
| APM | 4 | 4 |
| DRM | 23.5 | 23.5 |
| CLMA | 未取得 | 2137 |
| CLMS | 未取得 | 639 |
按u_core比较资源目标（W2≤14k LUT/7k FF/34 DRM/4 APM；W1≤9k/5k/30/4），结果：均满足。
资源使用率/可用数见resource_summary.txt，GPLL/PPLL均0；u_core CLMA/CLMS未取得，不能以总数替代。CLM总数来自P&R，控制集来自综合，详细map未取得对应总数，见clm.txt。

最差10条setup：

| # | 起点 → 终点 | 裕量 ns | 逻辑级数 |
|---|---|---:|---:|
| 1 | `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k_inv/CLKB` → `u_core/g_single.u_backend/mw_res_r[5]/opit_0_L6Q_perm/I3` | 0.153 | 5 |
| 2 | `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k/CLKB` → `u_core/g_single.u_backend/mw_res_r[3]/opit_0_L6Q_perm/I4` | 0.197 | 5 |
| 3 | `u_core/u_cache_ctrl/maint_size_o[4]/opit_0/CLK` → `u_core/u_dcache/maint_count_r[8]/opit_0_L6Q_perm/I1` | 0.210 | 14 |
| 4 | `u_core/g_single.u_ib/head_instr_r[6]/opit_0_L6Q_perm/CLK` → `u_core/g_single.u_backend/de_eaddr_r[28]/opit_0_AQ_perm/CE` | 0.212 | 6 |
| 5 | `u_core/g_single.u_backend/de_sel_m1_r/opit_0_inv_L6Q_perm/CLK` → `u_core/g_single.u_backend/em_res_r[7]/opit_0/D` | 0.220 | 7 |
| 6 | `u_core/g_single.u_backend/mw_res_r[27]/opit_0_L7Q_perm/CLK` → `u_core/g_single.u_backend/em_res_r[30]/opit_0/D` | 0.235 | 6 |
| 7 | `u_core/u_cache_ctrl/maint_size_o[4]/opit_0/CLK` → `u_core/u_dcache/maint_count_r[7]/opit_0_L6Q_perm/I4` | 0.235 | 14 |
| 8 | `u_core/g_single.u_backend/u_mul/N18/gopapm/CLK` → `u_core/g_single.u_backend/de_op2_r[31]/opit_0_L6Q_perm/I4` | 0.243 | 6 |
| 9 | `u_core/g_single.u_backend/bpu_valid_r/opit_0_inv_L6Q_perm/CLK` → `u_core/u_frontend/ras_wa_data_r[31:0]_2[26]/opit_0_L6Q_perm/I0` | 0.246 | 10 |
| 10 | `u_core/u_cache_ctrl/maint_size_o[4]/opit_0/CLK` → `u_core/u_dcache/maint_count_r[4]/opit_0_L6Q_perm/I3` | 0.251 | 13 |

最差200条共56类，合计200条；下表只列最差10类，完整分组见setup_top200_groups.tsv。分组去/opit_.../引脚和末级寄存器位号，RAM仅写逻辑实例名（/u_ip之前的包装实例），保留模块/数组索引；非寄存器端点保留原生实例名，不推断逻辑寄存器。

| 起点 → 终点（去位号） | 条数 | 最差裕量 ns |
|---|---:|---:|
| `u_core/u_dcache/g_way[0].u_data` → `u_core/g_single.u_backend/mw_res_r` | 6 | 0.153 |
| `u_core/u_dcache/g_way[1].u_data` → `u_core/g_single.u_backend/mw_res_r` | 4 | 0.197 |
| `u_core/u_cache_ctrl/maint_size_o` → `u_core/u_dcache/maint_count_r` | 7 | 0.210 |
| `u_core/g_single.u_ib/head_instr_r` → `u_core/g_single.u_backend/de_eaddr_r` | 10 | 0.212 |
| `u_core/g_single.u_backend/de_sel_m1_r` → `u_core/g_single.u_backend/em_res_r` | 1 | 0.220 |
| `u_core/g_single.u_backend/mw_res_r` → `u_core/g_single.u_backend/em_res_r` | 6 | 0.235 |
| `u_core/g_single.u_backend/u_mul/N18/gopapm` → `u_core/g_single.u_backend/de_op2_r` | 13 | 0.243 |
| `u_core/g_single.u_backend/bpu_valid_r` → `u_core/u_frontend/ras_wa_data_r[31:0]_2` | 7 | 0.246 |
| `u_core/u_dcache/g_way[1].u_data` → `u_core/g_single.u_backend/em_res_r` | 3 | 0.252 |
| `u_core/u_frontend/btb_valid_r` → `u_core/u_frontend/pc_r` | 4 | 0.265 |

u_zbb终点或中间节点路径：最差200条中4条，最差裕量0.430 ns；`u_core/g_single.u_backend/em_res_r[29]/opit_0/CLK` → `u_core/g_single.u_backend/mw_res_r[3]/opit_0_L6Q_perm/I0`，11级；明细见zbb_top200_paths.txt。

阶段用时采用原生Action Real time；IP生成整体用时未取得，stages.tsv保留全部BEGIN/END时间戳：

```text
2026-12-01T13:56:58.8343883+08:00 Action compile: Real time elapsed is 0h:0m:7s
2026-12-01T13:57:27.8809380+08:00 Action synthesize: Real time elapsed is 0h:0m:29s
2026-12-01T13:57:39.9338389+08:00 Action dev_map: Real time elapsed is 0h:0m:12s
2026-12-01T14:00:00.0165772+08:00 Action pnr: Real time elapsed is 0h:2m:21s
2026-12-01T14:00:20.2570709+08:00 Action report_timing: Real time elapsed is 0h:0m:20s
```

## 对比
差值是Zbb减同配置正式版，仅由两列原生数相减。

### Zbb W2与正式W2

| 指标（总数） | 正式 | Zbb | 差值 |
|---|---:|---:|---:|
| WNS ns | -0.029 | -0.161 | -0.132 |
| TNS ns | -0.029 | -1.583 | -1.554 |
| WHS slow ns | 0.143 | 0.113 | -0.030 |
| WHS fast ns | 0.102 | 0.100 | -0.002 |
| THS slow ns | 0.000 | 0.000 | 0.000 |
| THS fast ns | 0.000 | 0.000 | 0.000 |
| Frequency MHz | 164.2036 | 160.7200 | -3.4836 |
| LUT | 8899 | 9492 | 593 |
| FF | 6153 | 6160 | 7 |
| DRM | 24.5 | 24.5 | 0.0 |
| APM | 4 | 4 | 0 |
| Distributed RAM | 363 | 363 | 0 |
| IO | 4 | 4 | 0 |
| CLMA | 2584 | 2636 | 52 |
| CLMS | 787 | 924 | 137 |
| control sets | 113 | 113 | 0 |
| setup failing endpoints | 1 | 23 | 22 |
| hold slow failing endpoints | 0 | 0 | 0 |
| hold fast failing endpoints | 0 | 0 | 0 |

| u_core资源 | 正式 | Zbb | 差值 |
|---|---:|---:|---:|
| LUT | 8665 | 9257 | 592 |
| FF | 5307 | 5314 | 7 |
| Distributed RAM | 363 | 363 | 0 |
| APM | 4 | 4 | 0 |
| DRM | 24.5 | 24.5 | 0.0 |
| CLMA | 未取得 | 未取得 | 未取得 |
| CLMS | 未取得 | 未取得 | 未取得 |

### 正式W2与卡128

| 指标（总数） | 卡128 | 本卡正式 |
|---|---:|---:|
| WNS ns | -0.306 | -0.029 |
| TNS ns | -1.515 | -0.029 |
| WHS slow ns | 0.144 | 0.143 |
| WHS fast ns | 0.100 | 0.102 |
| THS slow ns | 0.000 | 0.000 |
| THS fast ns | 0.000 | 0.000 |
| Frequency MHz | 157.0598 | 164.2036 |
| LUT | 8874 | 8899 |
| FF | 6153 | 6153 |
| DRM | 24.5 | 24.5 |
| APM | 4 | 4 |
| Distributed RAM | 363 | 363 |
| IO | 4 | 4 |
| CLMA | 2524 | 2584 |
| CLMS | 824 | 787 |
| control sets | 113 | 113 |
| setup failing endpoints | 21 | 1 |
| hold slow failing endpoints | 0 | 0 |
| hold fast failing endpoints | 0 | 0 |

### Zbb W1与正式W1

| 指标（总数） | 正式 | Zbb | 差值 |
|---|---:|---:|---:|
| WNS ns | 0.224 | 0.153 | -0.071 |
| TNS ns | 0.000 | 0.000 | 0.000 |
| WHS slow ns | 0.143 | 0.135 | -0.008 |
| WHS fast ns | 0.100 | 0.100 | 0.000 |
| THS slow ns | 0.000 | 0.000 | 0.000 |
| THS fast ns | 0.000 | 0.000 | 0.000 |
| Frequency MHz | 171.3209 | 169.2620 | -2.0589 |
| LUT | 7024 | 7479 | 455 |
| FF | 5607 | 5611 | 4 |
| DRM | 23.5 | 23.5 | 0.0 |
| APM | 4 | 4 | 0 |
| Distributed RAM | 264 | 264 | 0 |
| IO | 4 | 4 | 0 |
| CLMA | 2095 | 2137 | 42 |
| CLMS | 589 | 639 | 50 |
| control sets | 106 | 106 | 0 |
| setup failing endpoints | 0 | 0 | 0 |
| hold slow failing endpoints | 0 | 0 | 0 |
| hold fast failing endpoints | 0 | 0 | 0 |

| u_core资源 | 正式 | Zbb | 差值 |
|---|---:|---:|---:|
| LUT | 6822 | 7278 | 456 |
| FF | 4761 | 4765 | 4 |
| Distributed RAM | 264 | 264 | 0 |
| APM | 4 | 4 | 0 |
| DRM | 23.5 | 23.5 | 0.0 |
| CLMA | 未取得 | 未取得 | 未取得 |
| CLMS | 未取得 | 未取得 | 未取得 |

### 正式W1与卡128

| 指标（总数） | 卡128 | 本卡正式 |
|---|---:|---:|
| WNS ns | 0.082 | 0.224 |
| TNS ns | 0.000 | 0.000 |
| WHS slow ns | 0.144 | 0.143 |
| WHS fast ns | 0.101 | 0.100 |
| THS slow ns | 0.000 | 0.000 |
| THS fast ns | 0.000 | 0.000 |
| Frequency MHz | 167.2520 | 171.3209 |
| LUT | 6936 | 7024 |
| FF | 5607 | 5607 |
| DRM | 23.5 | 23.5 |
| APM | 4 | 4 |
| Distributed RAM | 264 | 264 |
| IO | 4 | 4 |
| CLMA | 1984 | 2095 |
| CLMS | 665 | 589 |
| control sets | 106 | 106 |
| setup failing endpoints | 0 | 0 |
| hold slow failing endpoints | 0 | 0 |
| hold fast failing endpoints | 0 | 0 |

### 卡128路径类别追踪
仅在各工程最差200条setup中统计，没有出现写“不在最差200条”，不表示路径不存在或已满足时序。de0_sel1/2_r匹配原生de0_sel1/2_r_reg。

| 工程 | 起点类别 → 终点类别 | 条数 | 最差裕量 ns |
|---|---|---:|---:|
| 正式 W2 | `em0_fwd_r` → `redir_valid_r` | 0 | 不在最差 200 条 |
| 正式 W2 | `em0_fwd_r` → `em0_valid_r` | 0 | 不在最差 200 条 |
| 正式 W2 | `em0_fwd_r` → `em1_valid_r` | 0 | 不在最差 200 条 |
| 正式 W2 | `em0_fwd_r` → `em_tval_r` | 0 | 不在最差 200 条 |
| 正式 W2 | `em0_fwd_r` → `em_cause_r` | 0 | 不在最差 200 条 |
| 正式 W2 | `de0_sel2_r` → `em0_done_r` | 0 | 不在最差 200 条 |
| 正式 W2 | `de0_sel2_r` → `m_conflict_r` | 0 | 不在最差 200 条 |
| 正式 W2 | `de0_sel1_r` → `em0_res_r` | 4 | -0.029 |
| 正式 W2 | `de0_sel1_r` → `em0_fwd_r` | 1 | 0.217 |
| 正式 W2 | `de0_sel2_r` → `em_tval_r` | 19 | 0.169 |
| Zbb W2 | `em0_fwd_r` → `redir_valid_r` | 0 | 不在最差 200 条 |
| Zbb W2 | `em0_fwd_r` → `em0_valid_r` | 0 | 不在最差 200 条 |
| Zbb W2 | `em0_fwd_r` → `em1_valid_r` | 0 | 不在最差 200 条 |
| Zbb W2 | `em0_fwd_r` → `em_tval_r` | 0 | 不在最差 200 条 |
| Zbb W2 | `em0_fwd_r` → `em_cause_r` | 0 | 不在最差 200 条 |
| Zbb W2 | `de0_sel2_r` → `em0_done_r` | 0 | 不在最差 200 条 |
| Zbb W2 | `de0_sel2_r` → `m_conflict_r` | 0 | 不在最差 200 条 |
| Zbb W2 | `de0_sel1_r` → `em0_res_r` | 3 | 0.112 |
| Zbb W2 | `de0_sel1_r` → `em0_fwd_r` | 0 | 不在最差 200 条 |
| Zbb W2 | `de0_sel2_r` → `em_tval_r` | 12 | -0.037 |
| 正式 W1 | `mw_res_r` → `m_conflict_r` | 0 | 不在最差 200 条 |
| Zbb W1 | `mw_res_r` → `m_conflict_r` | 0 | 不在最差 200 条 |

## 与派卡前估算对比
任务卡第7节Yosys各行不含子模块；PDS backend/backend2含ALU/CSR/DIV/MUL/PMA/RF，frontend含tage/PMA。原生独占值未取得，不用减法推算；多个ALU/PMA实例分别列示。

### W2模块资源

| 模块 | 正式Yosys LUT/FF | 正式PDS LUT/FF | Zbb Yosys LUT/FF | Zbb PDS LUT/FF |
|---|---:|---:|---:|---:|
| backend | 2924/1854 | 5388/2659 | 3017/1858 | 5916/2665 |
| alu（各） | 539/0 | 418/0；377/0 | 594/0 | 454/0；402/0 |
| zbb | — | 未取得 | 389/0 | 225/0 |
| csr | 1157/589 | 962/580 | 1157/589 | 961/580 |
| csr_check | 20/0 | 8/0 | 20/0 | 8/0 |
| div | 716/384 | 623/385 | 716/384 | 622/385 |
| mul | 147/69 | 119/69 | 147/69 | 119/69 |
| cache_pma（各） | 16/0 | 8/0；4/0 | 16/0 | 8/0；4/0 |
| ib/ib2 | 708/425 | 495/421 | 746/425 | 512/421 |
| frontend | 1161/820 | 1298/1120 | 1161/820 | 1334/1121 |
| tage | 433/371 | 299/330 | 433/371 | 304/331 |
| dcache | 1976/806 | 1339/816 | 1964/806 | 1352/816 |
| icache | 209/124 | 89/130 | 209/124 | 87/130 |
| cache_ctrl | 164/166 | 56/161 | 164/166 | 56/161 |
| 合计估算 / PDS u_core | 10725/5608 | 8665/5307 | 11343/5612 | 9257/5314 |
| 打平估算 | 10177/5178 | 未取得同口径值 | 10748/5185 | 未取得同口径值 |

### W1模块资源

| 模块 | 正式Yosys LUT/FF | 正式PDS LUT/FF | Zbb Yosys LUT/FF | Zbb PDS LUT/FF |
|---|---:|---:|---:|---:|
| backend | 2068/1335 | 3582/2187 | 2125/1338 | 4036/2191 |
| alu（各） | — | 未取得 | — | 未取得 |
| zbb | — | 未取得 | 389/0 | 243/0 |
| csr | 1157/589 | 898/580 | 1157/589 | 899/580 |
| csr_check | 20/0 | 8/0 | 20/0 | 9/0 |
| div | 716/384 | 623/385 | 716/384 | 622/385 |
| mul | 147/69 | 85/37 | 147/69 | 85/37 |
| cache_pma（各） | 16/0 | 12/0；4/0 | 16/0 | 12/0；4/0 |
| ib/ib2 | 457/365 | 447/361 | 457/365 | 448/361 |
| frontend | 1133/818 | 1324/1106 | 1133/818 | 1325/1106 |
| tage | 433/371 | 303/319 | 433/371 | 304/319 |
| dcache | 1936/806 | 1329/816 | 1915/806 | 1327/816 |
| icache | 209/124 | 86/130 | 209/124 | 86/130 |
| cache_ctrl | 164/166 | 54/161 | 164/166 | 56/161 |
| 合计估算 / PDS u_core | 8472/5027 | 6822/4761 | 8897/5030 | 7278/4765 |
| 打平估算 | 7959/4650 | 未取得同口径值 | 8303/4654 | 未取得同口径值 |
正式与Zbb的D$ RTL相同，Yosys估算差别是优化结果；W1分模块MUL估算含可被打平删除的低位输出。所有整核资源目标以u_core比较，不能用探针顶层总FF替代。

## 问题与偏离
- 启动顺序与并发上限按任务卡执行；4个工程均完成IP生成、综合、布局布线和report_timing，未自行停止或重跑；未生成比特流。
- 已知Flow-0048/Flow-0163启动错误按任务卡继续；随后各工程10种IP生成均为0 error(s), 0 warning(s)，错误原文保留在各套run.log。
- 原生Timing-4087/4086提示obs_o、rst_n_i、stim_i无IO时序约束，沿用原探针约束；编译警告和完整日志本地保留。除p129z按授权覆盖4个src文件外，未修改RTL、约束、导入或流程脚本。
- 路径只选sequential timing path，按原生裕量跨slow/fast排序；逐级明细保留实例/引脚、物理位置、增量延迟及net fanout，独立逻辑cell type字段未取得，未推断。
- 两worktree及4工程均保留；未递归删除；所有提取输出均写本卡正式worktree的artifacts，未写历史卡目录；Zbb评估版worktree不提交。

## 本地路径
- 正式worktree：G:/orca/p129/EdRV32-Competition-2026；Zbb detached worktree：G:/orca/p129z/EdRV32-Competition-2026。
- 正式 W2工程：G:/orca/p129/EdRV32-FPGA/cpu2_core2
- 命令：pds_shell.exe -file G:/orca/p129/EdRV32-FPGA/cpu2_core2/run_core2.tcl -work_dir G:/orca/p129/EdRV32-FPGA/cpu2_core2 -project_name cpu2_core2，PDS bin加入PATH，PowerShell后台运行，每行加ISO时间戳写入run_core2.log。
- G:/orca/p129/EdRV32-FPGA/cpu2_core2/report_timing/edrv32_fpga_probe_cpu2_core2_top.rtr
- G:/orca/p129/EdRV32-FPGA/cpu2_core2/device_map/edrv32_fpga_probe_cpu2_core2_top.dmr
- G:/orca/p129/EdRV32-FPGA/cpu2_core2/place_route/edrv32_fpga_probe_cpu2_core2_top.prr
- G:/orca/p129/EdRV32-FPGA/cpu2_core2/synthesize/edrv32_fpga_probe_cpu2_core2_top_controlsets.txt
- G:/orca/p129/EdRV32-FPGA/cpu2_core2/run_core2.log
- Zbb W2工程：G:/orca/p129z/EdRV32-FPGA/cpu2_core2
- 命令：pds_shell.exe -file G:/orca/p129z/EdRV32-FPGA/cpu2_core2/run_core2.tcl -work_dir G:/orca/p129z/EdRV32-FPGA/cpu2_core2 -project_name cpu2_core2，PDS bin加入PATH，PowerShell后台运行，每行加ISO时间戳写入run_core2.log。
- G:/orca/p129z/EdRV32-FPGA/cpu2_core2/report_timing/edrv32_fpga_probe_cpu2_core2_top.rtr
- G:/orca/p129z/EdRV32-FPGA/cpu2_core2/device_map/edrv32_fpga_probe_cpu2_core2_top.dmr
- G:/orca/p129z/EdRV32-FPGA/cpu2_core2/place_route/edrv32_fpga_probe_cpu2_core2_top.prr
- G:/orca/p129z/EdRV32-FPGA/cpu2_core2/synthesize/edrv32_fpga_probe_cpu2_core2_top_controlsets.txt
- G:/orca/p129z/EdRV32-FPGA/cpu2_core2/run_core2.log
- 正式 W1工程：G:/orca/p129/EdRV32-FPGA/cpu2_core1
- 命令：pds_shell.exe -file G:/orca/p129/EdRV32-FPGA/cpu2_core1/run_core1.tcl -work_dir G:/orca/p129/EdRV32-FPGA/cpu2_core1 -project_name cpu2_core1，PDS bin加入PATH，PowerShell后台运行，每行加ISO时间戳写入run_core1.log。
- G:/orca/p129/EdRV32-FPGA/cpu2_core1/report_timing/edrv32_fpga_probe_cpu2_core1_top.rtr
- G:/orca/p129/EdRV32-FPGA/cpu2_core1/device_map/edrv32_fpga_probe_cpu2_core1_top.dmr
- G:/orca/p129/EdRV32-FPGA/cpu2_core1/place_route/edrv32_fpga_probe_cpu2_core1_top.prr
- G:/orca/p129/EdRV32-FPGA/cpu2_core1/synthesize/edrv32_fpga_probe_cpu2_core1_top_controlsets.txt
- G:/orca/p129/EdRV32-FPGA/cpu2_core1/run_core1.log
- Zbb W1工程：G:/orca/p129z/EdRV32-FPGA/cpu2_core1
- 命令：pds_shell.exe -file G:/orca/p129z/EdRV32-FPGA/cpu2_core1/run_core1.tcl -work_dir G:/orca/p129z/EdRV32-FPGA/cpu2_core1 -project_name cpu2_core1，PDS bin加入PATH，PowerShell后台运行，每行加ISO时间戳写入run_core1.log。
- G:/orca/p129z/EdRV32-FPGA/cpu2_core1/report_timing/edrv32_fpga_probe_cpu2_core1_top.rtr
- G:/orca/p129z/EdRV32-FPGA/cpu2_core1/device_map/edrv32_fpga_probe_cpu2_core1_top.dmr
- G:/orca/p129z/EdRV32-FPGA/cpu2_core1/place_route/edrv32_fpga_probe_cpu2_core1_top.prr
- G:/orca/p129z/EdRV32-FPGA/cpu2_core1/synthesize/edrv32_fpga_probe_cpu2_core1_top_controlsets.txt
- G:/orca/p129z/EdRV32-FPGA/cpu2_core1/run_core1.log
