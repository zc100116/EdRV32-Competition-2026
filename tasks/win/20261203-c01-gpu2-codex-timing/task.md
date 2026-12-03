# C01：Codex 独立分支 LOD/fetch 修复的 T 包时序复测

## 1. 目标

在卡 173 相同的器件、约束和 PDS 流程下，测量恢复 LOD 吞吐、拆开 fetch 首地址
乘法和基址加法后的 T 包。只综合、布局布线和提取报告，不生成 bitstream、不上板。
本卡同时测量资源和时序，作为后续候选的比较基线，不能只用频率评判效果。

## 2. 输入、改动与估算

- RTL 冻结提交：`5337f66c4`（`zc100116/gpu2-codex`），基于卡 173 的 `3a95a8731`。
  下发时使用含本卡的提交；其被测 RTL、探针、文件列表和约束与 `5337f66c4` 相同。
- 仅两项电路修改：LOD 消除两拍额外延迟；fetch 在 P_IDLE 保存 tile_index/bin_base，
  在原有 P_FIRST 地址输出寄存边界完成加法。无新增状态、接口或吞吐折中。
- 测试：LOD 30000 quads 逐位通过；T package 三变体通过。1792 对单纹理 3584 拍、
  双纹理 7168 拍。fetch 修改前后首片元 268 拍和全部场景总周期不变。
- 顶层 `edrv32_fpga_probe_gpu2_tile_top`，文件列表 `rtl/filelists/gpu2_probe_tile.f`，
  约束 `fpga/constraints/edrv32_fpga_probe_gpu2_tile_top.fdc`，流程
  `fpga/scripts/flow_probe_gpu2.tcl`。不得修改探针、约束、RTL 或综合/布局布线选项。
- 卡 173 原始结果：`10b4ac8aa12171ec89e69ac057188993cc28015e` 的
  `tasks/win/20261203-173-gpu2-tile-probe4/`。详细诊断与 Linux 证据见
  `docs/reports/2026-12-03-timing-gpu2-codex-card173-lod.md`。

一级模块以下为卡 173 实测（不是本卡测量）；未改模块沿用其数值作为本轮估算基准。

| 模块 | LUT | FF | 分布式 RAM | APM | DRM |
|---|---:|---:|---:|---:|---:|
| fetch | 681 | 1120 | 266 | 1 | 0 |
| vram | 387 | 768 | 384 | 0 | 0 |
| front | 911 | 253 | 0 | 0 | 0 |
| geom | 1738 | 1335 | 0 | 6 | 0.5 |
| setup | 8097 | 5099 | 63 | 18 | 0 |
| shade（含 LOD） | 7079 | 6747 | 971 | 4 | 1 |
| tex | 5196 | 4325 | 1003 | 17 | 16 |
| output | 571 | 861 | 147 | 0 | 0 |
| T 本体 | 24667 | 20516 | 2834 | 46 | 17.5 |

超过 5k 的一级模块内，主要二级模块的已测 LUT/FF：setup 的 na 382/154、nb 482/199、
nc 411/185、plus 1047/612、c1 和 c2 各 681/181、offset 1235/734；shade 的 raster
687/414、persp 1145/1078、LOD 1177/1012；tex 的 level 19/0、addr 1351/868、tags
1416/1174、data 1827/1260、filter 405/649。其余是父层运算/寄存器与 RAM 包装。

修改模块已在 sim-vm 用 Yosys 0.67+94 同条件估算：fetch 596→587 LUT、654→666 FF；
LOD 1456→1510 LUT、1022→895 FF。合计 +45 LUT、−115 FF，RAM 实例数不变。
代理差值只能表示修改量级：本轮 T 仍预计约 24.7k LUT，并未消除预算缺口。
`src/estimate.sh` 在仓库根目录运行可重现代理估算；PDS 的 APM、ROM 映射与 Yosys 不同。

预估比对（微架构 §5.7）：T 20500 LUT、17700 FF、35 APM、27 DRM；卡 173 相比
LUT 预估多 4167（20.3%）。setup（含 geom）、tex 是主要差额。用户 2026-12-03
已明确这些数字是预估，要求结合资源、时序和性能一起优化，不能只因超过预估停止
测量或一味压到该数字。此用户指令优先于 CLAUDE.md §10.3 的派卡限制；直接执行
本卡并同时报告资源与时序，无需再询问。整 GPU ≤45k LUT 的规格目标未修改。

## 3. 环境与隔离

Windows 配对环境 `windows`，PDS 2022.2-SP6.1 build 138931，
`G:/Program/pango/PDS_2022.2-SP6.1/bin`，PG2L200H-6 FBB676，165 MHz / 6.061 ns。
Orca 创建独立 worker worktree，从下发的本分支提交开始。只在该 worktree 写结果。
不得修改共享检出、Claude 分支或其他卡工程。全 Windows 同时最多 3 个 PDS 工程。

工程为 `G:/orca/gpu2-codex-c01/EdRV32-FPGA/gpu2_tile`。在
`G:/orca/gpu2-codex-c01/EdRV32-Competition-2026` 建目录 junction，指向 Orca
分配的源码 worktree，使现有脚本的相对路径正确；不再另建 git worktree。

## 4. IP

沿用卡 173 已确认配置，引用 `fpga/ip/` 中 gpu2 tile IP 创建说明。
从 `G:/orca/p173/EdRV32-FPGA/gpu2_tile/ipcore` 复制以下各 IP 的 `.idf` 到新工程，
在新工程重新生成：`ip_lutram_gpu2_tile_16x32`、`ip_lutram_gpu2_tile_32x32`、
`ip_lutram_gpu2_tile_64x32`、`ip_ram_gpu2_sdp36`、`ip_rom_gpu2_tile_p18`。
ROM 的 `INIT_FORMAT=HEX`，将源码 `fpga/ip/gpu_recip_p18.dat` 放入 ROM 目录，
`INIT_FILE=gpu_recip_p18.dat`。APM 使用原语。IP 配置缺失时直接报告，勿自行另换配置。
导入脚本文件头的旧实例统计不作为本轮依据；实例数从本轮报告取得。

## 5. 操作（全部由 Windows Codex 命令行完成）

1. 读完整 CLAUDE.md 和本卡，记录 worktree HEAD 和 PDS 版本；确认并发工程数，
   满 3 个时等已有任务结束，不停止他人的进程。
2. 创建第 3 节工程目录/junction；准备第 4 节 IP。在工程目录写驱动 `run_tile.tcl`：

   ```tcl
   set edrv32_probe_top edrv32_fpga_probe_gpu2_tile_top
   set edrv32_project_dir {G:/orca/gpu2-codex-c01/EdRV32-FPGA/gpu2_tile}
   set edrv32_ips {ip_lutram_gpu2_tile_16x32 ip_lutram_gpu2_tile_32x32 ip_lutram_gpu2_tile_64x32 ip_ram_gpu2_sdp36 ip_rom_gpu2_tile_p18}
   source {G:/orca/gpu2-codex-c01/EdRV32-Competition-2026/fpga/scripts/flow_probe_gpu2.tcl}
   ```

3. cwd 必须是工程目录，运行：

   ```powershell
   & 'G:/Program/pango/PDS_2022.2-SP6.1/bin/pds_shell.exe' -file run_tile.tcl -work_dir G:/orca/gpu2-codex-c01/EdRV32-FPGA/gpu2_tile -project_name gpu2_tile
   ```

   把进程输出写入工程 `run_tile.log`。按流程完成 IP、compile、synthesize、map、pnr、
   report_timing。保留原始报错；失败时报告阶段/原文，不修改 RTL、约束或重试。
4. 收集第 6 节结果，比较卡 173。重点分别列出 fetch 输入→tile_index、bin_base/tile_index
   →ar_addr，以及 LOD 内部路径；不能只按起点模块归类而遗漏进入模块的关键路径。
5. 在自己的分支提交本卡 `result.md` 和精简产物，提交信息
   `win: c01 gpu2 codex timing results`；推送到 `win/20261203-c01-gpu2-codex-timing`。
   禁止推送 main 或 Claude 分支。保留工程原生报告和日志的路径；不清理其他工程。

## 6. 产物及归属

只允许写本卡 `result.md`、`artifacts/` 及第 3 节新工程的本地产物。
`artifacts/` 必交：`timing_summary.txt`、`setup_top200.txt`、`setup_top20_detail.txt`、
`hold_top20.txt`、`resource_summary.txt`、`resource_hier.txt`、`clm.txt`、
`module_worst.txt`、精简阶段日志。模块资源列出第 2 节各模块及全部二级运算子模块，
与卡 173 并列。module_worst 以 slow 前 2000 条路径按起点归类，同时独立列出本卡关注
模块的入站最差路径，注明这种统计的范围。完整原生报告只记录 Windows 路径，不入库。

## 7. 验收

完成固定流程并提交可核对的报告就是本测量任务完成。165 MHz 是否通过、面积是否达标
分别报告；任何负裕量不得写成通过。无测试、无额外检查或保护电路的实现任务。

## 8. result.md 模板

```text
# C01 结果
- HEAD、PDS 版本、器件、约束、复现命令
- IP 生成情况和综合实例数
## 时序
- 布通情况；Slow/Fast WNS/TNS/WHS/THS；布局后 WNS
- 最差五条 setup、fetch 两段、LOD 最差路径（起点/终点/逻辑/布线/级数）
## 资源
- 总探针和 T 本体 LUT/FF/分布式 RAM/APM/DRM；CLMA/CLMS
- 第 2 节模块逐项与卡 173 对比；预算差额
## 阶段用时、问题与原生报告路径
```
