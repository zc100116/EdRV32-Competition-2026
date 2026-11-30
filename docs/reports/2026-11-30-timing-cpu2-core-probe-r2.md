# CPU2 整核 PDS 探针第 2 轮（卡 115 r2，W1/W2 NONE，165 MHz）

| 项 | 内容 |
|---|---|
| 被测 | CPU RTL 0856e2902（TC1 冻结版），任务卡 b7895cf36 |
| 工具 | PDS 2022.2-SP6.1，PG2L200H-6 FBB676，clk_i 6.061 ns，pds_shell 后台，W1/W2 并行，独立 worktree G:/orca/p115 |
| 结果 | 分支 win/20261129-115-cpu2-core-probes-r2 31984e6a5（result.md、artifacts/core{1,2}/） |

## 时序
| 项 | W1 第 1 轮 | W1 第 2 轮 | W2 第 1 轮 | W2 第 2 轮 |
|---|---:|---:|---:|---:|
| WNS (ns) | -5.115 | -2.947 | -8.223 | -3.837 |
| 估算频率 | 89.48 MHz | 111.01 MHz | 70.01 MHz | 101.03 MHz |

两种宽度的最差 200 条路径全部为负。
- W1：前 200 条起点 frontend 163、alu 37。最差 5 条都从 `u_frontend/g_tage.u_tage/g_table[3].g_bank[1].u_predict` 的 DRM 读出（CLKB）到 `u_frontend/oldest_pc_r[*]`，14 级，-2.947 ~ -2.870 ns。
- W2：前 200 条起点 issue 148、branch 32、alu 13、icache 7。最差 4 条从 `u_issue/g_pipe0.g_operand1.select_r[3]` 到 `u_dcache` word bank DRM 的 ADB/CEB，19 级，-3.837 ~ -3.773 ns；另有 branch redirect 到 frontend RAS 的路径，17 级，-3.760 ns。

## 资源（PDS；Yosys 估算在括号内，Yosys LUT 含 LUTRAM）
| 项 | W1 | W2 |
|---|---:|---:|
| LUT | 12862（core 12560；15218） | 19597（core 19256；23589） |
| FF | 7933（core 7087；7522） | 10245（core 9399；9709） |
| DRM | 30.5（估计 30.5） | 33.5（估计 33.5） |
| APM | 4 | 4 |
| 分布式 RAM | 825 | 1430 |
| CLMA / CLMS | 3540 / 1162 | 5474 / 1807 |

## 问题
compile 阶段 W 级 IPSpecCheck 04030101：`ip_ram_cpu2_tage` 为 256 深，地址 8 位，而 18K DRM 的 SDP 要求地址宽度 9–20 位，W1/W2 各 8 个实例。已改为 512 深、包装把最高地址位接 0（23dc62aa5），仍是每实例一块 18K DRM。本轮未重跑。

## 各阶段用时（s）
W1：IP 69、compile 17、synth 108、map 16、pnr 253、timing 25。W2：IP 68、compile 23、synth 178、map 21、pnr 467、timing 28。
