# 卡 123 第 3 轮结果
- HEAD：a1892b8a939e335c032a527eda9c8735f6a7b312；被测 RTL 提交 4b393458a。
- 工具：PDS 2022.2-SP6.1 build 138931；PG2L200H-6 FBB676；顶层 edrv32_fpga_probe_cpu2_core1_top，clk_cpu2_core1 周期 6.061 ns。
- IP：从第 2 轮 G:/orca/p123b/EdRV32-FPGA/cpu2_core1/ipcore 复制 10 种 IDF 和初始化文件，TAGE 沿用 9 位地址、512 行 0000 初始化版本，本轮未修改 IDF；按 fpga/ip/<名>.md 核对配置与重新生成的模块名、端口、位宽、深度、读延迟，结果一致。
- RF 32×32、BTB 64×59 组合读；base 2048×2、base_train 4096×2、tage/tage_train 512×16、tag 512×19、dtag 512×20、lru 512×1、data64 2048×64 同步一拍读，均关闭输出寄存器，DRM 开读时钟使能，data64 开 8 位 byte enable；原文见 ip_ports_options.txt。

## W1 重写版
- 已成功布通并完成 report_timing，未生成比特流；165 MHz 约束未满足。
- Slow setup WNS/TNS：-0.117/-0.251 ns；slow hold WHS/THS：0.146/0.000 ns；fast hold WHS/THS：0.101/0.000 ns；Estimated Frequency 161.8647 MHz。
- Map LUT 8112（6%）、FF 6321（2%）、DRM 27.5（7%）、APM 4（1%）、分布式 RAM 291（1%）、IO 4（1%）；GPLL/PPLL 均 0，LUT 达到 ≤9k 目标。
- P&R CLMA 2325、CLMS 793；综合 Number of unique control sets : 115。详细 map 中 CLM/控制集总数未取得，使用原生 P&R/综合报告；百分比与控制集原文见 clm.txt。
- 最差 10 条 setup 如下；最差路径为后端 em_res_r 到 em_res_r，其后为前端 PC 到 RAS；完整 200 条列表和 20 条逐级明细见 artifacts。

| # | 起点 → 终点 | 裕量 ns | 逻辑级数 |
|---|---|---:|---:|
| 1 | `u_core/u_backend/em_res_r[25]/opit_0_L6Q_perm/CLK` → `u_core/u_backend/em_res_r[29]/opit_0_L6Q_perm/I5` | -0.117 | 6 |
| 2 | `u_core/u_frontend/f1_pc_r[7]/opit_0_AQ_perm/CLK` → `u_core/u_frontend/ras_r[2][23]/opit_0_L6Q_perm/I3` | -0.042 | 11 |
| 3 | `u_core/u_frontend/f1_pc_r[7]/opit_0_AQ_perm/CLK` → `u_core/u_frontend/ras_r[7][23]/opit_0_L6Q_perm/I3` | -0.042 | 11 |
| 4 | `u_core/u_frontend/f1_pc_r[7]/opit_0_AQ_perm/CLK` → `u_core/u_frontend/ras_r[7][30]/opit_0_L6Q_perm/I1` | -0.036 | 13 |
| 5 | `u_core/u_frontend/f1_pc_r[7]/opit_0_AQ_perm/CLK` → `u_core/u_frontend/ras_r[2][29]/opit_0_L6Q_perm/I3` | -0.011 | 12 |
| 6 | `u_core/u_frontend/f1_pc_r[7]/opit_0_AQ_perm/CLK` → `u_core/u_frontend/ras_r[6][22]/opit_0_L6Q_perm/I2` | -0.003 | 11 |
| 7 | `u_core/u_frontend/f1_pc_r[7]/opit_0_AQ_perm/CLK` → `u_core/u_frontend/ras_r[4][27]/opit_0_L6Q_perm/I1` | 0.001 | 12 |
| 8 | `u_core/u_frontend/f1_pc_r[7]/opit_0_AQ_perm/CLK` → `u_core/u_frontend/ras_r[6][29]/opit_0_L6Q_perm/I4` | 0.027 | 12 |
| 9 | `u_core/u_frontend/f1_pc_r[7]/opit_0_AQ_perm/CLK` → `u_core/u_frontend/ras_r[6][27]/opit_0_L6Q_perm/I2` | 0.030 | 12 |
| 10 | `u_core/u_frontend/f1_pc_r[7]/opit_0_AQ_perm/CLK` → `u_core/u_frontend/ras_r[2][21]/opit_0_L6Q_perm/I1` | 0.043 | 10 |

- 各阶段用时采用原生 Action Real time（完整见 stages.tsv）：

```text
2026-11-30T23:41:20.2107285+08:00 Action compile: Real time elapsed is 0h:0m:8s
2026-11-30T23:41:55.9946267+08:00 Action synthesize: Real time elapsed is 0h:0m:36s
2026-11-30T23:42:10.1178308+08:00 Action dev_map: Real time elapsed is 0h:0m:15s
2026-11-30T23:45:03.2745330+08:00 Action pnr: Real time elapsed is 0h:2m:54s
2026-11-30T23:45:28.5556501+08:00 Action report_timing: Real time elapsed is 0h:0m:24s
```

IP 生成原生整体阶段用时未取得；stages.tsv 保留全部 BEGIN/END 时间戳及其差值，另列原生 Action 用时。

## 与上一轮对比
前两轮原生报告摘录见 round1_comparison_source.txt、round2_comparison_source.txt。

| 指标 | 第 1 轮 | 第 2 轮 | 第 3 轮 |
|---|---:|---:|---:|
| WNS | -0.283 | -0.104 | -0.117 |
| TNS | -1.850 | -0.365 | -0.251 |
| WHS slow | 0.108 | 0.086 | 0.146 |
| WHS fast | 0.100 | 0.060 | 0.101 |
| Frequency MHz | 157.6293 | 162.2060 | 161.8647 |
| LUT | 7905 | 7783 | 8112 |
| FF | 6321 | 6321 | 6321 |
| DRM | 27.5 | 27.5 | 27.5 |
| APM | 4 | 4 | 4 |
| CLMA | 2182 | 2269 | 2325 |
| CLMS | 773 | 632 | 793 |
| control sets | 115 | 115 | 115 |

## 与卡 115 第 2 轮 W1 对比
原文摘录见 card115_comparison_source.txt。

| 指标 | 卡 115 第 2 轮 W1 | 本轮 |
|---|---:|---:|
| WNS ns | -2.947 | -0.117 |
| Estimated Frequency MHz | 111.0124 | 161.8647 |
| LUT（map） | 12862 | 8112 |
| FF（map） | 7933 | 6321 |
| DRM | 30.5 | 27.5 |
| APM | 4 | 4 |
| CLMA | 3540 | 2325 |
| CLMS | 1162 | 793 |

## 与派卡前估算对比
Yosys 估算来自任务卡第 7 节；PDS 为 map 层次原文，backend 包含 csr/div/mul，frontend 包含 tage，未用减法推算独占资源。

| 模块 | Yosys LUT/FF | PDS 层次 LUT/FF |
|---|---:|---:|
| u_backend | 1833/1442 | 4353/2599 |
| u_csr | 1508/869 | 1769/863 |
| u_dcache | 1786/831 | 1256/844 |
| u_frontend | 1751/1314 | 2166/1741 |
| u_tage | 726/589 | 522/487 |
| u_div | 712/384 | 621/385 |
| u_icache | 198/124 | 83/130 |
| u_cache_ctrl | 164/166 | 55/161 |
| u_mul | 83/3 | 85/37 |

任务卡总计估算约 8800 LUT/5720 FF；顶层 PDS 8112 LUT/6321 FF（含探针），模块原文完整保留在 resource_hier.txt。

## 问题与偏离
- 与前两轮相同，本轮启动日志出现 Flow-0048（RF IDF 格式不受支持）/Flow-0163（run_core1.tcl 第 4 行解析失败）；按本轮任务卡视为已知信息，不停止、不重跑、不 ask。随后 10 种 IP 生成均为 0 error(s), 0 warning(s)，综合、布局布线和时序报告完成，未出现后续阶段失败；错误原文保留在 run.log。
- 前两轮 DMR 均有两个 u_ipm_distributed_sdpram_ip_lutram_cpu2_rf 层次实例，各为 LUT 16、FF 0、Distributed RAM 16；证据保留在各轮 comparison_source.txt，本轮同类实例见 resource_hier.txt。未推断启动错误的根因。
- 原生 Timing-4087/4086 提示 obs_o、rst_n_i、stim_i 未设置 IO 时序约束，沿用探针原约束；未修改 RTL、约束、导入或流程脚本。
- 路径只选 sequential timing path；setup/hold 各按原生裕量跨 slow/fast 排序。逐级明细保留实例/引脚、物理单元位置、增量延迟及 net fanout；独立逻辑 cell type 字段未取得，未推断。
- 无递归删除；第 1、2 轮及卡 115 工程未修改，完整原生报告仅保留本地。

## 本地路径
- 工程：G:/orca/p123c/EdRV32-FPGA/cpu2_core1。
- 驱动：工程下 run_core1.tcl；命令：`pds_shell.exe -file G:/orca/p123c/EdRV32-FPGA/cpu2_core1/run_core1.tcl -work_dir G:/orca/p123c/EdRV32-FPGA/cpu2_core1 -project_name cpu2_core1`，PDS bin 加入 PATH，以 PowerShell 后台运行，每行加 ISO 时间戳写入 run_core1.log。
- 原生报告（以下相对工程）：report_timing/edrv32_fpga_probe_cpu2_core1_top.rtr；device_map/edrv32_fpga_probe_cpu2_core1_top.dmr；place_route/edrv32_fpga_probe_cpu2_core1_top.prr；synthesize/edrv32_fpga_probe_cpu2_core1_top_controlsets.txt。
- 日志：工程下 run_core1.log、flow.log 和各阶段 run.log。
- 对比报告：G:/orca/p123/EdRV32-FPGA/cpu2_core1、G:/orca/p123b/EdRV32-FPGA/cpu2_core1、G:/orca/p115/EdRV32-FPGA/cpu2_core1 下对应原生报告。
