# 卡 128：CPU v2 W2 操作数选择和 W1 CSR 检查修改后整核探针（165 MHz，Windows worker 命令行后台运行）

## 1. 目标
把 CPU v2 双发射 W2 和单发射 W1 整核（FPU=NONE，含 L1 和 TAGE）分别做成独立探针工程，在 PG2L200H-6 上用 `pds_shell` 跑完综合和布局布线，取得 165 MHz（6.061 ns）约束下的真实时序路径和资源。只做时序和资源分析，不生成比特流，不上板。

## 2. 输入
| 项 | 内容 |
|---|---|
| 代码 | 被测 RTL 最后一次提交 `07a2c7d5f`。在共享检出 `G:\orca\EdRV32-Competition-2026` 里 `git fetch origin`，用 `git log -1 --format=%H origin/zc100116/gpu-dev -- tasks/win/20261201-128-cpu2-select-probe` 找到本卡提交，执行 `git worktree add -B win/20261201-128-cpu2-select-probe G:/orca/p128/EdRV32-Competition-2026 <本卡提交>`，记录 HEAD。共享检出里只允许 fetch/show/log/worktree add |
| W2 工程 | 目录 `G:\orca\p128\EdRV32-FPGA\cpu2_core2`；顶层 `edrv32_fpga_probe_cpu2_core2_top`；`edrv32_probe 2`；文件列表 `rtl/filelists/cpu2_probe_core2.f` |
| W1 工程 | 目录 `G:\orca\p128\EdRV32-FPGA\cpu2_core1`；顶层 `edrv32_fpga_probe_cpu2_core1_top`；`edrv32_probe 1`；文件列表 `rtl/filelists/cpu2_probe_core1.f` |
| 流程脚本 | `fpga/scripts/flow_probe_cpu2_core.tcl`（两个工程共用）；约束和导入脚本按 `edrv32_probe` 选择 |
| 设计说明 | `docs/design/2026-11-30-cpu2-rewrite-microarch.md` 的“卡 127 后的时序修改” |

单时钟 `clk_i`，约束 6.061 ns，没有 PLL。探针顶层、约束和流程与卡 127 相同。相对卡 127 的 RTL 修改：
- 只有 W1：非法 CSR 检查从 W 级移到 E 级；
- 只有 W2：按指令新旧匹配写者，操作数由一个 8 选 1 得到，bank 位只进入最后一位选择；转发选择不再依赖停顿条件。

## 3. 环境
PDS 2022.2-SP6.1（`G:\Program\pango\PDS_2022.2-SP6.1\bin`），PG2L200H-6 FBB676。

两个工程各用自己的目录和驱动脚本，可以同时运行，也可以先跑 W2。导入脚本按 `../../EdRV32-Competition-2026` 找仓库，两个工程都指向上面的 worktree。驱动脚本里 `edrv32_ip_dir` 设为各自的 `<工程>/ipcore`。卡 115、123、124、125、126、127 的目录都不动；不删除任何已有目录，也不做递归删除。

## 4. 需要的 IP
10 种 IP 的种类、参数和实例数都与卡 127 相同（`ip_ram_cpu2_cache_dtag`：W2 4 个、W1 2 个；`ip_lutram_cpu2_rf`：W2 8 个、W1 2 个）。把卡 127 两个工程 `G:\orca\p127\EdRV32-FPGA\cpu2_core2\ipcore` 和 `cpu2_core1\ipcore` 里这 10 种 IP 的 `.idf` 和初始化文件分别复制到本卡对应工程的 `ipcore\<IP名>\`，由流程脚本用 `ip_generate.exe -i` 重新生成；生成后核对模块名、端口、位宽、深度、读延迟，不一致就停下来用 ask 报告，不改包装模块。

## 5. 操作步骤（全部由 Windows Codex 完成）
| 步骤 | 内容 |
|---|---|
| 1 | 按第 2 节建 worktree，记录 HEAD |
| 2 | 按第 4 节为两个工程准备 IP |
| 3 | 在各自工程目录写本地驱动 `run_core2.tcl`、`run_core1.tcl`（设置 `edrv32_probe`、`edrv32_project_dir`、`edrv32_ip_dir`，再 `source` worktree 里的 `flow_probe_cpu2_core.tcl`）。执行 `pds_shell.exe -file run_core2.tcl -work_dir G:/orca/p128/EdRV32-FPGA/cpu2_core2 -project_name cpu2_core2`，W1 用 `run_core1.tcl`、`cpu2_core1`。每行输出加时间戳写入 `run_core2.log`、`run_core1.log`（做法同卡 127），后台运行 |
| 4 | **监控**：每 1～2 分钟看一次两个日志，各打印一行进度（配置、阶段、布线轮次、未布通数、已用时间、WNS）。布局后的 `Worst slack is ... after placement` 不低于 -3 ns 时打印并继续；低于 -3 ns，或者日志超过 30 分钟没有新行，用 ask 报告，附上进程两次相隔 2 分钟的 CPU 秒数和内存。worker 不自行停止 |
| 5 | 任一阶段报错：该工程停下，把错误原文和所在阶段用 ask 发给协调者，不改 RTL、约束或脚本后自行重跑，另一个工程继续。`Flow-0048 ... ip_lutram_cpu2_rf.idf is not supported` 和 `Flow-0163` 两行已知，不用 ask |
| 6 | 从原生报告整理第 6 节产物；找不到的字段写"未取得"，不推算 |
| 7 | 提交 `result.md` 和 `artifacts/`，提交信息 `win: 128 results`，只推送 `win/20261201-128-cpu2-select-probe` |
| 8 | 收尾：worktree 和两个工程目录都保留，不删除；共享检出不切分支 |

## 6. 产物（`tasks/win/20261201-128-cpu2-select-probe/artifacts/w2/` 和 `artifacts/w1/`，各一套）
- `timing_summary.txt`：clk 的 WNS/TNS/WHS/THS、违例端点数和估算频率（原文）；
- `setup_top200.txt`：最差 200 条 setup 路径，一行一条（起点、终点、裕量、逻辑级数）；
- `setup_top20_detail.txt`：最差 20 条 setup 路径的逐级明细（每级实例/引脚、单元类型、增量延迟、扇出）；
- `hold_top20.txt`：最差 20 条 hold 路径；
- `resource_summary.txt`：LUT、FF、DRM、APM、分布式 RAM、IO 的使用数和百分比；`resource_hier.txt`：按模块层次的资源；
- `clm.txt`：CLM 占用（CLMA/CLMS）和控制集数量（详细 map 报告原文）；
- `stages.tsv`：各阶段用时；`run.log`：日志首尾各 200 行和全部 Error/Critical Warning 行；
- 原生报告的完整文件只写 Windows 本地路径，不提交。

## 7. 派卡前的资源估算（CLAUDE.md 10.3）和卡 127 的路径类别
Yosys `synth_xilinx -nobram`，RAM 黑盒，分模块综合，各行不含子模块。单位 LUT/FF。“卡 127”列的 RTL 是 13ea71f77，其中 PDS 的 backend2/backend 和 frontend 含子模块。W1 的 alu 没有单列。

| 模块 | W2 PDS（卡 127） | W2 Yosys（卡 127） | W2 Yosys 本卡 | W1 PDS（卡 127） | W1 Yosys（卡 127） | W1 Yosys 本卡 |
|---|---:|---:|---:|---:|---:|---:|
| backend2（W2）/ backend（W1） | 5663 / 2658 | 3016 / 1854 | 2921 / 1854 | 3773 / 2200 | 2049 / 1335 | 2068 / 1335 |
| alu（仅 W2，2 个，各） | 414 / 0；374 / 0 | 534 / 0 | 534 / 0 | — | — | — |
| csr | 962 / 580 | 1157 / 589 | 1157 / 589 | 1031 / 580 | 1157 / 589 | 1157 / 589 |
| csr_check | 6 / 0 | 20 / 0 | 20 / 0 | 18 / 0 | 20 / 0 | 20 / 0 |
| div | 622 / 385 | 716 / 384 | 716 / 384 | 623 / 385 | 716 / 384 | 716 / 384 |
| mul（APM 4） | 118 / 69 | 147 / 69 | 147 / 69 | 85 / 37 | 147 / 69 | 147 / 69 |
| cache_pma（2 个，各） | 5 / 0；4 / 0 | 16 / 0 | 16 / 0 | 5 / 0；4 / 0 | 16 / 0 | 16 / 0 |
| ib2（W2）/ ib（W1） | 487 / 421 | 708 / 425 | 708 / 425 | 452 / 361 | 457 / 365 | 457 / 365 |
| frontend | 1278 / 1121 | 1161 / 820 | 1161 / 820 | 1299 / 1107 | 1133 / 818 | 1133 / 818 |
| tage | 297 / 332 | 433 / 371 | 433 / 371 | 297 / 320 | 433 / 371 | 433 / 371 |
| dcache | 1250 / 816 | 1851 / 806 | 1851 / 806 | 1241 / 816 | 1805 / 806 | 1809 / 806 |
| icache | 89 / 130 | 209 / 124 | 209 / 124 | 79 / 130 | 209 / 124 | 209 / 124 |
| cache_ctrl | 56 / 161 | 164 / 166 | 164 / 166 | 55 / 161 | 164 / 166 | 164 / 166 |
| 合计（PDS 为 `u_core`） | 8823 / 5307 | 10682 / 5608 | 10587 / 5608 | 6899 / 4775 | 8322 / 5027 | 8345 / 5027 |
| 打平合计 | — | 10098 / 5178 | 10166 / 5178 | — | 7698 / 4664 | 7758 / 4650 |

W1 的 dcache RTL 没有修改，多出的 4 LUT 是 Yosys 优化结果的差别。W1 的 mul 有 64 LUT、66 FF 属于用不到的低位输出，分模块综合没有删除，打平后会删掉。RAM 和 APM 的实例都没有变：预计 DRM W2 24.5、W1 23.5，APM 都是 4。

整核目标：W2 ≤ 14k LUT、≤ 7k FF、≤ 34 DRM、4 APM；W1 ≤ 9k LUT、≤ 5k FF、≤ 30 DRM、4 APM。设计说明没有给子模块单独的预算，按整核比较：W2 的分模块估算和 W1 的打平估算都在目标内。**探针顶层的输入输出寄存器会计入 PDS 总数，资源要同时列出 `u_core` 和总数**，用 `u_core` 与目标比较。result.md 里逐项和 PDS 的 resource_hier 对比。

卡 127 的路径类别（起点 → 终点，最差裕量 ns）。“改”表示本卡改了这条路径上的逻辑。

| 配置 | 起点 → 终点 | 卡 127 | 本卡 |
|---|---|---:|---|
| W1 | `mw_instr_r` → 各写使能、D$ RAM、IB、CSR（最差 200 条全部） | −0.161 | 改 |
| W2 | `h0_r` → D$ 数据 RAM | −0.201 | 改 |
| W2 | `h0_r` → `de0_eaddr_r` | −0.130 | 改 |
| W2 | `h0_r` → D$ tag RAM | −0.092 | 改 |
| W2 | `h0_r` → D$ LRU RAM | −0.073 | 改 |
| W2 | `div` 的 `rd_r` → `de0_sel2_r` | −0.189 | 改 |
| W2 | D$ tag RAM → `em0_res_r` | −0.165 | 未改 |
| W2 | `de0_sel2_r` → `em0_res_r` | −0.074 | 未改 |
| W2 | `em1_fwd_r` → `em0_res_r` | −0.050 | 未改 |
| W2 | `em0_fwd_r` → `em1_valid_r` | −0.025 | 未改 |
| W2 | `de0_sel2_r` → `m_conflict_r` | −0.011 | 未改 |

## 8. 通过判据
两个工程都跑完布局布线，并给出第 6 节产物。时序是否满足 165 MHz 不影响本卡完成，如实报告。

## 9. result.md 模板
```
# 卡 128 结果
- HEAD：
- IP：来源；核对结果；两个工程的 dtag、RF 实例数
## W2、W1（各写一份）
- 是否布通；WNS/TNS/WHS/THS；违例端点数；估算频率
- LUT/FF/DRM/APM/分布式 RAM（`u_core` 和总数）；CLM 占用；控制集
- 最差 10 条 setup（起点→终点，裕量，级数）
- 最差 200 条按起点/终点寄存器（去掉位号）归类：条数、最差裕量
- 各阶段用时
## 对比
- W2、W1 各与卡 127 对比：WNS/TNS、违例端点数、频率、LUT、FF、DRM、APM、CLM 并列
- 第 7 节列出的卡 127 路径类别：对应配置最差 200 条中各类的条数和最差裕量，没有出现写"不在最差 200 条"
## 与派卡前估算对比
- 第 7 节各模块 LUT/FF：Yosys 估算 vs PDS
## 问题与偏离
## 本地路径
- 工程、原生报告、日志
```
