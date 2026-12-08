# 卡 182：GPU v2 G 包重写版首次 165 MHz 探针（Windows worker 命令行后台运行）

## 1. 目标

重写后的 G 包 `edrv32_gpu2_geom`（命令/状态、索引查找与图元装配、属性取数、12 上下文 4 FMA lane 顶点引擎、单 FMA lane SFU、post（投影、裁剪、面积剔除、bbox、bin 项）、记录写出、bin；没有参数）做成独立探针，在 PG2L200H-6 上用 `pds_shell` 后台跑完综合和布局布线，取得 165 MHz（6.061 ns）约束下的真实资源（按模块层次）和时序路径。不生成比特流，不上板。被测 RTL 为本卡提交的父提交 `fe38cb8b6`。这是新 G 的第一次 PDS 测量，旧 G（卡 118 第 3 轮）为 27662 LUT / 23530 FF / 14 APM / 27 DRM，162.3 MHz。目标：165 MHz 下 WNS ≥ +0.3 ns（设计记录 `docs/design/2026-12-08-gpu2-geom-rewrite.md`）。

## 2. 输入

| 项 | 内容 |
|---|---|
| 代码 | 在共享检出 `G:\orca\EdRV32-Competition-2026` 里 `git fetch origin`，用 `git log -1 --format=%H origin/zc100116/gpu2-rw -- tasks/win/20261208-182-gpu2-geom-probe2` 找到本卡提交，执行 `git worktree add -B win/20261208-182-gpu2-geom-probe2 G:/orca/p182/EdRV32-Competition-2026 <本卡提交>`，记录 HEAD。共享检出里只允许 fetch/show/log/worktree add |
| 顶层 | `edrv32_fpga_probe_gpu2_geom_top`；约束 `fpga/constraints/edrv32_fpga_probe_gpu2_geom_top.fdc`（clk_i 6.061 ns）；导入 `fpga/scripts/import_probe_gpu2_geom_top.tcl`；文件列表 `rtl/filelists/gpu2_probe_geom.f`（引用 `gpu2_geom.f`，文件清单已经换成新 G） |
| 流程脚本 | `fpga/scripts/flow_probe_gpu2.tcl`（用法见文件头，与卡 181 相同） |
| 提取脚本 | 同卡 181：从 `win/20261129-115-cpu2-core-probes` 的 `artifacts/tools/extract.py`、`report.py` 复制到工程目录，只改路径，用完删除 |

## 3. 环境

PDS 2022.2-SP6.1（`G:\Program\pango\PDS_2022.2-SP6.1\bin`），PG2L200H-6 FBB676。工程 `G:\orca\p182\EdRV32-FPGA\gpu2_geom`（导入脚本按 `../../EdRV32-Competition-2026` 找到上面的 worktree）。所有文件都在工程目录下。开工前确认 Windows 上同时运行的 PDS 工程（含其他卡）不超过 3 个，超过就等。`G:/orca` 下其他卡的目录和 `G:/codex_project` 都不动。

## 4. 需要的 IP

7 种，选项以本卡提交里的 `fpga/ip/<名>.md` 为准。`.idf` 按顺序从仍然存在的旧工程 ipcore 中复制：`G:\orca\p181\EdRV32-FPGA\gpu2_tile\ipcore`（三种 LUTRAM、`ip_ram_gpu2_tile_data36`）、`G:\orca\p118\EdRV32-FPGA\gpu2_geom\ipcore`（`ip_ram_gpu2_sdp36`、`ip_ram_gpu2_sdp72`、`ip_rom_gpu2_sfu`）。`ip_ram_gpu2_geom_rf512` 是新 IP：按其说明从 `ip_ram_gpu2_tile_data36` 的 `.idf` 复制，只改模块名、深度 512 和地址位宽 9，写法照厂商 GUI 格式（true/false）。旧工程里找不到的 `.idf` 用 ask 报告，不要凭空编写。全部在新工程里重新生成，逐个核对模块名、端口名、位宽、深度、读延迟与说明一致，不一致就用 ask 停下。

| IP | 实例数（源码） |
|---|---:|
| `ip_ram_gpu2_sdp72` | 7（引擎属性 2、bin 5） |
| `ip_ram_gpu2_sdp36` | 6（引擎程序 2、post 输出 cache 4） |
| `ip_ram_gpu2_geom_rf512`（新） | 12（引擎 RF/常量） |
| `ip_rom_gpu2_sfu`（带初始化） | 1（SFU） |
| `ip_lutram_gpu2_tile_16x32` | 36 |
| `ip_lutram_gpu2_tile_32x32` | 3 |
| `ip_lutram_gpu2_tile_64x32` | 8（post 裁剪顶点池） |

实例数以综合结果为准，写进 result.md。ROM 初始化：在 worktree 里运行 `python -B tools/gpu2/gen_sfu_rom.py`，把生成的 `build/gpu2_sfu/rom.hex` 复制到 `ipcore\ip_rom_gpu2_sfu\`，`INIT_FORMAT=HEX`、相对路径 `INIT_FILE=<文件名>`；综合后在网表里核对该 DRM 的 INIT 前 4 个字与 rom.hex 前 4 行一致，写进 result.md。APM 用器件原语 GTP_APM_E2，不经 IP Compiler：`edrv32_apm_gpu2_u24xu24` 6 个（每个 head + shift16 共 2 APM：引擎 4 lane、SFU 1、post 1），`edrv32_apm_gpu2_geom_s18xs18` 2 个（面积），合计 14 APM。

## 5. 派卡前的资源估算（CLAUDE.md 10.3）

Yosys（`fe38cb8b6`，`synth -noabc; abc -lut 6`，按层次）。Yosys 没有进位链和 SRL，LUT 偏高；以往 CPU 探针 PDS/Yosys 约 0.75–0.85。参考值为设计记录"参考值"表（综合前，PDS 后修订）。

| 部分 | Yosys LUT | Yosys FF | 参考 LUT | 说明 |
|---|---:|---:|---:|---|
| 取数 front（lookup + fetch） | 4920 | 2734 | 2600（含命令/状态） | 64 项目录 17 位标签全相联比较 |
| 顶点引擎（控制 + 4 FMA lane + 4 短操作） | 6678 | 6381 | 5500 | 4 lane 按 60 拍/顶点要求确定；短操作延迟线在 PDS 中为 SRL |
| SFU（含 1 FMA） | 3209 | 1902 | 2400 | |
| post（含 FMA lane、q4、裁剪、emit、area、bbox、记录写出） | 8539 | 4246 | 1800 | 超出最多：记录暂存 256 位选择、128 槽完成位、FMA lane 916 |
| draw（含 4 个整数转换） | 728 | 851 | — | |
| bin | 1121 | 818 | 2000（含写出） | 旧单元沿用 |
| 命令/状态顶层 | 1281 | 443 | 见 front | |
| **G 合计** | **26476** | **17375** | **14300** | 预计 PDS 约 21–23k LUT、约 16–17k FF；APM 14；DRM 约 20（SDP72 7 + SDP36 6 + RF 12 个半块 + ROM 1） |

result.md 逐实例给出 PDS 数字，与上表并列。

## 6. 操作步骤（全部由 Windows Codex 完成）

| 步骤 | 内容 |
|---|---|
| 1 | 记录 G: 剩余空间（低于 10 GB 就用 ask 停下）；按第 2 节建 worktree，记录 HEAD |
| 2 | 按第 4 节准备 ipcore 和 ROM 初始化文件；在工程目录写本地驱动 `run_geom.tcl`：`set edrv32_probe_top edrv32_fpga_probe_gpu2_geom_top`、`set edrv32_project_dir {G:/orca/p182/EdRV32-FPGA/gpu2_geom}`、`set edrv32_ips {ip_ram_gpu2_sdp72 ip_ram_gpu2_sdp36 ip_ram_gpu2_geom_rf512 ip_rom_gpu2_sfu ip_lutram_gpu2_tile_16x32 ip_lutram_gpu2_tile_32x32 ip_lutram_gpu2_tile_64x32}`，再 `source` worktree 里的 `fpga/scripts/flow_probe_gpu2.tcl` |
| 3 | 在工程目录 `G:/orca/p182/EdRV32-FPGA/gpu2_geom` 下（不是仓库 worktree 下）后台执行 `pds_shell.exe -file run_geom.tcl -work_dir G:/orca/p182/EdRV32-FPGA/gpu2_geom -project_name gpu2_geom`，PowerShell 给每行加时间戳写入 `run_geom.log`。第一个 `EDRV32_STAGE` 之前的 Flow-0048/0163 两行是已知的预解析问题，照录 |
| 4 | 每 1～2 分钟看一次日志尾部，打印一行进度：阶段、布线迭代和未布通数、已用时间、WNS |
| 5 | 布局后日志出现 `Worst slack is ... after placement` 时，用 ask 发给协调者，不等回复继续；WNS 低于 -3 ns，或者日志超过 30 分钟没有新行，也用 ask 报告，附上 place_route 进程相隔 2 分钟的两次 CPU 秒数和内存。worker 不自行停止进程 |
| 6 | 之后任一阶段出现 `E:` 行：停下，把错误原文和阶段用 ask 发给协调者，不要改 RTL、约束或脚本后自行重跑 |
| 7 | 从原生报告整理第 7 节产物；找不到的字段写"未取得" |
| 8 | 提交 `result.md` 和 `artifacts/`，提交信息 `win: 182 results`，只推送 `win/20261208-182-gpu2-geom-probe2` |
| 9 | 收尾：执行 `git worktree remove G:/orca/p182/EdRV32-Competition-2026`；工程目录里删除 `ipcore` 以外的中间文件（综合/布局布线输出、提取脚本），保留驱动脚本、`run_geom.log` 和原生报告目录 `reports`。删除被拒绝就照录，不要换别的删除方式，也不要递归删除仓库检出；共享检出不切分支 |

## 7. 产物（`tasks/win/20261208-182-gpu2-geom-probe2/artifacts/`）

与卡 181 相同：`timing_summary.txt`、`setup_top200.txt`、`setup_start_modules.txt`、`setup_top20_detail.txt`、`hold_top20.txt`、`resource_summary.txt`、`resource_hier.txt`、`clm.txt`、`stages.tsv`、`run.log`、`module_worst.txt`、`setup_top2000.txt`、`slack_hist.txt`，另加 `fanout.txt`（同卡 118 第 2 轮：扇出最大的前 50 个 net 及扇出 > 16 的 net 总数）。

- `module_worst.txt` 和 `slack_hist.txt` 按 `u_geom/u_draw` 下一级实例（`u_lookup`、`u_fetch`、`u_engine`、`u_sfu`、`u_post`、`u_record`、`u_scale_x` 等）、`u_geom/u_bin`、`u_geom` 本层和探针顶层分列；`u_post` 再按 `u_lane`、`u_q4`、`u_clip`、`u_emit`、post 本层分列。
- `resource_hier.txt` 必须能区分上述每个实例，以及引擎的 `u_fma`/`u_short` 各 lane、SFU 的 `u_fma`。

原生报告完整文件只写 Windows 本地路径。

## 8. 通过判据

跑完布局布线并给出第 7 节产物。时序是否满足 165 MHz 不影响本卡完成，如实报告。

## 9. result.md 模板（正文不超过约 90 行）

```
# 卡 182 结果
- HEAD；PDS 版本；复现命令
- IP：生成与核对结果；各 IP 综合实例数；ROM INIT 前 4 字核对
## 时序
- 是否布通；Slow/Fast 的 WNS/TNS/WHS/THS；估算频率；布局后 WNS
- 最差 5 条 setup（起点→终点，裕量，级数）；前 200 条按起点模块归类的条数；前 2000 条中裕量 < +0.3 ns 的条数
## 资源
- 总计 LUT/FF/APM/DRM/分布式 RAM；CLMA/CLMS 占用；控制集数
- 第 5 节每一行：PDS map LUT/FF/APM/DRM，与 Yosys 估算并列
- 与卡 118 第 3 轮（旧 G：27662 LUT、23530 FF、14 APM、27 DRM，162.3 MHz）并列；slack_hist 的分桶条数
## 扇出
## 各阶段用时
## 问题与偏离
## 本地路径
```

## 10. 父提交的仿真证据

父提交 `fe38cb8b6`。本地 Verilator 5.020：`python3 verif/block/gpu2_geom/run.py` PASS（124 条命令、11 帧、8612 个写块与 Python 模型逐字节一致，含裁剪、flat、扩展记录、停止排空）；BENCH D1 55.93 拍/顶点（规格 60）、裁剪 643 拍/图元。单元测试 `verif/unit/gpu2_geom_{fma,engine,sfu,lookup,fetch}` 通过。RTL Verilator lint（`-Wall`，含探针顶层）和风格检查 0 告警。
