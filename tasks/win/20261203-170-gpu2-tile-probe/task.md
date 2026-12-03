# 卡 170：GPU v2 T 包重写后的整包时序/资源探针（Windows worker 命令行后台运行）

## 1. 目标

T 包 `edrv32_gpu2_tile` 已重写（取列表、顶点存储、front、geom、setup_attr、shade（raster、插值、透视、LOD）、纹理、片元输出；没有参数）。把它做成独立探针，在 PG2L200H-6 上用 `pds_shell` 后台跑完综合和布局布线，取得 165 MHz（6.061 ns）约束下的真实资源（按模块层次）和时序路径。不生成比特流，不上板。被测 RTL 为 `47c96377`（本卡提交的父提交）。

## 2. 输入

| 项 | 内容 |
|---|---|
| 代码 | 在共享检出 `G:\orca\EdRV32-Competition-2026` 里 `git fetch origin`，用 `git log -1 --format=%H origin/zc100116/gpu2-rw -- tasks/win/20261203-170-gpu2-tile-probe` 找到本卡提交，执行 `git worktree add -B win/20261203-170-gpu2-tile-probe G:/orca/p170/EdRV32-Competition-2026 <本卡提交>`，记录 HEAD。共享检出里只允许 fetch/show/log/worktree add |
| 顶层 | `edrv32_fpga_probe_gpu2_tile_top`；约束 `fpga/constraints/edrv32_fpga_probe_gpu2_tile_top.fdc`（clk_i 6.061 ns）；导入 `fpga/scripts/import_probe_gpu2_tile_top.tcl`；文件列表 `rtl/filelists/gpu2_probe_tile.f`（引用 `gpu2_tile.f`，文件清单已经换成新 T） |
| 流程脚本 | `fpga/scripts/flow_probe_gpu2.tcl`（用法见文件头，与卡 120 相同） |
| 提取脚本 | 同卡 120：从 `win/20261129-115-cpu2-core-probes` 的 `artifacts/tools/extract.py`、`report.py` 复制到工程目录，只改路径，用完删除 |

## 3. 环境

PDS 2022.2-SP6.1（`G:\Program\pango\PDS_2022.2-SP6.1\bin`），PG2L200H-6 FBB676。工程 `G:\orca\p170\EdRV32-FPGA\gpu2_tile`（导入脚本按 `../../EdRV32-Competition-2026` 找到上面的 worktree）。所有文件都在工程目录下。开工前确认 Windows 上同时运行的 PDS 工程（含其他卡）不超过 3 个，超过就等。`G:/orca` 下其他卡的目录和 `G:/codex_project` 都不动。

## 4. 需要的 IP

5 种，每种的选项见本卡提交里的 `fpga/ip/<名>.md`。`.idf` 可从卡 120 第 2 轮工程 `G:\orca\p120\EdRV32-FPGA\gpu2_tile\ipcore`（16x32、32x32、64x32、p18）和卡 118 工程 `G:\orca\p118\EdRV32-FPGA\gpu2_geom\ipcore`（sdp36）复制；目录已被清理就照说明无界面重写。复制后逐个对照说明核对，并在新工程里重新生成；模块名、端口名、位宽、深度、读延迟与说明不一致就停下 ask。

| IP | Yosys 估算实例数 |
|---|---:|
| `ip_lutram_gpu2_tile_16x32` | 112（取列表 19、顶点存储 24、shade 69（含透视 2）） |
| `ip_lutram_gpu2_tile_32x32` | 17（setup_attr 5、shade 2、片元输出 10） |
| `ip_lutram_gpu2_tile_64x32` | 35（纹理） |
| `ip_ram_gpu2_sdp36` | 16（纹理数据） |
| `ip_rom_gpu2_tile_p18`（带初始化） | 1（透视） |

实例数以综合结果为准，写进 result.md。ROM 初始化：`fpga/ip/gpu_recip_p18.dat` 复制到 `ipcore\ip_rom_gpu2_tile_p18\`，`.idf` 用卡 120 的写法（`INIT_FORMAT=HEX`、相对路径 `INIT_FILE=<文件名>`）。APM 用器件原语 GTP_APM_E2，不经 IP Compiler：`edrv32_apm_gpu2_tile_s25xs18` 28 个（geom 6、setup_attr 15、PolygonOffset 3、透视 4），`edrv32_apm_gpu2_geom_s18xs18` 18 个（纹理）。

## 5. 派卡前的资源估算（CLAUDE.md 10.3）

Yosys 逐模块打平估算，LUT 不含 LUTRAM（包装作黑盒），格式 LUT/FF/APM/DRM：

| 模块（实例） | 估算 | 额度 |
|---|---|---|
| 取列表 `u_fetch` | 921/654/0/0 | — |
| front `u_front` | 1178/242/0/0 | — |
| geom `u_geom` | 4203/1250/6/0 | setup 合计 6.5k |
| setup_attr `u_setup` | 11843/4995/18/0（含 PolygonOffset 约 1.6k） | （同上） |
| shade `u_shade`（含 raster 1713、透视 1564、LOD 1872） | 11143/4615/4/1 | 7.7k |
| 纹理 `u_tex` | 7491/3962/18/16 | 4k |
| 片元输出 `u_output` | 650/567/0/0 | — |
| 完整 T | 约 37.4k/16.3k/46/17 | 20.5k |

setup、shade、纹理已知超额，用户已知情；本卡的目的是取得真实数字，再决定面积整改的重点。卡 120 第 2 轮旧 T 的 PDS map 为 LUT 39868（同口径 Yosys 59023），本卡结果与它并列。

## 6. 操作步骤（全部由 Windows Codex 完成）

| 步骤 | 内容 |
|---|---|
| 1 | 按第 2 节建 worktree，记录 HEAD |
| 2 | 按第 4 节准备 ipcore 和 ROM 初始化文件；在工程目录写本地驱动 `run_tile.tcl`：`set edrv32_probe_top edrv32_fpga_probe_gpu2_tile_top`、`set edrv32_project_dir {G:/orca/p170/EdRV32-FPGA/gpu2_tile}`、`set edrv32_ips {ip_lutram_gpu2_tile_16x32 ip_lutram_gpu2_tile_32x32 ip_lutram_gpu2_tile_64x32 ip_ram_gpu2_sdp36 ip_rom_gpu2_tile_p18}`，再 `source` worktree 里的 `fpga/scripts/flow_probe_gpu2.tcl` |
| 3 | 后台执行 `pds_shell.exe -file run_tile.tcl -work_dir G:/orca/p170/EdRV32-FPGA/gpu2_tile -project_name gpu2_tile`，PowerShell 给每行加时间戳写入 `run_tile.log`。第一个 `EDRV32_STAGE` 之前的 Flow-0048/0163 两行是已知的预解析问题，照录 |
| 4 | 每 1～2 分钟看一次日志尾部，打印一行进度：阶段、布线迭代和未布通数、已用时间、WNS |
| 5 | 布局后日志出现 `Worst slack is ... after placement` 时，用 ask 发给协调者，不等回复继续；WNS 低于 -3 ns，或者日志超过 30 分钟没有新行，也用 ask 报告，附上 place_route 进程相隔 2 分钟的两次 CPU 秒数和内存。worker 不自行停止进程 |
| 6 | 之后任一阶段出现 `E:` 行：停下，把错误原文和阶段用 ask 发给协调者，不要改 RTL、约束或脚本后自行重跑 |
| 7 | 从原生报告整理第 7 节产物；找不到的字段写"未取得" |
| 8 | 提交 `result.md` 和 `artifacts/`，提交信息 `win: 170 results`，只推送 `win/20261203-170-gpu2-tile-probe` |
| 9 | 收尾：执行 `git worktree remove G:/orca/p170/EdRV32-Competition-2026`；工程目录里删除 `ipcore` 以外的中间文件（综合/布局布线输出、提取脚本），保留驱动脚本、`run_tile.log` 和原生报告目录 `reports`。删除失败就照录，不要递归删除仓库检出；共享检出不切分支 |

## 7. 产物（`tasks/win/20261203-170-gpu2-tile-probe/artifacts/`）

与卡 120 相同：`timing_summary.txt`、`setup_top200.txt`、`setup_start_modules.txt`、`setup_top20_detail.txt`、`hold_top20.txt`、`resource_summary.txt`、`resource_hier.txt`、`clm.txt`、`stages.tsv`、`run.log`。`resource_hier.txt` 必须能区分第 5 节表中的每个实例，以及 shade 下的 `u_raster`、`u_persp`、`u_lod`，纹理下的 `u_level`、`u_addr`、`u_tags`、`u_data`、`u_filter`，setup_attr 下的 `u_na`、`u_nb`、`u_nc`、`u_plus`、`u_c1`、`u_c2`、`u_offset`，以及顶层激励/观察逻辑。原生报告完整文件只写 Windows 本地路径。

## 8. 通过判据

跑完布局布线并给出第 7 节产物。时序是否满足 165 MHz 不影响本卡完成，如实报告。

## 9. result.md 模板（正文不超过约 90 行）

```
# 卡 170 结果
- HEAD；PDS 版本；复现命令
- IP：生成与核对结果；各 IP 综合实例数
## 时序
- 是否布通；Slow/Fast 的 WNS/TNS/WHS/THS；估算频率；布局后 WNS
- 最差 5 条 setup（起点→终点，裕量，级数）；前 200 条按起点模块归类的条数
## 资源
- 总计 LUT/FF/APM/DRM/分布式 RAM；CLMA/CLMS 占用；控制集数
- 第 5 节表中每个实例和第 7 节列出的子模块：PDS map LUT/FF/APM/DRM，与 Yosys 估算并列
- 与卡 120 第 2 轮（LUT 39868）并列
## 各阶段用时
## 问题与偏离
## 本地路径
```
