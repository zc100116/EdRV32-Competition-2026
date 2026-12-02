# 卡 142：CPU v3（W3）两级 BTB 后的整核探针（165 MHz，Windows worker 命令行后台运行）

## 1. 目标
在 PG2L200H-6 上用 `pds_shell` 对改为两级 BTB、并修改 CSR 串行译码后的 W3 整核做一次综合和布局布线，约束 165 MHz（6.061 ns），默认布局种子，只跑一次。只做分析，不生成比特流，不上板。

## 2. 输入
| 项 | 内容 |
|---|---|
| 本卡提交 | 在共享检出 `G:\orca\EdRV32-Competition-2026` 里 `git fetch origin`，用 `git log -1 --format=%H origin/zc100116/cpu3-dev -- tasks/win/20261202-142-cpu3-ubtb-probe` 找到。共享检出里只允许 fetch/show/log/worktree add |
| RTL | 本卡提交中的 RTL。`git worktree add -B win/20261202-142-cpu3-ubtb-probe G:/orca/p142/EdRV32-Competition-2026 <本卡提交>`，记录 HEAD。结果也在这个 worktree 提交 |
| 流程脚本 | `fpga/scripts/flow_probe_cpu3_core.tcl`（导入 `import_probe_cpu3_core_top.tcl`），不设置布局种子 |
| 设计说明 | `docs/spec/cpu-v3-spec.md`、`docs/design/2026-12-01-cpu3-microarch.md` |

| 工程名（`G:\orca\p142\EdRV32-FPGA\<工程名>`） | 顶层 | 文件列表 |
|---|---|---|
| `w3` | `edrv32_fpga_probe_cpu3_core_top` | `rtl/filelists/cpu3_probe.f` |

核实例在 `u_core`。

## 3. 环境
PDS 2022.2-SP6.1（`G:\Program\pango\PDS_2022.2-SP6.1\bin`），PG2L200H-6 FBB676。只用本卡自己的目录、驱动脚本和 ipcore；其他卡的目录都不动，不删除任何已有目录。提取脚本的路径要指向本卡。

## 4. 需要的 IP（14 种）
- 12 种与卡 141 相同：从 `G:\orca\p141\EdRV32-FPGA\w3\ipcore` 复制 `.idf` 和初始化文件。
- `ip_ram_cpu3_btb` 的说明已改为 512 深、地址 9 位（`fpga/ip/ip_ram_cpu3_btb.md`，18K 模式的最小地址宽度），包装把最高位接 0。按新说明修改复制来的 `.idf` 的深度和地址宽度，其他选项不变；生成后确认卡 141 的 IPSpecCheck 04030101 警告不再出现。
- 新增 `ip_lutram_cpu2_btb`（W2 的 LUTRAM BTB，64×59，`fpga/ip/ip_lutram_cpu2_btb.md`）：从 `G:\orca\p130\EdRV32-FPGA\w2_s0\ipcore` 复制 `.idf`。
- 全部由流程脚本 `ip_generate.exe -i` 重新生成；生成后核对模块名、端口、位宽、深度、读延迟，不一致就停下来用 ask 报告，不改包装模块。

预计实例数（以综合结果为准，不一致在 result.md 写明）：

| IP | 实例 | IP | 实例 |
|---|---:|---|---:|
| `ip_lutram_cpu2_rf` | 56 | `ip_ram_cpu3_btb` | 2 |
| `ip_lutram_cpu3_word6` | 78 | `ip_ram_cpu3_itab` | 1 |
| `ip_lutram_cpu3_flag` | 100 | `ip_lutram_cpu2_btb` | 2 |
| 其他 8 种 | 与卡 141 相同 | | |

## 5. 操作步骤（全部由 Windows Codex 完成）
| 步骤 | 内容 |
|---|---|
| 1 | 按第 2 节建 worktree，记录 HEAD；按第 4 节准备 IP |
| 2 | 写一个本地驱动（设置 `edrv32_project_dir`、`edrv32_ip_dir`，再 `source` 本卡 worktree 的 `flow_probe_cpu3_core.tcl`），用 `pds_shell.exe -file <驱动> -work_dir <工程目录> -project_name w3` 后台运行，每行输出加时间戳写入 `run_full.log`（做法同卡 130） |
| 3 | 每 1～2 分钟看一次日志，打印一行进度（阶段、布线轮次、未布通数、已用时间、WNS）。布局后的 WNS 低于 -3 ns，或者日志超过 30 分钟没有新行，用 ask 报告，不自行停止 |
| 4 | 任一阶段报错：停下，把错误原文和所在阶段用 ask 发给协调者，不改 RTL、约束或脚本，不自行重跑。`Flow-0048 ... .idf is not supported` 和 `Flow-0163` 两行已知，不用 ask |
| 5 | 从原生报告整理第 6 节产物；找不到的字段写"未取得"，不推算 |
| 6 | 提交 `result.md` 和 `artifacts/`，提交信息 `win: 142 results`，只推送 `win/20261202-142-cpu3-ubtb-probe`，随后立刻发 worker_done。worktree 和工程目录都保留，共享检出不切分支 |

## 6. 产物（`tasks/win/20261202-142-cpu3-ubtb-probe/artifacts/w3/`）
- `timing_summary.txt`：clk 的 WNS/TNS/WHS/THS、违例端点数和估算频率（原文）；
- `setup_top200.txt`：最差 200 条 setup 路径，一行一条（起点、终点、裕量、逻辑级数）；
- `setup_top20_detail.txt`：最差 20 条 setup 路径的逐级明细（每级实例/引脚、单元类型、增量延迟、扇出）；
- `hold_top20.txt`：最差 20 条 hold 路径；
- `resource_summary.txt`：LUT、FF、DRM、APM、分布式 RAM 的使用数和百分比，以及 CLMA/CLMS 占用和控制集数；
- `resource_hier.txt`：按模块层次的资源（展开到 `u_core` 下一级和二级）。

## 7. 派卡前的资源估算（CLAUDE.md 10.3）
Yosys xc7，分模块综合，LUT 不含分布式 RAM（LUTRAM 另计）。命令 `sh tools/cpu/cpu3_area.sh <模块>`。

| 模块 | Yosys LUT | 预算 |
|---|---:|---:|
| 前端（fetch、TAGE、BTB） | 1.48K | 1.8K |
| Align | 0.69K | 0.8K |
| 重命名和译码 | 2.17K | 2.2K |
| ROB | 0.40K | 1.2K（含 DP） |
| 发射队列和分派 | 3.08K | 1.6K |
| 寄存器堆和旁路 | 1.26K | 1.3K |
| 执行（ALU×2、MUL、DIV、Zbb、分支） | 2.74K | 1.6K |
| CSR 和串行控制 | 0.88K | 1.0K |
| LSU（store 队列、等待表、访存流水） | 2.67K | 1.0K |
| D$ 控制 | 1.07K | 1.8K |
| I$、cache 控制 | 约 0.3K | 0.3K |
| **分模块合计** | **约 16.7K** | **14.6K** |
| **整核展平** | **14.57K LUT / 6.73K FF，RAM32M 503、RAM64M 16，DSP 4**（提交 8efc8a672；之后只改了几行） | |

DRM 预计约 27.5（W2 的 24.5 加 BTB 2、间接跳转表 1），APM 4（乘法器）。超出预算的三项（发射队列、执行、LSU）由用户在本卡和性能结果出来后决定是否缩减，本卡只测量。

与卡 141 的差别（提交 4306a168b，规格 v0.6）：F1 改用 64×2 的 LUTRAM 小 BTB 预测，主 BTB（2×256 块 RAM）的输出寄存到 F2 核对，不同就纠正；CSR 串行译码寄存一拍。Yosys：`edrv32_cpu3_fetch` 约 1.40K LUT，另有 34 个 RAM64M。

要跟踪的路径类别（取最差 200 条里的最差裕量，并与卡 141 对比；没有出现写"不在最差 200 条"）：
1. 取指回路：`u_fetch/u_ubtb0`、`u_ubtb1` 或 `ub_ra_r` → I$ 数据/tag RAM 的 ADB/CEB；主 BTB RAM → 任何寄存器（卡 141 为 BTB → I$ -0.413）；
2. F2 纠正：`u_fetch` 的 F2 寄存器（`f2_tgt*_r`、`f2_next_r`、`f2_tdir_r` 等）→ I$ 地址或 `pc_r`；
3. TAGE 基表 / 间接跳转表 RAM → I$ 地址；
4. `u_align` → `u_csr/redir_pc_o`（卡 141 为 -0.391）；
5. `u_iq` → `g_mem` 的 mark/block/req（-0.269）；`u_exec` → `u_dcache/state_r`（-0.259）；BTB/小 BTB → `ras_top_r`（-0.221）；
6. 本轮最差 20 条里的其他路径。

本卡 RTL 已通过核级仿真第 7 轮：ISA、定向测试和 Spike 逐条比对全部通过。

## 8. 通过判据
跑完布局布线，并给出第 6 节产物。时序是否满足 165 MHz 不影响本卡完成，如实报告。

## 9. result.md 模板（正文不超过约 80 行，明细放在 artifacts）
```
# 卡 142 结果
- HEAD；IP 的来源、新 IP 的创建方式和核对结果；各 IP 实例数
## 汇总
布局后 WNS | WNS | TNS | 违例端点 | WHS slow/fast | 估算频率 | u_core LUT/FF | 总数 LUT/FF | DRM/APM | 分布式 RAM | CLMA/CLMS | 控制集
## 最差 10 条 setup（起点→终点，裕量，级数）
## 第 7 节路径类别：本卡与卡 141 对比
## 第 7 节的路径类别
## 按模块的 LUT/FF（u_core 下一级），与第 7 节估算对比
## 问题与偏离
## 本地路径
```
