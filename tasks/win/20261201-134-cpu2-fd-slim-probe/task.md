# 卡 134：精简 FPU 后的 W1/FD、W2/FD、W2/F 整核探针（165 MHz，Windows worker 命令行后台运行）

## 1. 目标
在 PG2L200H-6 上用 `pds_shell` 对 W1/FD、W2/FD 和 W2/F 各做一次综合和布局布线，约束 165 MHz（6.061 ns），测量 8ca2ba5b（缩短两条 FPU 路径，精简单、双精度运算单元，拍数不变）后的时序和资源，与卡 131、133 比较。都用默认布局种子，各跑一次。只做分析，不生成比特流，不上板。

## 2. 输入
| 项 | 内容 |
|---|---|
| 本卡提交 | 在共享检出 `G:\orca\EdRV32-Competition-2026` 里 `git fetch origin`，用 `git log -1 --format=%H origin/zc100116/gpu-dev -- tasks/win/20261201-134-cpu2-fd-slim-probe` 找到。共享检出里只允许 fetch/show/log/worktree add |
| RTL | 本卡提交中的 RTL。`git worktree add -B win/20261201-134-cpu2-fd-slim-probe G:/orca/p134/EdRV32-Competition-2026 <本卡提交>`，记录 HEAD。结果也在这个 worktree 提交 |
| 流程脚本 | `fpga/scripts/flow_probe_cpu2_core.tcl`，不设置布局种子 |
| 设计说明 | `docs/design/2026-12-01-cpu2-fpu-fd.md`、`docs/spec/fpu-spec.md` 5.2–5.5 |

| 工程名（`G:\orca\p134\EdRV32-FPGA\<工程名>`） | `edrv32_probe` | 顶层 | 文件列表 |
|---|---|---|---|
| `w1d` | `1_fd` | `edrv32_fpga_probe_cpu2_core1_fd_top` | `rtl/filelists/cpu2_probe_core1_fd.f` |
| `w2f` | `2_f` | `edrv32_fpga_probe_cpu2_core2_f_top` | `rtl/filelists/cpu2_probe_core2_f.f` |
| `w2d` | `2_fd` | `edrv32_fpga_probe_cpu2_core2_fd_top` | `rtl/filelists/cpu2_probe_core2_fd.f` |

三个工程的核实例都在 `u_probe/u_core`。

## 3. 环境
PDS 2022.2-SP6.1（`G:\Program\pango\PDS_2022.2-SP6.1\bin`），PG2L200H-6 FBB676。三个工程同时跑，各用自己的目录、驱动脚本和 ipcore。卡 115、123～133 的目录都不动，不删除任何已有目录。提取脚本的路径要指向本卡。

## 4. 需要的 IP
IP 与以前完全相同。`w1d`、`w2d` 从 `G:\orca\p133\EdRV32-FPGA\` 下同名工程的 `ipcore` 复制，`w2f` 从 `G:\orca\p131\EdRV32-FPGA\w2f\ipcore` 复制：只复制 `.idf` 和初始化文件到 `ipcore\<IP名>\`，由流程脚本重新生成，并核对模块名、端口、位宽、深度和读延迟。不需要新的 IP。FP 乘法器直接使用 `GTP_APM_E2` 原语（单精度 2 个；FD 再加双精度 3 个，`fpga/ip/apm_cpu2_fpu.md`），不需要生成。有不一致就停下来用 ask 报告，不改包装模块。

## 5. 操作步骤（全部由 Windows Codex 完成）
| 步骤 | 内容 |
|---|---|
| 1 | 按第 2 节建 worktree，记录 HEAD；按第 4 节准备 IP |
| 2 | 每个工程写一个本地驱动（设置 `edrv32_probe`、`edrv32_project_dir`、`edrv32_ip_dir`，再 `source` 本卡 worktree 的 `flow_probe_cpu2_core.tcl`），用 `pds_shell.exe -file <驱动> -work_dir <工程目录> -project_name <工程名>` 后台运行，每行输出加时间戳写入 `run_full.log`（做法同卡 133） |
| 3 | 每 1～2 分钟看一次日志，各打印一行进度（工程、阶段、布线轮次、未布通数、已用时间、WNS）。布局后的 WNS 低于 -3 ns，或者日志超过 30 分钟没有新行，用 ask 报告，不自行停止 |
| 4 | 任一阶段报错：该工程停下，把错误原文和所在阶段用 ask 发给协调者，不改 RTL、约束或脚本，不自行重跑，另一个工程继续。`Flow-0048 ... ip_lutram_cpu2_rf.idf is not supported` 和 `Flow-0163` 两行已知，不用 ask |
| 5 | 从原生报告整理第 6 节产物；找不到的字段写"未取得"，不推算 |
| 6 | 提交 `result.md` 和 `artifacts/`，提交信息 `win: 134 results`，只推送 `win/20261201-134-cpu2-fd-slim-probe`，随后立刻发 worker_done。worktree 和工程目录都保留，共享检出不切分支 |

## 6. 产物（`tasks/win/20261201-134-cpu2-fd-slim-probe/artifacts/<工程名>/`）
- `timing_summary.txt`：clk 的 WNS/TNS/WHS/THS、违例端点数和估算频率（原文）；
- `setup_top200.txt`：最差 200 条 setup 路径，一行一条（起点、终点、裕量、逻辑级数）；
- `setup_top20_detail.txt`：最差 20 条 setup 路径的逐级明细（每级实例/引脚、单元类型、增量延迟、扇出）；
- `hold_top20.txt`：最差 20 条 hold 路径；
- `resource_summary.txt`：LUT、FF、DRM、APM、分布式 RAM 的使用数和百分比，以及 CLMA/CLMS 占用和控制集数；
- `resource_hier.txt`：按模块层次的资源。

每个工程另外要 `setup_fpu.txt`：最差 200 条里起点或终点在 `u_fpu` 内的全部路径（格式同 `setup_top200.txt`）。没有就写"没有"。

## 7. 派卡前的资源估算（CLAUDE.md 10.3）
Yosys `synth_xilinx -nobram`，RAM 和 APM 为黑盒，分模块综合，各行不含子模块。单位 LUT/FF，不含分布式 RAM。

| 模块 | W1/FD | W2/FD | W2/F |
|---|---:|---:|---:|
| backend / backend2 | 1603 / 1386 | 3077 / 1906 | 3067 / 1871 |
| alu（W1 一个，W2 两个，各） | 258 / 0 | 258 / 0 | 265 / 0 |
| shift（W1 一个，W2 两个，各） | 197 / 0 | 197 / 0 | 209 / 0 |
| zbb | 147 / 0 | 147 / 0 | 147 / 0 |
| csr | 1214 / 599 | 1214 / 599 | 1220 / 599 |
| csr_check | 27 / 0 | 27 / 0 | 28 / 0 |
| div | 710 / 379 | 710 / 379 | 717 / 379 |
| mul（APM 4） | 147 / 69 | 147 / 69 | 147 / 69 |
| cache_pma（2 个，各） | 16 / 0 | 16 / 0 | 16 / 0 |
| ib / ib2 | 458 / 365 | 768 / 431 | 763 / 431 |
| frontend | 1109 / 696 | 1011 / 698 | 1044 / 698 |
| tage | 421 / 371 | 433 / 371 | 408 / 371 |
| dcache | 2015 / 806 | 2026 / 806 | 2021 / 806 |
| icache | 197 / 124 | 197 / 124 | 199 / 124 |
| cache_ctrl | 164 / 166 | 164 / 166 | 163 / 166 |
| **fpu**（顶层逻辑；FD 另有 36 个、F 另有 18 个 RAM32M） | 978 / 456 | 978 / 456 | 475 / 277 |
| **fpu_arith32**（APM 2，含乘法包装的 48 FF） | 1391 / 673 | 1391 / 673 | 1383 / 673 |
| **fpu_arith64**（APM 3） | 2725 / 1631 | 2725 / 1631 | — |
| **fpu_div64** / F 为 **fpu_div32** | 945 / 203 | 945 / 203 | 390 / 110 |
| **fpu_short32** | 94 / 0 | 94 / 0 | 94 / 0 |
| **fpu_short64** | 137 / 0 | 137 / 0 | — |
| **fpu_predecode**（W1 一个，W2 两个，各） | 20 / 0 | 20 / 0 | 17 / 0 |

FPU 各行是 8ca2ba5b 上只综合 FPU 的结果。其他模块的 RTL 没有变：FD 沿用卡 133 的估算，F 沿用卡 131 的估算。

修改前的 PDS 结果（`u_core` 的 LUT/FF；括号内是 `arith64`、`arith32` 的 LUT）：W1/FD 12308 / 7575（2601、1251），W2/FD 14133 / 8131（2586、1187），W2/F 10571 / 6239（卡 131）。预计 FD 的 LUT 会减少，具体以 PDS 为准；FF 基本不变。DRM 为 23.5（`w1d`）和 24.5（`w2d`、`w2f`）；APM 为 9（FD）和 6（F）。

卡 133 中 W2/FD 的 WNS 为 -0.239 ns，有 50 个违例端点；W2/F 为 +0.042 ns（卡 131）。两个 W2 工程另外列出以下各类在最差 200 条里的最差裕量（没有就写"不在最差 200 条"）：
- `u_ib/h0_r` → D$ 的 tag、数据 RAM 和 LRU；
- `arith64` 的 `t3_sig_r` → `fwb_data_r`、`fwb_high_r`（F 写"不适用"）；
- `m_a_r` → `u_arith` 的 `w_big_r`、`w_small_r`；
- `em0_res_r` → `u_zbb` → `mw0_res_r`；
- `de0_sel1_r`、`de0_sel2_r` → `em1_valid_r`。

要跟踪的路径类别（取最差 200 条里的最差裕量，没有出现写"不在最差 200 条"）。`w2f` 没有 D 相关的路径，这些项写"不适用"，FPU 内的除法器是 `u_fpu/g_single.u_div`。W1 的寄存器名为 `de_`/`em_`/`mw_`，W2 为 `de0_`/`em0_`/`mw0_`。除第 1、3、7 类外，`u_fpu` 内的名称都相对于 `u_fpu`；`g_double` 是 generate 块：
1. `u_fpu` 的冲突判断：IB 头寄存器、`de_instr_r`/`de0_instr_r`、`busy_r` → `wait_r`；`wait_r`、`conflict_r` → 后端任何寄存器或 D$ 数据 RAM；
2. FP RF（高、低两半）和整数前递 → M 级操作数寄存器、store 数据寄存器（`em_sdata_r`/`em0_sdata_r`）；
3. FLD/FSD 的拍控制：`de_low_r`、`mw_low_r`/`mw0_low_r`、`mw_started_r` → 后端、D$ 地址和中断判断；`mw_instr_r`/`mw0_instr_r` → `w_pair_i` → D$ 维护接收；
4. `g_double.u_arith64` 内部，按段列出：三颗 APM（`u_product`）输出 → 109 位累加（`sum_r`、`low_r`）；164 位对齐移位；加法；前导零计数和规格化；舍入 → 结果和 flags；
5. `u_arith` 内部；`g_double.u_div` 内部；`u_short` 和 `g_double.u_short64` → 后端的 M/W 结果寄存器；
6. `flags_r` 和提交信号 → `u_csr` 的 `fflags_r`、`fs_r`；
7. IB 预译码（I$ 数据 RAM → `u_ib` 的寄存器和 FIFO）；FP 译码 → 后端 D/E 寄存器。

## 8. 通过判据
三个工程都跑完布局布线，并给出第 6 节产物。时序是否满足 165 MHz 不影响本卡完成，如实报告。

## 9. result.md 模板（正文不超过约 80 行，明细放在 artifacts）
```
# 卡 134 结果
- HEAD；IP 的来源和核对结果
## 汇总表（3 行）
工程 | 布局后 WNS | WNS | TNS | 违例端点 | WHS slow/fast | 估算频率 | u_core LUT/FF | 总数 LUT/FF | DRM/APM | CLMA/CLMS | 控制集
## 三个工程各自最差 10 条 setup（起点→终点，裕量，级数）
## 第 7 节的路径类别 × 2 个工程
## 按模块的 LUT/FF，与第 7 节估算对比（FPU 各子模块分开列）
## 问题与偏离
## 本地路径
```
