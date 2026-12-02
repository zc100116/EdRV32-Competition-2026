# 卡 139：CPU v2 六种配置整核探针，提前 load 基址预选后（165 MHz，同一提交，Windows worker 命令行后台运行）

## 1. 目标
在 PG2L200H-6 上用 `pds_shell` 对 W1、W2 各三种 FPU 配置（NONE/F/FD）做综合和布局布线，约束 165 MHz（6.061 ns），测量 8745fc19 后的时序和资源：W2 提前 load 的旁路选择和管线 0 的 rs1 读地址提前一拍寄存，W1 提前地址直接取 I 型立即数（针对卡 138 的提前 load 地址路径，`docs/design/2026-12-02-cpu2-early-base.md`）。六个工程都用同一个提交、默认布局种子，各跑一次。只做分析，不生成比特流，不上板。

## 2. 输入
| 项 | 内容 |
|---|---|
| 本卡提交 | 在共享检出 `G:\orca\EdRV32-Competition-2026` 里 `git fetch origin`，用 `git log -1 --format=%H origin/zc100116/gpu-dev -- tasks/win/20261202-139-cpu2-early-base` 找到。共享检出里只允许 fetch/show/log/worktree add |
| RTL | 本卡提交中的 RTL。`git worktree add -B win/20261202-139-cpu2-early-base G:/orca/p139/EdRV32-Competition-2026 <本卡提交>`，记录 HEAD。结果也在这个 worktree 提交 |
| 流程脚本 | `fpga/scripts/flow_probe_cpu2_core.tcl`，不设置布局种子 |
| 设计说明 | `docs/design/2026-12-02-cpu2-early-base.md`；上一次结果 `docs/reports/2026-12-02-timing-cpu2-six-configs.md`（卡 137、138） |

| 工程名（`G:\orca\p139\EdRV32-FPGA\<工程名>`） | `edrv32_probe` | 顶层 | 文件列表 | 批次 |
|---|---|---|---|---|
| `w1n` | `1` | `edrv32_fpga_probe_cpu2_core1_top` | `rtl/filelists/cpu2_probe_core1.f` | 1 |
| `w1f` | `1_f` | `edrv32_fpga_probe_cpu2_core1_f_top` | `rtl/filelists/cpu2_probe_core1_f.f` | 1 |
| `w1d` | `1_fd` | `edrv32_fpga_probe_cpu2_core1_fd_top` | `rtl/filelists/cpu2_probe_core1_fd.f` | 1 |
| `w2n` | `2` | `edrv32_fpga_probe_cpu2_core2_top` | `rtl/filelists/cpu2_probe_core2.f` | 2 |
| `w2f` | `2_f` | `edrv32_fpga_probe_cpu2_core2_f_top` | `rtl/filelists/cpu2_probe_core2_f.f` | 2 |
| `w2d` | `2_fd` | `edrv32_fpga_probe_cpu2_core2_fd_top` | `rtl/filelists/cpu2_probe_core2_fd.f` | 2 |

同一时刻最多跑三个工程：第 1 批三个同时跑，全部结束后再跑第 2 批。核实例都在 `u_probe/u_core`。

## 3. 环境
PDS 2022.2-SP6.1（`G:\Program\pango\PDS_2022.2-SP6.1\bin`），PG2L200H-6 FBB676。卡 115、123～138 的目录都不动，不删除任何已有目录。提取脚本的路径要指向本卡。

## 4. 需要的 IP
IP 与卡 138 完全相同，没有新 IP。每个工程从 `G:\orca\p138\EdRV32-FPGA\w1n\ipcore` 复制 `.idf` 和初始化文件到 `ipcore\<IP名>\`（含 `ip_ram_cpu2_cache_dirty`），由流程脚本重新生成，并核对模块名、端口、位宽、深度和读延迟。FP 乘法器直接使用 `GTP_APM_E2` 原语，不需要生成。有不一致就停下来用 ask 报告，不改包装模块。

## 5. 操作步骤（全部由 Windows Codex 完成）
| 步骤 | 内容 |
|---|---|
| 1 | 按第 2 节建 worktree，记录 HEAD；按第 4 节准备 IP |
| 2 | 每个工程写一个本地驱动（设置 `edrv32_probe`、`edrv32_project_dir`、`edrv32_ip_dir`，再 `source` 本卡 worktree 的 `flow_probe_cpu2_core.tcl`），用 `pds_shell.exe -file <驱动> -work_dir <工程目录> -project_name <工程名>` 后台运行，每行输出加时间戳写入 `run_full.log`（做法同卡 134）。按第 2 节分两批 |
| 3 | 每 1～2 分钟看一次日志，各打印一行进度（工程、阶段、布线轮次、未布通数、已用时间、WNS）。布局后的 WNS 低于 -3 ns，或者日志超过 30 分钟没有新行，用 ask 报告，不自行停止 |
| 4 | 任一阶段报错：该工程停下，把错误原文和所在阶段用 ask 发给协调者，不改 RTL、约束或脚本，不自行重跑，其他工程继续。`Flow-0048 ... ip_lutram_cpu2_rf.idf is not supported` 和 `Flow-0163` 两行已知，不用 ask |
| 5 | 从原生报告整理第 6 节产物；找不到的字段写"未取得"，不推算 |
| 6 | 提交 `result.md` 和 `artifacts/`，提交信息 `win: 139 results`，只推送 `win/20261202-139-cpu2-early-base`，随后立刻发 worker_done。worktree 和工程目录都保留，共享检出不切分支 |

## 6. 产物（`tasks/win/20261202-139-cpu2-early-base/artifacts/<工程名>/`）
- `timing_summary.txt`：clk 的 WNS/TNS/WHS/THS、违例端点数和估算频率（原文）；
- `setup_top200.txt`：最差 200 条 setup 路径，一行一条（起点、终点、裕量、逻辑级数）；
- `setup_top20_detail.txt`：最差 20 条 setup 路径的逐级明细（每级实例/引脚、单元类型、增量延迟、扇出）；
- `hold_top20.txt`：最差 20 条 hold 路径；
- `resource_summary.txt`：LUT、FF、DRM、APM、分布式 RAM 的使用数和百分比，以及 CLMA/CLMS 占用和控制集数；
- `resource_hier.txt`：按模块层次的资源。

另外，每个工程写 `paths.txt`：下面每一类在最差 200 条里的最差裕量和级数，不在最差 200 条就写"不在最差 200 条"：
1. 终点在 `u_dcache` 的 RAM（ADB 或 CEB），起点为 `u_ib/h0_r`、`u_ib/h1_r`、`u_ib/head_instr_r`、`rf_bank_r`、`d0_epick_r` 或 `d0_rs1_r`（提前 load 地址）；按起点分别写；
2. 终点为 `d0_epick_r` 或 `d0_rs1_r`（W2，任何起点）；
3. 终点为 `u_ib/meta0_r`、`u_ib/meta1_r`、`u_ib/h0_r` 或 `u_ib/h1_r`（W2，任何起点）；
4. 起点为 `de0_sel1_r`、`de0_sel2_r`、`de1_sel1_r`、`de1_sel2_r`（任何终点）。
另外把第 1 类中最差的一条（没有就写没有）的逐级明细放进 `paths.txt`，格式同 `setup_top20_detail.txt`。

## 7. 派卡前的资源估算（CLAUDE.md 10.3）
相对卡 138 只改了 W2 的 IB 和后端、W1 的后端。Yosys `synth_xilinx -nobram`，NONE，只综合本模块（RAM 和子模块为黑盒），比较 b9aa6941 与 a657aa09（8745fc19 只改写了一个函数，逻辑相同；仅供参考，以 PDS 为准）：

| 模块 | 卡 138 LUT/FF | 本卡 LUT/FF | 变化 |
|---|---:|---:|---:|
| W2 后端 backend2 | 3080 / 1867 | 3104 / 1877 | +24 / +10 |
| W2 IB ib2 | 756 / 425 | 772 / 425 | +16 / 0 |
| W1 后端 backend | 1433 / 1346 | 1462 / 1346 | +29 / 0 |

其余模块不变，DRM/APM 不变。卡 138（提交 3e701ee5，RTL b9aa6941）的结果：

| 配置 | WNS（ns） | 估算频率（MHz） | 违例端点 | u_core LUT/FF | DRM/APM |
|---|---:|---:|---:|---|---|
| W1/NONE | +0.167 | 169.7 | 0 | 6736 / 4645 | 24 / 4 |
| W1/F | −0.076 | 163.0 | 7 | 8711 / 5684 | 24 / 6 |
| W1/FD | +0.204 | 170.7 | 0 | 11885 / 7576 | 24 / 9 |
| W2/NONE | −0.629 | 149.5 | 138 | 8547 / 5196 | 25 / 4 |
| W2/F | +0.096 | 167.6 | 0 | 10476 / 6241 | 25 / 6 |
| W2/FD | −0.155 | 160.9 | 22 | 13667 / 8133 | 25 / 9 |

## 8. 通过判据
六个工程都跑完布局布线，并给出第 6 节产物。时序是否满足 165 MHz 不影响本卡完成，如实报告。

## 9. result.md 模板（正文不超过约 90 行，明细放在 artifacts）
```
# 卡 139 结果
- HEAD；IP 的来源和核对结果
## 汇总表（6 行）
工程 | 布局后 WNS | WNS | TNS | 违例端点 | WHS slow/fast | 估算频率 | u_core LUT/FF | 总数 LUT/FF | DRM/APM | CLMA/CLMS | 控制集
## 每个工程最差 5 条 setup（起点→终点，裕量，级数）
## paths.txt：每个工程四类路径的最差裕量
## 与卡 138 对比：每个工程的 WNS 和 u_core LUT/FF
## 问题与偏离
## 本地路径
```
