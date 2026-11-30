# 卡 123 第 5 轮：去掉 gshare、TAGE 改 2 表、HPM 改 4 个后复测（2026-11-30）

第 4 轮结果（833c5ebc7）：WNS -0.066 ns，163.2 MHz，LUT 8114，FF 6421，DRM 27.5。本轮被测 RTL 改为 `5ee257b96`（规格 v0.10）：
- 去掉 gshare，少 2 个 `ip_ram_cpu2_base` 实例；
- TAGE 4 表改 2 表，`ip_ram_cpu2_tage` 8→4 个、`ip_ram_cpu2_tage_train` 4→2 个；
- HPM 8→4 个计数器。

IP 种类不变（仍是 10 种），只是实例数变少。预计 DRM 少约 4 块。

本轮做法与第 4 轮完全相同，只改以下几处：
1. 分支 `win/20261130-123-cpu2-w1-rewrite-probe-r5`，worktree `G:/orca/p123e/EdRV32-Competition-2026`，工程 `G:\orca\p123e\EdRV32-FPGA\cpu2_core1`；IP 从第 4 轮工程 `G:\orca\p123d\EdRV32-FPGA\cpu2_core1\ipcore` 复制。
2. result.md 的"与上一轮对比"列出第 4、5 轮，并给出一级模块（backend、csr、div、mul、frontend、tage、dcache、icache、cache_ctrl）的 LUT/FF/DRM 两轮对比。提交信息 `win: 123 r5 results`，只推送本轮分支。
3. Flow-0048/Flow-0163 两行已知，不用 ask。

---

# 卡 123 第 4 轮：ALU 前递专用副本和 RAS 延迟写后复测（2026-11-30）

第 3 轮结果（33201c391）：WNS -0.117 ns，161.9 MHz，LUT 8112。最差路径：ALU 前递环 `em_res_r → em_res_r`（布线占 83%），以及 `f1_pc_r → ras_r[*]`。被测 RTL 改为 `69594b1c3`（E 级 ALU 前递读 `em_fwd_r` 副本，带 keep/syn_preserve；RAS 存储的写入推迟一拍，读栈顶时旁路待写的值）。

本轮做法与第 3 轮完全相同，只改以下几处：
1. 分支 `win/20261130-123-cpu2-w1-rewrite-probe-r4`，worktree `G:/orca/p123d/EdRV32-Competition-2026`，工程 `G:\orca\p123d\EdRV32-FPGA\cpu2_core1`；IP 从第 3 轮工程 `G:\orca\p123c\EdRV32-FPGA\cpu2_core1\ipcore` 复制。
2. result.md 的"与上一轮对比"列出第 1–4 轮；另外确认综合后 `em_fwd_r` 没有和 `em_res_r` 合并（在 resource_hier、综合报告或网表里查得到 `em_fwd_r` 的寄存器；查不到写"未取得"）。提交信息 `win: 123 r4 results`，只推送本轮分支。
3. Flow-0048/Flow-0163 两行已知，不用 ask。

---

# 卡 123 第 3 轮：CSR 置位/清零改为各寄存器自取旧值后复测（2026-11-30）

第 2 轮结果（379a38fb4）：WNS -0.104 ns，162.2 MHz，LUT 7783。违例路径全部从 CSR 读多路选择器经 CSRRS/CSRRC 到各 CSR 寄存器。被测 RTL 改为 `4b393458a`（每个寄存器用自己的旧值做置位/清零，读多路选择器只送 rd 和 trace）。

本轮做法与第 2 轮完全相同，只改以下几处：
1. 分支 `win/20261130-123-cpu2-w1-rewrite-probe-r3`，worktree `G:/orca/p123c/EdRV32-Competition-2026`，工程 `G:\orca\p123c\EdRV32-FPGA\cpu2_core1`；IP 从第 2 轮工程 `G:\orca\p123b\EdRV32-FPGA\cpu2_core1\ipcore` 复制。
2. result.md 的"与上一轮对比"列出第 1、2、3 轮；提交信息 `win: 123 r3 results`，只推送本轮分支。
3. 两轮都出现的 Flow-0048/Flow-0163 两行已知，不用 ask。

---

# 卡 123 第 2 轮：修正乘法到提前访存地址路径后复测（2026-11-30）

第 1 轮结果（665adc103）：WNS -0.283 ns，157.6 MHz，LUT 7905。违例的 12 条路径里 11 条从 MUL 的 APM 经 WB 末级加法、D 级旁路、提前地址加法到 D$ RAM；另一条从 D$ 状态到除法器操作数使能。被测 RTL 改为 `65473c199`（早地址操作数不再取 WB 级乘法结果；除法器在 E 级等待期间采样操作数）。

本轮与第 1 轮相同，只有以下几点不同：
1. **代码**：用 `git log -1 --format=%H origin/zc100116/gpu-dev -- tasks/win/20261130-123-cpu2-w1-rewrite-probe/task.md` 找到本轮提交，执行 `git worktree add -B win/20261130-123-cpu2-w1-rewrite-probe-r2 G:/orca/p123b/EdRV32-Competition-2026 <本轮提交>`，记录 HEAD。第 1 轮的 `G:/orca/p123` 不动（其 worktree 删除失败，照旧保留）。
2. **工程目录**：`G:\orca\p123b\EdRV32-FPGA\cpu2_core1`。IP：把第 1 轮工程 `G:\orca\p123\EdRV32-FPGA\cpu2_core1\ipcore` 下 10 种 IP 的 `.idf` 和初始化文件（含已改为 9 位地址的 TAGE）复制过来，由流程脚本重新生成并照常核对。
3. **result.md**：增加"与第 1 轮对比"一节（WNS/TNS、频率、LUT、FF、DRM、APM、CLMA/CLMS、控制集并列）；最差 10 条 setup 照列。提交信息 `win: 123 r2 results`，只推送 `win/20261130-123-cpu2-w1-rewrite-probe-r2`。收尾 `git worktree remove G:/orca/p123b/EdRV32-Competition-2026`，失败就照录。
4. 第 7 节资源估算不变（本轮改动只涉及几个多路选择器和使能）。

---

# 卡 123：CPU v2 W1 重写版整核时序探针（165 MHz，Windows worker 命令行后台运行）

## 1. 目标
把重写后的 CPU v2 单发射整数核（W1，FPU=NONE，含 L1 和 TAGE）做成独立探针工程，在 PG2L200H-6 上用 `pds_shell` 跑完综合和布局布线，取得 165 MHz（6.061 ns）约束下的真实时序路径和资源。只做时序和资源分析，不生成比特流，不上板。

## 2. 输入
| 项 | 内容 |
|---|---|
| 代码 | 被测 RTL 最后一次提交 `6f2895664`。在共享检出 `G:\orca\EdRV32-Competition-2026` 里 `git fetch origin`，用 `git log -1 --format=%H origin/zc100116/gpu-dev -- tasks/win/20261130-123-cpu2-w1-rewrite-probe` 找到本卡提交，执行 `git worktree add -B win/20261130-123-cpu2-w1-rewrite-probe G:/orca/p123/EdRV32-Competition-2026 <本卡提交>`，记录 HEAD。共享检出里只允许 fetch/show/log/worktree add |
| 工程 | 顶层 `edrv32_fpga_probe_cpu2_core1_top`；约束 `fpga/constraints/edrv32_fpga_probe_cpu2_core1_top.fdc`；导入脚本 `fpga/scripts/import_probe_cpu2_core1_top.tcl`；文件列表 `rtl/filelists/cpu2_probe_core1.f`（已改为重写版：`-f cpu2.f` 加复位同步和探针顶层） |
| 流程脚本 | `fpga/scripts/flow_probe_cpu2_core.tcl`（只支持 `edrv32_probe 1`；W2 本轮不跑） |
| 设计说明 | `docs/design/2026-11-30-cpu2-rewrite-microarch.md` |

单时钟 `clk_i`，约束 6.061 ns，没有 PLL；复位经 `edrv32_reset_sync`，输入由 256 位 LFSR 驱动，输出逐口寄存后折叠到一个管脚（顶层与卡 115 相同）。

## 3. 环境
PDS 2022.2-SP6.1（`G:\Program\pango\PDS_2022.2-SP6.1\bin`），PG2L200H-6 FBB676。

工程目录 `G:\orca\p123\EdRV32-FPGA\cpu2_core1`，导入脚本按 `../../EdRV32-Competition-2026` 找仓库，正好指向上面的 worktree。驱动脚本里 `edrv32_ip_dir` 设为 `<工程>/ipcore`。卡 115 的工程目录不动，也不删任何东西（本机策略不允许递归删除）。

## 4. 需要的 IP
共 10 种，清单由 `flow_probe_cpu2_core.tcl` 决定：`ip_lutram_cpu2_rf`、`ip_lutram_cpu2_btb`、`ip_ram_cpu2_base`、`ip_ram_cpu2_base_train`、`ip_ram_cpu2_tage`、`ip_ram_cpu2_tage_train`、`ip_ram_cpu2_cache_tag`、`ip_ram_cpu2_cache_dtag`、`ip_ram_cpu2_cache_lru`、`ip_ram_cpu2_cache_data64`。

全部 10 种在卡 115 第 2 轮工程 `G:\orca\p115\EdRV32-FPGA\cpu2_core1\ipcore` 里都有 `.idf`：复制到本工程 `ipcore\<IP名>\`，逐项对照本卡提交里的 `fpga/ip/<IP名>.md` 核对选项，由流程脚本用 `ip_generate.exe -i` 重新生成。生成后逐个核对模块名、端口、位宽、深度、读延迟；不一致就停下来用 ask 报告，不改包装模块。

## 5. 操作步骤（全部由 Windows Codex 完成）
| 步骤 | 内容 |
|---|---|
| 1 | 按第 2 节建 worktree，记录 HEAD |
| 2 | 按第 4 节准备 IP |
| 3 | 在工程目录写本地驱动 `run_core1.tcl`（设置 `edrv32_probe 1`、`edrv32_project_dir`、`edrv32_ip_dir`，再 `source` worktree 里的 `flow_probe_cpu2_core.tcl`），执行 `pds_shell.exe -file run_core1.tcl -work_dir G:/orca/p123/EdRV32-FPGA/cpu2_core1 -project_name cpu2_core1`，每行输出加时间戳写入 `run_core1.log`（做法同卡 115），后台运行 |
| 4 | **监控**：每 1～2 分钟看一次日志，打印一行进度（阶段、布线轮次、未布通数、已用时间、WNS）。布局后日志出现 `Worst slack is ... after placement` 时，用 ask 把这一行发给协调者。WNS 低于 -3 ns 或者日志超过 30 分钟没有新行，也用 ask 报告，附上进程两次相隔 2 分钟的 CPU 秒数和内存。worker 不自行停止 |
| 5 | 任一阶段报错：停下，把错误原文和所在阶段用 ask 发给协调者，不改 RTL、约束或脚本后自行重跑 |
| 6 | 从原生报告整理第 6 节产物；找不到的字段写"未取得"，不推算 |
| 7 | 提交 `result.md` 和 `artifacts/`，提交信息 `win: 123 results`，只推送 `win/20261130-123-cpu2-w1-rewrite-probe` |
| 8 | 收尾：删除驱动脚本以外的临时文件；执行 `git worktree remove G:/orca/p123/EdRV32-Competition-2026`（失败就照录，不递归删除）；工程目录保留，共享检出不切分支 |

## 6. 产物（`tasks/win/20261130-123-cpu2-w1-rewrite-probe/artifacts/`）
- `timing_summary.txt`：clk 的 WNS/TNS/WHS/THS 和估算频率（原文）；
- `setup_top200.txt`：最差 200 条 setup 路径，一行一条（起点、终点、裕量、逻辑级数）；
- `setup_top20_detail.txt`：最差 20 条 setup 路径的逐级明细（每级实例/引脚、单元类型、增量延迟、扇出）；
- `hold_top20.txt`：最差 20 条 hold 路径；
- `resource_summary.txt`：LUT、FF、DRM、APM、分布式 RAM、IO 的使用数和百分比；`resource_hier.txt`：按模块层次的资源；
- `clm.txt`：CLM 占用（CLMA/CLMS）和控制集数量（详细 map 报告原文）；
- `stages.tsv`：各阶段用时；`run.log`：日志首尾各 200 行和全部 Error/Critical Warning 行；
- 原生报告的完整文件只写 Windows 本地路径，不提交。

## 7. 派卡前的资源估算（CLAUDE.md 10.3）
Yosys `synth_xilinx -nobram`，RAM 黑盒，提交 `6f2895664` 之前的等价 RTL（`0efc08b71`；之后只把数组变量下标改成显式选择器）。单位 LUT/FF：

| 一级模块 | LUT | FF | 备注 |
|---|---:|---:|---|
| backend（D/E/M/W/WB、RF、旁路、早 load 地址） | 1833 | 1442 | |
| csr（含 HPM3–10） | 1508 | 869 | |
| dcache（含存储队列、维护） | 1786 | 831 | LUTRAM 7 |
| frontend（F0–F2、IB、BTB、gshare、RAS） | 1751 | 1314 | LUTRAM 46 |
| tage | 726 | 589 | |
| div | 712 | 384 | |
| icache | 198 | 124 | |
| cache_ctrl | 164 | 166 | |
| mul | 83 | 3 | APM 4 |
| 合计 | 约 8800 | 约 5720 | LUTRAM 105 单元 |

DRM 实例 26 个：cache_data64 ×4（I$/D$ 各 2 路），base ×3，base_train ×1，tage ×8，tage_train ×4，cache_tag ×2，cache_dtag ×2，cache_lru ×2；估计物理约 27 块 36K。目标：W1 ≤ 9k LUT（设计说明）。result.md 里逐项和 PDS 的 resource_hier 对比。

## 8. 通过判据
跑完布局布线并给出第 6 节产物。时序是否满足 165 MHz 不影响本卡完成，如实报告。

## 9. result.md 模板
```
# 卡 123 结果
- HEAD：
- IP：来源（复制卡 115 的 .idf）；核对结果
## W1 重写版
- 是否布通；WNS/TNS/WHS/THS；估算频率
- LUT/FF/DRM/APM/分布式 RAM；CLM 占用；控制集
- 最差 10 条 setup（起点→终点，裕量，级数）
- 各阶段用时
## 与卡 115 第 2 轮 W1 对比
- WNS、频率、LUT、FF、DRM、APM、CLM 并列
## 与派卡前估算对比
- 一级模块 LUT/FF：Yosys 估算 vs PDS
## 问题与偏离
## 本地路径
- 工程、原生报告、日志
```
