# C06：握手与同步 RAM 读地址结构测量

## 1. 目标

只运行一次固定PDS流程，测量完整T中纹理末pass提前形成、三组队列后继指针
寄存后的资源与全体路径族。以C05为主对照，不扫描参数，不逐条负端点试跑。

## 2. 输入、结构与验证

- 被测RTL：`f54a1f8f8`。下发提交只再增加本任务卡和状态文档，从指定下发HEAD
  创建 `win/20261203-c06-gpu2-codex-readaddr`，记录完整HEAD。
- 规格GPU v2 v0.44 §§2.6/2.7/2.8/2.11/7；设计为
  `docs/design/2026-12-03-gpu2-codex-joint-optimization.md` C06节；
  验证为 `docs/testplan/gpu2-codex-timing-testplan.md` CN07；功能与资源证据为
  `docs/reports/2026-12-03-perf-gpu2-codex-c06.md`。
- tex使用寄存的末pass标志生成ready；shade job/sample与output payload各保留
  4/5/6位后继指针，晚到握手仅选择当前/后继读地址。无新流水级、容量或端口变化，
  不加宽数据槽，不改变C05其余结构、IP、约束或布局参数。
- C05基线RTL `14081c66c`、结果 `d54d0c6eb`：Slow −0.027/−0.027ns，
  1个负端点，Estimated Frequency164.2576MHz；map27153 LUT/24393 FF、
  post-PNR30916 LUT/24393 FF，分布RAM2882/APM47/DRM18。
- 严格整T RTL lint和改动文件风格零告警，独立评审 `ctx_d20fff7fa672` 无发现。
  sim-vm既有texture4000请求/3963结果/10164拍、完整三角形三个变体、独立矩形
  8880像素全部通过。三角形总周期24242/14295/14295、首片元268，矩形9327拍，
  NEAREST/LINEAR稳态1792/3584拍及首片元143/142，全部与C05一致。

sim-vm Yosys0.67+94，同轮配对LUT6代理，RAM/APM为固定blackbox：

| 一级模块 | C05 LUT/FF | C06 LUT/FF | 增量 |
|---|---:|---:|---:|
| shade | 10266/5712 | 10323/5721 | +57/+9 |
| tex | 6460/4292 | 6482/4293 | +22/+1 |
| output | 396/567 | 408/573 | +12/+6 |
| 上述不重叠模块合计 | 17122/10571 | 17213/10587 | +91/+16 |

未改一级模块：C05代理front2147/828、setup10892/5055；历史代理fetch586/667、
VRAM387/768、geom1735/1335。未改二级模块沿用C05：rect_walk1201/927、
raster984/491、tex_addr2894/1332，已包含在父模块，不重复计入。
这些是代理，不是物理总量；完整C05 map模块层次见C05 artifacts/resource_hier.txt。
本卡src/estimate.py及上引perf报告给出基线导出和复现命令。

用户已明确预算是预估，应联合评价性能、频率和资源，不以T的20500 LUT预估
机械压缩或中止。整GPU≤45k规格目标未变，仍报告各阶段及模块的实际资源。

## 3. 环境、归属与 IP

复用完成C05的Windows worker。工具
`G:/Program/pango/PDS_2022.2-SP6.1/bin/pds_shell.exe`，
PDS2022.2-SP6.1 build138931，PG2L200H-6 FBB676，6.061ns/165MHz。
新工程 `G:/orca/gpu2-codex-c06/EdRV32-FPGA/gpu2_tile`；新根目录下
`EdRV32-Competition-2026` junction指向worker检出，保留脚本相对路径。
Windows同时最多3个PDS工程，满额等待，不停止他人进程。

仅可提交本卡 `result.md` 与 `artifacts/`。不改RTL、约束、共享脚本、main、
Claude工作区或C01–C05工程/报告；原生工程/IP/全量报告保留Windows本地。

从 `G:/orca/p173/EdRV32-FPGA/gpu2_tile/ipcore/<IP>/<IP>.idf` 复制五种配置：
`ip_lutram_gpu2_tile_16x32`、`ip_lutram_gpu2_tile_32x32`、
`ip_lutram_gpu2_tile_64x32`、`ip_ram_gpu2_sdp36`、`ip_rom_gpu2_tile_p18`。
沿用 `fpga/ip/` 创建说明及C05原配置，不改IP参数。ROM复制仓库
`fpga/ip/gpu_recip_p18.dat`，INIT_FORMAT=HEX、INIT_FILE=gpu_recip_p18.dat。
APM沿用原语。IDF确实缺失时直接报告，不创建替代。

## 4. Windows Codex 执行步骤

以下均已授权命令行执行，无需逐步GUI确认。

1. 完整阅读CLAUDE和本卡，fetch指定下发提交，创建结果分支，记录HEAD、工具与并发。
2. 创建工程/junction，复制五种IDF及ROM数据；写入工程 `run_tile.tcl`：

   ```tcl
   set edrv32_probe_top edrv32_fpga_probe_gpu2_tile_top
   set edrv32_project_dir {G:/orca/gpu2-codex-c06/EdRV32-FPGA/gpu2_tile}
   set edrv32_ips {ip_lutram_gpu2_tile_16x32 ip_lutram_gpu2_tile_32x32 ip_lutram_gpu2_tile_64x32 ip_ram_gpu2_sdp36 ip_rom_gpu2_tile_p18}
   source {G:/orca/gpu2-codex-c06/EdRV32-Competition-2026/fpga/scripts/flow_probe_gpu2.tcl}
   ```

3. 在新工程cwd执行并保存run_tile.log：

   ```powershell
   & 'G:/Program/pango/PDS_2022.2-SP6.1/bin/pds_shell.exe' -file run_tile.tcl -work_dir G:/orca/gpu2-codex-c06/EdRV32-FPGA/gpu2_tile -project_name gpu2_tile
   ```

   固定IP生成→compile→ADS→dev_map→PNR→report_timing。脚本保持
   `dc_duplication FALSE`及其余参数，不生成bitstream。失败报告阶段和原文，
   不改设置/RTL，不重跑、不另启候选。
4. 使用C05已完成的原生.rtr/.dmr/.prr提取方法，生成下列精简产物。
   不因报告较大略过家族分析，不另跑PDS。可参考卡115原提取脚本
   `origin/win/20261129-115-cpu2-core-probes:tasks/win/20261129-115-cpu2-core-probes/artifacts/tools/extract.py`，
   不沿用CPU专用路径或结论。
5. 填写result.md，提交并推送 `win/20261203-c06-gpu2-codex-readaddr`，回报commit。

## 5. 产物与通过判据

- slow/fast setup/hold汇总、负端点数、原生Estimated Frequency；最差200条setup
  简表、最差20条逐级明细、20条hold。
- map总量/层次、post-PNR LUT/FF、RAM/APM/DRM及CLMA/CLMS；对比C05和C03-B。
  层次包含所有一级模块，以及setup/norm48、shade/rect_walk/raster/persp/LOD、
  tex/addr/tags/data/filter；父子不能重复相加。
- Slow前2000条全部按目的模块/寄存器族分组，列计数、最差slack、级数范围、
  逻辑/布线分量及skew，包含正裕量家族。未出现的仅写窗口内未取得。
- 本轮重点分别选实际最差路径：tex末pass/ready→shade坐标RAM RADDR；
  shade job RAM RADDR；output payload RAM RADDR；三个后继指针自身反馈；
  tex f_last装载与更新；tex advance至各级CE。若不同条件起点的路径都出现，
  分别列出，以免用一条新的最差路径掩盖同族其他逻辑来源。
- 同时保留C05近临界族：setup/u_plus/s1_q、front→p1_ep、tex tag reserved、
  rect front span、tex level_mask及fill数据分发；列范围内的最差路径供整体评估。
- 精确非时钟/复位网的fanout、net delay、sink族及示例，关注advance、q_row、
  plane_addr、三个RAM读地址及后继指针。不同位不相加，map和route口径分开。
  原生未列出的位明确说明，不把无下标别名强行解释为某一位。
- 原生拥塞记录的位置和实际数值，缺失明确说明；不得只凭长布线断言拥塞。
- 实际命令、各阶段耗时、原生报告路径。对比只读取已完成C05/C03-B结果，
  不等待或启动C03-D，不恢复C04复制组合实验。

流程完成与165MHz通过分开，是否采用由协调者联合评价功能、周期、资源和
路径族。worker不因为某条路径或预估预算自动启动修改或第二次测量。

## 6. result.md 模板

输入HEAD与RTL提交 → 工具/器件/约束/命令/IP → 四角时序/频率 → map和PNR资源
及C05/C03-B比较 → 完整路径族与本轮控制/读地址重点 → 扇出/拥塞证据与范围 →
耗时/原生位置 → 流程结论、165MHz是否通过、缺失项。
