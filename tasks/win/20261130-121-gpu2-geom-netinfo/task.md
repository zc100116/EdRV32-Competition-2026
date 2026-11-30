# 卡 121：卡 118 第 2 轮 G 工程的网表补充信息（只读，不重跑）

## 1. 目标
在卡 118 第 2 轮已完成的工程上只做读取，取得高扇出 net 的驱动逻辑和负载引脚，以及 ADS 中控制 SRL 抽取和等价寄存器合并的受支持设置的手册原文，供 G 包逐条整改扇出。

## 2. 输入
- 工程：`G:\orca\p118\EdRV32-FPGA\gpu2_geom`（卡 118 第 2 轮，RTL 7c5aba6fb，结果 9817955b9）。不重新综合，也不重新布局布线。
- 本卡提交：`git log -1 --format=%H origin/zc100116/gpu-dev -- tasks/win/20261130-121-gpu2-geom-netinfo`。新建 worktree：`git worktree add -B win/20261130-121-gpu2-geom-netinfo G:/orca/p121/EdRV32-Competition-2026 <本卡提交>`。共享检出里只允许 fetch、show、log 和 worktree add。

## 3. 环境
PDS 2022.2-SP6.1，PG2L200H-6 FBB676。

## 4. IP
无。

## 5. 步骤（全部由 Windows Codex 完成）
1. **net 明细**：从工程中已有的综合和映射输出里找到下列 net，每个 net 写出驱动单元的实例名和类型、驱动单元的输入 net（能看到 LUT 方程或 INIT 就附上），以及全部负载引脚（实例名/引脚；超过 40 个时列前 40 个，并给出按层次前缀汇总的条数）。能对应到原 RTL 信号名的写上，对应不上的写"未取得"。
   - 输入来源：优先用工程里已有的网表文本文件（例如 synthesize 或 device_map 目录下的 .vm/.v 网表，或者可读的报告）。只能用 pds_shell 只读命令导出时，命令要先从 `pds_shell` 帮助里确认，并写进 result.md。任何命令都不得改写工程。
   - net 列表：`N0_0`、`u_geom/u_clear_bbox/N2`、`u_geom/u_draw/N630`、`u_geom/u_draw/u_write/N240`、`u_geom/u_draw/u_post/N12264`、`N145`、`_N39722`、`_N39742`、`N252`、`N248`、`N285`、`N339`、`_N52738`、`_N52721`、`N5286`、`N5223`、`N392`、`N1766`、`N292`（名字以 `tasks/win/20261130-118-gpu2-geom-probe/artifacts/fanout.txt` 中的写法为准，带层次前缀的按原样找），另加 `u_geom/u_draw/u_clip/u_intersection/state_r_reg[12]`。最后这一项要说明它为什么被做成 SRL（opit_0_srl），以及这个 SRL 由哪几个 RTL 寄存器合并而来。
2. **副本保留**：在综合日志（synthesize/run.log 等）里搜索寄存器合并、等价寄存器删除、SRL 抽取相关的消息（例如 merge、equivalent、duplicate、shift register、SRL 这类关键词），原文各取最多 60 行，并统计各类消息的条数。
3. **ADS 设置原文**：在 PDS 自带的 ADS Synthesis User Guide 和综合命令帮助里，查找以下设置的原文、语法、取值范围、作用范围和页码：关闭 SRL 抽取，或按实例禁止 SRL；保留寄存器、阻止等价寄存器合并（例如 syn_preserve、syn_keep、syn_srlstyle 或其他名字）。手册没有的写"未找到"，并列出查过的文件。
4. 结果写成 `result.md` 和 `artifacts/netinfo.txt`、`artifacts/merge_log.txt`、`artifacts/ads_attributes.txt`。提交信息 `win: 121 results`，只推送 `win/20261130-121-gpu2-geom-netinfo`。然后 `git worktree remove G:/orca/p121/EdRV32-Competition-2026`，工程目录不动，共享检出不动。

## 6. 产物
见第 5 步第 4 点。

## 7. 通过判据
每个 net 都有驱动类型和负载，或者写明未取得的原因；三类设置都有原文，或者写明"未找到"及查过的文件。

## 8. result.md 模板
```
# 卡 121 结果
- HEAD；数据来源文件（完整路径）和所用命令
## net 明细摘要（每个 net 一行：驱动类型 / 负载数 / 主要负载层次 / 对应的 RTL 名）
## SRL 由来
## 合并/SRL 消息统计
## ADS 设置原文（页码）
## 问题
```
