# C07：指数与共享平面读地址结构测量

## 1. 目标

只运行一次完整T固定PDS流程，联合评价C07功能不变的指数/读地址结构的资源与
时序；C05为采用基线，C06提供局部结构比较，不扫描参数或复制开关。

## 2. 输入、结构与验证

- 被测RTL：`4f593b861`；从协调者给出的下发HEAD创建
  `win/20261203-c07-gpu2-codex-exponents`，记录完整HEAD。
- 规格GPU v2 v0.44 §§2.6/2.7/2.8/2.11/7；设计为
  `docs/design/2026-12-03-gpu2-codex-joint-optimization.md` C07节；
  验证CN02/03/04/08及 `docs/reports/2026-12-03-perf-gpu2-codex-c07.md`。
- 保留C06末pass/坐标后继6位，撤回job/output后继10位；setup subnormal直接
  形成偏置指数、末端公共指数使用并行比较和单次移位量相减；shade plane RAM
  预读下一slot，地址不再依赖当拍握手。没有新增级、RAM/APM、容量或端口。
  front RTL不改，不改变PDS复制设置。
- 严格整T lint和改动RTL风格零告警，独立评审ctx_c0c54b369eb2无发现。
  setup单元3000图元/13354属性（含24组subnormal边界）通过；三角形三个变体
  总周期24242/14295/14295、首片元268；矩形8880像素/9327拍，稳态1792对
  NEAREST1792拍、LINEAR3584拍及暖cache首片元143/142，全部与C05一致。

sim-vm Yosys0.67+94同轮配对LUT6代理，RAM/APM固定blackbox：

| 一级模块 | C05 LUT/FF | C07 LUT/FF | 增量 |
|---|---:|---:|---:|
| shade | 10266/5712 | 10305/5717 | +39/+5 |
| tex | 6460/4292 | 6482/4293 | +22/+1 |
| setup_attr | 10892/5055 | 10861/5055 | −31/0 |
| 上述不重叠合计 | 27618/15059 | 27648/15065 | +30/+6 |

未改一级模块代理：front2147/828、output396/567、fetch586/667、VRAM387/768、
geom1735/1335。未改二级rect_walk1201/927、raster984/491、tex_addr2894/1332
沿用C05，已包含父模块。全层次物理基线见C05/C06的resource_hier.txt。
上述估算不含blackbox内部资源，不冒充完整T物理利用率；复现命令见上引perf报告
及本卡src/estimate.py。功能及资源证据均已齐备。

C05主基线RTL14081c66c：Slow −0.027/−0.027ns，1负端点；map27153/24393、
PNR30916/24393 LUT/FF。C06 RTLf54a1f8f8：Slow −0.104/−0.115ns，2负端点；
map27417/24409、PNR31206/24409。两者RAM/APM均2882分布RAM/47APM/18DRM。
用户要求预算作为预估、联合评价周期/时序/资源；不因T的20500 LUT预估中止，
整GPU≤45k规格目标未变。

## 3. 环境、归属和 IP

复用C06 Windows worker，工具
`G:/Program/pango/PDS_2022.2-SP6.1/bin/pds_shell.exe`，
PDS2022.2-SP6.1 build138931，PG2L200H-6 FBB676，6.061ns/165MHz。
新工程 `G:/orca/gpu2-codex-c07/EdRV32-FPGA/gpu2_tile`；同根目录下
`EdRV32-Competition-2026` junction指向worker检出。Windows最多3个PDS工程，
满额等待，不停止他人进程。仅可提交本卡result.md与artifacts；不改RTL、共享
脚本/约束/IP配置、main、Claude文件或旧工程/报告。原生工程/IP/报告留Windows。

复制 `G:/orca/p173/EdRV32-FPGA/gpu2_tile/ipcore/<IP>/<IP>.idf` 原配置：
`ip_lutram_gpu2_tile_16x32`、`ip_lutram_gpu2_tile_32x32`、
`ip_lutram_gpu2_tile_64x32`、`ip_ram_gpu2_sdp36`、`ip_rom_gpu2_tile_p18`。
沿用fpga/ip创建说明；ROM复制仓库fpga/ip/gpu_recip_p18.dat，
INIT_FORMAT=HEX、INIT_FILE=gpu_recip_p18.dat。APM用原语；配置缺失直接报告。

## 4. Windows Codex 命令行步骤

以下全部已授权命令行执行，无需逐步GUI确认。

1. 读CLAUDE及本卡，fetch下发提交，创建结果分支并记录HEAD、工具、并发。
2. 准备新工程/junction和五种IP，写工程run_tile.tcl：

   ```tcl
   set edrv32_probe_top edrv32_fpga_probe_gpu2_tile_top
   set edrv32_project_dir {G:/orca/gpu2-codex-c07/EdRV32-FPGA/gpu2_tile}
   set edrv32_ips {ip_lutram_gpu2_tile_16x32 ip_lutram_gpu2_tile_32x32 ip_lutram_gpu2_tile_64x32 ip_ram_gpu2_sdp36 ip_rom_gpu2_tile_p18}
   source {G:/orca/gpu2-codex-c07/EdRV32-Competition-2026/fpga/scripts/flow_probe_gpu2.tcl}
   ```

3. 工程cwd执行并保存run_tile.log：

   ```powershell
   & 'G:/Program/pango/PDS_2022.2-SP6.1/bin/pds_shell.exe' -file run_tile.tcl -work_dir G:/orca/gpu2-codex-c07/EdRV32-FPGA/gpu2_tile -project_name gpu2_tile
   ```

   固定IP→compile→ADS→dev_map→PNR→report_timing，dc_duplication FALSE及
   其余参数不变，不生成bitstream。失败报告阶段/原文，不修改或自动重跑。
4. 复用C06提取方法，收集下列产物；不因报告较大而略过整族分析，不另跑PDS。
5. 提交本卡result/artifacts并推送结果分支，worker_done给准确commit/关键数字。

## 5. 产物和判据

- slow/fast setup/hold汇总、负端点数、原生频率；setup最差200条简表、20条
  逐级明细、20条hold；实际命令/阶段耗时/完整原生报告位置。
- map总量及层次、PNR LUT/FF、分布RAM/APM/DRM、CLMA/CLMS；对比C05/C06。
  层次覆盖所有一级模块，以及setup/norm48、shade/rect_walk/raster/persp/LOD、
  tex/addr/tags/data/filter。不把父子相加，不将未改模块映射差值强行归因于新RTL。
- 全部Slow前2000条按目的模块/寄存器族分组，计数、最差slack、级数、逻辑/布线
  分量、skew，包含正裕量。窗口内没有的明确写未取得，不声称无时序问题。
- 单列本轮整族路径：front/VRAM→setup p1_ep/p1_er/p1_mag；p1→p2_shift；
  setup各字段→common指数/q1_shift；shade plane_next/地址→各plane RAM RADDR；
  shade proceed/upd/q_row→插值CE；tex ready→shade坐标RAM；job/output RAM地址。
  各族取实际最差路径，区分不同来源和端点，检查是否只是最差路径转移。
- 同时保留rect pair CE/valid、texture advance→各级CE、setup其他近临界族。
  给精确非时钟/复位网的fanout、net delay及sink族：lane_sel、plane_addr、q_row、
  advance及读地址。map/route口径分开，无位下标别名不能强行认作某位，不合计多位。
- 原生拥塞产物路径与读数；不能仅凭高扇出或长布线归因拥塞。

测量完成与165MHz通过分开；协调者联合功能、周期、资源和路径族决定采用。
只执行本次固定测量，不启动C03-D/C04变体，不根据单个端点自行修改或再跑。

## 6. result.md 模板

输入HEAD/RTL → 工具/器件/约束/命令/IP → 四角时序/频率 → map/PNR资源及
C05/C06差值 → 所有路径族/本轮重点/扇出与拥塞范围 → 耗时与原生位置 →
流程完成情况、165MHz是否通过、缺失项。
