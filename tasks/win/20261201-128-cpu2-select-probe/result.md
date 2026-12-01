# 卡 127 结果
- HEAD：9329ca9b5a5cbe565fc166905a9f3dc65409e8bd；被测 RTL 最后提交 07a2c7d5f。
- PDS 2022.2-SP6.1 build 138931；PG2L200H-6 FBB676；FPU=NONE；clk_i 周期6.061 ns；W2/W1分别设置edrv32_probe 2/1。
- 两工程分别复制卡127对应工程的10种IDF与初始化文件，未改参数；按fpga/ip/<名>.md核对重新生成的模块名、端口、宽度、深度、读延迟均吻合。RF32×32、BTB64×59组合读；base2048×2、base_train4096×2、tage/tage_train512×16、tag512×19、dtag512×20、lru512×1、data64 2048×64同步一拍读；关闭输出寄存器，DRM开读时钟使能，data64开8位byte enable，参数/端口原文见各套ip_ports_options.txt。

## W2
- RF 8、dtag 4实例，与任务卡一致；原生层次证据见ip_instances.txt。
- 已成功布通并完成report_timing，未生成比特流；本次165 MHz约束未满足。

| 时序/资源指标 | 原生数值 |
|---|---:|
| WNS ns | -0.306 |
| TNS ns | -1.515 |
| WHS slow ns | 0.144 |
| WHS fast ns | 0.100 |
| THS slow ns | 0.000 |
| THS fast ns | 0.000 |
| Frequency MHz | 157.0598 |
| LUT | 8874 |
| FF | 6153 |
| DRM | 24.5 |
| APM | 4 |
| Distributed RAM | 363 |
| IO | 4 |
| CLMA | 2524 |
| CLMS | 824 |
| control sets | 113 |
| setup failing endpoints | 21 |
| hold slow failing endpoints | 0 |
| hold fast failing endpoints | 0 |

| 资源 | u_core | 总数（含探针） |
|---|---:|---:|
| LUT | 8643 | 8874 |
| FF | 5307 | 6153 |
| Distributed RAM | 363 | 363 |
| APM | 4 | 4 |
| DRM | 24.5 | 24.5 |
| CLMA | 未取得 | 2524 |
| CLMS | 未取得 | 824 |
资源使用率/可用数见resource_summary.txt，GPLL/PPLL均0；u_core的CLMA/CLMS未取得，不能以总数替代。CLM总数使用P&R原文，控制集使用综合原文，详细map未取得对应总数，见clm.txt。
按u_core比较资源目标，LUT/FF/DRM/APM均满足；W2目标为≤14k/≤7k/≤34/4，W1为≤9k/≤5k/≤30/4。

最差10条setup：

| # | 起点 → 终点 | 裕量 ns | 逻辑级数 |
|---|---|---:|---:|
| 1 | `u_core/g_dual.u_backend/em0_fwd_r[5]/opit_0_L6Q_perm/CLK` → `u_core/g_dual.u_backend/redir_valid_r/opit_0_inv_L6Q_perm/I4` | -0.306 | 11 |
| 2 | `u_core/g_dual.u_backend/de0_sel1_r_reg[1]/opit_0_inv_L6Q_perm/CLK` → `u_core/g_dual.u_backend/em0_res_r[31]/opit_0/D` | -0.280 | 7 |
| 3 | `u_core/g_dual.u_backend/de0_sel2_r_reg[2]/opit_0_inv_AQ_perm/CLK` → `u_core/g_dual.u_backend/em0_done_r/opit_0_L6Q_perm/I5` | -0.189 | 11 |
| 4 | `u_core/g_dual.u_backend/de0_sel2_r_reg[2]/opit_0_inv_AQ_perm/CLK` → `u_core/u_dcache/m_conflict_r/opit_0_inv_L6Q_perm/I4` | -0.184 | 11 |
| 5 | `u_core/g_dual.u_backend/em0_fwd_r[5]/opit_0_L6Q_perm/CLK` → `u_core/g_dual.u_backend/em0_valid_r/opit_0_inv_L6Q_perm/I4` | -0.074 | 11 |
| 6 | `u_core/g_dual.u_backend/em0_fwd_r[5]/opit_0_L6Q_perm/CLK` → `u_core/g_dual.u_backend/em_tval_r[11]/opit_0_L6Q_perm/I1` | -0.073 | 11 |
| 7 | `u_core/g_dual.u_backend/em0_fwd_r[5]/opit_0_L6Q_perm/CLK` → `u_core/g_dual.u_backend/em0_valid_r/opit_0_inv_L6Q_perm/I3` | -0.072 | 11 |
| 8 | `u_core/g_dual.u_backend/em0_fwd_r[5]/opit_0_L6Q_perm/CLK` → `u_core/g_dual.u_backend/em_tval_r[1]/opit_0_L6Q_perm/I1` | -0.049 | 11 |
| 9 | `u_core/g_dual.u_backend/de0_sel2_r_reg[2]/opit_0_inv_AQ_perm/CLK` → `u_core/g_dual.u_backend/em_tval_r[18]/opit_0_L6Q_perm/I4` | -0.044 | 11 |
| 10 | `u_core/g_dual.u_backend/em0_fwd_r[5]/opit_0_L6Q_perm/CLK` → `u_core/g_dual.u_backend/em_tval_r[7]/opit_0_L6Q_perm/I0` | -0.037 | 11 |

最差200条分组共45类、合计200条。下表只列最差15类，完整分组见setup_top200_groups.tsv；这是对原生路径的计数统计；去掉/opit_.../引脚与末级寄存器位号，保留数组/模块索引；RAM仅按逻辑实例名（/u_ip之前的包装实例）归类，不展开内部地址/数据分块或引脚；非寄存器端点保留原生实例名，不推断逻辑寄存器。

| 起点 → 终点（去位号） | 条数 | 最差裕量 ns |
|---|---:|---:|
| `u_core/g_dual.u_backend/em0_fwd_r` → `u_core/g_dual.u_backend/redir_valid_r` | 2 | -0.306 |
| `u_core/g_dual.u_backend/de0_sel1_r_reg` → `u_core/g_dual.u_backend/em0_res_r` | 2 | -0.280 |
| `u_core/g_dual.u_backend/de0_sel2_r_reg` → `u_core/g_dual.u_backend/em0_done_r` | 1 | -0.189 |
| `u_core/g_dual.u_backend/de0_sel2_r_reg` → `u_core/u_dcache/m_conflict_r` | 1 | -0.184 |
| `u_core/g_dual.u_backend/em0_fwd_r` → `u_core/g_dual.u_backend/em0_valid_r` | 3 | -0.074 |
| `u_core/g_dual.u_backend/em0_fwd_r` → `u_core/g_dual.u_backend/em_tval_r` | 26 | -0.073 |
| `u_core/g_dual.u_backend/de0_sel2_r_reg` → `u_core/g_dual.u_backend/em_tval_r` | 27 | -0.044 |
| `u_core/g_dual.u_backend/de0_sel1_r_reg` → `u_core/g_dual.u_backend/em0_fwd_r` | 1 | -0.035 |
| `u_core/g_dual.u_backend/em0_fwd_r` → `u_core/g_dual.u_backend/em_cause_r` | 4 | -0.031 |
| `u_core/g_dual.u_backend/em0_fwd_r` → `u_core/g_dual.u_backend/em1_valid_r` | 3 | -0.022 |
| `u_core/g_dual.u_backend/em0_fwd_r` → `u_core/g_dual.u_backend/redir_pc_r` | 15 | 0.006 |
| `u_core/u_dcache/maint_active_r` → `u_core/g_dual.u_backend/u_csr/hpm_count_r[1]` | 3 | 0.019 |
| `u_core/g_dual.u_ib/h1_r` → `u_core/u_dcache/g_way[0].u_data` | 25 | 0.030 |
| `u_core/g_dual.u_backend/em0_fwd_r` → `u_core/g_dual.u_backend/bpu_mispredict_r` | 1 | 0.037 |
| `u_core/u_dcache/maint_active_r` → `u_core/g_dual.u_backend/u_csr/instret_r` | 2 | 0.051 |

阶段用时为原生Action Real time，IP生成整体原生用时未取得，stages.tsv保留全部BEGIN/END时间戳：

```text
2026-12-01T13:13:39.8403036+08:00 Action compile: Real time elapsed is 0h:0m:8s
2026-12-01T13:14:16.2807528+08:00 Action synthesize: Real time elapsed is 0h:0m:37s
2026-12-01T13:14:29.5793399+08:00 Action dev_map: Real time elapsed is 0h:0m:14s
2026-12-01T13:17:32.5655634+08:00 Action pnr: Real time elapsed is 0h:3m:3s
2026-12-01T13:17:54.1395147+08:00 Action report_timing: Real time elapsed is 0h:0m:21s
```

### 与卡127对比
原生摘录见previous_comparison_source.txt，资源为顶层总数。

| 指标 | 卡127 | 本卡 |
|---|---:|---:|
| WNS ns | -0.201 | -0.306 |
| TNS ns | -3.280 | -1.515 |
| WHS slow ns | 0.144 | 0.144 |
| WHS fast ns | 0.101 | 0.100 |
| THS slow ns | 0.000 | 0.000 |
| THS fast ns | 0.000 | 0.000 |
| Frequency MHz | 159.6934 | 157.0598 |
| LUT | 9055 | 8874 |
| FF | 6153 | 6153 |
| DRM | 24.5 | 24.5 |
| APM | 4 | 4 |
| Distributed RAM | 363 | 363 |
| IO | 4 | 4 |
| CLMA | 2587 | 2524 |
| CLMS | 750 | 824 |
| control sets | 113 | 113 |
| setup failing endpoints | 47 | 21 |
| hold slow failing endpoints | 0 | 0 |
| hold fast failing endpoints | 0 | 0 |

## W1
- RF 2、dtag 2实例，与任务卡一致；原生层次证据见ip_instances.txt。
- 已成功布通并完成report_timing，未生成比特流；满足本次6.061 ns时钟约束。

| 时序/资源指标 | 原生数值 |
|---|---:|
| WNS ns | 0.082 |
| TNS ns | 0.000 |
| WHS slow ns | 0.144 |
| WHS fast ns | 0.101 |
| THS slow ns | 0.000 |
| THS fast ns | 0.000 |
| Frequency MHz | 167.2520 |
| LUT | 6936 |
| FF | 5607 |
| DRM | 23.5 |
| APM | 4 |
| Distributed RAM | 264 |
| IO | 4 |
| CLMA | 1984 |
| CLMS | 665 |
| control sets | 106 |
| setup failing endpoints | 0 |
| hold slow failing endpoints | 0 |
| hold fast failing endpoints | 0 |

| 资源 | u_core | 总数（含探针） |
|---|---:|---:|
| LUT | 6734 | 6936 |
| FF | 4761 | 5607 |
| Distributed RAM | 264 | 264 |
| APM | 4 | 4 |
| DRM | 23.5 | 23.5 |
| CLMA | 未取得 | 1984 |
| CLMS | 未取得 | 665 |
资源使用率/可用数见resource_summary.txt，GPLL/PPLL均0；u_core的CLMA/CLMS未取得，不能以总数替代。CLM总数使用P&R原文，控制集使用综合原文，详细map未取得对应总数，见clm.txt。
按u_core比较资源目标，LUT/FF/DRM/APM均满足；W2目标为≤14k/≤7k/≤34/4，W1为≤9k/≤5k/≤30/4。

最差10条setup：

| # | 起点 → 终点 | 裕量 ns | 逻辑级数 |
|---|---|---:|---:|
| 1 | `u_core/g_single.u_backend/mw_res_r[15]/opit_0_L6Q_perm/CLK` → `u_core/u_dcache/m_conflict_r/opit_0_inv_L6Q_perm/I3` | 0.082 | 9 |
| 2 | `u_core/u_cache_ctrl/maint_size_o[6]/opit_0/CLK` → `u_core/u_dcache/maint_count_r[8]/opit_0_L6Q_perm/I1` | 0.195 | 12 |
| 3 | `u_core/g_single.u_backend/mw_instr_r[12]/opit_0/CLK` → `u_core/g_single.u_backend/u_csr/cycle_r[60]/opit_0_inv_AQ_perm/CE` | 0.201 | 5 |
| 4 | `u_core/u_cache_ctrl/maint_size_o[6]/opit_0/CLK` → `u_core/u_dcache/maint_count_r[7]/opit_0_L6Q_perm/I4` | 0.229 | 12 |
| 5 | `u_core/g_single.u_backend/wb_valid_r/opit_0_inv_L6Q_perm/CLK` → `u_core/u_dcache/u_lru/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_lru/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/ADB[10]` | 0.241 | 7 |
| 6 | `u_core/u_dcache/g_way[1].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dtag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB` → `u_core/g_single.u_backend/em_res_r[14]/opit_0/D` | 0.242 | 6 |
| 7 | `u_core/g_single.u_backend/mw_instr_r[12]/opit_0/CLK` → `u_core/g_single.u_backend/u_csr/cycle_r[62]/opit_0_inv_AQ_perm/CE` | 0.244 | 5 |
| 8 | `u_core/u_dcache/g_way[1].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dtag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB` → `u_core/u_dcache/beat_r[2]/opit_0_L6Q_perm/CE` | 0.276 | 4 |
| 9 | `u_core/g_single.u_backend/mw_res_r[15]/opit_0_L6Q_perm/CLK` → `u_core/g_single.u_backend/em_done_r/opit_0_L6Q_perm/I1` | 0.281 | 9 |
| 10 | `u_core/u_cache_ctrl/maint_size_o[6]/opit_0/CLK` → `u_core/u_dcache/maint_count_r[5]/opit_0_L6Q_perm/I4` | 0.286 | 12 |

最差200条分组共64类、合计200条。下表只列最差15类，完整分组见setup_top200_groups.tsv；这是对原生路径的计数统计；去掉/opit_.../引脚与末级寄存器位号，保留数组/模块索引；RAM仅按逻辑实例名（/u_ip之前的包装实例）归类，不展开内部地址/数据分块或引脚；非寄存器端点保留原生实例名，不推断逻辑寄存器。

| 起点 → 终点（去位号） | 条数 | 最差裕量 ns |
|---|---:|---:|
| `u_core/g_single.u_backend/mw_res_r` → `u_core/u_dcache/m_conflict_r` | 1 | 0.082 |
| `u_core/u_cache_ctrl/maint_size_o` → `u_core/u_dcache/maint_count_r` | 8 | 0.195 |
| `u_core/g_single.u_backend/mw_instr_r` → `u_core/g_single.u_backend/u_csr/cycle_r` | 13 | 0.201 |
| `u_core/g_single.u_backend/wb_valid_r` → `u_core/u_dcache/u_lru` | 4 | 0.241 |
| `u_core/u_dcache/g_way[1].u_tag` → `u_core/g_single.u_backend/em_res_r` | 3 | 0.242 |
| `u_core/u_dcache/g_way[1].u_tag` → `u_core/u_dcache/beat_r` | 3 | 0.276 |
| `u_core/g_single.u_backend/mw_res_r` → `u_core/g_single.u_backend/em_done_r` | 2 | 0.281 |
| `u_core/u_dcache/state_r_reg` → `u_core/g_single.u_backend/u_csr/instret_r` | 13 | 0.287 |
| `u_core/u_dcache/g_way[0].u_data` → `u_core/g_single.u_backend/em_res_r` | 3 | 0.292 |
| `u_core/g_single.u_backend/de_sel_w1_r` → `u_core/g_single.u_backend/em_res_r` | 1 | 0.294 |
| `u_core/g_single.u_backend/de_instr_r` → `u_core/g_single.u_backend/em_res_r` | 3 | 0.315 |
| `u_core/u_dcache/g_way[1].u_data` → `u_core/g_single.u_backend/em_res_r` | 5 | 0.338 |
| `u_core/u_dcache/g_way[0].u_data` → `u_core/g_single.u_backend/mw_res_r` | 2 | 0.340 |
| `u_core/u_frontend/f1_pc_r` → `u_core/u_frontend/pc_r` | 6 | 0.344 |
| `u_core/u_frontend/u_tage/c_prov_r` → `u_core/u_frontend/u_tage/g_train[0].u_ram` | 3 | 0.351 |

阶段用时为原生Action Real time，IP生成整体原生用时未取得，stages.tsv保留全部BEGIN/END时间戳：

```text
2026-12-01T13:13:39.3483538+08:00 Action compile: Real time elapsed is 0h:0m:8s
2026-12-01T13:14:10.5511072+08:00 Action synthesize: Real time elapsed is 0h:0m:32s
2026-12-01T13:14:23.8513883+08:00 Action dev_map: Real time elapsed is 0h:0m:14s
2026-12-01T13:16:44.1060482+08:00 Action pnr: Real time elapsed is 0h:2m:21s
2026-12-01T13:17:07.7003031+08:00 Action report_timing: Real time elapsed is 0h:0m:22s
```

### 与卡127对比
原生摘录见previous_comparison_source.txt，资源为顶层总数。

| 指标 | 卡127 | 本卡 |
|---|---:|---:|
| WNS ns | -0.161 | 0.082 |
| TNS ns | -1.474 | 0.000 |
| WHS slow ns | 0.148 | 0.144 |
| WHS fast ns | 0.102 | 0.101 |
| THS slow ns | 0.000 | 0.000 |
| THS fast ns | 0.000 | 0.000 |
| Frequency MHz | 160.7200 | 167.2520 |
| LUT | 7101 | 6936 |
| FF | 5621 | 5607 |
| DRM | 23.5 | 23.5 |
| APM | 4 | 4 |
| Distributed RAM | 264 | 264 |
| IO | 4 | 4 |
| CLMA | 1991 | 1984 |
| CLMS | 696 | 665 |
| control sets | 106 | 106 |
| setup failing endpoints | 29 | 0 |
| hold slow failing endpoints | 0 | 0 |
| hold fast failing endpoints | 0 | 0 |

## 卡127路径类别在本卡的结果
只统计对应配置的最差200条，没有出现写“不在最差200条”；这不代表路径不存在或已满足时序。RAM类别按D$数据/tag/LRU的原生IP路径识别；div.rd_r仅匹配除法器；de0_sel2_r匹配原生de0_sel2_r_reg。

| 配置 | 起点类别 → 终点类别 | 最差200条中条数 | 最差裕量 ns |
|---|---|---:|---:|
| W2 | `h0_r` → `D$ 数据 RAM` | 0 | 不在最差 200 条 |
| W2 | `h0_r` → `de0_eaddr_r` | 0 | 不在最差 200 条 |
| W2 | `h0_r` → `D$ tag RAM` | 0 | 不在最差 200 条 |
| W2 | `h0_r` → `D$ LRU RAM` | 0 | 不在最差 200 条 |
| W2 | `div.rd_r` → `de0_sel2_r` | 0 | 不在最差 200 条 |
| W2 | `D$ tag RAM` → `em0_res_r` | 2 | 0.087 |
| W2 | `de0_sel2_r` → `em0_res_r` | 0 | 不在最差 200 条 |
| W2 | `em1_fwd_r` → `em0_res_r` | 0 | 不在最差 200 条 |
| W2 | `em0_fwd_r` → `em1_valid_r` | 3 | -0.022 |
| W2 | `de0_sel2_r` → `m_conflict_r` | 1 | -0.184 |
| W1 | `mw_instr_r` → `全部终点` | 28 | 0.201 |

## 与派卡前估算对比
Yosys取任务卡第7节本卡列，各行不含子模块；PDS backend/backend2包含ALU、CSR、DIV、MUL、PMA、RF，frontend包含tage/PMA。独占值未取得，不通过减法推算；多个ALU/PMA实例按原生顺序分别列示。

| 模块 | W2 Yosys LUT/FF | W2 PDS LUT/FF | W1 Yosys LUT/FF | W1 PDS LUT/FF |
|---|---:|---:|---:|---:|
| backend/backend2 | 2921/1854 | 5431/2658 | 2068/1335 | 3591/2187 |
| alu（各） | 534/0 | 411/0；368/0 | — | 未取得 |
| csr | 1157/589 | 960/580 | 1157/589 | 898/580 |
| csr_check | 20/0 | 9/0 | 20/0 | 14/0 |
| div | 716/384 | 623/385 | 716/384 | 623/385 |
| mul | 147/69 | 119/69 | 147/69 | 85/37 |
| cache_pma（各） | 16/0 | 8/0；4/0 | 16/0 | 6/0；4/0 |
| ib/ib2 | 708/425 | 494/421 | 457/365 | 431/361 |
| frontend | 1161/820 | 1324/1121 | 1133/818 | 1329/1106 |
| tage | 433/371 | 301/331 | 433/371 | 303/319 |
| dcache | 1851/806 | 1250/816 | 1809/806 | 1241/816 |
| icache | 209/124 | 88/130 | 209/124 | 88/130 |
| cache_ctrl | 164/166 | 56/161 | 164/166 | 54/161 |
| 合计估算 / PDS u_core | 10587/5608 | 8643/5307 | 8345/5027 | 6734/4761 |
| 打平估算 | 10166/5178 | 未取得同口径值 | 7758/4650 | 未取得同口径值 |
W1的MUL分模块估算包含可被打平删除的低位输出；本卡PDS原值见表。D$、CSR、IB、TAGE、I$等LUT低于各自估算；backend/frontend包含关系不同，不据此判断独占资源增减。所有资源目标按u_core比较。

## 问题与偏离
- 两工程启动均有已知Flow-0048/Flow-0163，按任务卡继续；随后10种IP生成均为0 error(s), 0 warning(s)，综合/布局布线/时序阶段全部完成，未自行停止或重跑，错误原文见各套run.log。
- 两工程布局结果均已按任务卡打印并继续，原文见本地完整run_coreN.log。
- 原生Timing-4087/4086提示obs_o、rst_n_i、stim_i无IO时序约束，沿用探针原约束；编译警告和完整日志本地保留，未修改RTL、约束、导入或流程脚本。
- 仅选sequential timing path，setup/hold按原生裕量跨slow/fast排序；明细保留实例/引脚、物理位置、增量延迟与net fanout，独立逻辑cell type字段未取得，未推断。
- worktree与两工程均保留；未递归删除，共享检出和历史工程原生文件未改；完整原生报告仅留本地。整理脚本首次误调用卡127提取脚本，仅同内容重写卡127已提交的精简产物；已纠正到卡128路径，卡127 git status --short为空，未改变其已提交内容或原生报告。

## 本地路径
- worktree：G:/orca/p128/EdRV32-Competition-2026。
- W2工程：G:/orca/p128/EdRV32-FPGA/cpu2_core2；驱动run_core2.tcl设置edrv32_probe 2，PDS bin加入PATH，以PowerShell后台运行，每行加ISO时间戳写run_core2.log。
- W2命令：pds_shell.exe -file G:/orca/p128/EdRV32-FPGA/cpu2_core2/run_core2.tcl -work_dir G:/orca/p128/EdRV32-FPGA/cpu2_core2 -project_name cpu2_core2。
- G:/orca/p128/EdRV32-FPGA/cpu2_core2/report_timing/edrv32_fpga_probe_cpu2_core2_top.rtr
- G:/orca/p128/EdRV32-FPGA/cpu2_core2/device_map/edrv32_fpga_probe_cpu2_core2_top.dmr
- G:/orca/p128/EdRV32-FPGA/cpu2_core2/place_route/edrv32_fpga_probe_cpu2_core2_top.prr
- G:/orca/p128/EdRV32-FPGA/cpu2_core2/synthesize/edrv32_fpga_probe_cpu2_core2_top_controlsets.txt
- G:/orca/p128/EdRV32-FPGA/cpu2_core2/run_core2.log
- W1工程：G:/orca/p128/EdRV32-FPGA/cpu2_core1；驱动run_core1.tcl设置edrv32_probe 1，PDS bin加入PATH，以PowerShell后台运行，每行加ISO时间戳写run_core1.log。
- W1命令：pds_shell.exe -file G:/orca/p128/EdRV32-FPGA/cpu2_core1/run_core1.tcl -work_dir G:/orca/p128/EdRV32-FPGA/cpu2_core1 -project_name cpu2_core1。
- G:/orca/p128/EdRV32-FPGA/cpu2_core1/report_timing/edrv32_fpga_probe_cpu2_core1_top.rtr
- G:/orca/p128/EdRV32-FPGA/cpu2_core1/device_map/edrv32_fpga_probe_cpu2_core1_top.dmr
- G:/orca/p128/EdRV32-FPGA/cpu2_core1/place_route/edrv32_fpga_probe_cpu2_core1_top.prr
- G:/orca/p128/EdRV32-FPGA/cpu2_core1/synthesize/edrv32_fpga_probe_cpu2_core1_top_controlsets.txt
- G:/orca/p128/EdRV32-FPGA/cpu2_core1/run_core1.log
