# 卡 175：GPU v2 T 包按结构整改后重测（Windows worker 命令行后台运行）

## 1. 目标

T 包 `edrv32_gpu2_tile`（取列表、顶点存储、front（含矩形单元）、geom、setup_attr、shade（raster、矩形发生器、插值、透视、LOD）、纹理、片元输出；没有参数）做成独立探针，在 PG2L200H-6 上用 `pds_shell` 后台跑完综合和布局布线，取得 165 MHz（6.061 ns）约束下的真实资源（按模块层次）和时序路径。不生成比特流，不上板。被测 RTL 为本卡提交的父提交。卡 174 布通 160.69 MHz（WNS −0.162 ns、TNS −0.352 ns）。本轮：（1）卡 174 剩余三类结构问题的整改（norm48 指数候选前移寄存、front 属性选择按半字复制、移位寄存器末级改为触发器）；（2）新增矩形路径（front 的 `u_rect`、shade 的 `u_rect_gen`、片元输出成对条目），首次实测其资源；（3）纹理坐标移位增加矩形取整模式，32 位求最高位改为树。虚拟机单元和包级测试已在父提交 1bdc805a0 上通过。

## 2. 输入

| 项 | 内容 |
|---|---|
| 代码 | 在共享检出 `G:\orca\EdRV32-Competition-2026` 里 `git fetch origin`，用 `git log -1 --format=%H origin/zc100116/gpu2-rw -- tasks/win/20261203-175-gpu2-tile-probe6` 找到本卡提交，执行 `git worktree add -B win/20261203-175-gpu2-tile-probe6 G:/orca/p175/EdRV32-Competition-2026 <本卡提交>`，记录 HEAD。共享检出里只允许 fetch/show/log/worktree add |
| 顶层 | `edrv32_fpga_probe_gpu2_tile_top`；约束 `fpga/constraints/edrv32_fpga_probe_gpu2_tile_top.fdc`（clk_i 6.061 ns）；导入 `fpga/scripts/import_probe_gpu2_tile_top.tcl`；文件列表 `rtl/filelists/gpu2_probe_tile.f`（引用 `gpu2_tile.f`，文件清单已经换成新 T） |
| 流程脚本 | `fpga/scripts/flow_probe_gpu2.tcl`（用法见文件头，与卡 120 相同） |
| 提取脚本 | 同卡 120：从 `win/20261129-115-cpu2-core-probes` 的 `artifacts/tools/extract.py`、`report.py` 复制到工程目录，只改路径，用完删除 |

## 3. 环境

PDS 2022.2-SP6.1（`G:\Program\pango\PDS_2022.2-SP6.1\bin`），PG2L200H-6 FBB676。工程 `G:\orca\p175\EdRV32-FPGA\gpu2_tile`（导入脚本按 `../../EdRV32-Competition-2026` 找到上面的 worktree）。所有文件都在工程目录下。开工前确认 Windows 上同时运行的 PDS 工程（含其他卡）不超过 3 个，超过就等。`G:/orca` 下其他卡的目录和 `G:/codex_project` 都不动。

## 4. 需要的 IP

5 种，与卡 170 相同。`.idf` 从卡 174 工程 `G:\orca\p174\EdRV32-FPGA\gpu2_tile\ipcore` 复制到新工程，在新工程里重新生成，并照卡 170 的做法核对。

| IP | 实例数（源码） |
|---|---:|
| `ip_lutram_gpu2_tile_16x32` | 112（取列表 19、顶点存储 24、shade 69（含透视 2）） |
| `ip_lutram_gpu2_tile_32x32` | 17（setup_attr 5、shade 2、片元输出 10） |
| `ip_lutram_gpu2_tile_64x32` | 35（纹理） |
| `ip_ram_gpu2_sdp36` | 16（纹理数据） |
| `ip_rom_gpu2_tile_p18`（带初始化） | 1（透视） |

实例数以综合结果为准，写进 result.md。ROM 初始化：`fpga/ip/gpu_recip_p18.dat` 复制到 `ipcore\ip_rom_gpu2_tile_p18\`，`.idf` 用卡 120 的写法（`INIT_FORMAT=HEX`、相对路径 `INIT_FILE=<文件名>`）。APM 用器件原语 GTP_APM_E2，不经 IP Compiler：`edrv32_apm_gpu2_tile_s25xs18` 28 个（geom 6、setup_attr 15、PolygonOffset 3、透视 4），`edrv32_apm_gpu2_geom_s18xs18` 18 个（纹理）。

## 5. 派卡前的资源估算（CLAUDE.md 10.3）

基准为卡 174 实测：完整 T map LUT 24658、FF 20443、APM 46、DRM 17.5。

| 部分 | LUT | FF | 依据 |
|---|---:|---:|---|
| 结构整改（norm48 ×4、选择复制、移位寄存器末级、矩形 LOD 寄存） | ≈0 | +90 | 源码计数 |
| front `u_rect`（矩形单元） | +1100 | +570 | Yosys XC7 代理 |
| shade `u_rect_gen`（矩形发生器） | +900 | +1080 | Yosys XC7 代理 |
| shade、output、tile 的接口和成对条目 | +100 | +10 | 估计 |
| **预计完整 T** | **≈26.8k** | **≈22.2k** | APM、DRM 不变 |

微架构预算（docs/design/2026-12-02-gpu2-rewrite-microarch.md 5.7）中矩形对属于"光栅"2200 LUT；setup、纹理已超预算，面积调整在时序收敛后单独决定。result.md 逐实例与卡 174 并列。

## 6. 操作步骤（全部由 Windows Codex 完成）

| 步骤 | 内容 |
|---|---|
| 1 | 记录 G: 剩余空间（低于 10 GB 就用 ask 停下）；按第 2 节建 worktree，记录 HEAD |
| 2 | 按第 4 节准备 ipcore 和 ROM 初始化文件；在工程目录写本地驱动 `run_tile.tcl`：`set edrv32_probe_top edrv32_fpga_probe_gpu2_tile_top`、`set edrv32_project_dir {G:/orca/p175/EdRV32-FPGA/gpu2_tile}`、`set edrv32_ips {ip_lutram_gpu2_tile_16x32 ip_lutram_gpu2_tile_32x32 ip_lutram_gpu2_tile_64x32 ip_ram_gpu2_sdp36 ip_rom_gpu2_tile_p18}`，再 `source` worktree 里的 `fpga/scripts/flow_probe_gpu2.tcl` |
| 3 | 在工程目录 `G:/orca/p175/EdRV32-FPGA/gpu2_tile` 下（不是仓库 worktree 下）后台执行 `pds_shell.exe -file run_tile.tcl -work_dir G:/orca/p175/EdRV32-FPGA/gpu2_tile -project_name gpu2_tile`，PowerShell 给每行加时间戳写入 `run_tile.log`。第一个 `EDRV32_STAGE` 之前的 Flow-0048/0163 两行是已知的预解析问题，照录 |
| 4 | 每 1～2 分钟看一次日志尾部，打印一行进度：阶段、布线迭代和未布通数、已用时间、WNS |
| 5 | 布局后日志出现 `Worst slack is ... after placement` 时，用 ask 发给协调者，不等回复继续；WNS 低于 -3 ns，或者日志超过 30 分钟没有新行，也用 ask 报告，附上 place_route 进程相隔 2 分钟的两次 CPU 秒数和内存。worker 不自行停止进程 |
| 6 | 之后任一阶段出现 `E:` 行：停下，把错误原文和阶段用 ask 发给协调者，不要改 RTL、约束或脚本后自行重跑 |
| 7 | 从原生报告整理第 7 节产物；找不到的字段写"未取得" |
| 8 | 提交 `result.md` 和 `artifacts/`，提交信息 `win: 175 results`，只推送 `win/20261203-175-gpu2-tile-probe6` |
| 9 | 收尾：执行 `git worktree remove G:/orca/p175/EdRV32-Competition-2026`；工程目录里删除 `ipcore` 以外的中间文件（综合/布局布线输出、提取脚本），保留驱动脚本、`run_tile.log` 和原生报告目录 `reports`。删除被拒绝就照录，不要换别的删除方式，也不要递归删除仓库检出；共享检出不切分支 |

## 7. 产物（`tasks/win/20261203-175-gpu2-tile-probe6/artifacts/`）

与卡 120 相同：`timing_summary.txt`、`setup_top200.txt`、`setup_start_modules.txt`、`setup_top20_detail.txt`、`hold_top20.txt`、`resource_summary.txt`、`resource_hier.txt`、`clm.txt`、`stages.tsv`、`run.log`。另交 `module_worst.txt`：取 slow corner 最差 2000 条 setup 路径，按起点所在的 `u_tile` 下一级实例（u_fetch、u_vram、u_front、u_geom、u_setup、u_shade、u_tex、u_output）和二级实例（如 u_shade/u_lod、u_tex/u_addr）分组，每组列出最差裕量、路径数和最差那条的终点；不在前 2000 条里的实例写"无"。`resource_hier.txt` 必须能区分卡 170 第 5 节表中的每个实例，以及 front 下的 `u_rect`，shade 下的 `u_raster`、`u_rect_gen`、`u_persp`、`u_lod`，纹理下的 `u_level`、`u_addr`、`u_tags`、`u_data`、`u_filter`，setup_attr 下的 `u_na`、`u_nb`、`u_nc`、`u_plus`、`u_c1`、`u_c2`、`u_offset`，以及顶层激励/观察逻辑。原生报告完整文件只写 Windows 本地路径。

## 8. 通过判据

跑完布局布线并给出第 7 节产物。时序是否满足 165 MHz 不影响本卡完成，如实报告。

## 9. result.md 模板（正文不超过约 90 行）

```
# 卡 175 结果
- HEAD；PDS 版本；复现命令
- IP：生成与核对结果；各 IP 综合实例数
## 时序
- 是否布通；Slow/Fast 的 WNS/TNS/WHS/THS；估算频率；布局后 WNS
- 最差 5 条 setup（起点→终点，裕量，级数）；前 200 条按起点模块归类的条数
## 资源
- 总计 LUT/FF/APM/DRM/分布式 RAM；CLMA/CLMS 占用；控制集数
- 卡 170 第 5 节表中每个实例和第 7 节列出的子模块：PDS map LUT/FF/APM/DRM，与卡 174 并列（u_rect、u_rect_gen 为新增）
- 与卡 174（LUT 24658，160.69 MHz，WNS −0.162 ns）并列
## 各阶段用时
## 问题与偏离
## 本地路径
```
