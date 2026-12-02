# 卡 137：CPU v2 六种配置整核探针（165 MHz，同一提交，Windows worker 命令行后台运行）

## 1. 目标
在 PG2L200H-6 上用 `pds_shell` 对 W1、W2 各三种 FPU 配置（NONE/F/FD）做综合和布局布线，约束 165 MHz（6.061 ns），测量 cpu-v2-spec v0.19（同址读写修复，`docs/design/2026-12-02-cpu2-ram-same-address.md`）后的时序和资源。六个工程都用同一个提交、默认布局种子，各跑一次。只做分析，不生成比特流，不上板。

## 2. 输入
| 项 | 内容 |
|---|---|
| 本卡提交 | 在共享检出 `G:\orca\EdRV32-Competition-2026` 里 `git fetch origin`，用 `git log -1 --format=%H origin/zc100116/gpu-dev -- tasks/win/20261202-137-cpu2-six-configs` 找到。共享检出里只允许 fetch/show/log/worktree add |
| RTL | 本卡提交中的 RTL。`git worktree add -B win/20261202-137-cpu2-six-configs G:/orca/p137/EdRV32-Competition-2026 <本卡提交>`，记录 HEAD。结果也在这个 worktree 提交 |
| 流程脚本 | `fpga/scripts/flow_probe_cpu2_core.tcl`，不设置布局种子 |
| 设计说明 | `docs/design/2026-12-02-cpu2-ram-same-address.md`、`docs/spec/cpu-v2-spec.md` 3.10 |

| 工程名（`G:\orca\p137\EdRV32-FPGA\<工程名>`） | `edrv32_probe` | 顶层 | 文件列表 | 批次 |
|---|---|---|---|---|
| `w1n` | `1` | `edrv32_fpga_probe_cpu2_core1_top` | `rtl/filelists/cpu2_probe_core1.f` | 1 |
| `w1f` | `1_f` | `edrv32_fpga_probe_cpu2_core1_f_top` | `rtl/filelists/cpu2_probe_core1_f.f` | 1 |
| `w1d` | `1_fd` | `edrv32_fpga_probe_cpu2_core1_fd_top` | `rtl/filelists/cpu2_probe_core1_fd.f` | 1 |
| `w2n` | `2` | `edrv32_fpga_probe_cpu2_core2_top` | `rtl/filelists/cpu2_probe_core2.f` | 2 |
| `w2f` | `2_f` | `edrv32_fpga_probe_cpu2_core2_f_top` | `rtl/filelists/cpu2_probe_core2_f.f` | 2 |
| `w2d` | `2_fd` | `edrv32_fpga_probe_cpu2_core2_fd_top` | `rtl/filelists/cpu2_probe_core2_fd.f` | 2 |

同一时刻最多跑三个工程：第 1 批三个同时跑，全部结束后再跑第 2 批。核实例都在 `u_probe/u_core`。

## 3. 环境
PDS 2022.2-SP6.1（`G:\Program\pango\PDS_2022.2-SP6.1\bin`），PG2L200H-6 FBB676。卡 115、123～136 的目录都不动，不删除任何已有目录。提取脚本的路径要指向本卡。

## 4. 需要的 IP
- 六个工程用同一组 IP（见流程脚本的 `edrv32_ips`）。从 `G:\orca\p135\EdRV32-FPGA\w1d\ipcore` 复制 `.idf` 和初始化文件到每个工程的 `ipcore\<IP名>\`，由流程脚本重新生成。`ip_ram_cpu2_cache_dtag` 已经删除，不复制。
- 新 IP `ip_ram_cpu2_cache_dirty`（`fpga/ip/ip_ram_cpu2_cache_dirty.md`）：复制 `ip_ram_cpu2_cache_tag` 的 `.idf`，只改模块名、读写宽度（16）和字节写使能（开启，2 位）。生成后核对端口名、位宽、深度、读延迟和读使能，必须与创建说明一致。改不出来或生成报错时，用 ask 报告原文，不要换成别的 IP，也不改包装模块。
- 每个 IP 都核对模块名、端口、位宽、深度和读延迟。FP 乘法器直接使用 `GTP_APM_E2` 原语（`fpga/ip/apm_cpu2_fpu.md`），不需要生成。有不一致就停下来用 ask 报告。

## 5. 操作步骤（全部由 Windows Codex 完成）
| 步骤 | 内容 |
|---|---|
| 1 | 按第 2 节建 worktree，记录 HEAD；按第 4 节准备 IP，先在一个工程里生成 `ip_ram_cpu2_cache_dirty` 并核对，再复制到其余工程 |
| 2 | 每个工程写一个本地驱动（设置 `edrv32_probe`、`edrv32_project_dir`、`edrv32_ip_dir`，再 `source` 本卡 worktree 的 `flow_probe_cpu2_core.tcl`），用 `pds_shell.exe -file <驱动> -work_dir <工程目录> -project_name <工程名>` 后台运行，每行输出加时间戳写入 `run_full.log`（做法同卡 134）。按第 2 节分两批 |
| 3 | 每 1～2 分钟看一次日志，各打印一行进度（工程、阶段、布线轮次、未布通数、已用时间、WNS）。布局后的 WNS 低于 -3 ns，或者日志超过 30 分钟没有新行，用 ask 报告，不自行停止 |
| 4 | 任一阶段报错：该工程停下，把错误原文和所在阶段用 ask 发给协调者，不改 RTL、约束或脚本，不自行重跑，其他工程继续。`Flow-0048 ... ip_lutram_cpu2_rf.idf is not supported` 和 `Flow-0163` 两行已知，不用 ask |
| 5 | 从原生报告整理第 6 节产物；找不到的字段写"未取得"，不推算 |
| 6 | 提交 `result.md` 和 `artifacts/`，提交信息 `win: 137 results`，只推送 `win/20261202-137-cpu2-six-configs`，随后立刻发 worker_done。worktree 和工程目录都保留，共享检出不切分支 |

## 6. 产物（`tasks/win/20261202-137-cpu2-six-configs/artifacts/<工程名>/`）
- `timing_summary.txt`：clk 的 WNS/TNS/WHS/THS、违例端点数和估算频率（原文）；
- `setup_top200.txt`：最差 200 条 setup 路径，一行一条（起点、终点、裕量、逻辑级数）；
- `setup_top20_detail.txt`：最差 20 条 setup 路径的逐级明细（每级实例/引脚、单元类型、增量延迟、扇出）；
- `hold_top20.txt`：最差 20 条 hold 路径；
- `resource_summary.txt`：LUT、FF、DRM、APM、分布式 RAM 的使用数和百分比，以及 CLMA/CLMS 占用和控制集数；
- `resource_hier.txt`：按模块层次的资源。

另外，每个工程都列出最差 200 条里起点或终点在 `u_dcache` 或 `u_icache` 内的全部路径（格式同 `setup_top200.txt`），写入 `setup_cache.txt`；没有就写"没有"。

## 7. 派卡前的资源估算（CLAUDE.md 10.3）
只有 D$ 和 I$ 改了。Yosys `synth_xilinx -nobram`，RAM 为黑盒，只综合这两个模块（不含子模块），比较本卡提交与修改前的 3cba25f07；单位 LUT/FF：

| 模块 | 修改前 | 本卡 | 变化 |
|---|---:|---:|---:|
| dcache W1 | 1975 / 806 | 2068 / 805 | +93 / −1 |
| dcache W2 | 2034 / 806 | 2073 / 805 | +39 / −1 |
| icache | 197 / 124 | 204 / 125 | +7 / +1 |

其余模块与上一次 PDS 相同。上一次的 PDS 结果（`u_core`，165 MHz，默认种子）：

| 配置 | 卡 | WNS（ns） | 估算频率（MHz） | 违例端点 | u_core LUT/FF | DRM/APM |
|---|---|---:|---:|---:|---|---|
| W1/NONE | 132 | +0.181 | 170.1 | 0 | 6736 / 4645 | 23.5 / 4 |
| W1/F | 132（FPU 精简前） | +0.153 | 169.3 | 0 | 8739 / 5683 | 23.5 / 6 |
| W1/FD | 135 | +0.127 | 168.5 | 0 | 11890 / 7575 | 23.5 / 9 |
| W2/NONE | 131 | +0.073 | 167.0 | 0 | 8537 / 5195 | 24.5 / 4 |
| W2/F | 134 | −0.010 | 164.7 | 1 | 10504 / 6239 | 24.5 / 6 |
| W2/FD | 134 | +0.006 | 165.2 | 0 | 13630 / 8131 | 24.5 / 9 |

预计每种配置 DRM 增加 0.5（D$ 的 tag 由 20 位改为 19 位，块数不变，另加一块 cache_dirty），APM 不变，LUT 小幅增加。

## 8. 通过判据
六个工程都跑完布局布线，并给出第 6 节产物。时序是否满足 165 MHz 不影响本卡完成，如实报告。

## 9. result.md 模板（正文不超过约 90 行，明细放在 artifacts）
```
# 卡 137 结果
- HEAD；IP 的来源和核对结果（含 ip_ram_cpu2_cache_dirty 的端口和设置）
## 汇总表（6 行）
工程 | 布局后 WNS | WNS | TNS | 违例端点 | WHS slow/fast | 估算频率 | u_core LUT/FF | 总数 LUT/FF | DRM/APM | CLMA/CLMS | 控制集
## 每个工程最差 5 条 setup（起点→终点，裕量，级数）
## setup_cache.txt 中每个工程的最差 3 条（没有写"没有"）
## 每个工程 u_dcache、u_icache 的 LUT/FF/DRM，与第 7 节估算对比
## 问题与偏离
## 本地路径
```
