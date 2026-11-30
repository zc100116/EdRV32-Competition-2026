# 卡 125：CPU v2 W2 时序修改后的双发射整核探针（165 MHz，Windows worker 命令行后台运行）

## 1. 目标
把 CPU v2 双发射整数核 W2（F1 基表方向 + 卡 124 路径修改，ISSUE_WIDTH=2，FPU=NONE，含 L1 和 TAGE）做成独立探针工程，在 PG2L200H-6 上用 `pds_shell` 跑完综合和布局布线，取得 165 MHz（6.061 ns）约束下的真实时序路径和资源。只做时序和资源分析，不生成比特流，不上板。

## 2. 输入
| 项 | 内容 |
|---|---|
| 代码 | 被测 RTL 最后一次提交 `cf35a3d9e`（含 F1 基表方向 `a497b08d6`）。在共享检出 `G:\orca\EdRV32-Competition-2026` 里 `git fetch origin`，用 `git log -1 --format=%H origin/zc100116/gpu-dev -- tasks/win/20261130-125-cpu2-w2-timing-probe` 找到本卡提交，执行 `git worktree add -B win/20261130-125-cpu2-w2-timing-probe G:/orca/p125/EdRV32-Competition-2026 <本卡提交>`，记录 HEAD。共享检出里只允许 fetch/show/log/worktree add |
| 工程 | 顶层 `edrv32_fpga_probe_cpu2_core2_top`；约束 `fpga/constraints/edrv32_fpga_probe_cpu2_core2_top.fdc`；导入脚本 `fpga/scripts/import_probe_cpu2_core2_top.tcl`；文件列表 `rtl/filelists/cpu2_probe_core2.f`（新增 `edrv32_cpu2_csr_check.v`） |
| 流程脚本 | `fpga/scripts/flow_probe_cpu2_core.tcl`，设 `edrv32_probe 2` |
| 设计说明 | `docs/design/2026-11-30-cpu2-rewrite-microarch.md` 的“W2a 损失分析与 F1 方向改进”和“卡 124 后的时序修改” |

单时钟 `clk_i`，约束 6.061 ns，没有 PLL。探针顶层与卡 124 相同。

## 3. 环境
PDS 2022.2-SP6.1（`G:\Program\pango\PDS_2022.2-SP6.1\bin`），PG2L200H-6 FBB676。

工程目录 `G:\orca\p125\EdRV32-FPGA\cpu2_core2`；导入脚本按 `../../EdRV32-Competition-2026` 找仓库，正好指向上面的 worktree。驱动脚本里 `edrv32_ip_dir` 设为 `<工程>/ipcore`。卡 115、123、124 的目录都不动；不删除任何已有目录，也不做递归删除。

## 4. 需要的 IP
IP 种类和实例数与卡 124 相同，共 10 种，清单由 `flow_probe_cpu2_core.tcl` 决定。把卡 124 工程 `G:\orca\p124\EdRV32-FPGA\cpu2_core2\ipcore` 里这 10 种 IP 的 `.idf` 和初始化文件复制到本工程 `ipcore\<IP名>\`，由流程脚本用 `ip_generate.exe -i` 重新生成；生成后核对模块名、端口、位宽、深度、读延迟，不一致就停下来用 ask 报告，不改包装模块。

`ip_lutram_cpu2_rf` 仍为 8 个实例。

## 5. 操作步骤（全部由 Windows Codex 完成）
| 步骤 | 内容 |
|---|---|
| 1 | 按第 2 节建 worktree，记录 HEAD |
| 2 | 按第 4 节准备 IP |
| 3 | 在工程目录写本地驱动 `run_core2.tcl`（设置 `edrv32_probe 2`、`edrv32_project_dir`、`edrv32_ip_dir`，再 `source` worktree 里的 `flow_probe_cpu2_core.tcl`），执行 `pds_shell.exe -file run_core2.tcl -work_dir G:/orca/p125/EdRV32-FPGA/cpu2_core2 -project_name cpu2_core2`，每行输出加时间戳写入 `run_core2.log`（做法同卡 124），后台运行 |
| 4 | **监控**：每 1～2 分钟看一次日志，打印一行进度（阶段、布线轮次、未布通数、已用时间、WNS）。布局后日志出现 `Worst slack is ... after placement` 时，用 ask 把这一行发给协调者。WNS 低于 -3 ns 或者日志超过 30 分钟没有新行，也用 ask 报告，附上进程两次相隔 2 分钟的 CPU 秒数和内存。worker 不自行停止 |
| 5 | 任一阶段报错：停下，把错误原文和所在阶段用 ask 发给协调者，不改 RTL、约束或脚本后自行重跑。`Flow-0048 ... ip_lutram_cpu2_rf.idf is not supported` 和 `Flow-0163` 两行已知，不用 ask |
| 6 | 从原生报告整理第 6 节产物；找不到的字段写"未取得"，不推算 |
| 7 | 提交 `result.md` 和 `artifacts/`，提交信息 `win: 125 results`，只推送 `win/20261130-125-cpu2-w2-timing-probe` |
| 8 | 收尾：worktree 和工程目录都保留，不删除；共享检出不切分支 |

## 6. 产物（`tasks/win/20261130-125-cpu2-w2-timing-probe/artifacts/`）
- `timing_summary.txt`：clk 的 WNS/TNS/WHS/THS 和估算频率（原文）；
- `setup_top200.txt`：最差 200 条 setup 路径，一行一条（起点、终点、裕量、逻辑级数）；
- `setup_top20_detail.txt`：最差 20 条 setup 路径的逐级明细（每级实例/引脚、单元类型、增量延迟、扇出）；
- `hold_top20.txt`：最差 20 条 hold 路径；
- `resource_summary.txt`：LUT、FF、DRM、APM、分布式 RAM、IO 的使用数和百分比；`resource_hier.txt`：按模块层次的资源；
- `clm.txt`：CLM 占用（CLMA/CLMS）和控制集数量（详细 map 报告原文）；
- `stages.tsv`：各阶段用时；`run.log`：日志首尾各 200 行和全部 Error/Critical Warning 行；
- 原生报告的完整文件只写 Windows 本地路径，不提交。

## 7. 派卡前的资源估算（CLAUDE.md 10.3）
Yosys `synth_xilinx -nobram`，RAM 黑盒，同一流程。单位 LUT/FF。PDS 列是卡 124 的层次报告原值，backend2 含子模块、PMA 和 RF，frontend 含 tage：

| 模块 | 卡 124 PDS | Yosys 修改前（a497b08d6） | Yosys 本卡（cf35a3d9e） |
|---|---:|---:|---:|
| backend2 | 5454 / 2637 | 2793 / 1853 | 2816 / 1853 |
| alu（2 个，各） | 413 / 0、383 / 0 | 529 / 0 | 529 / 0 |
| csr | 907 / 579 | 1183 / 589 | 1157 / 589 |
| csr_check（E 级） | — | — | 20 / 0 |
| div | 623 / 385 | 716 / 384 | 716 / 384 |
| mul（APM 4） | 86 / 37 | 83 / 3 | 83 / 3 |
| cache_pma（backend、frontend 各一个） | 7 / 0、4 / 0 | 16 / 0 | 16 / 0 |
| ib2 | 505 / 421 | 700 / 425 | 708 / 425 |
| frontend | 1262 / 1118 | 1161 / 820 | 1161 / 820 |
| tage | 293 / 331 | 433 / 371 | 433 / 371 |
| dcache | 1246 / 842 | 1789 / 830 | 1787 / 830 |
| icache | 85 / 130 | 208 / 124 | 208 / 124 |
| cache_ctrl | 55 / 161 | 164 / 166 | 164 / 166 |
| 合计（PDS 为 `u_core`） | 8607 / 5309 | 10320 / 5565 | 10343 / 5565 |

Yosys 各行不含子模块。整核预算：W2 ≤ 14k LUT、≤ 7k FF、≤ 34 DRM、4 APM。设计说明没有给子模块单独的预算，所以按整核比较：LUT、FF 估算都在预算内；RAM 类 IP 与卡 124 相同（当时实测 23.5 DRM）。result.md 里逐项和 PDS 的 resource_hier 对比。

## 8. 通过判据
跑完布局布线并给出第 6 节产物。时序是否满足 165 MHz 不影响本卡完成，如实报告。

## 9. result.md 模板
```
# 卡 125 结果
- HEAD：
- IP：来源；核对结果；RF 实例数
## W2
- 是否布通；WNS/TNS/WHS/THS；估算频率
- LUT/FF/DRM/APM/分布式 RAM；CLM 占用；控制集
- 最差 10 条 setup（起点→终点，裕量，级数）
- em0_fwd_r、em1_fwd_r 是否保留为独立寄存器（查不到写"未取得"）
- 各阶段用时
## 与卡 124 W2a 对比
- WNS、频率、LUT、FF、DRM、APM、CLM 并列
## 与派卡前估算对比
- 第 7 节各模块 LUT/FF：Yosys 估算 vs PDS
## 问题与偏离
## 本地路径
- 工程、原生报告、日志
```
