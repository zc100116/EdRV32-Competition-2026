# 卡 123 第 4 轮结果
- HEAD：dcda2d7394b9817f143fd2410e162bd57e2330b2；被测 RTL 提交 69594b1c3。
- 工具：PDS 2022.2-SP6.1 build 138931；PG2L200H-6 FBB676；顶层 edrv32_fpga_probe_cpu2_core1_top，clk_cpu2_core1 周期 6.061 ns。
- IP：从第 3 轮 G:/orca/p123c/EdRV32-FPGA/cpu2_core1/ipcore 复制 10 种 IDF 和初始化文件，TAGE 沿用 9 位地址/512 行 0000 初始化版本，本轮未修改 IDF；按 fpga/ip/<名>.md 核对重新生成后的模块名、端口、宽度、深度及读延迟，均吻合。
- RF 32×32、BTB 64×59 组合读；base 2048×2、base_train 4096×2、tage/tage_train 512×16、tag 512×19、dtag 512×20、lru 512×1、data64 2048×64 同步一拍读。均关闭输出寄存器，DRM 开读时钟使能，data64 开 8 位 byte enable。原文见 ip_ports_options.txt。

## W1 重写版
- 已成功布通并完成 report_timing，未生成比特流；165 MHz 约束未满足。
- Slow setup WNS/TNS：-0.066/-0.066 ns；slow hold WHS/THS：0.107/0.000 ns；fast hold WHS/THS：0.100/0.000 ns；Estimated Frequency 163.2120 MHz。
- Map LUT 8114、FF 6421、DRM 27.5、APM 4、分布式 RAM 291、IO 4；使用率及可用数原文见 resource_summary.txt，GPLL/PPLL 均 0。LUT 达到 ≤9k 目标。
- P&R CLMA 2303、CLMS 799；综合 Number of unique control sets : 116。详细 map 中 CLM/控制集总数未取得，采用原生 P&R/综合报告，见 clm.txt。
- `em_fwd_r` 已保留：综合网表有独立 GTP_DFF_E 实例 em_fwd_r[0] 至 em_fwd_r[31]，带 PAP_PRESERVE="TRUE"，并有独立 em_res_r 寄存器实例，未合并；声明及实例原文见 em_fwd_preservation.txt。
- 最差 10 条 setup 如下，完整 200 条列表及最差 20 条逐级明细见 artifacts。

| # | 起点 → 终点 | 裕量 ns | 逻辑级数 |
|---|---|---:|---:|
| 1 | `u_core/u_backend/de_sel_m1_r/opit_0_inv_L6Q_perm/CLK` → `u_core/u_backend/redir_pc_r[31]/opit_0_AQ_perm/I4` | -0.066 | 14 |
| 2 | `u_core/u_backend/em_fwd_r[10]/opit_0_L6Q_perm/CLK` → `u_core/u_backend/em_done_r/opit_0_L6Q_perm/I5` | 0.031 | 9 |
| 3 | `u_core/u_backend/em_fwd_r[10]/opit_0_L6Q_perm/CLK` → `u_core/u_dcache/m_conflict_r/opit_0_inv_L6Q_perm/I5` | 0.040 | 9 |
| 4 | `u_core/u_backend/mw_instr_r[24]/opit_0/CLK` → `u_core/u_backend/u_csr/instret_r[62]/opit_0_inv_L6Q_perm/I0` | 0.066 | 21 |
| 5 | `u_core/u_backend/mw_instr_r[24]/opit_0/CLK` → `u_core/u_backend/u_csr/instret_r[59]/opit_0_inv_L6Q_perm/I5` | 0.073 | 20 |
| 6 | `u_core/u_backend/mw_instr_r[24]/opit_0/CLK` → `u_core/u_backend/mw_pc_r[8]/opit_0/CE` | 0.109 | 6 |
| 7 | `u_core/u_backend/mw_instr_r[24]/opit_0/CLK` → `u_core/u_backend/mw_pc_r[12]/opit_0/CE` | 0.109 | 6 |
| 8 | `u_core/u_backend/mw_instr_r[24]/opit_0/CLK` → `u_core/u_backend/u_csr/instret_r[61]/opit_0_inv_L6Q_perm/I5` | 0.110 | 21 |
| 9 | `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k/CLKB` → `u_core/u_backend/mw_res_r[4]/opit_0_L6Q_perm/I2` | 0.134 | 3 |
| 10 | `u_core/u_backend/mw_instr_r[24]/opit_0/CLK` → `u_core/u_backend/de_op2_r[3]/opit_0_L6Q_perm/CE` | 0.139 | 8 |

- 各阶段用时见 stages.tsv，原生 Action Real time 如下；IP 生成原生整体用时未取得，保留 BEGIN/END 时间戳。

```text
2026-12-01T00:02:48.3127436+08:00 Action compile: Real time elapsed is 0h:0m:8s
2026-12-01T00:03:24.0550173+08:00 Action synthesize: Real time elapsed is 0h:0m:37s
2026-12-01T00:03:37.9335796+08:00 Action dev_map: Real time elapsed is 0h:0m:14s
2026-12-01T00:06:44.0386965+08:00 Action pnr: Real time elapsed is 0h:3m:7s
2026-12-01T00:07:10.2358293+08:00 Action report_timing: Real time elapsed is 0h:0m:26s
```

## 与上一轮对比
前 3 轮原生报告摘录见 round1/round2/round3_comparison_source.txt。

| 指标 | 第 1 轮 | 第 2 轮 | 第 3 轮 | 第 4 轮 |
|---|---:|---:|---:|---:|
| WNS ns | -0.283 | -0.104 | -0.117 | -0.066 |
| TNS ns | -1.850 | -0.365 | -0.251 | -0.066 |
| WHS slow ns | 0.108 | 0.086 | 0.146 | 0.107 |
| WHS fast ns | 0.100 | 0.060 | 0.101 | 0.100 |
| THS slow ns | 0.000 | 0.000 | 0.000 | 0.000 |
| THS fast ns | 0.000 | 0.000 | 0.000 | 0.000 |
| Frequency MHz | 157.6293 | 162.2060 | 161.8647 | 163.2120 |
| LUT | 7905 | 7783 | 8112 | 8114 |
| FF | 6321 | 6321 | 6321 | 6421 |
| DRM | 27.5 | 27.5 | 27.5 | 27.5 |
| APM | 4 | 4 | 4 | 4 |
| Distributed RAM | 291 | 291 | 291 | 291 |
| IO | 4 | 4 | 4 | 4 |
| CLMA | 2182 | 2269 | 2325 | 2303 |
| CLMS | 773 | 632 | 793 | 799 |
| control sets | 115 | 115 | 115 | 116 |

## 与卡 115 第 2 轮 W1 对比
原文见 card115_comparison_source.txt。

| 指标 | 卡 115 第 2 轮 W1 | 本轮 |
|---|---:|---:|
| WNS ns | -2.947 | -0.066 |
| Estimated Frequency MHz | 111.0124 | 163.2120 |
| LUT（map） | 12862 | 8114 |
| FF（map） | 7933 | 6421 |
| DRM | 30.5 | 27.5 |
| APM | 4 | 4 |
| CLMA | 3540 | 2303 |
| CLMS | 1162 | 799 |

## 与派卡前估算对比
Yosys 估算来自任务卡第 7 节；PDS 为 map 层次原文，backend 包含 csr/div/mul，frontend 包含 tage，未用减法推算独占资源。

| 模块 | Yosys LUT/FF | PDS 层次 LUT/FF |
|---|---:|---:|
| u_backend | 1833/1442 | 4350/2631 |
| u_csr | 1508/869 | 1696/863 |
| u_dcache | 1786/831 | 1253/844 |
| u_frontend | 1751/1314 | 2177/1809 |
| u_tage | 726/589 | 541/487 |
| u_div | 712/384 | 624/385 |
| u_icache | 198/124 | 79/130 |
| u_cache_ctrl | 164/166 | 55/161 |
| u_mul | 83/3 | 85/37 |

任务卡合计估算约 8800 LUT/5720 FF；本轮顶层 8114 LUT/6421 FF（含探针）。

## 问题与偏离
- 启动仍有已知 Flow-0048（RF IDF 格式不受支持）/Flow-0163（run_core1.tcl 第 4 行解析失败），按任务卡继续运行；随后 10 种 IP 生成均为 0 error(s), 0 warning(s)，后续阶段全部完成，未自行停止或重跑。错误原文保留在 run.log，本轮 RF 子实例见 resource_hier.txt。
- 原生 Timing-4087/4086 提示 obs_o、rst_n_i、stim_i 无 IO 时序约束，沿用现有探针约束；未修改 RTL、约束、导入或流程脚本。
- 路径只选 sequential timing path，按原生裕量跨 slow/fast 排序；逐级明细保留实例/引脚、物理单元位置、增量延迟及 net fanout，独立逻辑 cell type 字段未取得，未推断。
- 未递归删除，前 3 轮与卡 115 工程未修改，完整原生报告仅留本地。

## 本地路径
- 工程：G:/orca/p123d/EdRV32-FPGA/cpu2_core1。
- 驱动：工程下 run_core1.tcl；命令：`pds_shell.exe -file G:/orca/p123d/EdRV32-FPGA/cpu2_core1/run_core1.tcl -work_dir G:/orca/p123d/EdRV32-FPGA/cpu2_core1 -project_name cpu2_core1`，PDS bin 加入 PATH，PowerShell 后台执行，每行加 ISO 时间戳写入 run_core1.log。
- 原生报告（相对工程）：report_timing/edrv32_fpga_probe_cpu2_core1_top.rtr；device_map/edrv32_fpga_probe_cpu2_core1_top.dmr；place_route/edrv32_fpga_probe_cpu2_core1_top.prr；synthesize/edrv32_fpga_probe_cpu2_core1_top_controlsets.txt；synthesize/edrv32_fpga_probe_cpu2_core1_top_syn.vm。
- 日志：工程下 run_core1.log、flow.log 和各阶段 run.log。
- 前 3 轮与卡 115 对比报告：G:/orca/p123、p123b、p123c、p115 下 EdRV32-FPGA/cpu2_core1 中对应原生报告。
