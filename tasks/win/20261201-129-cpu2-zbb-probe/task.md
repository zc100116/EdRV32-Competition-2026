# 卡 129：CPU v2 正式 RTL 和 Zbb 评估版整核探针（165 MHz，Windows worker 命令行后台运行）

## 1. 目标
在 PG2L200H-6 上用 `pds_shell` 跑 4 个独立整核探针的综合和布局布线：正式 RTL 的 W2、W1，以及 Zbb 评估版的 W2、W1。约束都是 165 MHz（6.061 ns），比较 Zbb 对时序和资源的影响。FPU=NONE，含 L1 和 TAGE。只做分析，不生成比特流，不上板。Zbb 评估版不是正式 RTL，不合入。

## 2. 输入
| 项 | 内容 |
|---|---|
| 本卡提交 | 在共享检出 `G:\orca\EdRV32-Competition-2026` 里 `git fetch origin`，用 `git log -1 --format=%H origin/zc100116/gpu-dev -- tasks/win/20261201-129-cpu2-zbb-probe` 找到。共享检出里只允许 fetch/show/log/worktree add |
| 正式 RTL | 最后一次 RTL 提交 `1390d23c0`。`git worktree add -B win/20261201-129-cpu2-zbb-probe G:/orca/p129/EdRV32-Competition-2026 <本卡提交>`，记录 HEAD。结果也在这个 worktree 提交 |
| Zbb 评估版 | `git worktree add --detach G:/orca/p129z/EdRV32-Competition-2026 <本卡提交>`，再把其中 `tasks/win/20261201-129-cpu2-zbb-probe/src/` 的 4 个 `.v` 复制到同一 worktree 的 `rtl/cpu2/`，覆盖同名文件。复制后 `git status --short` 应只有这 4 个文件有修改，结果写入 result.md。这个 worktree 不提交 |
| W2 工程 | 正式 `G:\orca\p129\EdRV32-FPGA\cpu2_core2`，Zbb `G:\orca\p129z\EdRV32-FPGA\cpu2_core2`；顶层 `edrv32_fpga_probe_cpu2_core2_top`；`edrv32_probe 2`；文件列表 `rtl/filelists/cpu2_probe_core2.f` |
| W1 工程 | 正式 `G:\orca\p129\EdRV32-FPGA\cpu2_core1`，Zbb `G:\orca\p129z\EdRV32-FPGA\cpu2_core1`；顶层 `edrv32_fpga_probe_cpu2_core1_top`；`edrv32_probe 1`；文件列表 `rtl/filelists/cpu2_probe_core1.f` |
| 流程脚本 | `fpga/scripts/flow_probe_cpu2_core.tcl`（4 个工程共用）；约束和导入脚本按 `edrv32_probe` 选择 |
| 设计说明 | `docs/design/2026-11-30-cpu2-rewrite-microarch.md` 的“卡 128 后的时序修改”和“Zbb 评估” |

单时钟 `clk_i`，约束 6.061 ns，没有 PLL。探针顶层、约束和流程与卡 128 相同。正式 RTL 相对卡 128：D$ store 冲突比较只用已寄存的地址；W2 的有符号比较由减法借位得到。Zbb 评估版在正式 RTL 上增加完整的 Zbb（拆分版），新模块 `edrv32_cpu2_zbb` 写在 `edrv32_cpu2_alu.v` 中，文件列表不变。

## 3. 环境
PDS 2022.2-SP6.1（`G:\Program\pango\PDS_2022.2-SP6.1\bin`），PG2L200H-6 FBB676。

4 个工程各用自己的目录和驱动脚本，**同时最多跑 3 个**，顺序为正式 W2、Zbb W2、正式 W1、Zbb W1。导入脚本按 `../../EdRV32-Competition-2026` 找仓库，p129 和 p129z 下的工程分别指向各自的 worktree。驱动脚本里 `edrv32_ip_dir` 设为各自的 `<工程>/ipcore`。卡 115、123～128 的目录都不动；不删除任何已有目录，也不做递归删除。提取脚本的路径要指向本卡，不能写入以前卡的目录。

## 4. 需要的 IP
10 种 IP 的种类、参数和实例数都与卡 128 相同（`ip_ram_cpu2_cache_dtag`：W2 4 个、W1 2 个；`ip_lutram_cpu2_rf`：W2 8 个、W1 2 个）。Zbb 不增加 IP。把卡 128 工程 `G:\orca\p128\EdRV32-FPGA\cpu2_core2\ipcore` 的 `.idf` 和初始化文件分别复制到两个 W2 工程的 `ipcore\<IP名>\`，`cpu2_core1\ipcore` 的复制到两个 W1 工程，由流程脚本用 `ip_generate.exe -i` 重新生成；生成后核对模块名、端口、位宽、深度、读延迟，不一致就停下来用 ask 报告，不改包装模块。

## 5. 操作步骤（全部由 Windows Codex 完成）
| 步骤 | 内容 |
|---|---|
| 1 | 按第 2 节建两个 worktree，记录 HEAD；在 p129z 中复制 4 个文件 |
| 2 | 按第 4 节为 4 个工程准备 IP |
| 3 | 在各自工程目录写本地驱动 `run_core2.tcl` 或 `run_core1.tcl`（设置 `edrv32_probe`、`edrv32_project_dir`、`edrv32_ip_dir`，再 `source` 对应 worktree 里的 `flow_probe_cpu2_core.tcl`）。执行 `pds_shell.exe -file run_core2.tcl -work_dir <工程目录> -project_name cpu2_core2`，W1 用 `run_core1.tcl`、`cpu2_core1`。每行输出加时间戳写入 `run_core2.log`、`run_core1.log`（做法同卡 128），后台运行，按第 3 节的顺序和上限启动 |
| 4 | **监控**：每 1～2 分钟看一次正在运行的日志，各打印一行进度（版本、配置、阶段、布线轮次、未布通数、已用时间、WNS）。布局后的 `Worst slack is ... after placement` 不低于 -3 ns 时打印并继续；低于 -3 ns，或者日志超过 30 分钟没有新行，用 ask 报告，附上进程两次相隔 2 分钟的 CPU 秒数和内存。worker 不自行停止 |
| 5 | 任一阶段报错：该工程停下，把错误原文和所在阶段用 ask 发给协调者，不改 RTL、约束或脚本后自行重跑，其他工程继续。`Flow-0048 ... ip_lutram_cpu2_rf.idf is not supported` 和 `Flow-0163` 两行已知，不用 ask |
| 6 | 从原生报告整理第 6 节产物；找不到的字段写"未取得"，不推算 |
| 7 | 提交 `result.md` 和 `artifacts/`，提交信息 `win: 129 results`，只推送 `win/20261201-129-cpu2-zbb-probe` |
| 8 | 收尾：两个 worktree 和 4 个工程目录都保留，不删除；共享检出不切分支 |

## 6. 产物（`tasks/win/20261201-129-cpu2-zbb-probe/artifacts/` 下的 `w2/`、`w1/`、`zbb_w2/`、`zbb_w1/`，各一套）
- `timing_summary.txt`：clk 的 WNS/TNS/WHS/THS、违例端点数和估算频率（原文）；
- `setup_top200.txt`：最差 200 条 setup 路径，一行一条（起点、终点、裕量、逻辑级数）；
- `setup_top20_detail.txt`：最差 20 条 setup 路径的逐级明细（每级实例/引脚、单元类型、增量延迟、扇出）；
- `hold_top20.txt`：最差 20 条 hold 路径；
- `resource_summary.txt`：LUT、FF、DRM、APM、分布式 RAM、IO 的使用数和百分比；`resource_hier.txt`：按模块层次的资源；
- `clm.txt`：CLM 占用（CLMA/CLMS）和控制集数量（详细 map 报告原文）；
- `stages.tsv`：各阶段用时；`run.log`：日志首尾各 200 行和全部 Error/Critical Warning 行；
- 原生报告的完整文件只写 Windows 本地路径，不提交。

## 7. 派卡前的资源估算（CLAUDE.md 10.3）和卡 128 的路径类别
Yosys `synth_xilinx -nobram`，RAM 黑盒，分模块综合，各行不含子模块。单位 LUT/FF。“卡 128”列是 PDS 实测，RTL 为 07a2c7d5f，其中 backend2/backend 和 frontend 含子模块。W1 没有单列的 alu。

| 模块 | W2 PDS（卡 128） | W2 正式 | W2 Zbb | W1 PDS（卡 128） | W1 正式 | W1 Zbb |
|---|---:|---:|---:|---:|---:|---:|
| backend2（W2）/ backend（W1） | 5431 / 2658 | 2924 / 1854 | 3017 / 1858 | 3591 / 2187 | 2068 / 1335 | 2125 / 1338 |
| alu（仅 W2，2 个，各） | 411 / 0；368 / 0 | 539 / 0 | 594 / 0 | — | — | — |
| zbb（仅 Zbb 版，1 个） | — | — | 389 / 0 | — | — | 389 / 0 |
| csr | 960 / 580 | 1157 / 589 | 1157 / 589 | 898 / 580 | 1157 / 589 | 1157 / 589 |
| csr_check | 9 / 0 | 20 / 0 | 20 / 0 | 14 / 0 | 20 / 0 | 20 / 0 |
| div | 623 / 385 | 716 / 384 | 716 / 384 | 623 / 385 | 716 / 384 | 716 / 384 |
| mul（APM 4） | 119 / 69 | 147 / 69 | 147 / 69 | 85 / 37 | 147 / 69 | 147 / 69 |
| cache_pma（2 个，各） | 8 / 0；4 / 0 | 16 / 0 | 16 / 0 | 6 / 0；4 / 0 | 16 / 0 | 16 / 0 |
| ib2（W2）/ ib（W1） | 494 / 421 | 708 / 425 | 746 / 425 | 431 / 361 | 457 / 365 | 457 / 365 |
| frontend | 1324 / 1121 | 1161 / 820 | 1161 / 820 | 1329 / 1106 | 1133 / 818 | 1133 / 818 |
| tage | 301 / 331 | 433 / 371 | 433 / 371 | 303 / 319 | 433 / 371 | 433 / 371 |
| dcache | 1250 / 816 | 1976 / 806 | 1964 / 806 | 1241 / 816 | 1936 / 806 | 1915 / 806 |
| icache | 88 / 130 | 209 / 124 | 209 / 124 | 88 / 130 | 209 / 124 | 209 / 124 |
| cache_ctrl | 56 / 161 | 164 / 166 | 164 / 166 | 54 / 161 | 164 / 166 | 164 / 166 |
| 合计（PDS 为 `u_core`） | 8643 / 5307 | 10725 / 5608 | 11343 / 5612 | 6734 / 4761 | 8472 / 5027 | 8897 / 5030 |
| 打平合计 | — | 10177 / 5178 | 10748 / 5185 | — | 7959 / 4650 | 8303 / 4654 |

正式版和 Zbb 版的 dcache RTL 相同，LUT 差别来自 Yosys 优化结果。W1 的 mul 有 64 LUT、66 FF 属于用不到的低位输出，分模块综合没有删除，打平后会删掉。RAM 和 APM 的实例都没有变：预计 DRM W2 24.5、W1 23.5，APM 都是 4。

整核目标：W2 ≤ 14k LUT、≤ 7k FF、≤ 34 DRM、4 APM；W1 ≤ 9k LUT、≤ 5k FF、≤ 30 DRM、4 APM。设计说明没有给子模块单独的预算，按整核比较：两个版本 W2 的分模块估算和 W1 的打平估算都在目标内。**探针顶层的输入输出寄存器会计入 PDS 总数，资源要同时列出 `u_core` 和总数**，用 `u_core` 与目标比较。result.md 里逐项和 PDS 的 resource_hier 对比。

卡 128 的路径类别（起点 → 终点，最差裕量 ns）：

| 配置 | 起点 → 终点 | 卡 128 | 正式 RTL |
|---|---|---:|---|
| W2 | `em0_fwd_r` → `redir_valid_r` / `em0_valid_r` / `em1_valid_r` | −0.306 / −0.074 / −0.022 | 改 |
| W2 | `em0_fwd_r` → `em_tval_r` / `em_cause_r` | −0.073 / −0.031 | 改 |
| W2 | `de0_sel2_r` → `em0_done_r` / `m_conflict_r` | −0.189 / −0.184 | 改 |
| W2 | `de0_sel1_r` → `em0_res_r` / `em0_fwd_r` | −0.280 / −0.035 | 未改 |
| W2 | `de0_sel2_r` → `em_tval_r` | −0.044 | 未改 |
| W1 | `mw_res_r` → `m_conflict_r` | +0.082 | 改 |

## 8. 通过判据
4 个工程都跑完布局布线，并给出第 6 节产物。时序是否满足 165 MHz 不影响本卡完成，如实报告。

## 9. result.md 模板
```
# 卡 129 结果
- HEAD；p129z 复制后的 git status
- IP：来源；核对结果；4 个工程的 dtag、RF 实例数
## 正式 W2、正式 W1、Zbb W2、Zbb W1（各写一份）
- 是否布通；布局后 WNS；WNS/TNS/WHS/THS；违例端点数；估算频率
- LUT/FF/DRM/APM/分布式 RAM（`u_core` 和总数）；CLM 占用；控制集
- 最差 10 条 setup（起点→终点，裕量，级数）
- 最差 200 条按起点/终点寄存器（去掉位号）归类：条数、最差裕量
- 终点或中间节点属于 `u_zbb` 的 setup 路径（仅 Zbb 版）：最差 200 条中的条数和最差裕量；没有就写"不在最差 200 条"
- 各阶段用时
## 对比
- 正式 W2、W1 各与卡 128 对比：WNS/TNS、违例端点数、频率、LUT、FF、DRM、APM、CLM 并列
- Zbb W2、W1 各与本卡正式版对比，同上
- 第 7 节列出的路径类别：4 个工程中对应配置最差 200 条里的条数和最差裕量，没有出现写"不在最差 200 条"
## 与派卡前估算对比
- 第 7 节各模块 LUT/FF：Yosys 估算 vs PDS
## 问题与偏离
## 本地路径
- 工程、原生报告、日志
```
