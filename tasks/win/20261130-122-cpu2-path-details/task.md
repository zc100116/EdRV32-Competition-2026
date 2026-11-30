# 卡 122：从卡 115 第 2 轮的原生时序报告补取路径逐级明细（只读）

## 1. 目标
从卡 115 第 2 轮已完成工程的原生 report_timing 报告中，摘出指定几条路径的完整逐级明细，供 CPU 按实际失败根因整改。

## 2. 输入
- 工程：`G:\orca\p115\EdRV32-FPGA\cpu2_core1`（W1）、`G:\orca\p115\EdRV32-FPGA\cpu2_core2`（W2），RTL 0856e2902，结果 31984e6a5。不重新综合、布局布线。
- 本卡提交：`git log -1 --format=%H origin/zc100116/gpu-dev -- tasks/win/20261130-122-cpu2-path-details`。新建 worktree：`git worktree add -B win/20261130-122-cpu2-path-details G:/orca/p122/EdRV32-Competition-2026 <本卡提交>`。共享检出里只允许 fetch/show/log/worktree add。

## 3. 环境
PDS 2022.2-SP6.1，PG2L200H-6 FBB676。

## 4. IP
无。

## 5. 步骤（全部由 Windows Codex 完成）
1. 找到两个工程 report_timing 阶段生成的原生时序报告（卡 115 用它提取了 setup_top200 和 top20 明细，含 200 条路径）。对下表每一组，在报告中找该起点到该终点前缀的最差一条路径，原样摘出完整逐级明细：每一级的实例/引脚、单元类型、增量延迟、累计延迟、扇出，以及路径头部的 slack、数据到达时间、要求时间和时钟偏斜。

   | 编号 | 工程 | 起点前缀 | 终点前缀 |
   |---|---|---|---|
   | A | W1 | `u_core/u_alu/g_pipe0.wb_data_r` | `u_core/u_lsu` 状态寄存器或 `u_core/u_dcache` RAM 引脚（取最差一条） |
   | B | W2 | `u_core/u_alu/g_pipe1.g_late.g_operand1.select_r` | `u_core/u_branch/redirect_pc_r` 或 `u_core/u_frontend/ex_predict_train_tag3_r`（两者各取一条） |
   | C | W2 | `u_core/u_issue/tail_r` | `u_core/u_frontend/u_ib/g_dual_head.g_cache.payload_r` |
   | D | W2 | `u_core/u_icache/g_way` 下 `g_dual.u_tag1` 的 RAM | `u_core/u_frontend/oldest_pc_r`（报告里终点如果是组合引脚，就沿路径一直写到实际的寄存器） |
   | E | W2 | `u_core/u_alu/g_pipe0.mem_result_select_r` | `u_core/u_alu` 下的 `mem_result_r` |

2. 报告里没有某组路径（例如不在 200 条之内）：先用 `pds_shell` 帮助确认 `report_timing` 的 `-from`/`-to`（或等价）选项，在已完成的工程上只针对该组生成一份报告，命令写进 result.md，不能改动工程设计；如果帮助里没有这类选项，就写"未取得"，并写明查过的帮助内容。
3. 结果写成 `result.md` 和 `artifacts/path_details.txt`（每组一节，标注来源文件和行号）。提交信息 `win: 122 results`，只推送 `win/20261130-122-cpu2-path-details`。然后 `git worktree remove G:/orca/p122/EdRV32-Competition-2026`（删除失败就照录，不要递归删除），工程目录不动。

## 6. 产物
见第 5 步第 3 点。

## 7. 通过判据
A–E 每组都有完整逐级明细，或者写明未取得的原因。

## 8. result.md 模板
```
# 卡 122 结果
- HEAD；报告来源文件（完整路径）；所用命令
## A–E 每组一行：起点 → 终点、slack、级数、主要延迟组成（逻辑/布线）
## 问题
```
