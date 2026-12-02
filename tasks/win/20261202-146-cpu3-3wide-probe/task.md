# 卡 146：CPU v3（W3）三发射整核探针（165 MHz，Windows worker 命令行后台运行）

## 1. 目标
在 PG2L200H-6 上用 `pds_shell` 对三发射 W3 整核做一次综合和布局布线，约束 165 MHz（6.061 ns），默认布局种子，只跑一次。只做分析，不生成比特流，不上板。

## 2. 输入
| 项 | 内容 |
|---|---|
| 本卡提交 | 在共享检出 `G:\orca\EdRV32-Competition-2026` 里 `git fetch origin`，用 `git log -1 --format=%H origin/zc100116/cpu3-dev -- tasks/win/20261202-146-cpu3-3wide-probe` 找到。共享检出里只允许 fetch/show/log/worktree add |
| RTL | 本卡提交。`git worktree add -B win/20261202-146-cpu3-3wide-probe G:/orca/p146/EdRV32-Competition-2026 <本卡提交>`，记录 HEAD。结果在这个 worktree 提交 |
| 流程脚本 | worktree 里的 `fpga/scripts/flow_probe_cpu3_core.tcl`（导入 `import_probe_cpu3_core_top.tcl`），不设置布局种子 |
| 设计说明 | `docs/spec/cpu-v3-spec.md` v0.7、`docs/design/2026-12-02-cpu3-3wide.md` |

| 工程目录 | 工程名 | 顶层 | 文件列表 |
|---|---|---|---|
| `G:\orca\p146\EdRV32-FPGA\w3` | `w3` | `edrv32_fpga_probe_cpu3_core_top` | `rtl/filelists/cpu3_probe.f` |

核实例在 `u_core`。导入脚本按工程目录的 `../../EdRV32-Competition-2026` 找仓库，确认日志里 `edrv32: repo` 一行指向 `G:/orca/p146/EdRV32-Competition-2026`。

## 3. 环境
PDS 2022.2-SP6.1（`G:\Program\pango\PDS_2022.2-SP6.1\bin`），PG2L200H-6 FBB676。只用本卡自己的目录、驱动脚本和 ipcore；其他卡的目录都不动，不删除任何已有目录。提取脚本的路径要指向本卡。

## 4. 需要的 IP（15 种，清单以 `flow_probe_cpu3_core.tcl` 为准）
- 14 种与卡 143 相同：从 `G:\orca\p143\EdRV32-FPGA\w3a\ipcore` 复制 `.idf` 和初始化文件。
- 1 种新 IP：`ip_ram_cpu3_icache_data128`（I$ 数据，1024 × 128，简单双口，同步读一拍，无字节使能，无输出寄存器，无初始化文件），选项见 `fpga/ip/ip_ram_cpu3_icache_data128.md`。以同为 DRM 简单双口的 `ip_ram_cpu2_cache_data64` 的 `.idf` 为样板，只改模块名、宽度和深度（`CAS_MODE` 与样板相同）；无界面做不到时停下来，用 ask 把需要用户在 IP Compiler 里做的事发给协调者。
- 全部由流程脚本 `ip_generate.exe -i` 生成。生成后逐个核对模块名、端口、位宽、深度、读延迟与 `rtl/tech/edrv32_ram_cpu[23]_*.v` 的包装一致，不一致就停下来用 ask 报告，不改包装模块。实例数以综合结果为准；`ip_ram_cpu2_cache_data64` 只剩 D$ 的实例，`ip_ram_cpu3_icache_data128` 应为 2 个，在 result.md 列出各 IP 实例数。

## 5. 操作步骤（全部由 Windows Codex 完成）
| 步骤 | 内容 |
|---|---|
| 1 | 按第 2 节建 worktree，记录 HEAD；按第 4 节准备 ipcore |
| 2 | 写一个本地驱动（设置 `edrv32_project_dir`、`edrv32_ip_dir`，再 `source` worktree 里的 `flow_probe_cpu3_core.tcl`），用 `pds_shell.exe -file <驱动> -work_dir <工程目录> -project_name w3` 后台运行，每行输出加时间戳写入 `run_full.log`（做法同卡 143） |
| 3 | 每 1～2 分钟看一次日志，在终端打印一行进度（阶段、布线轮次、未布通数、已用时间、WNS），不向协调者发心跳消息。布局后的 WNS 低于 -3 ns，或者日志超过 30 分钟没有新行，用 ask 报告，不自行停止 |
| 4 | 任一阶段报错：停下来，把错误原文和所在阶段用 ask 发给协调者，不改 RTL、约束或脚本，不自行重跑。`Flow-0048 ... .idf is not supported` 和 `Flow-0163` 两行已知，不用 ask |
| 5 | 结束后从原生报告整理第 6 节产物；找不到的字段写"未取得"，不推算 |
| 6 | 在 `G:/orca/p146/...` 提交 `result.md` 和 `artifacts/`，提交信息 `win: 146 results`，只推送 `win/20261202-146-cpu3-3wide-probe`，随后立刻发 worker_done。worktree 和工程目录保留，共享检出不切分支 |

## 6. 产物（`tasks/win/20261202-146-cpu3-3wide-probe/artifacts/`）
- `timing_summary.txt`：clk 的 WNS/TNS/WHS/THS、违例端点数和估算频率（原文）；
- `setup_top200.txt`：最差 200 条 setup 路径，一行一条（起点、终点、裕量、逻辑级数）；
- `setup_top20_detail.txt`：最差 20 条 setup 路径的逐级明细（每级实例/引脚、单元类型、增量延迟、扇出）；
- `hold_top20.txt`：最差 20 条 hold 路径；
- `resource_summary.txt`：LUT、FF、DRM、APM、分布式 RAM 的使用数和百分比，以及 CLMA/CLMS 占用和控制集数；
- `resource_hier.txt`：按模块层次的资源（展开到 `u_core` 下一级和二级）。

## 7. 派卡前的资源估算（CLAUDE.md 10.3）
基准是卡 143 `w3a`（二发射，u_core 13134 LUT / 7035 FF，DRM 27.5，APM 4）。本卡 RTL 改为三发射（规格 v0.7）。各模块估算 = 本卡 RTL 的 Yosys 逻辑 LUT × 该模块卡 143 的 PDS/Yosys 比值（估算，Yosys 数据见设计记录 2026-12-02-cpu3-3wide 第 9 节；align、iq 为本卡提交的改进后数字）：

| 模块 | 卡 143 PDS | 本卡估算 | 主要变化 |
|---|---:|---:|---|
| u_fetch + u_icache | 1698 | 约 2030 | 16 字节取指组、位置 3 位、TAGE 按 4 字选择、I$ 数据 128 位 |
| u_align | 561 | 约 1500 | 8 半字缓冲、3 槽窗口 |
| u_rename | 1730 | 约 2980 | 第 3 份译码、9 个读口、4 组空闲队列、ALU 排序 |
| u_rob | 290 | 约 435 | 4 bank、3 提交 |
| u_iq | 2246 | 约 4190 | 18 项、3 个选择、4 个广播、6 个 DP 源 |
| u_prf | 385 | 约 640 | 40 份 32×32 LUTRAM |
| u_exec | 2760 | 约 3660 | ALU2、旁路 |
| u_lsu | 1924 | 约 1920 | 基本不变 |
| u_csr、u_dcache、u_cache_ctrl | 1492 | 约 1490 | 不变 |
| u_core 合计 | 13134 | 约 18.8K | FF 约 8.3K；DRM 约 30（BTB/TAGE/基础表按 4 字分 bank） |

规格 7.4 的 LUT 预算是 16.4K，估算超出约 2.4K；本卡的目的就是取得实测数字，再决定裁减。

要跟踪的路径类别（取最差 200 条里的最差裕量；没有出现写"不在最差 200 条"）：
1. 整数队列唤醒选择环：`u_iq` 的 `g_int` `req_r` → 选择 → 广播寄存器号 → 源比较 → `wait_r`/`req_r`（卡 143 为 -0.196）；
2. 访存队列：`g_mem` 的 req/block/wait/mark；
3. 重命名：`u_align/s_*_o` → `u_rename` 的接收（`go`）、`g_map.map_r`、空闲队列指针；`u_rename` → `dp_*`；
4. 旁路和执行：`u_iq/rr*_data_o`、`u_exec` EX/WB → `u_exec` 操作数、`u_lsu/ag_base_r`；
5. Align 窗口：`u_align` 的 `h0_lanes_r`/`h1_lanes_r`/`off_r`/`left_r` → `s_*_o` 或 `off_r`/`left_r`；
6. 取指：`u_fetch` BTB/TAGE → I$ 地址、F1/F2 预测选择；
7. ROB 提交 3 条：`u_rob` 头部 → `free_*`、`u_rename` 空闲队列、`u_lsu` store 提交；
8. 本轮最差 20 条里的其他路径。

本卡 RTL 的核级仿真（第 15 轮）已全部通过，结果由协调者核对。

## 8. 通过判据
跑完布局布线，并给出第 6 节产物。时序是否满足 165 MHz、资源是否在估算内都不影响本卡完成，如实报告。

## 9. result.md 模板（正文不超过约 100 行，明细放在 artifacts）
```
# 卡 146 结果
- worktree HEAD；IP 来源和核对结果（新 IP 的 .idf 怎样得到）；各 IP 实例数
## 汇总
布局后 WNS | WNS | TNS | 违例端点 | WHS slow/fast | 估算频率 | u_core LUT/FF | 总数 LUT/FF | DRM/APM | 分布式 RAM | CLMA/CLMS | 控制集
## 最差 10 条 setup（起点→终点，裕量，级数）
## 第 7 节路径类别（与卡 143 w3a 对比）
## 按模块的 LUT/FF（u_core 下一级，与卡 143 w3a 和第 7 节估算对比）
## 问题与偏离
## 本地路径
```
