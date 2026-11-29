# 卡 119：GPU v2 tile 侧纹理 cache 子块时序/资源探针（Windows worker 命令行后台运行）

## 1. 目标

把 T 包的纹理 cache 子块 `edrv32_gpu2_tile_cache`（64 KiB 默认：tag、miss 合并、队列、bank 仲裁、选槽/tap 掩码、8 tap 返回）做成独立探针，在 PG2L200H-6 上用 `pds_shell` 后台跑完综合和布局布线，取得 220 MHz 约束下的真实资源（按模块层次）和时序路径。不生成比特流，不上板。

## 2. 输入

| 项 | 内容 |
|---|---|
| 代码 | 用 `git log -1 --format=%H origin/zc100116/gpu-dev -- tasks/win/20261130-119-gpu2-tile-cache-probe` 找到本卡提交，从它拉出 `win/20261130-119-gpu2-tile-cache-probe`，记录 HEAD（被测 RTL 为 86c4e13f5） |
| 顶层 | `edrv32_fpga_probe_gpu2_tile_cache_top`；约束 `fpga/constraints/edrv32_fpga_probe_gpu2_tile_cache_top.fdc`（clk_i 4.545 ns）；导入 `fpga/scripts/import_probe_gpu2_tile_cache_top.tcl`；文件列表 `rtl/filelists/gpu2_probe_tile_cache.f` |
| 流程脚本 | `fpga/scripts/flow_probe_gpu2.tcl`（用法见文件头，与卡 116 相同） |
| 提取脚本 | 同卡 116：从卡 115 结果分支 `win/20261129-115-cpu2-core-probes` 的 `artifacts/tools/extract.py`、`report.py` 复制到工程目录后只改路径，用完删除 |

## 3. 环境

PDS 2022.2-SP6.1（`G:\Program\pango\PDS_2022.2-SP6.1\bin`），PG2L200H-6 FBB676。工程放在 `G:\orca\EdRV32-FPGA\gpu2_tile_cache`。所有文件都在工程目录下。运行期间仓库检出停在本卡分支。

## 4. 需要的 IP

4 种，均无初始化，选项见 `fpga/ip/<名>.md`；照卡 115/116/118 的做法无界面写 `.idf`，放在 `G:\orca\EdRV32-FPGA\gpu2_tile_cache\ipcore\<名>\<名>.idf`，由流程的 `ip_generate` 阶段生成；生成后逐个核对模块名、端口名、位宽、深度、读延迟与说明一致，不一致就停下 ask。

| IP | 实例数 |
|---|---:|
| `ip_ram_gpu2_tile_data` | 16 |
| `ip_lutram_gpu2_tile_16x32` | 25 |
| `ip_lutram_gpu2_tile_256x20` | 8 |
| `ip_lutram_gpu2_tile_256x2` | 1 |

无 APM。

## 5. 操作步骤（全部由 Windows Codex 完成）

| 步骤 | 内容 |
|---|---|
| 1 | `git fetch`，检出本卡提交并建分支，记录 HEAD |
| 2 | 按第 4 节准备 ipcore；在工程目录写本地驱动 `run_tile_cache.tcl`：`set edrv32_probe_top edrv32_fpga_probe_gpu2_tile_cache_top`、`set edrv32_project_dir {G:/orca/EdRV32-FPGA/gpu2_tile_cache}`、`set edrv32_ips {ip_ram_gpu2_tile_data ip_lutram_gpu2_tile_16x32 ip_lutram_gpu2_tile_256x20 ip_lutram_gpu2_tile_256x2}`，再 `source` 仓库里的 `flow_probe_gpu2.tcl` |
| 3 | 后台执行 `pds_shell.exe -file run_tile_cache.tcl -work_dir G:/orca/EdRV32-FPGA/gpu2_tile_cache -project_name gpu2_tile_cache`，PowerShell 给每行加时间戳写入 `run_tile_cache.log`。第一个 `EDRV32_STAGE` 之前的 Flow-0048/0163 两行是已知的预解析问题，照录 |
| 4 | **每 1～2 分钟**看一次日志尾部，打印一行进度：阶段、布线迭代和未布通数、已用时间、WNS |
| 5 | 之后任一阶段出现 `E:` 行：停下，把错误原文和阶段发给协调者，不要改 RTL、约束或脚本后自行重跑 |
| 6 | 从原生报告整理第 6 节产物；找不到的字段写"未取得" |
| 7 | 提交 `result.md` 和 `artifacts/`，提交信息 `win: 119 results`，只推送 `win/20261130-119-gpu2-tile-cache-probe` |
| 8 | 清理：删除驱动脚本以外的临时文件；工程目录和 ipcore 保留；仓库检出切回 `main`，确认没有未提交改动 |

## 6. 产物（`tasks/win/20261130-119-gpu2-tile-cache-probe/artifacts/`）

与卡 116 相同：`timing_summary.txt`、`setup_top200.txt`、`setup_top20_detail.txt`、`hold_top20.txt`、`resource_summary.txt`、`resource_hier.txt`、`clm.txt`、`stages.tsv`、`run.log`。`resource_hier.txt` 必须能区分 cache 子块的各子模块（tag 查询前端/tag 存储、条目状态与 miss 合并、miss FSM、队列、bank 仲裁、选槽/tap 掩码、tap 返回路由、data RAM）和顶层激励/观察逻辑。原生报告完整文件只写 Windows 本地路径。

## 7. 通过判据

跑完布局布线并给出第 6 节产物。时序是否满足 220 MHz 不影响本卡完成，如实报告。

## 8. result.md 模板

```
# 卡 119 结果
- HEAD：
- IP：生成与核对结果
## 时序
- 是否布通；WNS/TNS/WHS/THS；估算频率
- 最差 5 条 setup（起点→终点，裕量，级数）；前 200 条按起点模块归类的条数
## 资源
- 总计 LUT/FF/APM/DRM/分布式 RAM；CLM 占用；控制集
- 按 cache 子模块，及顶层激励/观察
## 各阶段用时
## 问题与偏离
## 本地路径
```
