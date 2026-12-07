# 卡 176：GPU v2 T 包时序余量改造后重测（Windows worker 命令行后台运行）

## 1. 目标

T 包 `edrv32_gpu2_tile`（取列表、顶点存储、front（含矩形单元）、geom、setup_attr、shade（raster、矩形发生器、插值、透视、LOD）、纹理、片元输出；没有参数）做成独立探针，在 PG2L200H-6 上用 `pds_shell` 后台跑完综合和布局布线，取得 165 MHz（6.061 ns）约束下的真实资源（按模块层次）和时序路径。不生成比特流，不上板。被测 RTL 为本卡提交的父提交。卡 175 布通 152.07 MHz（WNS −0.515 ns），最差 200 条路径裕量全部 ≤ +0.27 ns。本轮目标：165 MHz 下 WNS ≥ +0.3 ns（设计记录 `docs/design/2026-12-07-gpu2-tile-timing-margin.md`）。相对卡 175 的变化：（1）aliased 线和点、平滑点（geom、raster、shade、片元输出 352 位 payload）；（2）卡 175 三类整改（front 属性输出寄存、矩形 LOD 绝对值寄存、log8 改逻辑实现、纹理行乘法 APM 只留乘法寄存器）；（3）时序余量第一批：纹理数据 DRM 写口寄存并开输出寄存器（新 IP）、纹理地址加两级、shade 平面加一级并按平面复制控制（纹理 bank 随之增至 16 个）、各 RAM 读地址只来自寄存器副本、setup 量化合并加法。仿真主机的单元和包级测试见第 10 节。

## 2. 输入

| 项 | 内容 |
|---|---|
| 代码 | 在共享检出 `G:\orca\EdRV32-Competition-2026` 里 `git fetch origin`，用 `git log -1 --format=%H origin/zc100116/gpu2-rw -- tasks/win/20261207-176-gpu2-tile-probe7` 找到本卡提交，执行 `git worktree add -B win/20261207-176-gpu2-tile-probe7 G:/orca/p176/EdRV32-Competition-2026 <本卡提交>`，记录 HEAD。共享检出里只允许 fetch/show/log/worktree add |
| 顶层 | `edrv32_fpga_probe_gpu2_tile_top`；约束 `fpga/constraints/edrv32_fpga_probe_gpu2_tile_top.fdc`（clk_i 6.061 ns）；导入 `fpga/scripts/import_probe_gpu2_tile_top.tcl`；文件列表 `rtl/filelists/gpu2_probe_tile.f`（引用 `gpu2_tile.f`，文件清单已经换成新 T） |
| 流程脚本 | `fpga/scripts/flow_probe_gpu2.tcl`（用法见文件头，与卡 120 相同） |
| 提取脚本 | 同卡 120：从 `win/20261129-115-cpu2-core-probes` 的 `artifacts/tools/extract.py`、`report.py` 复制到工程目录，只改路径，用完删除 |

## 3. 环境

PDS 2022.2-SP6.1（`G:\Program\pango\PDS_2022.2-SP6.1\bin`），PG2L200H-6 FBB676。工程 `G:\orca\p176\EdRV32-FPGA\gpu2_tile`（导入脚本按 `../../EdRV32-Competition-2026` 找到上面的 worktree）。所有文件都在工程目录下。开工前确认 Windows 上同时运行的 PDS 工程（含其他卡）不超过 3 个，超过就等。`G:/orca` 下其他卡的目录和 `G:/codex_project` 都不动。

## 4. 需要的 IP

5 种。4 种与卡 175 相同，`.idf` 从卡 175 工程 `G:\orca\p175\EdRV32-FPGA\gpu2_tile\ipcore` 复制到新工程，在新工程里重新生成，照卡 170 的做法核对。新增 `ip_ram_gpu2_tile_data36`，替代 `ip_ram_gpu2_sdp36`：按 `fpga/ip/ip_ram_gpu2_tile_data36.md`，从卡 175 的 `ip_ram_gpu2_sdp36.idf` 复制，只改模块名，并打开输出寄存器（按厂商 GUI 的写法，逐项核对）。生成后在 result.md 写明实际端口列表和输出寄存器的取值；端口与创建说明不一致时，用 ask 停下，不改包装。

| IP | 实例数（源码） |
|---|---:|
| `ip_lutram_gpu2_tile_16x32` | 112（取列表 19、顶点存储 24、shade 69（含透视 2）） |
| `ip_lutram_gpu2_tile_32x32` | 16（setup_attr 5、片元输出 11） |
| `ip_lutram_gpu2_tile_64x32` | 37（纹理 35、shade 2） |
| `ip_ram_gpu2_tile_data36`（新） | 16（纹理数据） |
| `ip_rom_gpu2_tile_p18`（带初始化） | 1（透视） |

实例数以综合结果为准，写进 result.md。ROM 初始化同卡 175：`fpga/ip/gpu_recip_p18.dat` 复制到 `ipcore\ip_rom_gpu2_tile_p18\`，`INIT_FORMAT=HEX`、相对路径 `INIT_FILE=<文件名>`。APM 用器件原语 GTP_APM_E2，不经 IP Compiler：`edrv32_apm_gpu2_tile_s25xs18` 28 个（geom 6、setup_attr 15、PolygonOffset 3、透视 4），`edrv32_apm_gpu2_geom_s18xs18` 16 个（纹理过滤），`edrv32_apm_gpu2_tile_s18xs18_m` 2 个（纹理行乘法）。

## 5. 派卡前的资源估算（CLAUDE.md 10.3）

基准为卡 175 实测：完整 T map LUT 27633、FF 23008、APM 47、DRM 18。增量用 Yosys XC7 层次综合对比卡 175 的父提交 e32dffa6f 与 97dbd3a4e（`build/gpu2rw/est176/`），LUT 按卡 175 的 PDS/Yosys 比例 0.89 折算。

| 部分 | Yosys LUT | Yosys FF | 依据 |
|---|---:|---:|---|
| geom（线、点、平滑点的包围盒、带状边、区间） | +1075 | +415 | Yosys |
| raster（线区间判定、平滑点覆盖表） | +223 | +90 | Yosys |
| tex_data（写口寄存、R0 级） | −19 | +330 | Yosys |
| setup_attr（量化合并加法） | −176 | 0 | Yosys |
| 其余（shade P 级与副本、tex_addr M/O 两级与多实例的轴模块、front、output、rect） | −113 | +632 | Yosys 合计减上列 |
| shade 纹理 bank 8 → 16（1b1848eca，未进 Yosys 对比） | +约 50 | +约 150 | 估算：bank 状态数组加倍，u/v 字缓冲换 64×32 |
| **Yosys 合计（到 97dbd3a4e）** | **+990（30984→31974）** | **+1467（23339→24806）** | |
| **预计完整 T（PDS）** | **≈28.6k** | **≈24.7k** | APM 46（行乘法 2 个换成乘法寄存器原语）、DRM 17（log8 改逻辑） |

参考值（设计记录 2026-12-07）：T 约 30k LUT / 30k FF。result.md 逐实例与卡 175 并列。

## 6. 操作步骤（全部由 Windows Codex 完成）

| 步骤 | 内容 |
|---|---|
| 1 | 记录 G: 剩余空间（低于 10 GB 就用 ask 停下）；按第 2 节建 worktree，记录 HEAD |
| 2 | 按第 4 节准备 ipcore 和 ROM 初始化文件；在工程目录写本地驱动 `run_tile.tcl`：`set edrv32_probe_top edrv32_fpga_probe_gpu2_tile_top`、`set edrv32_project_dir {G:/orca/p176/EdRV32-FPGA/gpu2_tile}`、`set edrv32_ips {ip_lutram_gpu2_tile_16x32 ip_lutram_gpu2_tile_32x32 ip_lutram_gpu2_tile_64x32 ip_ram_gpu2_tile_data36 ip_rom_gpu2_tile_p18}`，再 `source` worktree 里的 `fpga/scripts/flow_probe_gpu2.tcl` |
| 3 | 在工程目录 `G:/orca/p176/EdRV32-FPGA/gpu2_tile` 下（不是仓库 worktree 下）后台执行 `pds_shell.exe -file run_tile.tcl -work_dir G:/orca/p176/EdRV32-FPGA/gpu2_tile -project_name gpu2_tile`，PowerShell 给每行加时间戳写入 `run_tile.log`。第一个 `EDRV32_STAGE` 之前的 Flow-0048/0163 两行是已知的预解析问题，照录 |
| 4 | 每 1～2 分钟看一次日志尾部，打印一行进度：阶段、布线迭代和未布通数、已用时间、WNS |
| 5 | 布局后日志出现 `Worst slack is ... after placement` 时，用 ask 发给协调者，不等回复继续；WNS 低于 -3 ns，或者日志超过 30 分钟没有新行，也用 ask 报告，附上 place_route 进程相隔 2 分钟的两次 CPU 秒数和内存。worker 不自行停止进程 |
| 6 | 之后任一阶段出现 `E:` 行：停下，把错误原文和阶段用 ask 发给协调者，不要改 RTL、约束或脚本后自行重跑 |
| 7 | 从原生报告整理第 7 节产物；找不到的字段写"未取得" |
| 8 | 提交 `result.md` 和 `artifacts/`，提交信息 `win: 176 results`，只推送 `win/20261207-176-gpu2-tile-probe7` |
| 9 | 收尾：执行 `git worktree remove G:/orca/p176/EdRV32-Competition-2026`；工程目录里删除 `ipcore` 以外的中间文件（综合/布局布线输出、提取脚本），保留驱动脚本、`run_tile.log` 和原生报告目录 `reports`。删除被拒绝就照录，不要换别的删除方式，也不要递归删除仓库检出；共享检出不切分支 |

## 7. 产物（`tasks/win/20261207-176-gpu2-tile-probe7/artifacts/`）

与卡 175 相同：`timing_summary.txt`、`setup_top200.txt`、`setup_start_modules.txt`、`setup_top20_detail.txt`、`hold_top20.txt`、`resource_summary.txt`、`resource_hier.txt`、`clm.txt`、`stages.tsv`、`run.log`、`module_worst.txt`（分组同卡 175）。另交两个文件：
- `setup_top2000.txt`：slow corner 最差 2000 条 setup 路径，一行一条（起点、终点、裕量、逻辑级数），用来看整体余量分布；
- `slack_hist.txt`：这 2000 条按裕量分桶（< 0、0～0.1、0.1～0.2、0.2～0.3、0.3～0.5、≥ 0.5 ns）的条数，再按 `u_tile` 下一级实例分列。

`resource_hier.txt` 必须能区分卡 175 结果表中的每个实例，以及顶层激励/观察逻辑。原生报告完整文件只写 Windows 本地路径。

## 8. 通过判据

跑完布局布线并给出第 7 节产物。时序是否满足 165 MHz 不影响本卡完成，如实报告。

## 9. result.md 模板（正文不超过约 90 行）

```
# 卡 176 结果
- HEAD；PDS 版本；复现命令
- IP：生成与核对结果；各 IP 综合实例数
## 时序
- 是否布通；Slow/Fast 的 WNS/TNS/WHS/THS；估算频率；布局后 WNS
- 最差 5 条 setup（起点→终点，裕量，级数）；前 200 条按起点模块归类的条数；前 2000 条中裕量 < +0.3 ns 的条数
## 资源
- 总计 LUT/FF/APM/DRM/分布式 RAM；CLMA/CLMS 占用；控制集数
- 卡 175 结果表中每个实例：PDS map LUT/FF/APM/DRM，与卡 175 并列
- 与卡 175（LUT 27633、FF 23008，152.07 MHz，WNS −0.515 ns）并列；slack_hist 的分桶条数
## 各阶段用时
## 问题与偏离
## 本地路径
```

## 10. 父提交的仿真证据

父提交 1b1848eca（仿真主机回归 12，Verilator 5.051）：

| 测试 | 结果 |
|---|---|
| `verif/unit/gpu2_tile_geom` 种子 1–4 | 4/4 通过 |
| `verif/unit/gpu2_tile_tex` 种子 1、2 | 2/2 通过（cycles 11220、10619） |
| `verif/unit/gpu2_tile_tex_axis` | 通过（6000 例） |
| `verif/unit/gpu2_tile_setup_attr` 种子 1、2 | 2/2 通过 |
| `verif/block/gpu2_tile/package` 三遍 | 3/3 通过，fragments 5491/4819/4819，dense 3584/7168 拍 |

RTL Verilator lint（`-Wall`）和风格检查 0 告警。
