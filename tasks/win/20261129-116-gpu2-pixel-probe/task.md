# 卡 116：GPU v2 两 lane 像素算术时序/资源探针（Windows worker 命令行后台运行）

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
