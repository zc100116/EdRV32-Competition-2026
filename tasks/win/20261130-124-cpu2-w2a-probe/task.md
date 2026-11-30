# 卡 124：CPU v2 W2a 双发射整核时序探针（165 MHz，Windows worker 命令行后台运行）

## 1. 目标
把 CPU v2 双发射整数核 W2a（ISSUE_WIDTH=2，FPU=NONE，含 L1 和 TAGE）做成独立探针工程，在 PG2L200H-6 上用 `pds_shell` 跑完综合和布局布线，取得 165 MHz（6.061 ns）约束下的真实时序路径和资源。只做时序和资源分析，不生成比特流，不上板。

## 2. 输入
| 项 | 内容 |
|---|---|
| 代码 | 被测 RTL 最后一次提交 `02969a9a6`（含 D$ 修复 `ecff66e86`）。在共享检出 `G:\orca\EdRV32-Competition-2026` 里 `git fetch origin`，用 `git log -1 --format=%H origin/zc100116/gpu-dev -- tasks/win/20261130-124-cpu2-w2a-probe` 找到本卡提交，执行 `git worktree add -B win/20261130-124-cpu2-w2a-probe G:/orca/p124/EdRV32-Competition-2026 <本卡提交>`，记录 HEAD。共享检出里只允许 fetch/show/log/worktree add |
| 工程 | 顶层 `edrv32_fpga_probe_cpu2_core2_top`；约束 `fpga/constraints/edrv32_fpga_probe_cpu2_core2_top.fdc`；导入脚本 `fpga/scripts/import_probe_cpu2_core2_top.tcl`；文件列表 `rtl/filelists/cpu2_probe_core2.f`（已改为重写版） |
| 流程脚本 | `fpga/scripts/flow_probe_cpu2_core.tcl`，设 `edrv32_probe 2` |
| 设计说明 | `docs/design/2026-11-30-cpu2-rewrite-microarch.md` 的"双发射（W2）"和"W2a 实现结果" |

单时钟 `clk_i`，约束 6.061 ns，没有 PLL。除发射宽度外，探针顶层与卡 123 相同。

## 3. 环境
PDS 2022.2-SP6.1（`G:\Program\pango\PDS_2022.2-SP6.1\bin`），PG2L200H-6 FBB676。

工程目录 `G:\orca\p124\EdRV32-FPGA\cpu2_core2`；导入脚本按 `../../EdRV32-Competition-2026` 找仓库，正好指向上面的 worktree。驱动脚本里 `edrv32_ip_dir` 设为 `<工程>/ipcore`。卡 115、123 的目录都不动；不删除任何已有目录，也不做递归删除。

## 4. 需要的 IP
IP 种类与卡 123 相同，共 10 种，清单由 `flow_probe_cpu2_core.tcl` 决定。把第 5 轮工程 `G:\orca\p123e\EdRV32-FPGA\cpu2_core1\ipcore` 里这 10 种 IP 的 `.idf` 和初始化文件复制到本工程 `ipcore\<IP名>\`，由流程脚本用 `ip_generate.exe -i` 重新生成；生成后核对模块名、端口、位宽、深度、读延迟，不一致就停下来用 ask 报告，不改包装模块。

实例数变化：`ip_lutram_cpu2_rf` 2 → 8 个（两个写口各 4 个读副本），其余不变。

## 5. 操作步骤（全部由 Windows Codex 完成）
| 步骤 | 内容 |
|---|---|
| 1 | 按第 2 节建 worktree，记录 HEAD |
| 2 | 按第 4 节准备 IP |
| 3 | 在工程目录写本地驱动 `run_core2.tcl`（设置 `edrv32_probe 2`、`edrv32_project_dir`、`edrv32_ip_dir`，再 `source` worktree 里的 `flow_probe_cpu2_core.tcl`），执行 `pds_shell.exe -file run_core2.tcl -work_dir G:/orca/p124/EdRV32-FPGA/cpu2_core2 -project_name cpu2_core2`，每行输出加时间戳写入 `run_core2.log`（做法同卡 123），后台运行 |
| 4 | **监控**：每 1～2 分钟看一次日志，打印一行进度（阶段、布线轮次、未布通数、已用时间、WNS）。布局后日志出现 `Worst slack is ... after placement` 时，用 ask 把这一行发给协调者。WNS 低于 -3 ns 或者日志超过 30 分钟没有新行，也用 ask 报告，附上进程两次相隔 2 分钟的 CPU 秒数和内存。worker 不自行停止 |
| 5 | 任一阶段报错：停下，把错误原文和所在阶段用 ask 发给协调者，不改 RTL、约束或脚本后自行重跑。`Flow-0048 ... ip_lutram_cpu2_rf.idf is not supported` 和 `Flow-0163` 两行已知，不用 ask |
| 6 | 从原生报告整理第 6 节产物；找不到的字段写"未取得"，不推算 |
| 7 | 提交 `result.md` 和 `artifacts/`，提交信息 `win: 124 results`，只推送 `win/20261130-124-cpu2-w2a-probe` |
| 8 | 收尾：worktree 和工程目录都保留，不删除；共享检出不切分支 |

## 6. 产物（`tasks/win/20261130-124-cpu2-w2a-probe/artifacts/`）
- `timing_summary.txt`：clk 的 WNS/TNS/WHS/THS 和估算频率（原文）；
- `setup_top200.txt`：最差 200 条 setup 路径，一行一条（起点、终点、裕量、逻辑级数）；
- `setup_top20_detail.txt`：最差 20 条 setup 路径的逐级明细（每级实例/引脚、单元类型、增量延迟、扇出）；
- `hold_top20.txt`：最差 20 条 hold 路径；
- `resource_summary.txt`：LUT、FF、DRM、APM、分布式 RAM、IO 的使用数和百分比；`resource_hier.txt`：按模块层次的资源；
- `clm.txt`：CLM 占用（CLMA/CLMS）和控制集数量（详细 map 报告原文）；
- `stages.tsv`：各阶段用时；`run.log`：日志首尾各 200 行和全部 Error/Critical Warning 行；
- 原生报告的完整文件只写 Windows 本地路径，不提交。

## 7. 派卡前的资源估算（CLAUDE.md 10.3）
Yosys `synth_xilinx -nobram`，RAM 黑盒，提交 `02969a9a6`，W1 用同一提交和同一流程。单位 LUT/FF：

| 模块 | W1 估算 | W2a 估算 | 备注 |
|---|---:|---:|---|
| backend / backend2（不含下面的子模块） | 1879 / 1336 | 2793 / 1853 | 8 个 RF 实例 |
| alu | 在 backend 内 | 529 / 0，共 2 个 | 移位、Zba、比较 |
| csr | 1183 / 589 | 1183 / 589 | |
| div | 716 / 384 | 716 / 384 | |
| mul | 83 / 3 | 83 / 3 | APM 4 |
| cache_pma | 16 / 0 | 16 / 0 | |
| ib / ib2 | 457 / 365 | 700 / 425 | LUTRAM 37 / 38 |
| frontend（不含 tage） | 1154 / 818 | 1154 / 818 | |
| tage | 437 / 371 | 437 / 371 | |
| dcache | 1784 / 830 | 1787 / 830 | LUTRAM 7 |
| icache | 208 / 124 | 208 / 124 | |
| cache_ctrl | 164 / 166 | 164 / 166 | |
| 合计 | 8097 / 4986 | 10315 / 5563 | LUTRAM 96 / 133 单元 |

整核预算（设计说明"资源目标"）：W2 ≤ 14k LUT、≤ 7k FF、≤ 34 DRM、4 APM。设计说明没有给各子模块单独的预算，所以按整核比较：估算 LUT、FF 都在预算内；RAM 类 IP 的种类和实例数与卡 123 第 5 轮相同（当时实测 23.5 DRM），RF 是 LUTRAM，不占 DRM。result.md 里逐项和 PDS 的 resource_hier 对比。

## 8. 通过判据
跑完布局布线并给出第 6 节产物。时序是否满足 165 MHz 不影响本卡完成，如实报告。

## 9. result.md 模板
```
# 卡 124 结果
- HEAD：
- IP：来源；核对结果；RF 实例数
## W2a
- 是否布通；WNS/TNS/WHS/THS；估算频率
- LUT/FF/DRM/APM/分布式 RAM；CLM 占用；控制集
- 最差 10 条 setup（起点→终点，裕量，级数）
- em0_fwd_r、em1_fwd_r 是否保留为独立寄存器（查不到写"未取得"）
- 各阶段用时
## 与卡 123 第 5 轮 W1 对比
- WNS、频率、LUT、FF、DRM、APM、CLM 并列
## 与派卡前估算对比
- 第 7 节各模块 LUT/FF：Yosys 估算 vs PDS
## 问题与偏离
## 本地路径
- 工程、原生报告、日志
```
