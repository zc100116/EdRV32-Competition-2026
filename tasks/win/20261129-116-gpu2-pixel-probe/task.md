# 卡 116 第四轮：完整像素通路复测（env 选择预译码、减法后寄存）

第三轮（结果分支 9be488809）：LUT 4605 / FF 4382 / APM 28 / DRM 5，Slow WNS −1.782 ns（158.1 MHz），最差 8 级，从 env 模式寄存器经跨 lane 参数选择、减法进 APM X。本轮只换被测 RTL，其余全部按第二、三轮执行（同一工程目录、驱动、IP、产物格式）。

| 项 | 第四轮内容 |
|---|---|
| 代码 | 本轮任务卡提交（`git log -1 --format=%H origin/zc100116/gpu-dev -- tasks/win/20261129-116-gpu2-pixel-probe`）；被测 RTL 5b875edc6。相对第三轮改了 `edrv32_gpu2_pix_color/env/env_args/env_math/path.v` 和探针顶层，新增 `edrv32_gpu2_pix_env_config.v`、`edrv32_gpu2_pix_env_pick.v`（`gpu2_probe_pixel.f` 已加入） |
| IP | 不变 |
| 结果分支 | 继续 `win/20261129-116-gpu2-pixel-probe`：第三轮的 result.md 和 artifacts 移到 `round3/`，合入本轮任务卡提交 |
| result.md | 加一节与第三轮、第二轮的对比：WNS、估算频率、前 200 条路径按起点模块归类的条数、最差路径级数、LUT/FF/APM/DRM、u_color/u_rmw 及两 lane u_env 的 LUT/FF |

---

# 第三轮任务卡（保留供参照）

## 卡 116 第三轮：完整像素通路复测（fog_valid_r 锥修正）

第二轮（结果分支 42bb222a3）：LUT 4247 / FF 4246 / APM 28 / DRM 5，Slow WNS −1.053 ns（178.6 MHz），最差路径从 `u_color/fog_valid_r` 到两 lane `u_env` 的 APM X 输入，6–9 级。本轮只换被测 RTL，其余全部按第二轮执行（同一工程目录 `G:\orca\EdRV32-FPGA\gpu2_pixel`、同一驱动、同一产物格式）。

| 项 | 第三轮内容 |
|---|---|
| 代码 | 本轮任务卡提交（`git log -1 --format=%H origin/zc100116/gpu-dev -- tasks/win/20261129-116-gpu2-pixel-probe`）；被测 RTL 为 63d8937e8 起的像素通路（之后的提交不改探针文件）。相对第二轮只改了 `edrv32_gpu2_pix_color.v`、`edrv32_gpu2_pix_env.v`，新增 `edrv32_gpu2_pix_env_args.v`、`edrv32_gpu2_pix_env_math.v`（文件列表 `gpu2_probe_pixel.f` 已加入） |
| IP | 与第二轮相同、未改说明和包装；工程 ipcore 里的 3 个 IP 由流程照常重新生成即可 |
| 结果分支 | 继续用 `win/20261129-116-gpu2-pixel-probe`：第二轮的 result.md 和 artifacts 移到 `round2/`，合入本轮任务卡提交 |
| result.md | 加一节与第二轮的对比：WNS、估算频率、最差路径起点和级数、LUT/FF/APM/DRM、u_color 及两 lane u_env 的 LUT/FF |

---

# 第二轮任务卡（保留供参照）

## 卡 116 第二轮：GPU v2 完整像素通路探针（片元输入 → 像素算术 → tile 缓冲读改写）

第一轮（结果分支 `win/20261129-116-gpu2-pixel-probe` 7d5472d34）只测了两 lane 像素算术：LUT 4329、FF 3559、APM 32、DRM 0、WNS −0.707 ns。本轮按下面各项替换第一轮的对应内容；没有提到的节（环境、第 6 节产物格式、提取脚本、通过判据）照旧。

| 项 | 第二轮内容 |
|---|---|
| 代码 | 本轮任务卡提交（`git log -1 --format=%H origin/zc100116/gpu-dev -- tasks/win/20261129-116-gpu2-pixel-probe`）；被测 RTL 为 3679ca1bb（核心 9ae7acc4b、探针 778724c47、tile/RMW d8210e462）。在同一结果分支上继续提交，第一轮的 result.md 和 artifacts 移到 `round1/` 子目录保留 |
| 顶层/约束/导入/文件列表 | 名字同第一轮；顶层已扩成 `u_path`（`u_color`、`u_rmw`、`u_buffer`）完整链，约束仍是 4.545 ns |
| IP | 3 种，按 `fpga/ip/<名>.md` 创建：`ip_ram_gpu2_queue`（已有说明，卡 112 生成过）、`ip_ram_gpu2_tile18`（新）、`ip_lutram_gpu2_pixel32`（新）。照卡 115 的做法无界面写 `.idf`，放在 `G:\orca\EdRV32-FPGA\gpu2_pixel\ipcore\<名>\<名>.idf`，用 `ip_generate.exe -i` 生成；生成后逐个核对模块名、端口名、位宽、深度、读延迟与说明一致，不一致就停下 ask。APM 仍用器件原语 GTP_APM_E2，不生成 |
| 驱动 | `run_pixel.tcl` 在第一轮基础上加一行 `set edrv32_ips {ip_ram_gpu2_queue ip_ram_gpu2_tile18 ip_lutram_gpu2_pixel32}`，流程脚本已支持 `ip_generate` 阶段 |
| resource_hier.txt | 按 `u_path.u_color` / `u_path.u_rmw` / `u_path.u_buffer` 分层，`u_color` 下再分两 lane 的各个算术单元；单列顶层激励/观察逻辑（LFSR、epoch、初始化/读回、fold）；DRM、APM、分布式 RAM 按实例列出 |
| result.md | 第 8 节模板加两行：IP 创建方式和核对结果；与第一轮的总量对比 |

预期（Yosys/RTL 估算，仅供核对，不作判据）：默认 16/16 格式下 tile 缓冲 5 DRM；APM 上限 32（窄目标时 blend alpha 乘积可能被剪掉，以 PDS 实测为准）。

---

# 第一轮任务卡（保留供参照）

## 卡 116：GPU v2 两 lane 像素算术时序/资源探针（Windows worker 命令行后台运行）

## 1. 目标

把 GPU v2 命令/像素包的两 lane 像素算术（env/COMBINE、fog、coverage、blend、tests、logic）做成独立探针，在 PG2L200H-6 上用 `pds_shell` 后台跑完综合和布局布线，取得 220 MHz 约束下的真实资源（按模块层次）和时序路径，用来校准 Yosys 代理。不生成比特流，不上板。

## 2. 输入

| 项 | 内容 |
|---|---|
| 代码 | 用 `git log -1 --format=%H origin/zc100116/gpu-dev -- tasks/win/20261129-116-gpu2-pixel-probe` 找到本卡提交，从它拉出 `win/20261129-116-gpu2-pixel-probe`，记录 HEAD（被测 RTL 为 687149b0a 起的像素算术） |
| 顶层 | `edrv32_fpga_probe_gpu2_pixel_top`；约束 `fpga/constraints/edrv32_fpga_probe_gpu2_pixel_top.fdc`（clk_i 4.545 ns）；导入 `fpga/scripts/import_probe_gpu2_pixel_top.tcl`；文件列表 `rtl/filelists/gpu2_probe_pixel.f` |
| 流程脚本 | `fpga/scripts/flow_probe_gpu2.tcl`（用法见文件头；命令与卡 115 相同，不需要生成 IP） |
| 提取脚本 | 卡 115 结果分支 `win/20261129-115-cpu2-core-probes` 的 `tasks/win/20261129-115-cpu2-core-probes/artifacts/tools/extract.py`、`report.py`：复制到本卡工程目录后只改路径，用来提取第 6 节产物 |

## 3. 环境

PDS 2022.2-SP6.1（`G:\Program\pango\PDS_2022.2-SP6.1\bin`），PG2L200H-6 FBB676。工程放在 `G:\orca\EdRV32-FPGA\gpu2_pixel`（使导入脚本的 `../../EdRV32-Competition-2026` 指向仓库检出）。所有文件都在工程目录下。运行期间仓库检出停在本卡分支。

## 4. 需要的 IP

无。APM 使用器件库原语 GTP_APM_E2（见 `fpga/ip/ip_apm_gpu2_pixel.md`）。

## 5. 操作步骤（全部由 Windows Codex 完成）

| 步骤 | 内容 |
|---|---|
| 1 | `git fetch`，检出本卡提交并建分支，记录 HEAD |
| 2 | 在工程目录写本地驱动 `run_pixel.tcl`：`set edrv32_probe_top edrv32_fpga_probe_gpu2_pixel_top`、`set edrv32_project_dir {G:/orca/EdRV32-FPGA/gpu2_pixel}`，再 `source` 仓库里的 `flow_probe_gpu2.tcl` |
| 3 | 后台执行 `pds_shell.exe -file run_pixel.tcl -work_dir G:/orca/EdRV32-FPGA/gpu2_pixel -project_name gpu2_pixel`，PowerShell 给每行加时间戳写入 `run_pixel.log`（`2>&1 \| ForEach-Object { "$(Get-Date -Format o) $_" } \| Out-File -Encoding utf8 run_pixel.log`） |
| 4 | **每 1～2 分钟**看一次日志尾部，打印一行进度：当前阶段（`EDRV32_STAGE`）、布线迭代轮次和未布通数（PnR 阶段）、已用时间、出现的 WNS；协调者随时会问进度 |
| 5 | 任一阶段报错：停下，把错误原文和所在阶段发给协调者，不要改 RTL、约束或脚本后自行重跑 |
| 6 | 从原生报告整理第 6 节产物；找不到的字段写"未取得"，不要推算 |
| 7 | 提交 `result.md` 和 `artifacts/`，提交信息 `win: 116 results`，只推送 `win/20261129-116-gpu2-pixel-probe` |
| 8 | 清理：删除驱动脚本以外的临时文件；工程目录保留供重跑；仓库检出切回 `main`，确认没有未提交改动 |

## 6. 产物（`tasks/win/20261129-116-gpu2-pixel-probe/artifacts/`）

- `timing_summary.txt`：clk 的 WNS/TNS/WHS/THS 和估算频率；
- `setup_top200.txt`：最差 200 条 setup 路径，一行一条（起点、终点、裕量、逻辑级数）；
- `setup_top20_detail.txt`：最差 20 条 setup 路径的逐级明细；
- `hold_top20.txt`；
- `resource_summary.txt`：LUT、FF、DRM、APM、分布式 RAM、IO 的使用数和百分比；
- `resource_hier.txt`：按模块层次的资源，必须能区分两 lane 的 `u_env`、`u_fog`、`u_blend`、`u_tests`、`u_logic`（以及 coverage）和顶层激励/观察逻辑；
- `clm.txt`：CLMA/CLMS 占用和控制集数量；
- `stages.tsv`：各阶段用时（由 `EDRV32_STAGE` 行的时间戳计算）；`run.log`：日志首尾各 200 行和全部 Error/Critical Warning 行。
- 原生报告完整文件只写 Windows 本地路径，不提交。

## 7. 通过判据

跑完布局布线并给出第 6 节产物。时序是否满足 220 MHz 不影响本卡完成，如实报告。

## 8. result.md 模板

```
# 卡 116 结果
- HEAD：
## 时序
- 是否布通；WNS/TNS/WHS/THS；估算频率
- 最差 5 条 setup（起点→终点，裕量，级数）
## 资源
- 总计 LUT/FF/APM/DRM/分布式 RAM；CLM 占用；控制集
- 按模块：每 lane 的 u_env/u_fog/coverage/u_blend/u_tests/u_logic，及顶层激励/观察
## 各阶段用时
## 问题与偏离
## 本地路径
```
