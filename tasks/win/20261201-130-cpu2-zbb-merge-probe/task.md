# 卡 130：CPU v2 合入 Zbb 和时序修改后的整核探针，多个布局种子（165 MHz，Windows worker 命令行后台运行）

## 1. 目标
在 PG2L200H-6 上用 `pds_shell` 跑 11 个独立整核探针的综合和布局布线，约束都是 165 MHz（6.061 ns），回答三个问题：新 RTL 是否改善 W2 时序、D$/I$ 数据 RAM 的 `CAS_MODE` 从 18K 改为 36K 是否有用、布局种子带来多大波动。FPU=NONE，含 L1 和 TAGE。只做分析，不生成比特流，不上板。

## 2. 输入
| 项 | 内容 |
|---|---|
| 本卡提交 | 在共享检出 `G:\orca\EdRV32-Competition-2026` 里 `git fetch origin`，用 `git log -1 --format=%H origin/zc100116/gpu-dev -- tasks/win/20261201-130-cpu2-zbb-merge-probe` 找到。共享检出里只允许 fetch/show/log/worktree add |
| 新 RTL | 最后一次 RTL 提交 `66020986`。`git worktree add -B win/20261201-130-cpu2-zbb-merge-probe G:/orca/p130/EdRV32-Competition-2026 <本卡提交>`，记录 HEAD。结果也在这个 worktree 提交 |
| 基线 RTL | `git worktree add --detach G:/orca/p130b/EdRV32-Competition-2026 <本卡提交>`，在其中执行 `git checkout 1390d23c0 -- rtl/cpu2 rtl/filelists/cpu2.f`。多出的 `edrv32_cpu2_shift.v`、`edrv32_cpu2_zbb.v` 不在文件列表里，不影响。`git status --short` 写入 result.md。这个 worktree 不提交 |
| 文件列表 | W2 顶层 `edrv32_fpga_probe_cpu2_core2_top`，`edrv32_probe 2`，`rtl/filelists/cpu2_probe_core2.f`；W1 顶层 `edrv32_fpga_probe_cpu2_core1_top`，`edrv32_probe 1`，`rtl/filelists/cpu2_probe_core1.f` |
| 流程脚本 | `fpga/scripts/flow_probe_cpu2_core.tcl`。与卡 129 唯一的差别：`pnr` 增加 `-gplace_seed $edrv32_place_seed`，驱动脚本必须设置 `edrv32_place_seed` |
| 设计说明 | `docs/design/2026-11-30-cpu2-rewrite-microarch.md` 的“Zbb 精简合入和卡 129 后的时序修改” |

11 个工程。新 RTL 的工程在 `G:\orca\p130\EdRV32-FPGA\<工程名>`，基线工程在 `G:\orca\p130b\EdRV32-FPGA\<工程名>`：

| 启动顺序 | 工程名 | RTL | 配置 | 数据 RAM 的 `CAS_MODE` | 种子 |
|---:|---|---|---|---|---:|
| 1～3 | `w2_s0`、`w2_s1`、`w2_s2` | 新 | W2 | 18K（与卡 129 相同） | 0、1、2 |
| 4～6 | `w2k_s0`、`w2k_s1`、`w2k_s2` | 新 | W2 | 36K | 0、1、2 |
| 7～9 | `base_s0`、`base_s1`、`base_s2` | 基线 | W2 | 18K | 0、1、2 |
| 10 | `w1_s0` | 新 | W1 | 18K | 0 |
| 11 | `w1k_s0` | 新 | W1 | 36K | 0 |

## 3. 环境
PDS 2022.2-SP6.1（`G:\Program\pango\PDS_2022.2-SP6.1\bin`），PG2L200H-6 FBB676。

每个工程用自己的目录、驱动脚本和 ipcore，**同时最多跑 3 个**，按上表顺序启动。开始前先用 `pnr -help` 核对 `-gplace_seed` 的取值范围和默认值（手册 4.x 写默认值为 0），写入 result.md；0、1、2 中有不允许的值就用 ask 报告。卡 115、123～129 的目录都不动，不删除任何已有目录，也不做递归删除。提取脚本的路径要指向本卡，不能写入以前卡的目录。

## 4. 需要的 IP
10 种 IP，种类、参数和实例数都与卡 129 相同，没有新增 IP。把卡 129 工程 `G:\orca\p129\EdRV32-FPGA\cpu2_core2\ipcore` 的 `.idf` 和初始化文件复制到各 W2 工程的 `ipcore\<IP名>\`，`cpu2_core1\ipcore` 的复制到两个 W1 工程，由流程脚本重新生成。

`w2k_*` 和 `w1k_s0` 只改 `ip_ram_cpu2_cache_data64` 的一个选项：`CAS_MODE` 从 `18K` 改为 `36K`（卡 129 的 `ip_ports_options.txt` 中列为 `enum 18K,36K,64K`），端口、位宽、深度、字节写使能、读延迟都不变。生成后先看网表或生成的 Verilog，写清每个实例用了几个什么原语（例如 `GTP_DRM36K_E1` × 4），以及 `ADDR_LOOP`、`DATA_LOOP` 各是几。**期望：没有地址分区译码（`ADDR_LOOP` 只有 1 个），每个实例占用的 DRM 不变（4 个）。** 与期望不同，或者端口、读延迟有变化，用 ask 报告，`w2k_*` 和 `w1k_s0` 先不跑，其他工程照常。

每种 IP 的模块名、端口、位宽、深度、读延迟都要核对，不一致就停下来用 ask 报告，不改包装模块。

## 5. 操作步骤（全部由 Windows Codex 完成）
| 步骤 | 内容 |
|---|---|
| 1 | 按第 2 节建两个 worktree，记录 HEAD 和 `git status --short` |
| 2 | 按第 4 节准备 IP |
| 3 | 每个工程写一个本地驱动（设置 `edrv32_probe`、`edrv32_place_seed`、`edrv32_project_dir`、`edrv32_ip_dir`，再 `source` 对应 worktree 的 `flow_probe_cpu2_core.tcl`），用 `pds_shell.exe -file <驱动> -work_dir <工程目录> -project_name <工程名>` 后台运行，每行输出加时间戳写入日志（做法同卡 129） |
| 4 | **监控**：每 1～2 分钟看一次正在运行的日志，各打印一行进度（工程、阶段、布线轮次、未布通数、已用时间、WNS）。布局后的 `Worst slack is ... after placement` 低于 -3 ns，或者日志超过 30 分钟没有新行，用 ask 报告。worker 不自行停止 |
| 5 | 任一阶段报错：该工程停下，把错误原文和所在阶段用 ask 发给协调者，不改 RTL、约束或脚本后自行重跑，其他工程继续。`Flow-0048 ... ip_lutram_cpu2_rf.idf is not supported` 和 `Flow-0163` 两行已知，不用 ask |
| 6 | 从原生报告整理第 6 节产物；找不到的字段写"未取得"，不推算 |
| 7 | 提交 `result.md` 和 `artifacts/`，提交信息 `win: 130 results`，只推送 `win/20261201-130-cpu2-zbb-merge-probe`，随后立刻发 worker_done |
| 8 | 收尾：两个 worktree 和 11 个工程目录都保留，不删除；共享检出不切分支 |

## 6. 产物（`tasks/win/20261201-130-cpu2-zbb-merge-probe/artifacts/<工程名>/`）
11 个工程都要有：
- `timing_summary.txt`：clk 的 WNS/TNS/WHS/THS、违例端点数和估算频率（原文）；
- `setup_top200.txt`：最差 200 条 setup 路径，一行一条（起点、终点、裕量、逻辑级数）；
- `setup_top20_detail.txt`：最差 20 条 setup 路径的逐级明细（每级实例/引脚、单元类型、增量延迟、扇出）；
- `resource_summary.txt`：LUT、FF、DRM、APM、分布式 RAM 的使用数和百分比。

只有种子 0 的 5 个工程还要：`resource_hier.txt`（按模块层次的资源）、`clm.txt`（CLMA/CLMS 占用和控制集）、`hold_top20.txt`、`stages.tsv`；`w2k_s0`、`w1k_s0` 另外要 `ip_data64.txt`（第 4 节要求的原语和循环数）。原生报告的完整文件只写 Windows 本地路径，不提交。

## 7. 派卡前的资源估算（CLAUDE.md 10.3）和卡 129 的路径类别
Yosys `synth_xilinx -nobram`，RAM 黑盒，分模块综合，各行不含子模块。单位 LUT/FF。“卡 129”列是 PDS 实测的正式版（RTL 1390d23c0，没有 Zbb），后端和 frontend 含子模块。

| 模块 | W2 1390d23c0（Yosys） | W2 新 RTL（Yosys） | W1 1390d23c0（Yosys） | W1 新 RTL（Yosys） |
|---|---:|---:|---:|---:|
| backend2（W2）/ backend（W1） | 2924 / 1854 | 2992 / 1861 | 2068 / 1335 | 1371 / 1341 |
| alu（W2 2 个，W1 1 个，各） | 539 / 0 | 258 / 0 | — | 258 / 0 |
| shift（每个 ALU 1 个，各） | — | 197 / 0 | — | 197 / 0 |
| zbb（1 个） | — | 147 / 0 | — | 147 / 0 |
| csr | 1157 / 589 | 1190 / 589 | 1157 / 589 | 1190 / 589 |
| csr_check | 20 / 0 | 20 / 0 | 20 / 0 | 20 / 0 |
| div | 716 / 384 | 716 / 384 | 716 / 384 | 715 / 384 |
| mul（APM 4） | 147 / 69 | 147 / 69 | 147 / 69 | 147 / 69 |
| cache_pma（2 个，各） | 16 / 0 | 16 / 0 | 16 / 0 | 16 / 0 |
| ib2（W2）/ ib（W1） | 708 / 425 | 757 / 425 | 457 / 365 | 457 / 365 |
| frontend | 1161 / 820 | 1161 / 820 | 1133 / 818 | 1133 / 818 |
| tage | 433 / 371 | 433 / 371 | 433 / 371 | 433 / 371 |
| dcache | 1976 / 806 | 1963 / 806 | 1936 / 806 | 1927 / 806 |
| icache | 209 / 124 | 197 / 124 | 209 / 124 | 197 / 124 |
| cache_ctrl | 164 / 166 | 164 / 166 | 164 / 166 | 164 / 166 |
| 合计 | 10725 / 5608 | 10829 / 5615 | 8472 / 5027 | 8388 / 5033 |
| 打平合计 | 10177 / 5178 | 10251 / 5188 | 7959 / 4650 | 8068 / 4656 |
| PDS `u_core`（卡 129） | 8665 / 5307 | — | 6822 / 4761 | — |

整核目标：W2 ≤ 14k LUT、≤ 7k FF、≤ 34 DRM、4 APM；W1 ≤ 9k LUT、≤ 5k FF、≤ 30 DRM、4 APM。预计 DRM W2 24.5、W1 23.5，APM 都是 4。**探针顶层的输入输出寄存器会计入 PDS 总数，资源要同时列出 `u_core` 和总数**，用 `u_core` 与目标比较。

要在 11 个工程里跟踪的路径类别（起点 → 终点）：

| 配置 | 起点 → 终点 | 卡 129 最差 ns | 新 RTL |
|---|---|---|---|
| W2 | `de0_sel1_r`、`em0_fwd_r` → `em0_res_r` / `em0_fwd_r`（移位） | 正式版 −0.029 | 改 |
| W2 | `mw1_valid_r` → `redir_pc_r` | Zbb 评估版 −0.158 | 改 |
| W2 | `mw1_valid_r` → `hpm_count_r` / `cycle_r` | Zbb 评估版 −0.122 / −0.056 | 改 |
| W2 | `de0_sel2_r`、`de1_sel2_r` → `em_tval_r` | −0.037（评估版）、+0.139（正式版） | 改 |
| W2 | `em1_rd_r`、`h1_r` → D$ 数据 RAM（地址和 CEB） | 评估版 −0.161，正式版 +0.086 | 只有 36K 版改了 IP |
| W2 | `em0_res_r` → `mw0_res_r`（经过 `u_zbb`） | 评估版 +0.065 | 改 |
| W2/W1 | D$ 数据或 tag RAM → `em0_res_r`、`mw0_res_r`（W1 为 `em_res_r`、`mw_res_r`） | 评估版 +0.041 | 只有 36K 版改了 IP |

## 8. 通过判据
11 个工程都跑完布局布线（第 4 节允许的例外除外），并给出第 6 节产物。时序是否满足 165 MHz 不影响本卡完成，如实报告。

## 9. result.md 模板（正文不超过约 120 行，明细放在 artifacts）
```
# 卡 130 结果
- HEAD；p130b 的 git status；`-gplace_seed` 的取值范围和默认值
- IP：来源；核对结果；36K 版的原语、ADDR_LOOP/DATA_LOOP 和 DRM 数
## 汇总表（11 行）
工程 | 布局后 WNS | WNS | TNS | 违例端点 | WHS slow/fast | 估算频率 | u_core LUT/FF | 总数 LUT/FF | DRM/APM
## 每组 W2（新 18K、新 36K、基线）：3 个种子的 WNS 最小、中位、最大
- base_s0 与卡 129 正式 W2（WNS −0.029，8665/5307）是否相同
## 每个工程最差 5 条 setup（起点→终点，裕量，级数）
## 第 7 节的路径类别 × 11 个工程：最差 200 条里的最差裕量，没有出现写"不在最差 200 条"
## 种子 0 的 5 个工程：按模块的 LUT/FF 与第 7 节 Yosys 估算对比
## 问题与偏离
## 本地路径
```
