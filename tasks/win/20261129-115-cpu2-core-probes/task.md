# 卡 115：CPU v2 整核时序探针（W1/W2 NONE，Windows worker 命令行后台运行）

## 1. 目标

把 CPU v2 单发射（W1）和双发射（W2）两种整数核（FPU=NONE，含 L1）各做成一个独立探针工程，在 PG2L200H-6 上用 `pds_shell` 后台跑完综合和布局布线，取得 165 MHz 约束下的真实时序路径和资源。只做时序和资源分析，不生成比特流，不上板。

## 2. 输入

| 项 | 内容 |
|---|---|
| 代码 | 用 `git log -1 --format=%H origin/zc100116/gpu-dev -- tasks/win/20261129-115-cpu2-core-probes` 找到本卡提交，从它拉出 `win/20261129-115-cpu2-core-probes`，记录 HEAD |
| 工程 1（W1） | 顶层 `edrv32_fpga_probe_cpu2_core1_top`；约束 `fpga/constraints/edrv32_fpga_probe_cpu2_core1_top.fdc`；导入脚本 `fpga/scripts/import_probe_cpu2_core1_top.tcl`；文件列表 `rtl/filelists/cpu2_probe_core1.f` |
| 工程 2（W2） | 同上，编号 core2 |
| 流程脚本 | `fpga/scripts/flow_probe_cpu2_core.tcl`（用法见脚本文件头和 `docs/reports/2026-11-29-timing-cpu2-core-probe-prep.md`） |
| PDS 命令参考 | 本卡 `src/pds-cli-help.txt`（本机 pds_shell 的 help 原文整理） |

两个工程都是单时钟 `clk_i`，约束 6.061 ns（165 MHz），没有 PLL；复位经 `edrv32_reset_sync`，输入由 256 位 LFSR 驱动，输出逐口寄存后折叠到一个管脚。

## 3. 环境

PDS 2022.2-SP6.1（`G:\Program\pango\PDS_2022.2-SP6.1\bin`），PG2L200H-6 FBB676。

**目录约定**：仓库检出为 `G:\orca\EdRV32-Competition-2026`；工程放在 `G:\orca\EdRV32-FPGA\cpu2_core1`、`G:\orca\EdRV32-FPGA\cpu2_core2`，使导入脚本的 `../../EdRV32-Competition-2026` 正好指向仓库检出；按 GUI 管理工程的方式，所有文件都在各自工程目录下：IP 的 `.idf` 和初始化文件放在 `<工程>\ipcore\<IP名>\`（IP Compiler 在工程中新建 IP 的默认位置），`ip_generate.exe` 的输出就落在该目录，不自定义输出位置；两个工程各自生成自己需要的 IP。运行期间仓库检出必须停在本卡分支。

## 4. 需要的 IP

W1 共 11 种、W2 共 12 种，清单和几何见 `docs/reports/2026-11-29-timing-cpu2-core-probe-prep.md` 的 IP 表，每种的选项见 `fpga/ip/<IP名>.md`。

1. **先尝试无界面创建**：查看 `G:\Program\pango\PDS_2022.2-SP6.1\doc\IP_Compiler_User_Guide.pdf` 中 `ip_generate.exe -f <Tcl>` 的脚本语法和 `.idf` 的格式，并参考安装目录 `example\*\ip\*\*.idf` 的实例文件。能按手册原文和 `fpga/ip/*.md` 的选项写出 `.idf` 或 `-f` 脚本时，用 `ip_generate.exe` 生成。
2. 生成后**逐个核对**生成的模块名、端口名、位宽、深度、读延迟与 `fpga/ip/<IP名>.md` 一致；不一致就停下，把实际端口记入 result.md，不要改包装模块。
3. 手册里找不到无界面创建的方法，或者生成失败：停下来，把需要用户在 IP Compiler 界面里创建的 IP 清单（名称、类型、几何、说明文件、保存路径）发给协调者，由用户创建 `.idf` 后再继续。之后各轮只用 `ip_generate.exe -i` 重新生成。

## 5. 操作步骤（全部由 Windows Codex 完成，不需要用户操作 GUI，第 4 节第 3 条除外）

| 步骤 | 内容 |
|---|---|
| 1 | `git fetch`，检出本卡提交并建分支（见第 2 节），记录 HEAD |
| 2 | 按第 4 节准备 IP |
| 3 | 在 `G:\orca\EdRV32-FPGA\cpu2_core1` 写本地驱动 `run_core1.tcl`（设置 `edrv32_probe 1`、`edrv32_project_dir`、`edrv32_ip_dir`，再 `source` 仓库里的 `flow_probe_cpu2_core.tcl`），执行 `pds_shell.exe -file run_core1.tcl -work_dir G:/orca/EdRV32-FPGA/cpu2_core1 -project_name cpu2_core1`，在 PowerShell 中给每行输出加时间戳后写入 `run_core1.log`（例如 `& pds_shell.exe ... 2>&1 | ForEach-Object { "$(Get-Date -Format o) $_" } | Out-File -Encoding utf8 run_core1.log`；PDS 的 Tcl 没有 `clock` 命令，阶段标记本身不带时间）。后台运行，**每 5～10 分钟看一次日志尾部**的 `EDRV32_STAGE BEGIN/END` 标记和错误，不要中途重启 |
| 4 | 任一阶段报错：停下，把错误原文和所在阶段发给协调者，不要改 RTL、约束或脚本后自行重跑 |
| 5 | 工程 1 完成后，同样跑工程 2（不要两个同时跑，避免占满内存） |
| 6 | 从各工程的原生报告中整理第 6 节的产物；找不到的字段写"未取得"，不要推算 |
| 7 | 提交 `result.md` 和 `artifacts/`，提交信息 `win: 115 results`，只推送 `win/20261129-115-cpu2-core-probes` |
| 8 | **清理**：删除驱动脚本以外的临时文件（解压、复制、转换过程中产生的中间文件和临时目录）。工程目录 `cpu2_core1/2`（含 ipcore）保留，供下一轮重跑；仓库检出切回 `main`，确认没有未提交改动 |

## 6. 产物（`tasks/win/20261129-115-cpu2-core-probes/artifacts/core{1,2}/`）

- `timing_summary.txt`：clk 的 WNS/TNS/WHS/THS 和估算频率（Slow Corner 等原文）；
- `setup_top200.txt`：最差 200 条 setup 路径，一行一条（起点、终点、裕量、逻辑级数）；
- `setup_top20_detail.txt`：最差 20 条 setup 路径的逐级明细；
- `hold_top20.txt`：最差 20 条 hold 路径；
- `resource_summary.txt`：LUT、FF、DRM、APM、分布式 RAM、IO 的使用数和百分比；`resource_hier.txt`：按模块层次的资源（PDS 能给出时）；
- `clm.txt`：CLM 占用（CLMA/CLMS）和控制集数量（详细 map 报告原文）；
- `stages.tsv`：各阶段用时（由日志中 `EDRV32_STAGE BEGIN/END` 行的时间戳计算）；`run.log`：pds_shell 日志的首尾各 200 行和全部 Error/Critical Warning 行；
- 原生报告的完整文件只写 Windows 本地路径，不提交。

## 7. 通过判据

两个工程都跑完布局布线并给出第 6 节产物。时序是否满足 165 MHz 不影响本卡完成，如实报告。

## 8. result.md 模板

```
# 卡 115 结果
- HEAD：
- IP：创建方式（ip_generate 脚本 / 用户 GUI）；核对结果
## 工程 1（W1）
- 是否布通；WNS/TNS/WHS/THS；估算频率
- LUT/FF/DRM/APM/分布式 RAM；CLM 占用；控制集
- 最差 5 条 setup（起点→终点，裕量，级数）
- 各阶段用时
## 工程 2（W2）
（同上）
## 问题与偏离
## 本地路径
- 工程、原生报告、日志
```
