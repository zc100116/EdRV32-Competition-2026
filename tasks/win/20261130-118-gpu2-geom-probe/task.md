# 卡 118 第 3 轮：165 MHz 约束，G RTL 9695652a3（2026-11-30）

GPU 设计频率已改为 150 MHz（spec v0.36），所有 gpu2 探针约束改为 6.061 ns（165 MHz）。本轮除以下几点外，与第 2 轮（下文）相同：

1. **代码**：被测 RTL `9695652a3`（G 冻结版，只改了第 2 轮实测失败的路径，SFU 历史压缩），约束 `fpga/constraints/edrv32_fpga_probe_gpu2_geom_top.fdc` 已是 `-period {6.061}`。在共享检出 fetch 后，用 `git log -1 --format=%H origin/zc100116/gpu-dev -- tasks/win/20261130-118-gpu2-geom-probe` 找到本轮提交，执行 `git worktree add -B win/20261130-118-gpu2-geom-probe-r3 G:/orca/p118/EdRV32-Competition-2026 <本轮提交>`，记录 HEAD。
2. **工程**：沿用 `G:\orca\p118\EdRV32-FPGA\gpu2_geom`，ipcore 不重新生成。IP 种类与第 2 轮相同，6 种都已生成；先核对本轮提交中 `fpga/ip/` 的说明与第 2 轮一致，有变化就停下来问。综合前删除上一轮的 compile/synthesize/device_map/place_route 等输出目录，ipcore 和驱动脚本保留；然后从头跑完整流程。
3. **新增核对**：区域副本有没有被保留下来。在 resource_hier 或网表里，按 `intersect` 的状态/选择副本、`post` 的预译码寄存器这两处，列出各副本寄存器在综合后是否还在（实例名和数量）。
4. **result.md**：增加“与第 2 轮对比”一节，第 2 轮是 4.545 ns 约束，本轮是 6.061 ns，两个约束都写明。其余同第 2 轮：布局后 WNS 用 ask 报告，日志 30 分钟没有新行也用 ask 报告。
5. **推送**：只推送新分支 `win/20261130-118-gpu2-geom-probe-r3`；收尾时执行 `git worktree remove G:/orca/p118/EdRV32-Competition-2026`。

---

# 卡 118 第 2 轮：G 包时序收敛后重测（2026-11-30）

本轮流程、环境、步骤 3～7 与第 1 轮（下文）相同，第 1、8 步由下面第 1、5 点取代，只改以下几点：

1. **独立检出（可与其他卡并行）**：本轮不用共享检出 `G:\orca\EdRV32-Competition-2026` 跑，那里同时有别的卡在用，不要在其中切分支或 reset。在共享检出里 `git fetch origin`，用 `git log -1 --format=%H origin/zc100116/gpu-dev -- tasks/win/20261130-118-gpu2-geom-probe` 找到本轮提交，然后建独立 worktree：`git worktree add -B win/20261130-118-gpu2-geom-probe G:/orca/p118/EdRV32-Competition-2026 <本轮提交>`。第 1 轮的 result.md 和 artifacts 在 `origin/win/20261130-118-gpu2-geom-probe` 上，本轮覆盖写入，旧内容可从该分支历史找回。被测 RTL 为 `7c5aba6fb`（G 包时序收敛冻结版）。记录 HEAD。之后所有仓库操作（生成 SFU ROM、提交、推送）都在这个 worktree 里做。
2. **IP**：清单改为下表，选项以本轮提交里的 `fpga/ip/<名>.md` 为准；工程目录 ipcore 里第 1 轮的 `.idf` 逐个对照说明更新，不在下表的删掉，然后从头生成。`run_geom.tcl` 的 `edrv32_ips` 同步改成这 6 个。

   | IP | 实例数 |
   |---|---:|
   | `ip_ram_gpu2_sdp36` | 17 |
   | `ip_ram_gpu2_sdp72` | 9 |
   | `ip_rom_gpu2_sfu`（初始化同第 1 轮） | 1 |
   | `ip_ram_gpu2_queue` | 74 |
   | `ip_lutram_gpu2_sfu_word16` | 43 |
   | `ip_lutram_gpu2_geom_word16_64` | 32 |

   APM 不变：GTP_APM_E2 原语 head×6 + shift16×6 + s18xs18×2 = 14。
3. **工程**：新工程目录为 `G:\orca\p118\EdRV32-FPGA\gpu2_geom`。导入脚本按 `../../EdRV32-Competition-2026` 找仓库，这个布局正好指向上面的 worktree。把第 1 轮工程 `G:\orca\EdRV32-FPGA\gpu2_geom\ipcore` 下的 `.idf` 复制过来，按第 2 点更新后从头生成；`run_geom.tcl` 里的 `edrv32_project_dir` 改成新目录，`source` 新 worktree 里的 `fpga/scripts/flow_probe_gpu2.tcl`；pds_shell 的 `-work_dir` 同步改。第 1 轮的工程目录不要动。
4. **新增产物 `fanout.txt`**：从综合或映射的原生报告中摘出扇出最大的前 50 个 net（net 名、扇出、驱动单元）；同时列出扇出超过 16 的 net 总数。PDS 报告里没有这一节就写"未取得"，并写明查过哪些报告文件。
5. **收尾**：清理只针对本卡的 worktree 和工程目录；完成后执行 `git worktree remove G:/orca/p118/EdRV32-Competition-2026`（工程目录 `G:\\orca\\p118\\EdRV32-FPGA` 保留），共享检出不切分支。
6. **布线监控**：日志一出现 `Worst slack is ... after placement` 就把这一行用 ask 发给协调者。若 WNS 低于 -3 ns，或布线阶段日志超过 30 分钟没有新行，也用 ask 报告（附 place_route 进程两次相隔 2 分钟的 CPU 秒数和内存），由协调者决定是否停止布线、改取布线前时序。worker 不自行停止。
7. **result.md**：在第 1 轮模板基础上增加"与第 1 轮对比"一节（WNS、LUT、FF、DRM、APM、分布式 RAM、CLM 占用各一行，两轮数字并列）和"扇出"一节。资源按模块层次时，需能看出 math 每个 lane、SFU 两份和 bin。

---

# 卡 118：GPU v2 几何包（G）整包时序/资源探针（Windows worker 命令行后台运行）

## 1. 目标

把整个 G 包 `edrv32_gpu2_geom`（几何命令、取数/索引 cache/图元装配、4 lane 顶点引擎与 2 SFU、裁剪/投影/剔除、bin）做成独立探针，在 PG2L200H-6 上用 `pds_shell` 后台跑完综合和布局布线，取得 220 MHz 约束下的真实资源（按模块层次）和时序路径。不生成比特流，不上板。

## 2. 输入

| 项 | 内容 |
|---|---|
| 代码 | 用 `git log -1 --format=%H origin/zc100116/gpu-dev -- tasks/win/20261130-118-gpu2-geom-probe` 找到本卡提交，从它拉出 `win/20261130-118-gpu2-geom-probe`，记录 HEAD（被测 RTL 为 250d7952a，探针 3c1bc8726） |
| 顶层 | `edrv32_fpga_probe_gpu2_geom_top`；约束 `fpga/constraints/edrv32_fpga_probe_gpu2_geom_top.fdc`（clk_i 4.545 ns）；导入 `fpga/scripts/import_probe_gpu2_geom_top.tcl`；文件列表 `rtl/filelists/gpu2_probe_geom.f` |
| 流程脚本 | `fpga/scripts/flow_probe_gpu2.tcl`（用法见文件头，与卡 116 相同） |
| 提取脚本 | 同卡 116：从卡 115 结果分支 `win/20261129-115-cpu2-core-probes` 的 `artifacts/tools/extract.py`、`report.py` 复制到工程目录后只改路径，用完删除 |

## 3. 环境

PDS 2022.2-SP6.1（`G:\Program\pango\PDS_2022.2-SP6.1\bin`），PG2L200H-6 FBB676。工程放在 `G:\orca\EdRV32-FPGA\gpu2_geom`。所有文件都在工程目录下。运行期间仓库检出停在本卡分支。

## 4. 需要的 IP

8 种，每种的选项见 `fpga/ip/<名>.md`；照卡 115/116 的做法无界面写 `.idf`，放在 `G:\orca\EdRV32-FPGA\gpu2_geom\ipcore\<名>\<名>.idf`，由流程的 `ip_generate` 阶段生成；生成后逐个核对模块名、端口名、位宽、深度、读延迟与说明一致，不一致就停下 ask。卡 116 已生成过的 `ip_ram_gpu2_queue` 可直接复制其 `.idf`。

| IP | 实例数 |
|---|---:|
| `ip_ram_gpu2_sdp36` | 25 |
| `ip_ram_gpu2_sdp72` | 2 |
| `ip_rom_gpu2_sfu`（带初始化，见下） | 1 |
| `ip_ram_gpu2_queue` | 74 |
| `ip_lutram_gpu2_sfu_word16` | 39 |
| `ip_lutram_gpu2_sfu_word5` | 4 |
| `ip_lutram_gpu2_geom_word16` | 8 |
| `ip_lutram_gpu2_geom_word16_256` | 13 |

SFU ROM 初始化：在仓库检出里运行 `python -B tools/gpu2/gen_sfu_rom.py`，得到 `build/gpu2_sfu/rom.hex`（1024 行），按 `fpga/ip/ip_rom_gpu2_sfu.md` 复制到 `ipcore\ip_rom_gpu2_sfu\` 并在 `.idf` 中引用；其余存储无初始化。APM 用器件原语 GTP_APM_E2（head×6 + shift16×6 见 `apm_gpu_cascade.md`，s18xs18×2 见 `apm_gpu2_geom_s18xs18.md`），不经 IP Compiler。

## 5. 操作步骤（全部由 Windows Codex 完成）

| 步骤 | 内容 |
|---|---|
| 1 | `git fetch`，检出本卡提交并建分支，记录 HEAD |
| 2 | 按第 4 节准备 ipcore 和 ROM 初始化文件；在工程目录写本地驱动 `run_geom.tcl`：`set edrv32_probe_top edrv32_fpga_probe_gpu2_geom_top`、`set edrv32_project_dir {G:/orca/EdRV32-FPGA/gpu2_geom}`、`set edrv32_ips {ip_ram_gpu2_sdp36 ip_ram_gpu2_sdp72 ip_rom_gpu2_sfu ip_ram_gpu2_queue ip_lutram_gpu2_sfu_word16 ip_lutram_gpu2_sfu_word5 ip_lutram_gpu2_geom_word16 ip_lutram_gpu2_geom_word16_256}`，再 `source` 仓库里的 `flow_probe_gpu2.tcl` |
| 3 | 后台执行 `pds_shell.exe -file run_geom.tcl -work_dir G:/orca/EdRV32-FPGA/gpu2_geom -project_name gpu2_geom`，PowerShell 给每行加时间戳写入 `run_geom.log`。第一个 `EDRV32_STAGE` 之前的 Flow-0048/0163 两行是已知的预解析问题，照录 |
| 4 | **每 1～2 分钟**看一次日志尾部，打印一行进度：阶段、布线迭代和未布通数、已用时间、WNS |
| 5 | 之后任一阶段出现 `E:` 行：停下，把错误原文和阶段发给协调者，不要改 RTL、约束或脚本后自行重跑 |
| 6 | 从原生报告整理第 6 节产物；找不到的字段写"未取得" |
| 7 | 提交 `result.md` 和 `artifacts/`，提交信息 `win: 118 results`，只推送 `win/20261130-118-gpu2-geom-probe` |
| 8 | 清理：删除驱动脚本以外的临时文件（含仓库 build/gpu2_sfu 生成物）；工程目录和 ipcore 保留；仓库检出切回 `main`，确认没有未提交改动 |

## 6. 产物（`tasks/win/20261130-118-gpu2-geom-probe/artifacts/`）

与卡 116 相同：`timing_summary.txt`、`setup_top200.txt`、`setup_top20_detail.txt`、`hold_top20.txt`、`resource_summary.txt`、`resource_hier.txt`、`clm.txt`、`stages.tsv`、`run.log`。`resource_hier.txt` 必须能区分 G 包的一级子模块（命令/取数前端、index、assemble、vertex 控制与 math 4 lane、SFU、clip/intersect/project/area/bbox、post、write、bin），math 再分到每 lane和顶层激励/观察逻辑。原生报告完整文件只写 Windows 本地路径。

## 7. 通过判据

跑完布局布线并给出第 6 节产物。时序是否满足 220 MHz 不影响本卡完成，如实报告。

## 8. result.md 模板

```
# 卡 118 结果
- HEAD：
- IP：生成与核对结果
## 时序
- 是否布通；WNS/TNS/WHS/THS；估算频率
- 最差 5 条 setup（起点→终点，裕量，级数）；前 200 条按起点模块归类的条数
## 资源
- 总计 LUT/FF/APM/DRM/分布式 RAM；CLM 占用；控制集
- 按 G 包一级子模块（math 分 lane），及顶层激励/观察
## 各阶段用时
## 问题与偏离
## 本地路径
```
