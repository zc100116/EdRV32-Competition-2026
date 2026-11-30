# 卡 120 第 2 轮：T 包 setup 重构加 draw 整改后重测，165 MHz（2026-11-30）

GPU 设计频率已改为 150 MHz（spec v0.36），探针约束 `fpga/constraints/edrv32_fpga_probe_gpu2_tile_top.fdc` 已改为 6.061 ns。本轮除以下几点外，流程、产物和模板与第 1 轮（下文）相同。

1. **代码**：被测 RTL `868b010ef`（setup 改为 B① 固定流水，量化窄窗口，纹理 cache 全局两 line 查重）。在共享检出 `G:\orca\EdRV32-Competition-2026` 里 `git fetch origin`，用 `git log -1 --format=%H origin/zc100116/gpu-dev -- tasks/win/20261130-120-gpu2-tile-probe` 找到本轮提交，执行 `git worktree add -B win/20261130-120-gpu2-tile-probe-r2 G:/orca/p120/EdRV32-Competition-2026 <本轮提交>`，记录 HEAD。共享检出里只允许 fetch/show/log/worktree add。
2. **工程**：新建 `G:\orca\p120\EdRV32-FPGA\gpu2_tile`（导入脚本按 `../../EdRV32-Competition-2026` 找到上面的 worktree）。本机不允许递归删除，旧工程不动。
3. **IP**：按本轮提交的 `rtl/filelists/gpu2_tile.f` 里的 tech 包装共 9 种：`ip_lutram_gpu2_setup92`、`ip_ram_gpu2_sdp72`、`ip_rom_gpu2_tile_p18`（初始化 `fpga/ip/gpu_recip_p18.dat`）、`ip_lutram_gpu2_tile_16x32`、`ip_lutram_gpu2_tile_32x32`、`ip_lutram_gpu2_tile_64x32`、`ip_lutram_gpu2_tile_256x2`、`ip_lutram_gpu2_tile_256x20`、`ip_ram_gpu2_tile_data`。`.idf` 可以从第 1 轮工程 `G:\orca\EdRV32-FPGA\gpu2_tile\ipcore` 和卡 118 工程 `G:\orca\p118\EdRV32-FPGA\gpu2_geom\ipcore`（sdp72）复制，然后逐个对照本轮提交里的 `fpga/ip/<名>.md` 核对，并在新工程里重新生成。驱动脚本的 `edrv32_ips` 设为这 9 种。各 IP 的实例数以综合结果为准，写进 result.md；某种 IP 综合后没有实例，照实记录即可。
4. **派卡前的资源估算**（CLAUDE.md 10.3；Yosys，LUT 含 LUTRAM 估算，LUT/FF/APM/DRM）：完整 T 59023/32277/94/26。一级模块：frontend 568/1093/0/0，vertices 3506/1535/0/2，setup 12529/7645/30/7，draw 42472/21791/64/17，fragments 186/324/0/0。超过 5k 的二级模块：fixed_plane 9596/5492/24/0，interpolate 5584/3348/0/0，quantize_pair 6748/2137/0/0，perspective 7570/5468/8/1，sampler 13462/6562/56/16（其中 cache 8132/2565/0/16）。sampler、perspective、raster+interpolate 已知超出分配额，用户已知情；本卡的目的就是取得真实数字。result.md 里逐项和 PDS 的 resource_hier 对比，并与第 1 轮实测（LUT 127391）并列。
5. **监控**：每 1～2 分钟看一次日志，打印一行进度。布局后日志出现 `Worst slack is ... after placement` 时，用 ask 发给协调者；WNS 低于 -3 ns，或者日志超过 30 分钟没有新行，也用 ask 报告，附上 place_route 进程相隔 2 分钟的两次 CPU 秒数和内存。worker 不自行停止进程。
6. **推送和收尾**：只推送 `win/20261130-120-gpu2-tile-probe-r2`。完成后执行 `git worktree remove G:/orca/p120/EdRV32-Competition-2026`，删除失败就照录，不要递归删除；共享检出不切分支，工程目录保留。

---

# 卡 120：GPU v2 tile 侧包（T）整包时序/资源探针（Windows worker 命令行后台运行）

## 1. 目标

把整个 T 包 `edrv32_gpu2_tile`（列表遍历、顶点 cache、setup、双 lane 光栅与插值、透视/LOD、纹理 cache 与采样；默认 MAX_TEXTURE_SIZE=256、TEXTURE_CACHE_KIB=64）做成独立探针，在 PG2L200H-6 上用 `pds_shell` 后台跑完综合和布局布线，取得 220 MHz 约束下的真实资源（按模块层次）和时序路径。不生成比特流，不上板。

## 2. 输入

| 项 | 内容 |
|---|---|
| 代码 | 用 `git log -1 --format=%H origin/zc100116/gpu-dev -- tasks/win/20261130-120-gpu2-tile-probe` 找到本卡提交，从它拉出 `win/20261130-120-gpu2-tile-probe`，记录 HEAD（被测 RTL 与探针为 896bd33a8） |
| 顶层 | `edrv32_fpga_probe_gpu2_tile_top`；约束 `fpga/constraints/edrv32_fpga_probe_gpu2_tile_top.fdc`（clk_i 4.545 ns）；导入 `fpga/scripts/import_probe_gpu2_tile_top.tcl`；文件列表 `rtl/filelists/gpu2_probe_tile.f` |
| 流程脚本 | `fpga/scripts/flow_probe_gpu2.tcl`（用法见文件头，与卡 116 相同） |
| 提取脚本 | 同卡 116：从卡 115 结果分支 `win/20261129-115-cpu2-core-probes` 的 `artifacts/tools/extract.py`、`report.py` 复制到工程目录后只改路径，用完删除 |

## 3. 环境

PDS 2022.2-SP6.1（`G:\Program\pango\PDS_2022.2-SP6.1\bin`），PG2L200H-6 FBB676。工程放在 `G:\orca\EdRV32-FPGA\gpu2_tile`。所有文件都在工程目录下。运行期间仓库检出停在本卡分支。

## 4. 需要的 IP

8 种，每种的选项见 `fpga/ip/<名>.md`；照卡 115–119 的做法无界面写 `.idf`，放在 `G:\orca\EdRV32-FPGA\gpu2_tile\ipcore\<名>\<名>.idf`，由流程的 `ip_generate` 阶段生成；生成后逐个核对模块名、端口名、位宽、深度、读延迟与说明一致，不一致就停下 ask。卡 119 已生成过的 tile cache 类 IP 可复制其 `.idf`。

| IP | 实例数 |
|---|---:|
| `ip_lutram_gpu2_setup92` | 80 |
| `ip_lutram_gpu2_tile_16x32` | 74 |
| `ip_lutram_gpu2_tile_32x32` | 3 |
| `ip_lutram_gpu2_tile_64x32` | 32 |
| `ip_lutram_gpu2_tile_256x20` | 16 |
| `ip_lutram_gpu2_tile_256x2` | 1 |
| `ip_ram_gpu2_tile_data` | 18 |
| `ip_rom_gpu2_tile_p18`（带初始化，见下） | 1 |

ROM 初始化：仓库里的 `fpga/ip/gpu_recip_p18.dat`（1024 行，每行 5 位 HEX）复制到 `ipcore\ip_rom_gpu2_tile_p18\`，`.idf` 用卡 118 成功的写法（`INIT_FORMAT=HEX`、相对路径 `INIT_FILE=<文件名>`）。APM 用器件原语 GTP_APM_E2（共 88 个：head 64、setup_head 12、setup_shift16 12），不经 IP Compiler。

## 5. 操作步骤（全部由 Windows Codex 完成）

| 步骤 | 内容 |
|---|---|
| 1 | `git fetch`，检出本卡提交并建分支，记录 HEAD |
| 2 | 按第 4 节准备 ipcore 和 ROM 初始化文件；在工程目录写本地驱动 `run_tile.tcl`：`set edrv32_probe_top edrv32_fpga_probe_gpu2_tile_top`、`set edrv32_project_dir {G:/orca/EdRV32-FPGA/gpu2_tile}`、`set edrv32_ips {ip_lutram_gpu2_setup92 ip_lutram_gpu2_tile_16x32 ip_lutram_gpu2_tile_32x32 ip_lutram_gpu2_tile_64x32 ip_lutram_gpu2_tile_256x20 ip_lutram_gpu2_tile_256x2 ip_ram_gpu2_tile_data ip_rom_gpu2_tile_p18}`，再 `source` 仓库里的 `flow_probe_gpu2.tcl` |
| 3 | 后台执行 `pds_shell.exe -file run_tile.tcl -work_dir G:/orca/EdRV32-FPGA/gpu2_tile -project_name gpu2_tile`，PowerShell 给每行加时间戳写入 `run_tile.log`。第一个 `EDRV32_STAGE` 之前的 Flow-0048/0163 两行是已知的预解析问题，照录 |
| 4 | **每 1～2 分钟**看一次日志尾部，打印一行进度：阶段、布线迭代和未布通数、已用时间、WNS |
| 5 | 之后任一阶段出现 `E:` 行：停下，把错误原文和阶段发给协调者，不要改 RTL、约束或脚本后自行重跑 |
| 6 | 从原生报告整理第 6 节产物；找不到的字段写"未取得" |
| 7 | 提交 `result.md` 和 `artifacts/`，提交信息 `win: 120 results`，只推送 `win/20261130-120-gpu2-tile-probe` |
| 8 | 清理：删除驱动脚本以外的临时文件；工程目录和 ipcore 保留；仓库检出切回 `main`，确认没有未提交改动 |

## 6. 产物（`tasks/win/20261130-120-gpu2-tile-probe/artifacts/`）

与卡 116 相同：`timing_summary.txt`、`setup_top200.txt`、`setup_top20_detail.txt`、`hold_top20.txt`、`resource_summary.txt`、`resource_hier.txt`、`clm.txt`、`stages.tsv`、`run.log`。`resource_hier.txt` 必须能区分 T 包的一级子模块（列表遍历/状态、顶点 cache、setup、raster 与 interpolate、perspective/LOD、纹理寻址、纹理 cache、过滤、片元输出），以及每 lane 的划分和顶层激励/观察逻辑。原生报告完整文件只写 Windows 本地路径。

## 7. 通过判据

跑完布局布线并给出第 6 节产物。时序是否满足 220 MHz 不影响本卡完成，如实报告。

## 8. result.md 模板

```
# 卡 120 结果
- HEAD：
- IP：生成与核对结果
## 时序
- 是否布通；WNS/TNS/WHS/THS；估算频率
- 最差 5 条 setup（起点→终点，裕量，级数）；前 200 条按起点模块归类的条数
## 资源
- 总计 LUT/FF/APM/DRM/分布式 RAM；CLM 占用；控制集
- 按 T 包一级子模块（分 lane），及顶层激励/观察
## 各阶段用时
## 问题与偏离
## 本地路径
```
