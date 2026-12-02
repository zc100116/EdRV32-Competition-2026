# 卡 143：CPU v3（W3）第 2 轮时序修改的整核探针，两个工程并行（165 MHz，Windows worker 命令行后台运行）

## 1. 目标
在 PG2L200H-6 上用 `pds_shell` 对两个 W3 整核各做一次综合和布局布线，约束 165 MHz（6.061 ns），默认布局种子，各跑一次，两个工程同时运行。只做分析，不生成比特流，不上板。
- `w3a`：主线，第 2 轮时序修改；
- `w3b`：在 `w3a` 上只改整数发射队列的选择方式（按位置而不是按年龄），用来比较频率。

## 2. 输入
| 项 | 内容 |
|---|---|
| 本卡提交 | 在共享检出 `G:\orca\EdRV32-Competition-2026` 里 `git fetch origin`，用 `git log -1 --format=%H origin/zc100116/cpu3-dev -- tasks/win/20261202-143-cpu3-timing2-probe` 找到。共享检出里只允许 fetch/show/log/worktree add |
| `w3a` 的 RTL | 本卡提交。`git worktree add -B win/20261202-143-cpu3-timing2-probe G:/orca/p143/EdRV32-Competition-2026 <本卡提交>`，记录 HEAD。结果在这个 worktree 提交 |
| `w3b` 的 RTL | 提交 `6f63fd15ddacb955858a1e37ea75c6c66a768e35`（分支 `origin/zc100116/cpu3-exp-possel`）。`git worktree add --detach G:/orca/p143b/EdRV32-Competition-2026 6f63fd15ddacb955858a1e37ea75c6c66a768e35`，记录 HEAD；这个 worktree 只用来读 RTL，不提交 |
| 流程脚本 | 各自 worktree 里的 `fpga/scripts/flow_probe_cpu3_core.tcl`（导入 `import_probe_cpu3_core_top.tcl`），不设置布局种子 |
| 设计说明 | `docs/spec/cpu-v3-spec.md`、`docs/design/2026-12-01-cpu3-microarch.md` |

| 工程目录 | 工程名 | RTL 来自 | 顶层 | 文件列表 |
|---|---|---|---|---|
| `G:\orca\p143\EdRV32-FPGA\w3a` | `w3a` | `G:/orca/p143/...` | `edrv32_fpga_probe_cpu3_core_top` | `rtl/filelists/cpu3_probe.f` |
| `G:\orca\p143b\EdRV32-FPGA\w3b` | `w3b` | `G:/orca/p143b/...` | 同上 | 同上 |

核实例在 `u_core`。导入脚本按工程目录的 `../../EdRV32-Competition-2026` 找仓库，所以 `w3b` 的工程必须放在 `p143b` 下，确认日志里 `edrv32: repo` 一行指向各自的 worktree。

## 3. 环境
PDS 2022.2-SP6.1（`G:\Program\pango\PDS_2022.2-SP6.1\bin`），PG2L200H-6 FBB676。只用本卡自己的目录、驱动脚本和 ipcore；其他卡的目录都不动，不删除任何已有目录。提取脚本的路径要指向本卡。

## 4. 需要的 IP（14 种）
与卡 142 完全相同：从 `G:\orca\p142\EdRV32-FPGA\w3\ipcore` 复制 `.idf` 和初始化文件到两个工程各自的 ipcore，由流程脚本 `ip_generate.exe -i` 重新生成。生成后核对模块名、端口、位宽、深度、读延迟，不一致就停下来用 ask 报告。实例数应与卡 142 相同，不同在 result.md 写明。

## 5. 操作步骤（全部由 Windows Codex 完成）
| 步骤 | 内容 |
|---|---|
| 1 | 按第 2 节建两个 worktree，记录 HEAD；按第 4 节准备两个工程的 IP |
| 2 | 每个工程写一个本地驱动（设置 `edrv32_project_dir`、`edrv32_ip_dir`，再 `source` 对应 worktree 的 `flow_probe_cpu3_core.tcl`），用 `pds_shell.exe -file <驱动> -work_dir <工程目录> -project_name <工程名>` 后台运行，两个同时启动，每行输出加时间戳分别写入各自的 `run_full.log`（做法同卡 142） |
| 3 | 每 1～2 分钟看一次两个日志，每个工程打印一行进度（阶段、布线轮次、未布通数、已用时间、WNS）。布局后的 WNS 低于 -3 ns，或者日志超过 30 分钟没有新行，用 ask 报告，不自行停止 |
| 4 | 任一阶段报错：停下这个工程，把错误原文和所在阶段用 ask 发给协调者，不改 RTL、约束或脚本，不自行重跑。`Flow-0048 ... .idf is not supported` 和 `Flow-0163` 两行已知，不用 ask |
| 5 | 两个都结束后，从原生报告整理第 6 节产物；找不到的字段写"未取得"，不推算 |
| 6 | 在 `G:/orca/p143/...` 提交 `result.md` 和 `artifacts/`，提交信息 `win: 143 results`，只推送 `win/20261202-143-cpu3-timing2-probe`，随后立刻发 worker_done。worktree 和工程目录都保留，共享检出不切分支 |

## 6. 产物（`tasks/win/20261202-143-cpu3-timing2-probe/artifacts/w3a/` 和 `artifacts/w3b/`，各一套）
- `timing_summary.txt`：clk 的 WNS/TNS/WHS/THS、违例端点数和估算频率（原文）；
- `setup_top200.txt`：最差 200 条 setup 路径，一行一条（起点、终点、裕量、逻辑级数）；
- `setup_top20_detail.txt`：最差 20 条 setup 路径的逐级明细（每级实例/引脚、单元类型、增量延迟、扇出）；
- `hold_top20.txt`：最差 20 条 hold 路径；
- `resource_summary.txt`：LUT、FF、DRM、APM、分布式 RAM 的使用数和百分比，以及 CLMA/CLMS 占用和控制集数；
- `resource_hier.txt`：按模块层次的资源（展开到 `u_core` 下一级和二级）。

## 7. 派卡前的资源估算（CLAUDE.md 10.3）
以卡 142 的 PDS 结果为基准（u_core 13198 LUT / 6963 FF，DRM 27.5，APM 4，各模块见卡 142 result.md）。本卡改动都很小：
- `w3a`（相对卡 142 的 RTL 60527b6e6）：LSU 等待表的设备 load 头部比较和重新执行的取消各晚一拍（+约 25 FF）；store 数据先寄存再写 store 队列（+37 FF）；B 槽源寄存器用重命名表原值查忙位（新增 14 位端口，LUT 略减）；ROB walk 读地址改为寄存器（+11 FF）；ROB 头部的 load/store 当拍提交（+约 10 LUT）。预计 u_core 约 13.2K LUT / 7.05K FF，DRM、APM 不变。
- `w3b`：再去掉整数队列 12×12 的年龄矩阵（-66 FF，约 -100 LUT），改为按位置优先选择。

要跟踪的路径类别（取最差 200 条里的最差裕量，两个工程分别给出，并与卡 142 对比；没有出现写"不在最差 200 条"）：
1. `u_rob/head_r` → `u_lsu/rp1_valid_r`（卡 142 -0.333）；
2. `u_iq` 整数队列 `req0_r/req1_r` → `req0_r/req1_r`、`g_mem` 的 req/block/wait/mark（-0.321）；
3. `u_rename/dp_a_pd_o` → `u_iq/g_mem.block_r`（-0.268）；
4. `u_align/*_instr_o`、`u_rob/tail_r`、`u_rob/head_r` → `u_rename/g_map.map_r`（-0.237）；
5. `u_lsu/sd_ptr_r` → store 数据 LUTRAM 或 `dev_wdata_o`（-0.198）；
6. `u_rob/walk_r` → `u_fetch/u_tage/fold_*`（-0.186）；`u_exec/ex1_*` → `u_lsu/ag_base_r` 或 `u_exec/ex0_*`（-0.167）；`u_fetch/f1_pc_r` → I$（-0.119）；
7. 本轮最差 20 条里的其他路径；新出现的 `u_rob` 头部提交相关路径（`cm0`/`head_r` 等）单独列出。

本卡 RTL 的核级仿真（第 9 轮）与本卡并行进行，结果由协调者另行核对，不影响本卡操作。

## 8. 通过判据
跑完布局布线，并给出第 6 节产物。时序是否满足 165 MHz 不影响本卡完成，如实报告。

## 9. result.md 模板（正文不超过约 100 行，明细放在 artifacts）
```
# 卡 143 结果
- 两个 worktree 的 HEAD；IP 来源和核对结果；各 IP 实例数
## 汇总（w3a、w3b 各一行）
工程 | 布局后 WNS | WNS | TNS | 违例端点 | WHS slow/fast | 估算频率 | u_core LUT/FF | 总数 LUT/FF | DRM/APM | 分布式 RAM | CLMA/CLMS | 控制集
## 最差 10 条 setup（起点→终点，裕量，级数）
## 第 7 节路径类别：w3a、w3b 与卡 142 对比
## 按模块的 LUT/FF（u_core 下一级，w3a、w3b 两列），与卡 142 对比
## 问题与偏离
## 本地路径
```
