# 卡 123 第 5 轮结果
- HEAD：720d3fe494fa6fcc7ec9847e863b9a82b6f4733d；被测 RTL 提交 5ee257b96（规格 v0.10）。
- PDS 2022.2-SP6.1 build 138931；PG2L200H-6 FBB676；顶层 edrv32_fpga_probe_cpu2_core1_top，clk_cpu2_core1 周期 6.061 ns。
- IP：复制第 4 轮 G:/orca/p123d/EdRV32-FPGA/cpu2_core1/ipcore 的 10 种 IDF 和初始化文件，TAGE 沿用 9 位地址/512 行 0000 初始化版本，本轮未修改 IDF；按 fpga/ip/<名>.md 核对生成后模块名、端口、宽度、深度与读延迟，均吻合。
- RF 32×32、BTB 64×59 组合读；base 2048×2、base_train 4096×2、tage/tage_train 512×16、tag 512×19、dtag 512×20、lru 512×1、data64 2048×64 同步一拍读。均关闭输出寄存器，DRM 开读时钟使能，data64 开 8 位 byte enable；参数及端口原文见 ip_ports_options.txt。

## W1 重写版
- 已成功布通并完成 report_timing，满足本次 6.061 ns 时钟约束；未生成比特流。
- Slow setup WNS/TNS：0.072/0.000 ns；slow hold WHS/THS：0.110/0.000 ns；fast hold WHS/THS：0.100/0.000 ns；Estimated Frequency 166.9728 MHz。
- Map LUT 7081、FF 5647、DRM 23.5、APM 4、分布式 RAM 264、IO 4；百分比和可用数原文见 resource_summary.txt，GPLL/PPLL 均 0。LUT 达到 ≤9k 目标。
- P&R CLMA 1926、CLMS 701；综合 Number of unique control sets : 103。详细 map 中 CLM/控制集总数未取得，使用原生 P&R/综合报告，见 clm.txt。
- em_fwd_r 仍有带 PAP_PRESERVE="TRUE" 的独立 GTP_DFF_E 实例，em_res_r 为另一组寄存器，证据见 em_fwd_preservation.txt。
- 最差 10 条 setup 如下；完整 200 条列表和最差 20 条逐级明细见 artifacts。

| # | 起点 → 终点 | 裕量 ns | 逻辑级数 |
|---|---|---:|---:|
| 1 | `u_core/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k_inv/CLKB` → `u_core/u_backend/em_res_r[30]/opit_0/D` | 0.072 | 5 |
| 2 | `u_core/u_dcache/maint_set_r[8]/opit_0_AQ_perm/CLK` → `u_core/u_dcache/fsm_rd_addr_r[9]/opit_0_L6Q_perm/I2` | 0.092 | 4 |
| 3 | `u_core/u_frontend/head_instr_r[13]/opit_0_L7Q_perm/CLK` → `u_core/u_backend/de_bp_r[71]/opit_0/CE` | 0.095 | 7 |
| 4 | `u_core/u_frontend/head_instr_r[13]/opit_0_L7Q_perm/CLK` → `u_core/u_backend/de_bp_r[78]/opit_0/CE` | 0.095 | 7 |
| 5 | `u_core/u_frontend/head_instr_r[13]/opit_0_L7Q_perm/CLK` → `u_core/u_backend/de_bp_r[82]/opit_0/CE` | 0.095 | 7 |
| 6 | `u_core/u_backend/em_fwd_r[25]/opit_0_L6Q_perm/CLK` → `u_core/u_backend/em_res_r[13]/opit_0/D` | 0.118 | 7 |
| 7 | `u_core/u_dcache/maint_set_r[8]/opit_0_AQ_perm/CLK` → `u_core/u_dcache/fsm_rd_addr_r[7]/opit_0_L6Q_perm/I3` | 0.122 | 4 |
| 8 | `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k_inv/CLKB` → `u_core/u_backend/em_res_r[10]/opit_0/D` | 0.130 | 5 |
| 9 | `u_core/u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k_inv/CLKB` → `u_core/u_backend/em_res_r[0]/opit_0/D` | 0.133 | 4 |
| 10 | `u_core/u_frontend/head_instr_r[13]/opit_0_L7Q_perm/CLK` → `u_core/u_backend/de_bp_r[101]/opit_0/CE` | 0.145 | 7 |

- 各阶段用时采用原生 Action Real time，完整见 stages.tsv；IP 生成整体原生用时未取得，保留 BEGIN/END 时间戳。

```text
2026-12-01T00:45:32.1456037+08:00 Action compile: Real time elapsed is 0h:0m:8s
2026-12-01T00:46:03.1870312+08:00 Action synthesize: Real time elapsed is 0h:0m:32s
2026-12-01T00:46:16.9004106+08:00 Action dev_map: Real time elapsed is 0h:0m:14s
2026-12-01T00:48:31.1171585+08:00 Action pnr: Real time elapsed is 0h:2m:15s
2026-12-01T00:48:51.3691370+08:00 Action report_timing: Real time elapsed is 0h:0m:20s
```

## 与上一轮对比
第 4 轮原生摘录及层次数据见 round4_comparison_source.txt。

| 指标 | 第 4 轮 | 第 5 轮 |
|---|---:|---:|
| WNS ns | -0.066 | 0.072 |
| TNS ns | -0.066 | 0.000 |
| WHS slow ns | 0.107 | 0.110 |
| WHS fast ns | 0.100 | 0.100 |
| THS slow ns | 0.000 | 0.000 |
| THS fast ns | 0.000 | 0.000 |
| Frequency MHz | 163.2120 | 166.9728 |
| LUT | 8114 | 7081 |
| FF | 6421 | 5647 |
| DRM | 27.5 | 23.5 |
| APM | 4 | 4 |
| Distributed RAM | 291 | 264 |
| IO | 4 | 4 |
| CLMA | 2303 | 1926 |
| CLMS | 799 | 701 |
| control sets | 116 | 103 |

一级模块两轮 LUT/FF/DRM 原文如下；backend 包含 csr/div/mul，frontend 包含 tage，不能将这些行重复相加。

| 模块 | 第 4 轮 LUT/FF/DRM | 第 5 轮 LUT/FF/DRM |
|---|---:|---:|
| backend | 4350/2631/0 | 3751/2201/0 |
| csr | 1696/863/0 | 1056/581/0 |
| div | 624/385/0 | 623/385/0 |
| mul | 85/37/0 | 85/37/0 |
| frontend | 2177/1809/8.5 | 1738/1468/4.5 |
| tage | 541/487/7.5 | 296/320/4.5 |
| dcache | 1253/844/9.5 | 1256/841/9.5 |
| icache | 79/130/9.5 | 81/130/9.5 |
| cache_ctrl | 55/161/0 | 54/161/0 |

主要变化集中在 CSR 和前端/TAGE；dcache、icache 的 DRM 不变。表中数值均来自原生 DMR 层次行，未推算独占资源。

## 与卡 115 第 2 轮 W1 对比
原文见 card115_comparison_source.txt。

| 指标 | 卡 115 第 2 轮 W1 | 本轮 |
|---|---:|---:|
| WNS ns | -2.947 | 0.072 |
| Estimated Frequency MHz | 111.0124 | 166.9728 |
| LUT（map） | 12862 | 7081 |
| FF（map） | 7933 | 5647 |
| DRM | 30.5 | 23.5 |
| APM | 4 | 4 |
| CLMA | 3540 | 1926 |
| CLMS | 1162 | 701 |

## 与派卡前估算对比
Yosys 数值来自原任务卡第 7 节，代表裁减前的配置；本轮 gshare/TAGE/HPM 配置已变化，仅作历史参考。PDS 为包含子层次的原生数值。

| 模块 | Yosys LUT/FF | 本轮 PDS LUT/FF |
|---|---:|---:|
| backend | 1833/1442 | 3751/2201 |
| csr | 1508/869 | 1056/581 |
| div | 712/384 | 623/385 |
| mul | 83/3 | 85/37 |
| frontend | 1751/1314 | 1738/1468 |
| tage | 726/589 | 296/320 |
| dcache | 1786/831 | 1256/841 |
| icache | 198/124 | 81/130 |
| cache_ctrl | 164/166 | 54/161 |

原任务卡合计估算约 8800 LUT/5720 FF；本轮顶层 7081 LUT/5647 FF（含探针）。

## 问题与偏离
- 启动仍出现已知 Flow-0048（RF IDF 格式不受支持）/Flow-0163（run_core1.tcl 第 4 行解析失败），按本轮任务卡继续运行；随后 10 种 IP 生成均为 0 error(s), 0 warning(s)，后续阶段均完成，未自行停止或重跑。错误原文保留在 run.log，本轮 RF 子实例见 resource_hier.txt。
- 原生 Timing-4087/4086 提示 obs_o、rst_n_i、stim_i 无 IO 时序约束，沿用原探针约束；未修改 RTL、约束、导入或流程脚本。
- 路径只选 sequential timing path，按原生裕量跨 slow/fast 排序；逐级明细保留实例/引脚、物理单元位置、增量延迟及 net fanout，独立逻辑 cell type 字段未取得，未推断。
- 未递归删除，前 4 轮及卡 115 工程未修改；完整原生报告仅留本地。

## 本地路径
- 工程：G:/orca/p123e/EdRV32-FPGA/cpu2_core1。
- 驱动：工程下 run_core1.tcl；命令：`pds_shell.exe -file G:/orca/p123e/EdRV32-FPGA/cpu2_core1/run_core1.tcl -work_dir G:/orca/p123e/EdRV32-FPGA/cpu2_core1 -project_name cpu2_core1`，PDS bin 加入 PATH，PowerShell 后台执行，每行加 ISO 时间戳写入 run_core1.log。
- 原生报告（以下相对工程）：report_timing/edrv32_fpga_probe_cpu2_core1_top.rtr；device_map/edrv32_fpga_probe_cpu2_core1_top.dmr；place_route/edrv32_fpga_probe_cpu2_core1_top.prr；synthesize/edrv32_fpga_probe_cpu2_core1_top_controlsets.txt；synthesize/edrv32_fpga_probe_cpu2_core1_top_syn.vm。
- 日志：工程下 run_core1.log、flow.log 及各阶段 run.log。
- 对比原生报告：G:/orca/p123d/EdRV32-FPGA/cpu2_core1、G:/orca/p115/EdRV32-FPGA/cpu2_core1 下对应原生报告。
