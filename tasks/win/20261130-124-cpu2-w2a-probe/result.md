# 卡 124 结果
- HEAD：46406d9bb7c7ad55f4a813c924c7785b539bb027；被测 RTL 最后提交 02969a9a6（含 D$ 修复 ecff66e86）。
- PDS 2022.2-SP6.1 build 138931；PG2L200H-6 FBB676；顶层 edrv32_fpga_probe_cpu2_core2_top；ISSUE_WIDTH=2、FPU=NONE；clk_cpu2_core2 周期 6.061 ns。
- IP：从卡 123 第 5 轮 G:/orca/p123e/EdRV32-FPGA/cpu2_core1/ipcore 复制 10 种 IDF 及初始化文件，TAGE 使用 9 位地址、512 行 0000 初始化版本；未修改 IDF。按 fpga/ip/<名>.md 核对生成后模块名、端口、宽度、深度、读延迟，均一致。
- RF 32×32、BTB 64×59 组合读；base 2048×2、base_train 4096×2、tage/tage_train 512×16、tag 512×19、dtag 512×20、lru 512×1、data64 2048×64 同步一拍读。均关闭输出寄存器，DRM 开读时钟使能，data64 开 8 位 byte enable，参数及端口原文见 ip_ports_options.txt。
- RF 实例数为 8，原生 DMR 中为 u_rf0_a/b/c/d、u_rf1_a/b/c/d，每个下有 u_ip/u_ipm_distributed_sdpram_ip_lutram_cpu2_rf，见 rf_instances.txt；每个列出 LUT 16、Distributed RAM 16、FF 0。

## W2a
- 已成功布通并完成 report_timing；165 MHz 约束未满足，未生成比特流。
- 原生时序与资源关键数值如下；详细使用率与可用数见 resource_summary.txt。GPLL/PPLL 均 0；WHS 分 slow/fast corner 列示。

| 指标 | 原生数值 |
|---|---:|
| WNS ns | -0.858 |
| TNS ns | -471.484 |
| WHS slow ns | 0.151 |
| WHS fast ns | 0.106 |
| THS slow ns | 0.000 |
| THS fast ns | 0.000 |
| Frequency MHz | 144.5296 |
| LUT | 8842 |
| FF | 6155 |
| DRM | 23.5 |
| APM | 4 |
| Distributed RAM | 363 |
| IO | 4 |
| CLMA | 2528 |
| CLMS | 829 |
| control sets | 110 |

- LUT 8842 ≤ 14000、FF 6155 ≤ 7000、DRM 23.5 ≤ 34、APM 4，均满足任务卡整核资源预算。详细 map 未取得 CLM/控制集总数，clm.txt 使用原生 P&R 的 CLMA/CLMS 与综合报告的控制集数。
- em0_fwd_r、em1_fwd_r 均保留：综合网表各有 [0] 至 [31] 的 GTP_DFF_E 实例，带 PAP_PRESERVE="TRUE"，em0_res_r、em1_res_r 另有独立寄存器实例；原文见 fwd_preservation.txt。
- 最差 10 条 setup 如下，完整 200 条列表、20 条逐级明细及 20 条 hold 明细见 artifacts。

| # | 起点 → 终点 | 裕量 ns | 逻辑级数 |
|---|---|---:|---:|
| 1 | `u_core/g_dual.u_backend/de1_sel1_r_reg[0]/opit_0_inv_L6Q_perm/CLK` → `u_core/g_dual.u_backend/redir_valid_r/opit_0_inv_L6QL5Q1_perm/I5` | -0.858 | 11 |
| 2 | `u_core/g_dual.u_backend/mw0_instr_r[29]/opit_0/CLK` → `u_core/g_dual.u_backend/u_csr/instret_r[57]/opit_0_inv_L6Q_perm/I4` | -0.838 | 21 |
| 3 | `u_core/g_dual.u_backend/de1_sel1_r_reg[0]/opit_0_inv_L6Q_perm/CLK` → `u_core/g_dual.u_backend/em1_valid_r/opit_0_inv_L6Q_perm/I2` | -0.807 | 11 |
| 4 | `u_core/g_dual.u_ib/h1_r[32]/opit_0_L6Q_perm/CLK` → `u_core/g_dual.u_ib/meta1_r[52]/opit_0/CE` | -0.802 | 7 |
| 5 | `u_core/g_dual.u_ib/h1_r[32]/opit_0_L6Q_perm/CLK` → `u_core/g_dual.u_ib/meta1_r[55]/opit_0/CE` | -0.791 | 7 |
| 6 | `u_core/g_dual.u_backend/mw0_instr_r[29]/opit_0/CLK` → `u_core/g_dual.u_backend/u_csr/hpm_count_r[3][63]/opit_0_inv_AQ_perm/CIN` | -0.786 | 13 |
| 7 | `u_core/g_dual.u_ib/h1_r[32]/opit_0_L6Q_perm/CLK` → `u_core/g_dual.u_ib/meta1_r[114]/opit_0/CE` | -0.781 | 7 |
| 8 | `u_core/g_dual.u_ib/h1_r[32]/opit_0_L6Q_perm/CLK` → `u_core/g_dual.u_ib/meta1_r[115]/opit_0/CE` | -0.781 | 7 |
| 9 | `u_core/g_dual.u_ib/h1_r[32]/opit_0_L6Q_perm/CLK` → `u_core/g_dual.u_ib/meta0_r[56]/opit_0_L6Q_perm/CE` | -0.772 | 7 |
| 10 | `u_core/g_dual.u_ib/h1_r[32]/opit_0_L6Q_perm/CLK` → `u_core/g_dual.u_ib/meta0_r[57]/opit_0_L6Q_perm/CE` | -0.772 | 7 |

- 各阶段用时采用原生 Action Real time，完整见 stages.tsv；IP 生成整体原生用时未取得，保留全部 BEGIN/END 时间戳。

```text
2026-12-01T01:55:15.9264895+08:00 Action compile: Real time elapsed is 0h:0m:7s
2026-12-01T01:55:53.7307547+08:00 Action synthesize: Real time elapsed is 0h:0m:38s
2026-12-01T01:56:07.1242371+08:00 Action dev_map: Real time elapsed is 0h:0m:14s
2026-12-01T01:59:07.9906962+08:00 Action pnr: Real time elapsed is 0h:3m:1s
2026-12-01T01:59:29.5533137+08:00 Action report_timing: Real time elapsed is 0h:0m:21s
```

## 与卡 123 第 5 轮 W1 对比
W1 原生摘录见 w1_comparison_source.txt。

| 指标 | 卡 123 第 5 轮 W1 | 本卡 W2a |
|---|---:|---:|
| WNS ns | 0.072 | -0.858 |
| TNS ns | 0.000 | -471.484 |
| WHS slow ns | 0.110 | 0.151 |
| WHS fast ns | 0.100 | 0.106 |
| THS slow ns | 0.000 | 0.000 |
| THS fast ns | 0.000 | 0.000 |
| Frequency MHz | 166.9728 | 144.5296 |
| LUT | 7081 | 8842 |
| FF | 5647 | 6155 |
| DRM | 23.5 | 23.5 |
| APM | 4 | 4 |
| Distributed RAM | 264 | 363 |
| IO | 4 | 4 |
| CLMA | 1926 | 2528 |
| CLMS | 701 | 829 |
| control sets | 103 | 110 |

## 与派卡前估算对比
Yosys 估算来自任务卡第 7 节。PDS 层次报告包含子模块：backend2 行包含 ALU、CSR、DIV、MUL、PMA、RF；frontend 行包含 tage/PMA。原生报告未提供其独占数，以下直接并列原文口径，不用减法构造。

| 第 7 节模块 | W2a Yosys LUT/FF | PDS 原生 LUT/FF | 口径 |
|---|---:|---:|---|
| backend2 | 2793/1853（不含子模块） | 5454/2637 | g_dual.u_backend，含下面子模块；独占值未取得 |
| alu | 529/0，共 2 个 | u_alu0 413/0；u_alu1 383/0 | 两个实例分别列示，未合计 |
| csr | 1183/589 | 907/579 | u_csr |
| div | 716/384 | 623/385 | u_div |
| mul | 83/3 | 86/37 | u_mul，APM 4 |
| cache_pma | 16/0 | backend/u_pma 7/0；frontend/u_pma 4/0 | 两个层次分别列示 |
| ib2 | 700/425 | 505/421 | g_dual.u_ib；分布式 RAM 111 |
| frontend | 1154/818（不含 tage） | 1262/1118 | u_frontend，含 tage；独占值未取得 |
| tage | 437/371 | 293/331 | u_tage，DRM 4.5 |
| dcache | 1787/830 | 1246/842 | u_dcache，DRM 9.5 |
| icache | 208/124 | 85/130 | u_icache，DRM 9.5 |
| cache_ctrl | 164/166 | 55/161 | u_cache_ctrl |
| 合计估算 / PDS u_core | 10315/5563 | 8607/5309 | u_core 原生层次行 |
| 顶层（含探针） | 未取得 | 8842/6155 | 原生顶层行 |

CSR、IB2、TAGE、D$、I$ 的 LUT 低于估算，DIV 接近估算；MUL 的 FF 为 37，估算为 3，ALU 两个实例各自为 413 和 383 LUT。资源层次口径不同的 backend2/frontend 仅并列，不宣称独占资源相对估算的增减。原生完整层次表见 resource_hier.txt。

## 问题与偏离
- 启动仍有已知 Flow-0048（RF IDF 格式不受支持）/Flow-0163（run_core2.tcl 第 4 行解析失败），按任务卡继续运行；随后 10 种 IP 生成均为 0 error(s), 0 warning(s)，后续阶段完成，未自行停止或重跑。错误原文保留在 run.log，RF 实例存在的证据见 rf_instances.txt。
- 布局后原文 `Worst slack is -605, TNS after placement is -150952.` 已按要求 ask；协调者确认继续跑完。最终原生 WNS -0.858 ns。
- 原生 Timing-4087/4086 提示 obs_o、rst_n_i、stim_i 无 IO 时序约束，沿用原探针约束；编译存在反馈 mux 等警告，完整原生日志保留本地，未修改 RTL、约束、导入或流程脚本。
- 路径只选 sequential timing path，按原生裕量跨 slow/fast 排序；逐级明细保留实例/引脚、物理单元位置、增量延迟与 net fanout，独立逻辑 cell type 字段未取得，未推断。
- worktree 和工程目录按任务卡保留；未递归删除，不修改卡 115、123 的目录；完整原生报告只留本地。

## 本地路径
- worktree：G:/orca/p124/EdRV32-Competition-2026。
- 工程：G:/orca/p124/EdRV32-FPGA/cpu2_core2。
- 驱动：工程下 run_core2.tcl；命令：`pds_shell.exe -file G:/orca/p124/EdRV32-FPGA/cpu2_core2/run_core2.tcl -work_dir G:/orca/p124/EdRV32-FPGA/cpu2_core2 -project_name cpu2_core2`，PDS bin 加入 PATH，PowerShell 后台运行，每行加 ISO 时间戳写入 run_core2.log。
- 原生报告（以下相对工程）：report_timing/edrv32_fpga_probe_cpu2_core2_top.rtr；device_map/edrv32_fpga_probe_cpu2_core2_top.dmr；place_route/edrv32_fpga_probe_cpu2_core2_top.prr；synthesize/edrv32_fpga_probe_cpu2_core2_top_controlsets.txt；synthesize/edrv32_fpga_probe_cpu2_core2_top_syn.vm。
- 日志：工程下 run_core2.log、flow.log 及各阶段 run.log。
- W1 对比报告：G:/orca/p123e/EdRV32-FPGA/cpu2_core1 下对应原生报告。
