# 卡 123 结果
- HEAD：19334e10d8ba6f20d3aee2a23324149b644bc48f（任务卡提交；被测 RTL 最后提交 6f2895664）。
- 工具：PDS 2022.2-SP6.1 build 138931；PG2L200H-6 FBB676；顶层 edrv32_fpga_probe_cpu2_core1_top；时钟 clk_cpu2_core1，周期 6.061 ns。
- IP：复制卡 115 `G:/orca/p115/EdRV32-FPGA/cpu2_core1/ipcore` 的 10 种 .idf 与所需初始化文件；逐项按本卡 fpga/ip/<名>.md 核对。源 TAGE 的 WR_ADDR_WIDTH/RD_ADDR_WIDTH 为 8，与说明不符；经协调者授权，仅本工程副本改为 9，生成 512 行 0000 的 ip_ram_cpu2_tage.dat，IDF INIT_FILE 指向该文件，源工程不动。其余 9 种选项吻合。
- 10 种 IP 重新生成均为 0 error(s), 0 warning(s)。生成模块名、端口、位宽、深度和读延迟吻合：RF 32×32、BTB 64×59 组合读；base 2048×2、base_train 4096×2、tage/tage_train 512×16、tag 512×19、dtag 512×20、lru 512×1、data64 2048×64 同步一拍读，均无输出寄存器，DRM 开读时钟使能，data64 开 8 位 byte enable。端口及参数原文见 artifacts/ip_ports_options.txt。

## W1 重写版
- 已成功布通并完成 report_timing；未生成比特流。165 MHz 约束未满足。
- Slow setup WNS/TNS：-0.283/-1.850 ns；slow hold WHS/THS：0.108/0.000 ns；fast hold WHS/THS：0.100/0.000 ns。原生 Estimated Frequency 157.6293 MHz，Estimated Period 6.3440 ns。
- Device map：LUT 7905（5%）、FF 6321（2%）、DRM 27.5（7%）、APM 4（1%）、分布式 RAM 291（1%）、IO 4（1%）；GPLL/PPLL 均 0。LUT 达到任务卡 ≤9k 目标。
- P&R CLMA 2182（8%）、CLMS 773（8%）；综合 Number of unique control sets : 115。详细 map 报告未取得 CLM/控制集总数，采用原生 P&R/综合报告原文。P&R 另列 CLMA LUT 6489、CLMS LUT 2372；不将此物理占用口径与 map LUT 混同。
- 最差 10 条 setup 如下，按裕量排序，保留报告起止引脚名；完整 200 条见 setup_top200.txt。

| # | 起点 → 终点 | 裕量 ns | 逻辑级数 |
|---|---|---:|---:|
| 1 | `u_core/u_backend/u_mul/N18/gopapm/CLK` → `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k/CEB` | -0.283 | 10 |
| 2 | `u_core/u_backend/u_mul/N18/gopapm/CLK` → `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k/CEB` | -0.207 | 10 |
| 3 | `u_core/u_backend/u_mul/N18/gopapm/CLK` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k/CEB` | -0.161 | 10 |
| 4 | `u_core/u_backend/u_mul/N18/gopapm/CLK` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k_inv/CEB` | -0.136 | 10 |
| 5 | `u_core/u_backend/u_mul/N18/gopapm/CLK` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k_inv/ADB[13]` | -0.136 | 10 |
| 6 | `u_core/u_backend/u_mul/N18/gopapm/CLK` → `u_core/u_dcache/lk_addr_r[30]/opit_0_L6Q_perm/I5` | -0.097 | 9 |
| 7 | `u_core/u_dcache/state_r_reg[12]/opit_0_inv_L6Q_perm/CLK` → `u_core/u_backend/u_div/magnitude_a_r[0]/opit_0_L6Q_perm/CE` | -0.090 | 7 |
| 8 | `u_core/u_dcache/state_r_reg[12]/opit_0_inv_L6Q_perm/CLK` → `u_core/u_backend/u_div/src1_r[1]/opit_0_L6Q_perm/CE` | -0.090 | 7 |
| 9 | `u_core/u_backend/u_mul/N18/gopapm/CLK` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k/ADB[13]` | -0.089 | 10 |
| 10 | `u_core/u_backend/u_mul/N18/gopapm/CLK` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k_inv/ADB[13]` | -0.081 | 10 |

- 各阶段原生 Action Real time：compile 0h:0m:8s、synthesize 0h:0m:33s、dev_map 0h:0m:14s、pnr 0h:2m:57s、report_timing 0h:0m:22s。IP 生成原生阶段用时未取得；时间戳 BEGIN/END 为 23:16:39.2152537 至 23:17:41.2380071，详见 stages.tsv（时间戳差另列，不代替原生 Action 用时）。

## 与卡 115 第 2 轮 W1 对比
使用卡 115 留存本地原生报告，摘录见 card115_comparison_source.txt。

| 指标 | 卡 115 第 2 轮 W1 | 卡 123 W1 |
|---|---:|---:|
| WNS ns | -2.947 | -0.283 |
| Estimated Frequency MHz | 111.0124 | 157.6293 |
| LUT（map） | 12862 | 7905 |
| FF（map） | 7933 | 6321 |
| DRM | 30.5 | 27.5 |
| APM | 4 | 4 |
| CLMA | 3540 | 2182 |
| CLMS | 1162 | 773 |

## 与派卡前估算对比
Yosys 为任务卡第 7 节估算，PDS 为 device_map 原文包含子层次的数值。层次口径不同：PDS backend 包含 csr/div/mul，frontend 包含 tage；未用减法构造报告不存在的独占资源。

| 模块 | Yosys LUT/FF | PDS 层次 LUT/FF |
|---|---:|---:|
| backend | 1833/1442 | 4158/2600（含 csr/div/mul） |
| csr | 1508/869 | 2031/864 |
| dcache | 1786/831 | 1252/843 |
| frontend | 1751/1314 | 2160/1741（含 tage） |
| tage | 726/589 | 519/487 |
| div | 712/384 | 619/385 |
| icache | 198/124 | 80/130 |
| cache_ctrl | 164/166 | 55/161 |
| mul | 83/3 | 85/37 |
| 任务卡合计估算 / PDS u_core | 约8800/约5720 | 7705/5475 |
| 顶层（含探针） | 未取得 | 7905/6321 |

## 问题与偏离
- TAGE IDF 修正已获协调者授权，详见 IP 节；未修改 RTL、约束、导入或流程脚本。
- 时序报告保留 slow/fast setup/hold 原文；setup 取最差 200 条，hold 取最差 20 条（按原生裕量排序）。逐级明细原生列提供物理单元位置、实例/引脚、增量延迟及 net fanout；独立的逻辑 cell type 字段未取得，未推断。
- 原生 Timing-4087/4086 提示 obs_o、rst_n_i、stim_i 无 IO 时序约束，按探针现有约束执行；无阶段错误，不自行修改约束。
- 无递归删除，卡 115 工程未修改；原生报告完整文件仅保留本地。

## 本地路径
- 工程：G:/orca/p123/EdRV32-FPGA/cpu2_core1
- 驱动：工程下 run_core1.tcl；执行：`pds_shell.exe -file G:/orca/p123/EdRV32-FPGA/cpu2_core1/run_core1.tcl -work_dir G:/orca/p123/EdRV32-FPGA/cpu2_core1 -project_name cpu2_core1`（PDS bin 加入 PATH，PowerShell 每行加 ISO 时间戳写日志）。
- 日志：工程下 run_core1.log、flow.log、各阶段 run.log。
- 原生时序：report_timing/edrv32_fpga_probe_cpu2_core1_top.rtr（相对于工程，下同）。
- 原生资源/层次：device_map/edrv32_fpga_probe_cpu2_core1_top.dmr；CLM：place_route/edrv32_fpga_probe_cpu2_core1_top.prr；控制集：synthesize/edrv32_fpga_probe_cpu2_core1_top_controlsets.txt。
- 卡 115 对比报告：G:/orca/p115/EdRV32-FPGA/cpu2_core1 下 device_map/*.dmr、place_route/*.rtr 和 *.prr。
