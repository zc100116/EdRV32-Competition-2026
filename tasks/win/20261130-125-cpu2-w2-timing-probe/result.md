# 卡 125 结果
- HEAD：d962c3c3b9b438c289953e755d68669aa2c43b3a；被测 RTL 最后提交 cf35a3d9e（含 F1 基表方向 a497b08d6）。
- 工具：PDS 2022.2-SP6.1 build 138931；PG2L200H-6 FBB676；顶层 edrv32_fpga_probe_cpu2_core2_top，ISSUE_WIDTH=2、FPU=NONE，clk_cpu2_core2 周期 6.061 ns。
- IP：从卡 124 G:/orca/p124/EdRV32-FPGA/cpu2_core2/ipcore 复制 10 种 IDF 与初始化文件，TAGE 使用 9 位地址、512 行 0000 初始化版本，未修改 IDF；按 fpga/ip/<名>.md 核对重新生成后的模块名、端口、位宽、深度与读延迟，均一致。
- RF 32×32、BTB 64×59 组合读；base 2048×2、base_train 4096×2、tage/tage_train 512×16、tag 512×19、dtag 512×20、lru 512×1、data64 2048×64 同步一拍读。均关闭输出寄存器，DRM 开读时钟使能，data64 开 8 位 byte enable，参数及端口原文见 ip_ports_options.txt。
- RF 为 8 实例，原生 DMR 为 u_rf0_a/b/c/d、u_rf1_a/b/c/d，各有 u_ip/u_ipm_distributed_sdpram_ip_lutram_cpu2_rf；每个列出 LUT 16、Distributed RAM 16、FF 0，证据见 rf_instances.txt。

## W2
- 已成功布通并完成 report_timing；165 MHz 约束未满足，未生成比特流。
- 原生关键数值如下，资源百分比与可用数见 resource_summary.txt，GPLL/PPLL 均 0。

| 指标 | 原生数值 |
|---|---:|
| WNS ns | -0.093 |
| TNS ns | -0.487 |
| WHS slow ns | 0.102 |
| WHS fast ns | 0.103 |
| THS slow ns | 0.000 |
| THS fast ns | 0.000 |
| Frequency MHz | 162.4959 |
| LUT | 8956 |
| FF | 6143 |
| DRM | 23.5 |
| APM | 4 |
| Distributed RAM | 363 |
| IO | 4 |
| CLMA | 2517 |
| CLMS | 866 |
| control sets | 110 |

- LUT 8956 ≤ 14000、FF 6143 ≤ 7000、DRM 23.5 ≤ 34、APM 4，均满足整核资源预算。详细 map 未取得 CLM/控制集总数，clm.txt 使用原生 P&R CLMA/CLMS 和综合控制集原文。
- em0_fwd_r、em1_fwd_r 均保留：[0] 至 [31] 各有带 PAP_PRESERVE="TRUE" 的独立 GTP_DFF_E 实例，em0_res_r、em1_res_r 另有独立寄存器实例，见 fwd_preservation.txt。
- 最差 10 条 setup 如下，完整 200 条列表、20 条逐级明细和 20 条 hold 明细见 artifacts。

| # | 起点 → 终点 | 裕量 ns | 逻辑级数 |
|---|---|---:|---:|
| 1 | `u_core/g_dual.u_backend/rf_bank_r[30]/opit_0_inv_L6Q_perm/CLK` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k_inv/ADB[12]` | -0.093 | 7 |
| 2 | `u_core/g_dual.u_backend/rf_bank_r[30]/opit_0_inv_L6Q_perm/CLK` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k_inv/ADB[13]` | -0.085 | 7 |
| 3 | `u_core/g_dual.u_backend/em0_fwd_r[4]/opit_0_L6Q_perm/CLK` → `u_core/g_dual.u_backend/redir_pc_r[19]/opit_0_L6Q_perm/I1` | -0.065 | 9 |
| 4 | `u_core/g_dual.u_backend/rf_bank_r[30]/opit_0_inv_L6Q_perm/CLK` → `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k_inv/CEB` | -0.061 | 7 |
| 5 | `u_core/g_dual.u_backend/em0_fwd_r[4]/opit_0_L6Q_perm/CLK` → `u_core/g_dual.u_backend/redir_pc_r[28]/opit_0_L6Q_perm/I3` | -0.057 | 9 |
| 6 | `u_core/g_dual.u_backend/rf_bank_r[30]/opit_0_inv_L6Q_perm/CLK` → `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k_inv/ADB[12]` | -0.043 | 7 |
| 7 | `u_core/g_dual.u_backend/rf_bank_r[30]/opit_0_inv_L6Q_perm/CLK` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k_inv/CEB` | -0.042 | 7 |
| 8 | `u_core/g_dual.u_backend/rf_bank_r[30]/opit_0_inv_L6Q_perm/CLK` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k_inv/ADB[12]` | -0.023 | 7 |
| 9 | `u_core/g_dual.u_backend/em0_fwd_r[4]/opit_0_L6Q_perm/CLK` → `u_core/g_dual.u_backend/redir_valid_r/opit_0_inv_L6Q_perm/I3` | -0.010 | 9 |
| 10 | `u_core/g_dual.u_backend/em0_fwd_r[4]/opit_0_L6Q_perm/CLK` → `u_core/g_dual.u_backend/redir_pc_r[31]/opit_0_L6Q_perm/I2` | -0.008 | 9 |

- 各阶段用时采用原生 Action Real time，完整见 stages.tsv；IP 生成整体原生用时未取得，保留 BEGIN/END 时间戳。

```text
2026-12-01T02:23:54.0418680+08:00 Action compile: Real time elapsed is 0h:0m:8s
2026-12-01T02:24:29.9843788+08:00 Action synthesize: Real time elapsed is 0h:0m:36s
2026-12-01T02:24:43.0646529+08:00 Action dev_map: Real time elapsed is 0h:0m:14s
2026-12-01T02:27:20.2298966+08:00 Action pnr: Real time elapsed is 0h:2m:38s
2026-12-01T02:27:41.1435772+08:00 Action report_timing: Real time elapsed is 0h:0m:21s
```

### 最差 200 条 setup 分组
按去掉末级寄存器位号后的起点/终点配对，共 60 类、200 条；这是对原生路径的计数统计。去掉 /opit_.../引脚后缀及末尾位号，保留数组寄存器的上级索引（如 hpm_count_r[3]）、模块和 RAM 实例索引。RAM/非寄存器端点使用原生实例名，不推断逻辑寄存器。原生 pin 名仍在 setup_top200.txt，分组见 setup_top200_groups.tsv。

| 起点 → 终点（去位号） | 条数 | 最差裕量 ns |
|---|---:|---:|
| `u_core/g_dual.u_backend/rf_bank_r` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k_inv` | 7 | -0.093 |
| `u_core/g_dual.u_backend/em0_fwd_r` → `u_core/g_dual.u_backend/redir_pc_r` | 21 | -0.065 |
| `u_core/g_dual.u_backend/rf_bank_r` → `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k_inv` | 7 | -0.061 |
| `u_core/g_dual.u_backend/rf_bank_r` → `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k_inv` | 3 | -0.043 |
| `u_core/g_dual.u_backend/rf_bank_r` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k_inv` | 6 | -0.042 |
| `u_core/g_dual.u_backend/em0_fwd_r` → `u_core/g_dual.u_backend/redir_valid_r` | 1 | -0.010 |
| `u_core/g_dual.u_backend/mw1_valid_r` → `u_core/g_dual.u_backend/u_csr/hpm_count_r[3]` | 10 | 0.006 |
| `u_core/g_dual.u_backend/rf_bank_r` → `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k` | 4 | 0.008 |
| `u_core/g_dual.u_backend/rf_bank_r` → `u_core/u_dcache/u_lru/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_lru/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` | 1 | 0.028 |
| `u_core/g_dual.u_backend/em0_fwd_r` → `u_core/g_dual.u_backend/em1_valid_r` | 1 | 0.034 |
| `u_core/g_dual.u_backend/rf_bank_r` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k` | 5 | 0.044 |
| `u_core/u_cache_ctrl/maint_size_o` → `u_core/u_dcache/maint_count_r` | 2 | 0.063 |
| `u_core/g_dual.u_backend/de0_sel2_r_reg` → `u_core/g_dual.u_backend/em0_done_r` | 2 | 0.076 |
| `u_core/g_dual.u_backend/em0_fwd_r` → `u_core/g_dual.u_backend/em0_valid_r` | 1 | 0.078 |
| `u_core/g_dual.u_backend/de0_sel2_r_reg` → `u_core/u_dcache/N137_7/gateop_perm` | 1 | 0.090 |
| `u_core/g_dual.u_backend/rf_bank_r` → `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k_inv` | 2 | 0.092 |
| `u_core/g_dual.u_backend/em0_fwd_r` → `u_core/g_dual.u_backend/bpu_mispredict_r` | 1 | 0.097 |
| `u_core/g_dual.u_backend/de0_op1_r` → `u_core/g_dual.u_backend/em0_res_r` | 2 | 0.101 |
| `u_core/g_dual.u_backend/em0_done_r` → `u_core/g_dual.u_backend/de1_op2_r` | 7 | 0.107 |
| `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k_inv` → `u_core/g_dual.u_backend/em0_res_r` | 1 | 0.107 |
| `u_core/g_dual.u_backend/de0_sel2_r_reg` → `u_core/g_dual.u_backend/em0_res_r` | 3 | 0.109 |
| `u_core/g_dual.u_backend/de0_sel2_r_reg` → `u_core/g_dual.u_backend/em_tval_r` | 23 | 0.127 |
| `u_core/g_dual.u_backend/rf_bank_r` → `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k` | 2 | 0.127 |
| `u_core/g_dual.u_backend/em0_done_r` → `u_core/g_dual.u_backend/de1_op1_r` | 2 | 0.128 |
| `u_core/g_dual.u_ib/h0_r` → `u_core/u_dcache/lk_addr_r` | 6 | 0.136 |
| `u_core/g_dual.u_ib/h1_r` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k` | 2 | 0.138 |
| `u_core/g_dual.u_ib/h1_r` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k_inv` | 2 | 0.154 |
| `u_core/g_dual.u_ib/h1_valid_r` → `u_core/g_dual.u_backend/de0_tval_r` | 5 | 0.159 |
| `u_core/g_dual.u_backend/de1_rd_r` → `u_core/g_dual.u_backend/de0_op2_r` | 1 | 0.171 |
| `u_core/g_dual.u_backend/rf_bank_r` → `u_core/u_dcache/g_way[1].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dtag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` | 3 | 0.173 |
| `u_core/g_dual.u_backend/de1_rd_r` → `u_core/g_dual.u_ib/meta1_r` | 10 | 0.177 |
| `u_core/g_dual.u_ib/h0_r` → `u_core/g_dual.u_backend/de1_op1_r` | 5 | 0.179 |
| `u_core/g_dual.u_ib/h0_r` → `u_core/g_dual.u_ib/meta0_r` | 13 | 0.180 |
| `u_core/g_dual.u_backend/de0_sel1_r_reg` → `u_core/g_dual.u_backend/em0_res_r` | 3 | 0.185 |
| `u_core/g_dual.u_backend/de1_sel2_r_reg` → `u_core/g_dual.u_backend/em1_res_r` | 1 | 0.186 |
| `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` → `u_core/g_dual.u_backend/em0_res_r` | 1 | 0.188 |
| `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k_inv` → `u_core/g_dual.u_backend/mw0_res_r` | 1 | 0.194 |
| `u_core/g_dual.u_backend/rf_bank_r` → `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` | 3 | 0.199 |
| `u_core/g_dual.u_backend/redir_valid_r` → `u_core/g_dual.u_backend/de0_sel1_r_reg` | 1 | 0.200 |
| `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` → `u_core/g_dual.u_backend/mw0_res_r` | 1 | 0.202 |
| `u_core/g_dual.u_backend/rf_bank_r` → `u_core/u_dcache/g_way[0].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dtag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` | 1 | 0.204 |
| `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k_inv` → `u_core/g_dual.u_backend/em0_res_r` | 1 | 0.211 |
| `u_core/u_dcache/g_way[0].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dtag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` → `u_core/u_dcache/fsm_rd_addr_r` | 2 | 0.211 |
| `u_core/g_dual.u_ib/h0_r` → `u_core/g_dual.u_backend/de0_op1_r` | 1 | 0.212 |
| `u_core/g_dual.u_backend/rf_bank_r` → `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k` | 1 | 0.219 |
| `u_core/u_frontend/f1_pc_r` → `u_core/u_icache/g_way[0].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_tag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` | 1 | 0.220 |
| `u_core/g_dual.u_backend/em0_fwd_r` → `u_core/g_dual.u_backend/em_tval_r` | 6 | 0.222 |
| `u_core/g_dual.u_backend/u_div/rd_r` → `u_core/g_dual.u_backend/de0_sel2_r_reg` | 1 | 0.224 |
| `u_core/u_frontend/f1_pc_r` → `u_core/u_frontend/u_tage/g_pred[0].u_bank0/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_tage/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` | 1 | 0.224 |
| `u_core/u_frontend/f1_pc_r` → `u_core/u_frontend/u_tage/g_pred[0].u_bank1/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_tage/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` | 1 | 0.224 |
| `u_core/g_dual.u_backend/rf_bank_r` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k_inv` | 1 | 0.228 |
| `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k` → `u_core/g_dual.u_backend/em0_res_r` | 1 | 0.231 |
| `u_core/g_dual.u_backend/em0_fwd_r` → `u_core/g_dual.u_backend/div_squash_r` | 1 | 0.234 |
| `u_core/g_dual.u_backend/em0_fwd_r` → `u_core/g_dual.u_backend/bpu_valid_r` | 1 | 0.235 |
| `u_core/g_dual.u_backend/em0_fwd_r` → `u_core/g_dual.u_backend/em_cause_r` | 2 | 0.236 |
| `u_core/u_frontend/u_tage/u_base1/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_base/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` → `u_core/u_frontend/u_tage/g_pred[0].u_bank1/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_tage/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k` | 1 | 0.242 |
| `u_core/g_dual.u_backend/rf_bank_r` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k` | 1 | 0.246 |
| `u_core/g_dual.u_ib/h1_r` → `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k_inv` | 1 | 0.248 |
| `u_core/g_dual.u_backend/redir_valid_r` → `u_core/g_dual.u_backend/de1_sel1_r_reg` | 1 | 0.249 |
| `u_core/u_frontend/f1_pc_r` → `u_core/u_frontend/pc_r` | 1 | 0.249 |

## 与卡 124 W2a 对比
原生摘录见 card124_comparison_source.txt。

| 指标 | 卡 124 W2a | 卡 125 W2 |
|---|---:|---:|
| WNS ns | -0.858 | -0.093 |
| TNS ns | -471.484 | -0.487 |
| WHS slow ns | 0.151 | 0.102 |
| WHS fast ns | 0.106 | 0.103 |
| THS slow ns | 0.000 | 0.000 |
| THS fast ns | 0.000 | 0.000 |
| Frequency MHz | 144.5296 | 162.4959 |
| LUT | 8842 | 8956 |
| FF | 6155 | 6143 |
| DRM | 23.5 | 23.5 |
| APM | 4 | 4 |
| Distributed RAM | 363 | 363 |
| IO | 4 | 4 |
| CLMA | 2528 | 2517 |
| CLMS | 829 | 866 |
| control sets | 110 | 110 |

## 与派卡前估算对比
Yosys 来自任务卡第 7 节，本卡 commit cf35a3d9e；各行不含子模块。PDS 的 backend2 包含 ALU/CSR/DIV/MUL/PMA/RF，frontend 包含 tage/PMA，独占资源未取得，保留原文口径并列，不用减法推算。

| 模块 | 本卡 Yosys LUT/FF | 本卡 PDS LUT/FF | 说明 |
|---|---:|---:|---|
| backend2 | 2816/1853 | 5527/2624 | PDS 含子模块 |
| alu（2 个，各） | 529/0 | u_alu0 421/0；u_alu1 370/0 | 分别列示 |
| csr | 1157/589 | 960/580 | u_csr |
| csr_check | 20/0 | 8/0 | u_csr_check |
| div | 716/384 | 622/385 | u_div |
| mul | 83/3 | 87/37 | APM 4 |
| cache_pma | 16/0 | backend/u_pma 5/0；frontend/u_pma 4/0 | 两个实例 |
| ib2 | 708/425 | 483/421 | g_dual.u_ib |
| frontend | 1161/820 | 1305/1120 | PDS 含 tage/PMA |
| tage | 433/371 | 315/332 | u_tage |
| dcache | 1787/830 | 1260/841 | u_dcache |
| icache | 208/124 | 95/130 | u_icache |
| cache_ctrl | 164/166 | 56/161 | u_cache_ctrl |
| 合计估算 / PDS u_core | 10343/5565 | 8726/5297 | PDS 原生层次行 |
| 顶层（含探针） | 未取得 | 8956/6143 | PDS 顶层行 |

CSR、csr_check、IB2、TAGE、D$、I$、cache_ctrl 的 LUT 低于估算，DIV 接近估算，MUL 的 FF 为 37 而估算为 3。backend2/frontend 的包含关系不同，不作独占资源增减判断。完整原生层次表见 resource_hier.txt。

## 问题与偏离
- 启动仍有已知 Flow-0048（RF IDF 格式不受支持）/Flow-0163（run_core2.tcl 第 4 行解析失败），按任务要求继续；随后 10 种 IP 生成均为 0 error(s), 0 warning(s)，后续阶段全部完成，未停止或重跑。错误原文保留在 run.log；RF 实例存在的证据见 rf_instances.txt。
- 布局后原文 `Worst slack is -84, TNS after placement is -906.` 已打印；按本轮指示不 ask，继续完成。最终 WNS -0.093 ns。
- 原生 Timing-4087/4086 提示 obs_o、rst_n_i、stim_i 无 IO 时序约束；编译有反馈 mux、constant probe loop 等警告，完整原生日志本地保留。未修改 RTL、约束、导入或流程脚本。
- 路径只选 sequential timing path，按原生裕量跨 slow/fast 排序；逐级明细保留实例/引脚、物理单元位置、增量延迟及 net fanout，独立逻辑 cell type 字段未取得，未推断。
- 未递归删除；worktree 和工程目录保留；未修改共享检出或卡 115、123、124 的文件。完整原生报告仅留本地。

## 本地路径
- worktree：G:/orca/p125/EdRV32-Competition-2026。
- 工程：G:/orca/p125/EdRV32-FPGA/cpu2_core2。
- 驱动：工程下 run_core2.tcl；命令：`pds_shell.exe -file G:/orca/p125/EdRV32-FPGA/cpu2_core2/run_core2.tcl -work_dir G:/orca/p125/EdRV32-FPGA/cpu2_core2 -project_name cpu2_core2`，PDS bin 加入 PATH，以 PowerShell 后台运行，每行加 ISO 时间戳写入 run_core2.log。
- 原生报告（以下相对工程）：report_timing/edrv32_fpga_probe_cpu2_core2_top.rtr；device_map/edrv32_fpga_probe_cpu2_core2_top.dmr；place_route/edrv32_fpga_probe_cpu2_core2_top.prr；synthesize/edrv32_fpga_probe_cpu2_core2_top_controlsets.txt；synthesize/edrv32_fpga_probe_cpu2_core2_top_syn.vm。
- 日志：工程下 run_core2.log、flow.log 和各阶段 run.log。
- 卡 124 对比报告：G:/orca/p124/EdRV32-FPGA/cpu2_core2 下对应原生报告。
