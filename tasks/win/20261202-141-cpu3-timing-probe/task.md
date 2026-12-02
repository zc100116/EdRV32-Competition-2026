# 卡 141：CPU v3（W3）第 1 轮时序修改后的整核探针（165 MHz，Windows worker 命令行后台运行）

## 1. 目标
在 PG2L200H-6 上用 `pds_shell` 对按卡 140 结果做了第 1 轮时序修改的 W3 整核做一次综合和布局布线，约束 165 MHz（6.061 ns），默认布局种子，只跑一次。只做分析，不生成比特流，不上板。

## 2. 输入
| 项 | 内容 |
|---|---|
| 本卡提交 | 在共享检出 `G:\orca\EdRV32-Competition-2026` 里 `git fetch origin`，用 `git log -1 --format=%H origin/zc100116/cpu3-dev -- tasks/win/20261202-141-cpu3-timing-probe` 找到。共享检出里只允许 fetch/show/log/worktree add |
| RTL | 本卡提交中的 RTL。`git worktree add -B win/20261202-141-cpu3-timing-probe G:/orca/p141/EdRV32-Competition-2026 <本卡提交>`，记录 HEAD。结果也在这个 worktree 提交 |
| 流程脚本 | `fpga/scripts/flow_probe_cpu3_core.tcl`（导入 `import_probe_cpu3_core_top.tcl`），不设置布局种子 |
| 设计说明 | `docs/spec/cpu-v3-spec.md`、`docs/design/2026-12-01-cpu3-microarch.md` |

| 工程名（`G:\orca\p141\EdRV32-FPGA\<工程名>`） | 顶层 | 文件列表 |
|---|---|---|
| `w3` | `edrv32_fpga_probe_cpu3_core_top` | `rtl/filelists/cpu3_probe.f` |

核实例在 `u_core`。

## 3. 环境
PDS 2022.2-SP6.1（`G:\Program\pango\PDS_2022.2-SP6.1\bin`），PG2L200H-6 FBB676。只用本卡自己的目录、驱动脚本和 ipcore；其他卡的目录都不动，不删除任何已有目录。提取脚本的路径要指向本卡。

## 4. 需要的 IP（13 种，与卡 140 相同）
把卡 140 工程 `G:\orca\p140\EdRV32-FPGA\w3\ipcore` 里 13 种 IP 的 `.idf` 和初始化文件复制到本卡工程的 `ipcore\<IP名>\`，由流程脚本用 `ip_generate.exe -i` 重新生成；生成后核对模块名、端口、位宽、深度、读延迟，不一致就停下来用 ask 报告，不改包装模块。本轮没有新 IP。

预计实例数（以综合结果为准，不一致在 result.md 写明）：

| IP | 实例 | IP | 实例 |
|---|---:|---|---:|
| `ip_lutram_cpu2_rf` | 56 | `ip_ram_cpu3_btb` | 2 |
| `ip_lutram_cpu3_word6` | 80 | `ip_ram_cpu3_itab` | 1 |
| `ip_lutram_cpu3_flag` | 100 | 其他 8 种 | 与 W2 相同 |

## 5. 操作步骤（全部由 Windows Codex 完成）
| 步骤 | 内容 |
|---|---|
| 1 | 按第 2 节建 worktree，记录 HEAD；按第 4 节准备 IP |
| 2 | 写一个本地驱动（设置 `edrv32_project_dir`、`edrv32_ip_dir`，再 `source` 本卡 worktree 的 `flow_probe_cpu3_core.tcl`），用 `pds_shell.exe -file <驱动> -work_dir <工程目录> -project_name w3` 后台运行，每行输出加时间戳写入 `run_full.log`（做法同卡 130） |
| 3 | 每 1～2 分钟看一次日志，打印一行进度（阶段、布线轮次、未布通数、已用时间、WNS）。布局后的 WNS 低于 -3 ns，或者日志超过 30 分钟没有新行，用 ask 报告，不自行停止 |
| 4 | 任一阶段报错：停下，把错误原文和所在阶段用 ask 发给协调者，不改 RTL、约束或脚本，不自行重跑。`Flow-0048 ... .idf is not supported` 和 `Flow-0163` 两行已知，不用 ask |
| 5 | 从原生报告整理第 6 节产物；找不到的字段写"未取得"，不推算 |
| 6 | 提交 `result.md` 和 `artifacts/`，提交信息 `win: 141 results`，只推送 `win/20261202-141-cpu3-timing-probe`，随后立刻发 worker_done。worktree 和工程目录都保留，共享检出不切分支 |

## 6. 产物（`tasks/win/20261202-141-cpu3-timing-probe/artifacts/w3/`）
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

与卡 140 的差别（提交 a35e9bc5b，功能不变，第 5 轮仿真全部通过，CoreMark 6.382/MHz）：RAS 表项格式和写入延后一拍；发射队列每项多 6 个触发器用于广播（约 +72 FF，广播选择约 +60 LUT）；重命名的 ROB/store 队列余量寄存一拍；instret 累加延后一拍。资源预计与卡 140 相差在 200 LUT 以内。

要跟踪的路径类别（取最差 200 条里的最差裕量，并与卡 140 对比；没有出现写"不在最差 200 条"）：
1. BTB RAM → `u_fetch/ras_top_r`（卡 140 为 -0.784）；BTB RAM → `u_fetch/u_ras` 写使能（-0.521）；
2. `u_iq` 的 `req0_r/req1_r` → `req0_r/req1_r`（-0.730）；`u_iq` → `g_mem` 的 mark/block/req（-0.473）；
3. `u_rob/head_r` → `u_rename` 映射表（-0.694）；`u_rob/head_r` → `u_csr/instret_r`（-0.562）；
4. BTB RAM → I$ 数据/tag RAM 的 CEB/ADB（-0.550/-0.435）；
5. `u_exec` 旁路回路 `ex1_b_r` → `ex1_a_r`（-0.500）；D$ tag → `u_exec/ex0_base_r`（-0.436）；
6. 本轮新出现在最差 20 条里的其他路径。

本卡 RTL 已通过核级仿真第 5 轮：ISA、定向测试和 Spike 逐条比对全部通过。

## 8. 通过判据
跑完布局布线，并给出第 6 节产物。时序是否满足 165 MHz 不影响本卡完成，如实报告。

## 9. result.md 模板（正文不超过约 80 行，明细放在 artifacts）
```
# 卡 141 结果
- HEAD；IP 的来源、新 IP 的创建方式和核对结果；各 IP 实例数
## 汇总
布局后 WNS | WNS | TNS | 违例端点 | WHS slow/fast | 估算频率 | u_core LUT/FF | 总数 LUT/FF | DRM/APM | 分布式 RAM | CLMA/CLMS | 控制集
## 最差 10 条 setup（起点→终点，裕量，级数）
## 第 7 节路径类别：本卡与卡 140 对比
## 第 7 节的路径类别
## 按模块的 LUT/FF（u_core 下一级），与第 7 节估算对比
## 问题与偏离
## 本地路径
```
