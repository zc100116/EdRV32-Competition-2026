# 卡 123 第 2 轮结果
- HEAD：e8a5e875681d69fa6be3b81072b5a5fe0a58a8d8；被测 RTL 提交 65473c199。
- 工具：PDS 2022.2-SP6.1 build 138931；PG2L200H-6 FBB676；顶层 edrv32_fpga_probe_cpu2_core1_top；clk_cpu2_core1 周期 6.061 ns。
- IP：从第 1 轮 G:/orca/p123/EdRV32-FPGA/cpu2_core1/ipcore 复制 10 种 IDF 和初始化文件，TAGE 使用已修正的 9 位地址、512 行 0000 初始化版本；本轮未修改 IDF。按本卡 fpga/ip/<名>.md 核对选项，重新生成的 10 种 IP 均为 0 error(s), 0 warning(s)，模块名、端口、位宽、深度和读延迟吻合，原文见 ip_ports_options.txt。
- RF 32×32、BTB 64×59 组合读；base 2048×2、base_train 4096×2、tage/tage_train 512×16、tag 512×19、dtag 512×20、lru 512×1、data64 2048×64 同步一拍读。均无输出寄存器，DRM 开读时钟使能，data64 开 8 位 byte enable。

## W1 重写版
- 已成功布通并完成 report_timing，未生成比特流；165 MHz 约束未满足。
- Slow setup WNS/TNS：-0.104/-0.365 ns；slow hold WHS/THS：0.086/0.000 ns；fast hold WHS/THS：0.060/0.000 ns。原生 Estimated Frequency 162.2060 MHz，Estimated Period 6.1650 ns。
- Map LUT 7783（5%）、FF 6321（2%）、DRM 27.5（7%）、APM 4（1%）、分布式 RAM 291（1%）、IO 4（1%）；GPLL/PPLL 均 0。LUT 达到任务卡 ≤9k 目标。
- P&R CLMA 2269（8%）、CLMS 632（7%）；综合 Number of unique control sets : 115。详细 map 未取得 CLM/控制集总数，使用 P&R/综合原文，见 clm.txt。
- 最差 10 条 setup 如下；最差路径为 CSR HPM 计数器通路。完整 200 条列表及 20 条逐级明细见 artifacts。

| # | 起点 → 终点 | 裕量 ns | 逻辑级数 |
|---|---|---:|---:|
| 1 | `u_core/u_backend/u_csr/hpm_count_r[5][15]/opit_0_inv_L6Q_perm/CLK` → `u_core/u_backend/u_csr/hpm_count_r[6][47]/opit_0_inv_L6Q_perm/I2` | -0.104 | 6 |
| 2 | `u_core/u_backend/u_csr/hpm_count_r[5][15]/opit_0_inv_L6Q_perm/CLK` → `u_core/u_backend/u_csr/hpm_count_r[4][15]/opit_0_inv_L6Q_perm/I5` | -0.064 | 6 |
| 3 | `u_core/u_backend/mw_instr_r[22]/opit_0/CLK` → `u_core/u_backend/u_csr/hpm_count_r[4][6]/opit_0_inv_L6Q_perm/I4` | -0.057 | 6 |
| 4 | `u_core/u_backend/u_csr/hpm_count_r[5][15]/opit_0_inv_L6Q_perm/CLK` → `u_core/u_backend/u_csr/hpm_count_r[6][15]/opit_0_inv_L6Q_perm/I4` | -0.056 | 6 |
| 5 | `u_core/u_backend/u_csr/hpm_count_r[5][15]/opit_0_inv_L6Q_perm/CLK` → `u_core/u_backend/u_csr/hpm_count_r[0][47]/opit_0_inv_L6Q_perm/I3` | -0.044 | 6 |
| 6 | `u_core/u_backend/u_csr/hpm_count_r[5][15]/opit_0_inv_L6Q_perm/CLK` → `u_core/u_backend/u_csr/hpm_count_r[0][15]/opit_0_inv_L6Q_perm/I3` | -0.040 | 6 |
| 7 | `u_core/u_backend/u_csr/hpm_count_r[5][15]/opit_0_inv_L6Q_perm/CLK` → `u_core/u_backend/u_csr/hpm_count_r[4][47]/opit_0_inv_L6Q_perm/I2` | 0.004 | 6 |
| 8 | `u_core/u_backend/u_csr/hpm_count_r[5][15]/opit_0_inv_L6Q_perm/CLK` → `u_core/u_backend/u_csr/hpm_count_r[2][47]/opit_0_inv_L6Q_perm/I5` | 0.027 | 6 |
| 9 | `u_core/u_frontend/head_instr_r[4]/opit_0_L7Q_perm/CLK` → `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/ADB[13]` | 0.045 | 9 |
| 10 | `u_core/u_frontend/f1_pc_r[7]/opit_0_AQ_perm/CLK` → `u_core/u_frontend/ras_r[0][15]/opit_0_L6QL5Q_perm/CE` | 0.050 | 7 |

- 各阶段原生 Action Real time：compile 0h:0m:9s、synthesize 0h:0m:36s、dev_map 0h:0m:16s、pnr 0h:3m:50s、report_timing 0h:0m:24s。IP 生成原生阶段用时未取得，BEGIN/END 日志时间为 23:28:57.6761893 至 23:30:06.4422864；stages.tsv 另列时间戳差和原生 Action 用时。

## 与第 1 轮对比
原文摘录见 round1_comparison_source.txt。

| 指标 | 第 1 轮 | 第 2 轮 |
|---|---:|---:|
| WNS ns | -0.283 | -0.104 |
| TNS ns | -1.850 | -0.365 |
| Estimated Frequency MHz | 157.6293 | 162.2060 |
| LUT（map） | 7905 | 7783 |
| FF（map） | 6321 | 6321 |
| DRM | 27.5 | 27.5 |
| APM | 4 | 4 |
| CLMA | 2182 | 2269 |
| CLMS | 773 | 632 |
| 控制集 | 115 | 115 |

## 与卡 115 第 2 轮 W1 对比
原文摘录见 card115_comparison_source.txt。

| 指标 | 卡 115 第 2 轮 W1 | 卡 123 第 2 轮 W1 |
|---|---:|---:|
| WNS ns | -2.947 | -0.104 |
| Estimated Frequency MHz | 111.0124 | 162.2060 |
| LUT（map） | 12862 | 7783 |
| FF（map） | 7933 | 6321 |
| DRM | 30.5 | 27.5 |
| APM | 4 | 4 |
| CLMA | 3540 | 2269 |
| CLMS | 1162 | 632 |

## 与派卡前估算对比
Yosys 数字来自任务卡第 7 节；PDS 为 device_map 层次原文，backend 包含 csr/div/mul，frontend 包含 tage，未用减法推算独占资源。

| 模块 | Yosys LUT/FF | PDS 层次 LUT/FF |
|---|---:|---:|
| backend | 1833/1442 | 4189/2600（含 csr/div/mul） |
| csr | 1508/869 | 1998/863 |
| dcache | 1786/831 | 1215/843 |
| frontend | 1751/1314 | 2043/1741（含 tage） |
| tage | 726/589 | 518/487 |
| div | 712/384 | 621/385 |
| icache | 198/124 | 80/130 |
| cache_ctrl | 164/166 | 56/161 |
| mul | 83/3 | 85/37 |
| 任务卡合计估算 / PDS u_core | 约8800/约5720 | 7583/5475 |
| 顶层（含探针） | 未取得 | 7783/6321 |

## 问题与偏离
- 两轮日志启动时均出现相同的 `Flow-0048: The format of file {.../ip_lutram_cpu2_rf/ip_lutram_cpu2_rf.idf} is not supported` 和 `Flow-0163: Failed to parse file .../run_core1.tcl at line 4`。本轮发现后已 ask，协调者允许只读检查并继续监控，不停止、不重跑；随后 IP 生成、综合、布局布线与 report_timing 均完成，未出现后续阶段失败。两轮错误原文分别见 run.log、round1_comparison_source.txt。
- 第 1 轮原生 DMR 第 328、331 行确有两个 `u_ipm_distributed_sdpram_ip_lutram_cpu2_rf` 层次实例，各列 LUT 16、FF 0、Distributed RAM 16。证据摘录见 round1_comparison_source.txt；本轮 RF 子实例同样见 resource_hier.txt。该核对证明原生层次报告中存在 RF IP 实例；未对启动错误根因作推断。
- 原生 Timing-4087/4086 提示 obs_o、rst_n_i、stim_i 无 IO 时序约束，沿用现有探针约束，未修改 RTL、约束、导入脚本或流程脚本。
- 路径只选 sequential timing path，setup/hold 分别按原生裕量跨 slow/fast corner 排序；原生明细提供物理单元位置、实例/引脚、增量延迟和 net fanout，独立逻辑 cell type 字段未取得，未推断。
- 未递归删除；第 1 轮工程与卡 115 工程均未修改。完整原生报告仅保留本地。

## 本地路径
- 工程：G:/orca/p123b/EdRV32-FPGA/cpu2_core1。
- 驱动：工程下 run_core1.tcl；命令：`pds_shell.exe -file G:/orca/p123b/EdRV32-FPGA/cpu2_core1/run_core1.tcl -work_dir G:/orca/p123b/EdRV32-FPGA/cpu2_core1 -project_name cpu2_core1`，PDS bin 加入 PATH，以 PowerShell 后台运行，每行加 ISO 时间戳写入 run_core1.log。
- 原生报告（以下相对工程）：report_timing/edrv32_fpga_probe_cpu2_core1_top.rtr；device_map/edrv32_fpga_probe_cpu2_core1_top.dmr；place_route/edrv32_fpga_probe_cpu2_core1_top.prr；synthesize/edrv32_fpga_probe_cpu2_core1_top_controlsets.txt。
- 日志：工程下 run_core1.log、flow.log 和各阶段 run.log。
- 第 1 轮与卡 115 原生报告：G:/orca/p123/EdRV32-FPGA/cpu2_core1、G:/orca/p115/EdRV32-FPGA/cpu2_core1 下对应原生报告。
