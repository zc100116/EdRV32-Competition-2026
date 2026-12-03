# C05：完整 T 流水分段与共享选择结构测量

## 1. 目标

对完整 C05 候选只运行一次固定 PDS 流程，同时评价资源和整 T 时序路径族。
与完整矩形 C03-B 比较，不逐个负端点派卡、不扫描复制开关。

## 2. 输入、结构和验证

- 被测 RTL：`14081c66c`。从包含本卡的 `zc100116/gpu2-codex` 下发提交创建
  `win/20261203-c05-gpu2-codex-pipeline`，记录完整 HEAD；下发提交只增加任务/状态文档。
- 规格：GPU v2 v0.44 §§2.6/2.7/2.8/2.11/7；设计：
  `docs/design/2026-12-03-gpu2-codex-joint-optimization.md` C05节；验证：
  `docs/testplan/gpu2-codex-timing-testplan.md`；功能/代理证据：
  `docs/reports/2026-12-03-perf-gpu2-codex-c05.md`。
- 四处结构变化一起测：纹理 A1p 分开 offset 与 wrap/clamp；矩形 pair 槽隔离
  坐标→mask→握手反馈；front 共用三个顶点的 lane 选择再按 flat/swap 分发；
  raster 在装载时形成 sx+sy，覆盖运算并行。保留 C04 norm48 化简，移除 C04
  的13项 syn_maxfan 提示，使用原固定 `dc_duplication FALSE`，不调整其他设置。
- 轴6000组、纹理4000请求、矩形walk20例和两种在途flush均通过；最终完整
  三角形package三个变体及独立矩形8880像素通过。三角形1792对单/双纹理
  3584/7168拍，矩形NEAREST/LINEAR1792/3584拍。矩形包总周期9281→9327
  （+0.50%），暖cache首片元140→143/142；三角形总周期只增加2–4拍。
  本地整T严格lint和改动RTL风格零告警，独立静态评审无发现。

sim-vm Yosys0.67+94，完整业务源+固定RAM/APM blackbox，LUT6配对代理：

| 一级模块 | C03-B LUT/FF | C05 LUT/FF | 增量 |
|---|---:|---:|---:|
| front（含rect） | 2139/820 | 2147/828 | +8/+8 |
| shade | 10211/5365 | 10265/5712 | +54/+347 |
| tex | 6534/4098 | 6472/4292 | −62/+194 |
| setup_attr | 10844/5054 | 10892/5055 | +48/+1 |
| 上述合计，不重复计子块 | 29728/15337 | 29776/15887 | +48/+550 |

变化的二级模块：rect_walk1122/649→1201/927，raster907/422→984/491，
tex_addr2935/1138→2894/1332；已计入父模块。未改一级模块历史代理量级：
fetch586/667、VRAM387/768、geom1735/1335、output398/567。
RAM/APM实例数不增，代理不计blackbox内部资源，不把上述求和冒充物理T总量。
本卡 `src/estimate.py` 在sim-vm的完整Git检出中可复现配对估算。

用户明确资源预算是预估，要与时序和性能联合评价；允许内部切拍和有依据的分组驱动。
以上数据及C03-B实际27662 LUT/23851 FF作为比较依据，不因T超过20500预估中止。
该用户指令优先于CLAUDE§10.3旧派卡预算限制；整GPU≤45k规格目标未变。

## 3. 环境和归属

复用已完成 C04 的 Windows worker，切到本卡结果分支。工具
`G:/Program/pango/PDS_2022.2-SP6.1/bin/pds_shell.exe`，PDS2022.2-SP6.1 build138931，
PG2L200H-6 FBB676，6.061ns（165MHz）探针，不生成bitstream。

新工程：`G:/orca/gpu2-codex-c05/EdRV32-FPGA/gpu2_tile`。
新根目录下 `EdRV32-Competition-2026` junction 指向该worker检出，确保脚本
相对路径有效。不改C01–C04工程/报告、Claude工作区、main、共享RTL或约束。
全Windows最多3个PDS工程，满额等待已有任务完成，不停止他人的进程。

允许提交仅本卡 `result.md` 和 `artifacts/`。原生工程/IP/完整报告留新工程。

## 4. IP

从 `G:/orca/p173/EdRV32-FPGA/gpu2_tile/ipcore/<IP>/<IP>.idf` 复制已确认配置：
`ip_lutram_gpu2_tile_16x32`、`ip_lutram_gpu2_tile_32x32`、
`ip_lutram_gpu2_tile_64x32`、`ip_ram_gpu2_sdp36`、`ip_rom_gpu2_tile_p18`。
原配置来源/创建说明沿用C01/C03，不改参数。注意 `.idf` 位于各IP子目录中。
将仓库 `fpga/ip/gpu_recip_p18.dat` 放到ROM目录，INIT_FORMAT=HEX、
INIT_FILE=gpu_recip_p18.dat。APM沿用原语。配置确实缺失时直接报告，不伪造替代。

## 5. Windows Codex 执行步骤

全部已授权由worker命令行执行，不需要用户逐步GUI确认。

1. 完整读CLAUDE、本卡，fetch下发提交并创建本卡结果分支，记录HEAD、工具、并发占用。
2. 创建新工程和junction，复制五种IDF及ROM初始化数据。
3. 工程内生成 `run_tile.tcl`：

   ```tcl
   set edrv32_probe_top edrv32_fpga_probe_gpu2_tile_top
   set edrv32_project_dir {G:/orca/gpu2-codex-c05/EdRV32-FPGA/gpu2_tile}
   set edrv32_ips {ip_lutram_gpu2_tile_16x32 ip_lutram_gpu2_tile_32x32 ip_lutram_gpu2_tile_64x32 ip_ram_gpu2_sdp36 ip_rom_gpu2_tile_p18}
   source {G:/orca/gpu2-codex-c05/EdRV32-Competition-2026/fpga/scripts/flow_probe_gpu2.tcl}
   ```

4. 工程cwd执行：

   ```powershell
   & 'G:/Program/pango/PDS_2022.2-SP6.1/bin/pds_shell.exe' -file run_tile.tcl -work_dir G:/orca/gpu2-codex-c05/EdRV32-FPGA/gpu2_tile -project_name gpu2_tile
   ```

   保存输出到工程run_tile.log。执行IP生成→compile→ADS→map→PNR→report_timing。
   只用固定脚本，失败明确报告阶段/原文，不改RTL/IP/参数或自动重试。
5. 用已经在C04使用过的提取方法，从现有native .rtr/.dmr/.prr提取§6产物，
   不因文件较大而略过家族分析，不另跑PDS。卡115原提取工具亦可参考：
   `origin/win/20261129-115-cpu2-core-probes:tasks/win/20261129-115-cpu2-core-probes/artifacts/tools/extract.py`，
   不沿用CPU专用结论或硬编码路径。
6. 填result.md，提交并推送 `win/20261203-c05-gpu2-codex-pipeline`，回报commit。

## 6. 必需产物与通过判据

- 四角slow/fast setup/hold WNS/TNS/WHS/THS、负端点数、原生Estimated Frequency。
- 最差200条setup一行一条；最差20条setup逐级明细、20条hold。
- map总资源和层次资源、post-PNR LUT/FF、分布RAM/APM/DRM、CLMA/CLMS。
  层次至少区分front aggregate与精确rect front、shade aggregate与rect_walk/raster/
  persp/LOD、setup及norm48、texture及addr/tags/data/filter；不能把父子数重复相加。
- 全部Slow前2000条按目的模块/寄存器族分组，报告计数、最差裕量、级数范围、
  逻辑/布线分量和skew。包含正裕量族；未进入窗口明确写未进入，不能写成无问题。
- 单列本轮结构的前后路径：tex A0→A1、A1→A1p、A1p→A2/APM；rect坐标→pair
  mask/valid与pair/ready→step/CE、rect→tex；front lane/vertex selector及VRAM→
  setup p1_ep；raster sum_xy/cur_e→mask；setup norm48/乘积合成；shade/VRAM/fill
  共享控制分发。每族选择实际最差路径，给起终点、slack、级数和逻辑/布线分量。
- 对数据控制网按精确网/位统计fanout/net delay，排除时钟和复位。关注front
  lane_sel/vertex_sel、纹理各级控制、pair_valid/step、q_row/plane_addr等；同名
  家族不能把不同位的扇出相加成一条网。若有路由拥塞图/摘要，给原生位置和数据；
  缺失则说明，不能仅凭长布线宣称拥塞。
- 阶段耗时、实际命令、原始报告路径。以C03-B为同条件主对照，C04只作历史列，
  不等待/补跑C03-D，不发起第二轮。

测量流程完成与165MHz通过分开。是否采用由功能、周期、资源和路径族结果联合
决定；worker只报告事实，不因用户预估预算或某条负路径自行启动修改/实验。

## 7. result.md 模板

输入HEAD与实测RTL → 工具/器件/约束/命令/IP → 四角时序和原生频率 → map与
PNR资源及相对C03-B差值 → 本轮结构各路径族/高扇出/拥塞证据范围 → 耗时与
原生报告位置 → 流程是否完成、165MHz是否通过、尚未取得的项目。
