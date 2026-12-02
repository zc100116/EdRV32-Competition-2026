# 卡 148：CPU v3（W3）三发射时序第 2 轮的整核探针（165 MHz，Windows worker 命令行后台运行）

## 1. 目标
在 PG2L200H-6 上用 `pds_shell` 对时序第 2 轮修改后的三发射 W3 整核做一次综合和布局布线，约束 165 MHz（6.061 ns），默认布局种子，只跑一次。只做分析，不生成比特流，不上板。

## 2. 输入
| 项 | 内容 |
|---|---|
| 本卡提交 | 在共享检出 `G:\orca\EdRV32-Competition-2026` 里 `git fetch origin`，用 `git log -1 --format=%H origin/zc100116/cpu3-dev -- tasks/win/20261202-148-cpu3-iq-timing-probe2` 找到。共享检出里只允许 fetch/show/log/worktree add |
| RTL | 本卡提交。`git worktree add -B win/20261202-148-cpu3-iq-timing-probe2 G:/orca/p148/EdRV32-Competition-2026 <本卡提交>`，记录 HEAD。结果在这个 worktree 提交 |
| 流程脚本 | worktree 里的 `fpga/scripts/flow_probe_cpu3_core.tcl`（导入 `import_probe_cpu3_core_top.tcl`），不设置布局种子 |
| 设计说明 | `docs/spec/cpu-v3-spec.md` v0.7、`docs/design/2026-12-02-cpu3-3wide.md` |

| 工程目录 | 工程名 | 顶层 | 文件列表 |
|---|---|---|---|
| `G:\orca\p148\EdRV32-FPGA\w3` | `w3` | `edrv32_fpga_probe_cpu3_core_top` | `rtl/filelists/cpu3_probe.f` |

核实例在 `u_core`。导入脚本按工程目录的 `../../EdRV32-Competition-2026` 找仓库，确认日志里 `edrv32: repo` 一行指向 `G:/orca/p148/EdRV32-Competition-2026`。

## 3. 环境
PDS 2022.2-SP6.1（`G:\Program\pango\PDS_2022.2-SP6.1\bin`），PG2L200H-6 FBB676。只用本卡自己的目录、驱动脚本和 ipcore；其他卡的目录都不动，不删除任何已有目录。提取脚本的路径要指向本卡。

## 4. 需要的 IP（15 种）
与卡 147 完全相同：从 `G:\orca\p147\EdRV32-FPGA\w3\ipcore` 复制 `.idf` 和初始化文件，由流程脚本 `ip_generate.exe -i` 重新生成。生成后核对模块名、端口、位宽、深度、读延迟，不一致就停下来用 ask 报告。实例数应与卡 147 相同，不同在 result.md 写明。

## 5. 操作步骤（全部由 Windows Codex 完成）
| 步骤 | 内容 |
|---|---|
| 1 | 按第 2 节建 worktree，记录 HEAD；按第 4 节准备 ipcore |
| 2 | 写一个本地驱动（设置 `edrv32_project_dir`、`edrv32_ip_dir`，再 `source` worktree 里的 `flow_probe_cpu3_core.tcl`），用 `pds_shell.exe -file <驱动> -work_dir <工程目录> -project_name w3` 后台运行，每行输出加时间戳写入 `run_full.log`（做法同卡 147） |
| 3 | 每 1～2 分钟看一次日志，在终端打印一行进度（阶段、布线轮次、未布通数、已用时间、WNS），不向协调者发心跳消息。布局后的 WNS 低于 -3 ns，或者日志超过 30 分钟没有新行，用 ask 报告，不自行停止 |
| 4 | 任一阶段报错：停下来，把错误原文和所在阶段用 ask 发给协调者，不改 RTL、约束或脚本，不自行重跑。`Flow-0048 ... .idf is not supported` 和 `Flow-0163` 两行已知，不用 ask |
| 5 | 结束后从原生报告整理第 6 节产物；找不到的字段写"未取得"，不推算 |
| 6 | 在 `G:/orca/p148/...` 提交 `result.md` 和 `artifacts/`，提交信息 `win: 148 results`，只推送 `win/20261202-148-cpu3-iq-timing-probe2`，随后立刻发 worker_done。worktree 和工程目录保留，共享检出不切分支 |

## 6. 产物（`tasks/win/20261202-148-cpu3-iq-timing-probe2/artifacts/`）
- `timing_summary.txt`：clk 的 WNS/TNS/WHS/THS、违例端点数和估算频率（原文）；
- `setup_top200.txt`：最差 200 条 setup 路径，一行一条（起点、终点、裕量、逻辑级数）；
- `setup_top20_detail.txt`：最差 20 条 setup 路径的逐级明细（每级实例/引脚、单元类型、增量延迟、扇出）；
- `hold_top20.txt`：最差 20 条 hold 路径；
- `resource_summary.txt`：LUT、FF、DRM、APM、分布式 RAM 的使用数和百分比，以及 CLMA/CLMS 占用和控制集数；
- `resource_hier.txt`：按模块层次的资源（展开到 `u_core` 下一级和二级）。

## 7. 派卡前的资源估算（CLAUDE.md 10.3）
基准是卡 147（u_core 18702 LUT / 8412 FF，u_iq 4285 / 1726，DRM 30.5，APM 4）。本卡相对卡 147 有三处修改：
- `u_iq` fb06a774：分支取消的 ROB 比较提前两拍算好存入每项（每个整数和访存表项 +2 FF），`kill` 只剩"重定向有效 且 该位"；
- `u_lsu` 8f450cc8：`fail_o` 不再包含分支取消的 ROB 比较；
- `u_iq` 24074559：被 ALU 广播唤醒的源只记一位"上一拍被唤醒"，下一拍从寄存后的广播标记 `s1_mark_r` 取标记（每个源 +1 FF），`bc_mark` 不再扇出到各源。

预计 `u_iq` 约 4.3K LUT（±100）、FF 增加约 100 到 1.83K，`u_lsu` 不变，u_core 约 18.7K LUT / 8.5K FF；DRM、APM 不变。

要跟踪的路径类别（取最差 200 条里的最差裕量，与卡 147 对比；没有出现写"不在最差 200 条"）：
1. 起点 `u_exec/ex0_rob_r` 或 `ex_br_rob` 的路径（卡 147 −1.721，经 `u_lsu` 的 ROB 比较到 `fail` 和整数队列选择）；
2. 整数队列唤醒选择环：`g_int` 的 `reqa_r` → 选择 → 广播 → 源比较 → `wait_r`/`woke_r`/`mark_r`/`reqa_r`（卡 147：到 `mark_o` −1.552，到 `reqa_r` −1.465，到 `wait_r` −1.222）；
3. 选择 → RR 载荷：`reqa_r` → `rr0/rr1/rr2_data_o`（卡 147 −1.379）；
4. 访存队列：`g_mem` 的 req/block/wait/mark（卡 147 −1.414）；
5. 重命名：`u_rename/dp_pd_o`、`u_align/s_instr_o`、`u_rob/head_r` → `u_rename/g_map.map_r`（卡 147 −1.330 / −1.224 / −1.205）；
6. 本轮最差 20 条里的其他路径，以及最差 200 条按起点模块的分布（每个 `u_core` 下一级模块：条数、最差裕量）。

本卡 RTL 的核级仿真与本卡并行进行，结果由协调者另行核对，不影响本卡操作。

## 8. 通过判据
跑完布局布线，并给出第 6 节产物。时序是否满足 165 MHz、资源是否在估算内都不影响本卡完成，如实报告。

## 9. result.md 模板（正文不超过约 100 行，明细放在 artifacts）
```
# 卡 148 结果
- worktree HEAD；IP 来源和核对结果；各 IP 实例数
## 汇总
布局后 WNS | WNS | TNS | 违例端点 | WHS slow/fast | 估算频率 | u_core LUT/FF | 总数 LUT/FF | DRM/APM | 分布式 RAM | CLMA/CLMS | 控制集
## 最差 10 条 setup（起点→终点，裕量，级数）
## 第 7 节路径类别（与卡 147 对比）；最差 200 条按起点模块的分布
## 按模块的 LUT/FF（u_core 下一级，与卡 147 和第 7 节估算对比）
## 问题与偏离
## 本地路径
```
