# 卡 132：CPU v2 单发射接入 F FPU 后的整核探针（165 MHz，Windows worker 命令行后台运行）

## 1. 目标
在 PG2L200H-6 上用 `pds_shell` 对 W1/F 和同一份 RTL 的 W1/NONE 各做一次综合和布局布线，约束 165 MHz（6.061 ns），得到 FPU 对 W1 时序和资源的影响。都用默认布局种子，各跑一次。只做分析，不生成比特流，不上板。

## 2. 输入
| 项 | 内容 |
|---|---|
| 本卡提交 | 在共享检出 `G:\orca\EdRV32-Competition-2026` 里 `git fetch origin`，用 `git log -1 --format=%H origin/zc100116/gpu-dev -- tasks/win/20261201-132-cpu2-w1f-probe` 找到。共享检出里只允许 fetch/show/log/worktree add |
| RTL | 本卡提交中的 RTL。`git worktree add -B win/20261201-132-cpu2-w1f-probe G:/orca/p132/EdRV32-Competition-2026 <本卡提交>`，记录 HEAD。结果也在这个 worktree 提交 |
| 流程脚本 | `fpga/scripts/flow_probe_cpu2_core.tcl`，不设置布局种子 |
| 设计说明 | `docs/design/2026-12-01-cpu2-fpu-integration.md`、`docs/spec/cpu-v2-spec.md` 5.6 |

| 工程名（`G:\orca\p132\EdRV32-FPGA\<工程名>`） | `edrv32_probe` | 顶层 | 文件列表 |
|---|---|---|---|
| `w1f` | `1_f` | `edrv32_fpga_probe_cpu2_core1_f_top` | `rtl/filelists/cpu2_probe_core1_f.f` |
| `w1n` | `1` | `edrv32_fpga_probe_cpu2_core1_top` | `rtl/filelists/cpu2_probe_core1.f` |

`w1f` 的核实例在 `u_probe/u_core`，`w1n` 的在 `u_core`。

## 3. 环境
PDS 2022.2-SP6.1（`G:\Program\pango\PDS_2022.2-SP6.1\bin`），PG2L200H-6 FBB676。两个工程同时跑，各用自己的目录、驱动脚本和 ipcore。卡 115、123～131 的目录都不动，不删除任何已有目录。提取脚本的路径要指向本卡。

## 4. 需要的 IP
10 种 IP 的种类和参数与卡 130 的 `w1_s0` 相同（数据 RAM 的 `CAS_MODE` 为 18K）。把 `G:\orca\p130\EdRV32-FPGA\w1_s0\ipcore` 的 `.idf` 和初始化文件复制到两个工程的 `ipcore\<IP名>\`，由流程脚本重新生成，并核对模块名、端口、位宽、深度和读延迟。`w1f` 多用 3 个 `ip_lutram_cpu2_rf` 实例（FP 寄存器堆），不需要新的 IP。FP 乘法器直接使用 2 个 `GTP_APM_E2` 原语（`fpga/ip/apm_cpu2_fpu.md`），不需要生成。有不一致就停下来用 ask 报告，不改包装模块。

## 5. 操作步骤（全部由 Windows Codex 完成）
| 步骤 | 内容 |
|---|---|
| 1 | 按第 2 节建 worktree，记录 HEAD；按第 4 节准备 IP |
| 2 | 每个工程写一个本地驱动（设置 `edrv32_probe`、`edrv32_project_dir`、`edrv32_ip_dir`，再 `source` 本卡 worktree 的 `flow_probe_cpu2_core.tcl`），用 `pds_shell.exe -file <驱动> -work_dir <工程目录> -project_name <工程名>` 后台运行，每行输出加时间戳写入 `run_full.log`（做法同卡 130） |
| 3 | 每 1～2 分钟看一次日志，各打印一行进度（工程、阶段、布线轮次、未布通数、已用时间、WNS）。布局后的 WNS 低于 -3 ns，或者日志超过 30 分钟没有新行，用 ask 报告，不自行停止 |
| 4 | 任一阶段报错：该工程停下，把错误原文和所在阶段用 ask 发给协调者，不改 RTL、约束或脚本，不自行重跑，另一个工程继续。`Flow-0048 ... ip_lutram_cpu2_rf.idf is not supported` 和 `Flow-0163` 两行已知，不用 ask |
| 5 | 从原生报告整理第 6 节产物；找不到的字段写"未取得"，不推算 |
| 6 | 提交 `result.md` 和 `artifacts/`，提交信息 `win: 132 results`，只推送 `win/20261201-132-cpu2-w1f-probe`，随后立刻发 worker_done。worktree 和工程目录都保留，共享检出不切分支 |

## 6. 产物（`tasks/win/20261201-132-cpu2-w1f-probe/artifacts/<工程名>/`）
- `timing_summary.txt`：clk 的 WNS/TNS/WHS/THS、违例端点数和估算频率（原文）；
- `setup_top200.txt`：最差 200 条 setup 路径，一行一条（起点、终点、裕量、逻辑级数）；
- `setup_top20_detail.txt`：最差 20 条 setup 路径的逐级明细（每级实例/引脚、单元类型、增量延迟、扇出）；
- `hold_top20.txt`：最差 20 条 hold 路径；
- `resource_summary.txt`：LUT、FF、DRM、APM、分布式 RAM 的使用数和百分比，以及 CLMA/CLMS 占用和控制集数；
- `resource_hier.txt`：按模块层次的资源。

`w1f` 另外要 `setup_fpu.txt`：最差 200 条里起点或终点在 `u_fpu` 内的全部路径（格式同 `setup_top200.txt`）。没有就写"没有"。

## 7. 派卡前的资源估算（CLAUDE.md 10.3）
Yosys `synth_xilinx -nobram`，RAM 和 APM 为黑盒，W1/F，分模块综合，各行不含子模块。单位 LUT/FF，不含分布式 RAM。

| 模块 | 估算 | 模块 | 估算 |
|---|---:|---|---:|
| backend | 1464 / 1351 | frontend | 1104 / 696 |
| alu | 265 / 0 | tage | 408 / 371 |
| shift | 209 / 0 | dcache | 2059 / 806 |
| zbb | 147 / 0 | icache | 199 / 124 |
| csr | 1220 / 599 | cache_ctrl | 163 / 166 |
| csr_check | 28 / 0 | **fpu**（顶层逻辑，另有 18 个 RAM32M） | 467 / 277 |
| div | 717 / 379 | **fpu_arith32**（APM 2，含乘法包装的 48 FF） | 1440 / 672 |
| mul（APM 4） | 147 / 69 | **fpu_div32** | 422 / 110 |
| cache_pma（2 个，各） | 16 / 0 | **fpu_short32** | 97 / 0 |
| ib | 458 / 365 | **fpu_predecode**（1 个） | 17 / 0 |

| | 打平综合 | PDS `u_core`，旧 RTL（卡 130 `w1_s0`，没有 FPU） |
|---|---:|---:|
| W1/F | 10235 / 5577 | — |
| W1/NONE | 7828 / 4535 | 6971 / 4766 |

目标（用 `u_core` 比较，同时列出含探针寄存器的总数）：W1/F 比 W1/NONE 最多多 3.9k LUT、2 APM。W1 整数核目标为 9k LUT、5k FF、30 DRM、4 APM。预计两个工程都是 23.5 DRM，APM 为 6（`w1f`）和 4（`w1n`）。参考：W2 的 F 在 PDS 中增加 2034 LUT、1044 FF（卡 131）。

要跟踪的路径类别（取最差 200 条里的最差裕量，没有出现写"不在最差 200 条"）：
1. `u_fpu` 的冲突判断：IB 头寄存器（`u_ib`）、`de_instr_r`、`busy_r` → `wait_r`；
2. `wait_r` → 后端任何寄存器或 D$ 数据 RAM；
3. `conflict_r` → 后端任何寄存器；
4. FP RF → `m_a_r`/`m_b_r`/`m_c_r`、`em_sdata_r`；整数前递 → `m_a_r`；
5. `u_arith` 内部；`u_div` 内部（`u_fpu/u_div`）；`u_short` → `mw_res_r`；
6. `flags_r` 和提交信号 → `u_csr` 的 `fflags_r`、`fs_r`；
7. D 级 FP 译码：IB 头寄存器 → `de_exc_r`、`de_wen_r`、`de_own_r`，以及 D$ 提前地址（`de_eaddr_r`、D$ 数据 RAM）。

## 8. 通过判据
两个工程都跑完布局布线，并给出第 6 节产物。时序是否满足 165 MHz 不影响本卡完成，如实报告。

## 9. result.md 模板（正文不超过约 80 行，明细放在 artifacts）
```
# 卡 132 结果
- HEAD；IP 的来源和核对结果
## 汇总表（2 行）
工程 | 布局后 WNS | WNS | TNS | 违例端点 | WHS slow/fast | 估算频率 | u_core LUT/FF | 总数 LUT/FF | DRM/APM | CLMA/CLMS | 控制集
## 两个工程各自最差 10 条 setup（起点→终点，裕量，级数）
## 第 7 节的路径类别 × 2 个工程
## 按模块的 LUT/FF，与第 7 节估算对比（FPU 各子模块分开列）
## 问题与偏离
## 本地路径
```
