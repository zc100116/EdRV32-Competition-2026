# C08：插值共享及限定tag存储的联合物理测量

## 1. 目标

执行一次固定完整T流程，与C07同时比较性能不变条件下的资源、时序及拥塞。
不扫描参数，不运行单项或复制开关变体；资源预算为估算，不是停止测量的门禁。

## 2. 输入和已完成验证

被测RTL `0a61e7fe4`（A共享插值加法器+C四个tag bank使用现有SDP36）。从协调者
消息给出的完整下发HEAD创建 `win/20261203-c08-gpu2-codex-area`，记录完整HEAD。
B尾零计数实验没有纳入，width1没有纳入。规格gpu-v2-spec v0.44 §§2.6/2.7/2.8/
2.11/7；设计 `docs/design/2026-12-03-gpu2-codex-c08-area.md`，验证
`docs/testplan/gpu2-codex-c08-testplan.md`，证据见
`docs/reports/2026-12-03-resource-gpu2-codex-c08.md`。

12个原位宽插值平面各共享一个组更新/像素步进加法器，寄存器/使能/流水不变。
四个256x32 tag bank各用一个现有1024x36 SDP36，启用读一拍/同址old-data不变，
调用方转发不改。其他存储不迁移；全T DRM预计18→22，APM47不变。

本地完整T严格lint/改动RTL风格通过。A单项原triangle三变体、rect RC06–08
全部字段和周期与C07一致；C单项RAM契约22cycles/16checks及tex4000requests/
3963results/10164cycles/1326misses/2383beats通过。组合回归数据见上述测量报告，
协调者完成组合回归后才下发本卡，不要求Windows重跑Linux验证。

同轮sim-vm Yosys0.67+94配对父模块代理（存储/APM黑盒不计内部LUT/FF）：

| 一级模块 | C07 LUT6/FF | C08 LUT6/FF | 增量 |
|---|---:|---:|---:|
| shade | 10305/5717 | 9600/5717 | −705/0 |
| tex | 6482/4293 | 6328/4293 | −154/0 |
| setup_attr，未改 | 10861/5055 | 10861/5055 | 0/0 |
| front，未改 | 2147/828 | 2147/828 | 0/0 |
| output，未改 | 396/567 | 396/567 | 0/0 |
| fetch，未改 | 586/667 | 586/667 | 0/0 |
| VRAM，未改 | 387/768 | 387/768 | 0/0 |
| geom，未改 | 1735/1335 | 1735/1335 | 0/0 |

两个改动父模块彼此无实例包含，配对时只改其内部RTL；本轮结果可用于此组合，
不重复相同子树综合。未改代理沿用C07卡及引用的C05证据；二级rect_walk1201/927、
raster984/491、tex_addr2894/1332已含于父模块，不重复相加。没有超过5k LUT而
未单列估算的二级模块。shade RAM16x32×69、32x32×2、ROM×1/APM×4不变；tex
64x32宏35→19、SDP36宏16→20、APM×18不变。不得把−859周边LUT6直接称为物理
净收益，也不得把C07四个tag子模块644LUT/504FF再叠加为预测净收益。

C07原生基线RTL4f593b861，map探针27660LUT/24399FF，T本体27516/22991，
PNR31414/24399、分布RAM2882/APM47/DRM18；CLMA8047/CLMS2608个单元。
Slow setup +0.128/0ns，hold+0.121/0；Fast setup+2.484/0、hold+0.099/0；
Estimated Frequency168.5488MHz。原报告在C07任务目录及Windows独立工程。
原20500LUT预算与实际27516的差异已向用户报告并获授权继续联合优化。

## 3. 环境、归属和IP

复用保留的Windows worker。PDS2022.2-SP6.1 build138931，
`G:/Program/pango/PDS_2022.2-SP6.1/bin/pds_shell.exe`，
PG2L200H-6 FBB676，6.061ns/165MHz。新工程：
`G:/orca/gpu2-codex-c08/EdRV32-FPGA/gpu2_tile`，同根
`EdRV32-Competition-2026` junction指向worker检出。
Windows全局最多3个PDS工程；检查现有占用，满额等待，不停止他人进程。
只提交本卡result.md/artifacts；不修改RTL、脚本、约束、IP配置、main或旧工程。

复制原配置 `G:/orca/p173/EdRV32-FPGA/gpu2_tile/ipcore/<IP>/<IP>.idf`：
ip_lutram_gpu2_tile_16x32、ip_lutram_gpu2_tile_32x32、ip_lutram_gpu2_tile_64x32、
ip_ram_gpu2_sdp36、ip_rom_gpu2_tile_p18。配置在子目录中，不能只查ipcore顶层。
引用fpga/ip对应创建说明；ROM复制fpga/ip/gpu_recip_p18.dat，INIT_FORMAT=HEX、
INIT_FILE=gpu_recip_p18.dat。APM用原语，新增tag复用现有SDP36，无新增IP种类。
缺失配置直接报告，不替换。工程、IP、原始报告留Windows，不入库。

## 4. Windows Codex命令行步骤

以下均已授权命令行执行，不需要逐步GUI确认。

1. 完整读CLAUDE.md和本卡，fetch下发HEAD，建立结果分支，记录HEAD/工具/并发。
2. 准备新工程、junction、五种IP及run_tile.tcl：

   ```tcl
   set edrv32_probe_top edrv32_fpga_probe_gpu2_tile_top
   set edrv32_project_dir {G:/orca/gpu2-codex-c08/EdRV32-FPGA/gpu2_tile}
   set edrv32_ips {ip_lutram_gpu2_tile_16x32 ip_lutram_gpu2_tile_32x32 ip_lutram_gpu2_tile_64x32 ip_ram_gpu2_sdp36 ip_rom_gpu2_tile_p18}
   source {G:/orca/gpu2-codex-c08/EdRV32-Competition-2026/fpga/scripts/flow_probe_gpu2.tcl}
   ```

3. 工程cwd执行，保存run_tile.log：

   ```powershell
   & 'G:/Program/pango/PDS_2022.2-SP6.1/bin/pds_shell.exe' -file run_tile.tcl -work_dir G:/orca/gpu2-codex-c08/EdRV32-FPGA/gpu2_tile -project_name gpu2_tile
   ```

   IP→compile→synthesize→dev_map→PNR→report_timing，固定命令保持：

   ```tcl
   pnr -plc_decongestion 4 -slack_weight 10 -pin_cost_increasing_speed 600 -logic_optimize_lut6d_combing_strategy 0 -dc_duplication FALSE -dump_router_congestion_plot TRUE -report_timing -generate_bitstream FALSE
   report_timing -force_to_run -delay_type min_max -max_path 2000 -nworst 1 -input_pins TRUE
   ```

4. 复用自己C07成功的原生报告提取方法。失败直接报告阶段和原文，不修改/自动重跑。
   完成PNR后只提取现有报告，不能因top-2000缺某族而新跑变体或声称该族不存在。
5. 提交result.md/artifacts，推送本卡win分支；worker_done写commit及关键结果。

## 5. 必交产物和判据

- 四角setup/hold WNS/TNS、负端点数、Estimated Frequency、route slack。
  setup最差200条一行一条、20条逐级详情、20条hold；阶段命令、耗时和原生位置。
- map探针与T本体资源、PNR LUT/FF及CLMA/CLMS（分别给单元数量与LUT/FF），
  分布RAM/APM/DRM；按相同口径对比C07。probe包装单列，不把map→PNR差值全
  归因于复制或probe。一级层次全列，二级列setup子块、shade raster/rect_walk/
  persp/LOD、tex addr/tags/data/filter及四个tag bank，不把父子相加。
- 全部Slow setup top-2000按目的模块/寄存器族分组：数量、最差slack、级数、
  逻辑/布线分量和skew，包含正裕量。所有“未出现”结论明确限于该报告窗口。
- C08重点：fixed/texture各平面的b/r/out D与CE分开，op/s_r/q_row到共享加法器，
  start/gx/gy/held-base到结果；四个tag bank的DRM读/写地址、使能、数据输入，
  DRM输出到tag比较/hit/reserved/forwarding。逐族摘取窗口内最差，不用泛路径代替。
- 同时保留C07近临界族：front/VRAM→setup p1_ep/p1_er、公共指数/q1_shift，
  plane RAM地址、shade插值CE、texture advance/ready→坐标RAM、rect walk及job/
  output读地址。检查路径族裕量变化，不只列新的最差单端点。
- 精确非时钟/复位网fanout/net delay/sink族：op/s_r/q_row、plane_addr、lane_sel、
  tex advance、tag读写控制。区分map和route口径，不能把多位总线当成一个位。
- 原生拥塞读数/产物位置，比较C07同口径指标；可取得的DRM放置与相关布线证据。
  找不到的写未取得，不能只凭长网延迟判断拥塞，更不能宣称+4DRM必然无影响。

流程完成与165MHz通过分开报告；协调者依据组合性能、资源、路径族、拥塞共同
决定采用。本卡没有授权下一轮、全局复制开关扫描或任何RTL修改。

## 6. result.md模板

输入HEAD/RTL → 工具/器件/约束/命令/IP → 四角时序/频率 → map/PNR/层次资源及
C07差值 → top-2000族/插值与tag重点/扇出/DRM和拥塞 → 阶段耗时及原生位置 →
流程完成、165MHz是否通过、证据范围与缺失项。
