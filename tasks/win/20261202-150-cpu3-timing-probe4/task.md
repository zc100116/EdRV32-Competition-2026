# 卡 150：CPU v3（W3）三发射时序第 4 轮的整核探针（165 MHz，Windows worker 命令行后台运行）

## 1. 目标
在 PG2L200H-6 上用 `pds_shell` 对时序第 4 轮修改后的三发射 W3 整核做一次综合和布局布线，约束 165 MHz（6.061 ns），默认布局种子，只跑一次。只做分析，不生成比特流，不上板。

## 2. 输入
| 项 | 内容 |
|---|---|
| 本卡提交 | 在共享检出 `G:\orca\EdRV32-Competition-2026` 里 `git fetch origin`，用 `git log -1 --format=%H origin/zc100116/cpu3-dev -- tasks/win/20261202-150-cpu3-timing-probe4` 找到。共享检出里只允许 fetch/show/log/worktree add |
| RTL | 本卡提交。`git worktree add -B win/20261202-150-cpu3-timing-probe4 G:/orca/p150/EdRV32-Competition-2026 <本卡提交>`，记录 HEAD。结果在这个 worktree 提交 |
| 流程脚本 | worktree 里的 `fpga/scripts/flow_probe_cpu3_core.tcl`（导入 `import_probe_cpu3_core_top.tcl`），不设置布局种子 |
| 设计说明 | `docs/spec/cpu-v3-spec.md` v0.7、`docs/design/2026-12-02-cpu3-3wide.md` |

| 工程目录 | 工程名 | 顶层 | 文件列表 |
|---|---|---|---|
| `G:\orca\p150\EdRV32-FPGA\w3` | `w3` | `edrv32_fpga_probe_cpu3_core_top` | `rtl/filelists/cpu3_probe.f` |

核实例在 `u_core`。导入脚本按工程目录的 `../../EdRV32-Competition-2026` 找仓库，确认日志里 `edrv32: repo` 一行指向 `G:/orca/p150/EdRV32-Competition-2026`。

## 3. 环境
PDS 2022.2-SP6.1（`G:\Program\pango\PDS_2022.2-SP6.1\bin`），PG2L200H-6 FBB676。只用本卡自己的目录、驱动脚本和 ipcore；其他卡的目录都不动，不删除任何已有目录。提取脚本的路径要指向本卡。

## 4. 需要的 IP（15 种）
与卡 149 完全相同：从 `D:\orca\p149\EdRV32-FPGA\w3\ipcore`（卡 149 临时放在 D 盘） 复制 `.idf` 和初始化文件，由流程脚本 `ip_generate.exe -i` 重新生成。生成后核对模块名、端口、位宽、深度、读延迟，不一致就停下来用 ask 报告。实例数应与卡 149 相同，不同在 result.md 写明。

## 5. 操作步骤（全部由 Windows Codex 完成）
| 步骤 | 内容 |
|---|---|
| 1 | 按第 2 节建 worktree，记录 HEAD；按第 4 节准备 ipcore |
| 2 | 写一个本地驱动（设置 `edrv32_project_dir`、`edrv32_ip_dir`，再 `source` worktree 里的 `flow_probe_cpu3_core.tcl`），用 `pds_shell.exe -file <驱动> -work_dir <工程目录> -project_name w3` 后台运行，每行输出加时间戳写入 `run_full.log`（做法同卡 149） |
| 3 | 每 1～2 分钟看一次日志，在终端打印一行进度（阶段、布线轮次、未布通数、已用时间、WNS），不向协调者发心跳消息。布局后的 WNS 低于 -3 ns，或者日志超过 30 分钟没有新行，用 ask 报告，不自行停止 |
| 4 | 任一阶段报错：停下来，把错误原文和所在阶段用 ask 发给协调者，不改 RTL、约束或脚本，不自行重跑。`Flow-0048 ... .idf is not supported` 和 `Flow-0163` 两行已知，不用 ask |
| 5 | 结束后从原生报告整理第 6 节产物；找不到的字段写"未取得"，不推算 |
| 6 | 在 `G:/orca/p150/...` 提交 `result.md` 和 `artifacts/`，提交信息 `win: 150 results`，只推送 `win/20261202-150-cpu3-timing-probe4`。共享检出不切分支；本卡自己的 worktree 和工程目录保留（下一张卡的 IP 来源） |
| 7 | 推送成功后清理上两张卡的目录（它们的结果已在 origin）：在共享检出执行 `git -C G:/orca/EdRV32-Competition-2026 worktree remove --force D:/orca/p149/EdRV32-Competition-2026`，再删除整个 `D:/orca/p149`；对 `G:/orca/p148` 做同样两步；最后 `git worktree prune`。不删分支，不动其他目录。任何一步被权限策略拒绝：不要换别的方法重试，把被拒绝的命令原文写进 worker_done |
| 8 | 立刻发 worker_done（结论数字、分支名、第 7 步每个目录是否已删除） |

## 6. 产物（`tasks/win/20261202-150-cpu3-timing-probe4/artifacts/`）
- `timing_summary.txt`：clk 的 WNS/TNS/WHS/THS、违例端点数和估算频率（原文）；
- `setup_top200.txt`：最差 200 条 setup 路径，一行一条（起点、终点、裕量、逻辑级数）；
- `setup_top20_detail.txt`：最差 20 条 setup 路径的逐级明细（每级实例/引脚、单元类型、增量延迟、扇出）；
- `setup_class_detail.txt`：按第 7 节"逐级明细的额外要求"选出的路径的逐级明细；
- `hold_top20.txt`：最差 20 条 hold 路径；
- `resource_summary.txt`：LUT、FF、DRM、APM、分布式 RAM 的使用数和百分比，以及 CLMA/CLMS 占用和控制集数；
- `resource_hier.txt`：按模块层次的资源（展开到 `u_core` 下一级和二级）。

## 7. 派卡前的资源估算（CLAUDE.md 10.3）
基准是卡 149（u_core 18563 LUT / 8513 FF，DRM 30.5，APM 4）。本卡相对卡 149 有两处修改，都是同逻辑的结构调整，资源基本不变（±50 LUT）：
- `u_rename` 84cefae4：三个槽的接收链先不算 `space_w`（含 `dp_ready_i`、`walk_i`），最后再与它相与；
- 顶层 54b00ce8：取指重定向的数据选择（pc、FTQ 号、位置、taken、call）改用 `ex_br_valid_w`，ROB walk 只留在 valid 上。

要跟踪的路径类别（取最差 200 条里的最差裕量，与卡 149 对比；没有出现写"不在最差 200 条"）：
1. 起点 `u_rob/walk_cp_r` 的路径（卡 149：到 `u_fetch/u_tage/fold_*_r` −1.054）；
2. 整数队列唤醒选择环：`g_int` 的 `reqa_r` → `reqa_r`/`wait_r`/`woke_r`（卡 149 −1.033 / −0.892 / −0.759）；
3. 重命名：`u_rename/dp_valid_o` → `g_map.map_r`（−0.765）、`u_align/s_instr_o` → `g_map.map_r`（−0.919）、`u_rename/dp_valid_o` → `u_iq` 载荷 LUTRAM（−0.880）；
4. RR 载荷：`reqa_r` → `rr*_data_o`（−0.819）；
5. load 结果 → 执行操作数：D$ 数据/标签 RAM → `u_exec`、`u_lsu/ag_base_r`（−0.680 / −0.687）。

**逐级明细的额外要求**：`setup_class_detail.txt` 给上面 1～5 类各自最差的一条路径的逐级明细，以及最差 200 条里起点和终点（去掉位号）组合不同的前 10 类各自最差一条的逐级明细（与前面重复的不用再给）。

本卡 RTL 的核级仿真与本卡并行进行，结果由协调者另行核对，不影响本卡操作。

## 8. 通过判据
跑完布局布线，并给出第 6 节产物。时序是否满足 165 MHz、资源是否在估算内都不影响本卡完成，如实报告。

## 9. result.md 模板（正文不超过约 100 行，明细放在 artifacts）
```
# 卡 150 结果
- worktree HEAD；IP 来源和核对结果；各 IP 实例数
## 汇总
布局后 WNS | WNS | TNS | 违例端点 | WHS slow/fast | 估算频率 | u_core LUT/FF | 总数 LUT/FF | DRM/APM | 分布式 RAM | CLMA/CLMS | 控制集
## 最差 10 条 setup（起点→终点，裕量，级数）
## 第 7 节路径类别（与卡 149 对比）；最差 200 条按起点模块的分布
## 按模块的 LUT/FF（u_core 下一级，与卡 149 和第 7 节估算对比）
## 问题与偏离
## 本地路径
```
