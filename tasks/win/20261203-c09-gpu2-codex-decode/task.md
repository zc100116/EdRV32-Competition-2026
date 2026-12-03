# C09：插值预译码与front/setup重排联合物理测量

## 1. 目标

执行一次固定完整T流程，与C07/C08同时比较资源、整族时序、扇出和拥塞。
吞吐及首延迟保持原值；不扫描参数、不运行复制开关变体，不增加DRM。
资源预算为估算，依用户要求整体权衡，不作为停止本轮测量的门禁。

## 2. 输入与Linux证据

被测RTL为完整提交 `1c1cb9f1890096b55a5fc55c00cdce70cb6a9bd4`。
从协调者消息给出的完整下发HEAD建立 `win/20261203-c09-gpu2-codex-decode`，
该HEAD只在上述RTL提交后补充任务与证据文档。记录实际完整HEAD。
规格gpu-v2-spec v0.44 §§2.6/2.7/2.8/2.11/7；结构与验证依据：

- `docs/design/2026-12-03-gpu2-codex-c09-control.md`
- `docs/testplan/gpu2-codex-c09-testplan.md`
- `docs/reports/2026-12-03-resource-gpu2-codex-c09.md`

A是七位单份插值预译码，删除旧q_first后净声明+6FF，数据使能/寄存器/周期不变。
B保留三个物理FP32译码，顶点选择移到p1后；mapping与raw同沿，局部signed9及
三并行common比较，ordered_er先选择再减common，原输出边沿保持。
沿用C08四个tag DRM，全T预计47APM/22DRM；没有width1和旧fixed_conv尾零实验。

A、B各自原triangle/rect全部字段与C07周期保持，B追加mapping测试后3048图元/
13450属性通过，原3000/13354字段保持。组合1c1cb9f18严格整T lint/风格已通过，
组合回归各1PASS/0FAIL且全部规定周期不变，交叉评审无具体缺陷发现，证据见上述
报告；Windows不重复Linux验证。

sim-vm Yosys0.67+94父模块周边代理（RAM/APM黑盒不计内部资源）：

| 一级模块 | C08 LUT6/所有FF | C09 LUT6/所有FF | 差值 |
|---|---:|---:|---:|
| shade | 9554/5717 | 8455/5723 | −1099/+6 |
| front | 2147/828 | 2090/819 | −57/−9 |
| setup_attr | 10861/5055 | 11032/5057 | +171/+2 |
| tex，未改 | 6328/4293 | 6328/4293 | 0/0 |
| output，未改 | 396/567 | 396/567 | 0/0 |
| fetch，未改 | 586/667 | 586/667 | 0/0 |
| VRAM，未改 | 387/768 | 387/768 | 0/0 |
| geom，未改 | 1735/1335 | 1735/1335 | 0/0 |

A输入cc67ee7661、提交210199f96；B输入28d284a84、提交b2434c9ac。
未改模块沿用C08/C07卡及所引C05估算；二级rect_walk1201/927、raster984/491、
tex_addr2894/1332已含于父模块，不重复相加。没有遗漏预计超过5k LUT的二级模块。
shade RAM16x32×69、RAM32x32×2、ROM×1/APM×4不变；front/setup共18APM和
5个RAM黑盒不变。C09不进一步迁移存储。

三块代理净−985LUT6/−1FF只作结构估算：A同轮基线9554比历史9600少46，原因
未定位，不能用历史基线重算收益；B front/setup接口发生变化，独立setup输入未
约束真实front one-hot/flat关系，父模块之和不等于整T flatten净增量。
原始脚本存于本卡src，复现准备和命令见测量报告；不要求Windows运行Yosys。
原20500LUT目标与实际差异已向用户报告，用户要求基于实际资源/时序联合优化。

| 原生基线 | C07 | C08 |
|---|---:|---:|
| RTL | 4f593b861 | 0a61e7fe4 |
| map探针LUT/FF | 27660/24399 | 27271/23903 |
| map T本体LUT/FF | 27516/22991 | 27127/22495 |
| post-PNR LUT/FF | 31414/24399 | 31144/23903 |
| 分布RAM/APM/DRM | 2882/47/18 | 2386/47/22 |
| Slow setup WNS/TNS ns | +0.128/0 | −0.106/−0.106 |
| Estimated Frequency MHz | 168.5488 | 162.1534 |

C07仍为通过165MHz的基线；C08未采用。不能把map到PNR差值全归因于探针或复制。

## 3. 环境、IP与归属

复用保留的Windows worker，PDS2022.2-SP6.1 build138931，器件PG2L200H-6 FBB676，
6.061ns/165MHz，工具 `G:/Program/pango/PDS_2022.2-SP6.1/bin/pds_shell.exe`。
新工程 `G:/orca/gpu2-codex-c09/EdRV32-FPGA/gpu2_tile`；同根
`EdRV32-Competition-2026` junction指向worker检出。全局最多3个PDS工程，满额
等待，不停止他人进程。仅修改/提交本卡result.md及artifacts，不改RTL/脚本/约束/
IP配置/main/旧工程，不运行其他候选。

复制既有配置 `G:/orca/p173/EdRV32-FPGA/gpu2_tile/ipcore/<IP>/<IP>.idf`：
ip_lutram_gpu2_tile_16x32、ip_lutram_gpu2_tile_32x32、ip_lutram_gpu2_tile_64x32、
ip_ram_gpu2_sdp36、ip_rom_gpu2_tile_p18。配置在子目录；缺失直接报告，不替换。
创建说明见fpga/ip下对应文档；ROM用fpga/ip/gpu_recip_p18.dat，INIT_FORMAT=HEX、
INIT_FILE=gpu_recip_p18.dat。APM为原语，工程/IP/完整原始报告留Windows，不入库。

## 4. Windows Codex命令行步骤

以下命令行流程已授权，无需逐步GUI确认。

1. 完整阅读CLAUDE和本卡，fetch下发HEAD，建立结果分支，记录工具/HEAD/并发。
2. 准备独立工程、junction、上述IP与run_tile.tcl：

   ```tcl
   set edrv32_probe_top edrv32_fpga_probe_gpu2_tile_top
   set edrv32_project_dir {G:/orca/gpu2-codex-c09/EdRV32-FPGA/gpu2_tile}
   set edrv32_ips {ip_lutram_gpu2_tile_16x32 ip_lutram_gpu2_tile_32x32 ip_lutram_gpu2_tile_64x32 ip_ram_gpu2_sdp36 ip_rom_gpu2_tile_p18}
   source {G:/orca/gpu2-codex-c09/EdRV32-Competition-2026/fpga/scripts/flow_probe_gpu2.tcl}
   ```

3. 在工程cwd执行并保存run_tile.log：

   ```powershell
   & 'G:/Program/pango/PDS_2022.2-SP6.1/bin/pds_shell.exe' -file run_tile.tcl -work_dir G:/orca/gpu2-codex-c09/EdRV32-FPGA/gpu2_tile -project_name gpu2_tile
   ```

   IP→compile→synthesize→dev_map→PNR→report_timing，固定命令保持：

   ```tcl
   pnr -plc_decongestion 4 -slack_weight 10 -pin_cost_increasing_speed 600 -logic_optimize_lut6d_combing_strategy 0 -dc_duplication FALSE -dump_router_congestion_plot TRUE -report_timing -generate_bitstream FALSE
   report_timing -force_to_run -delay_type min_max -max_path 2000 -nworst 1 -input_pins TRUE
   ```

4. 复用C08成功的报告提取方法。阶段失败报告原文，不擅自改动/重跑；报告窗口中
   缺少某族，明确未取得，不运行新变体，不以其他路径替代或推断该族全部通过。
5. 提交result/artifacts，推送本卡win分支，worker_done给commit及关键数字。

## 5. 产物与判据

- 四角setup/hold WNS/TNS、负端点数、Estimated Frequency和route slack；setup
  最差200条列表、20条逐级详情、hold最差20条；命令/阶段耗时/完整报告位置。
- map探针、T本体、post-PNR资源；CLMA/CLMS分别列单元数量与LUT/FF，列分布RAM/
  APM/DRM/IO/PLL。与C07/C08同口径对照，probe包装单列；一级全部模块，二级
  setup各子块、shade raster/rect_walk/LOD/persp、tex addr/tags/data/filter及
  四个tag bank。shade直接子项与父级剩余资源分开，父子不可重复相加。
- 全部Slow top-2000按目的模块/寄存器族分组，数量、最差裕量、逻辑级数、逻辑/
  routed delay与skew；包含正裕量族。与C08的178族对照，不能只修/报最差端点。
- 插值各平面b/r/out的D/data与CE分别统计；七位rsel/bsel/ysel/double/start/
  row_write/held源到结果/使能，原s_r/q_row/plane_addr残余消费者，T1 held路径。
- front lane/raw到p1 sign/mag/zero/er/ep全部字段；p1 mapping及flat到p2 sign/
  mag/zero/shift、common选择，n_mag/norm48/plus/q1及s_held，检查是否将压力
  迁到stage2或其他族。没有返回的族明确限定为该top-2000窗口未出现。
- 保留plane RAM地址、texture advance/ready到坐标RAM、tag DRM地址/使能与输出
  到hit/reserved/forwarding、rect_walk、job/output读地址族证据。
- 精确非时钟/复位网fanout/net delay/sink族：七位预译码、s_r/q_row、lane_sel/
  mapping、plane_addr、tex advance/tag控制。总线按位，不由物理寄存器名猜逻辑
  网名；找不到写未取得，不编造物理副本保留或负载分区。
- 原生拥塞指标、路由完成情况、DRM相关布线/放置的可得证据，与C07/C08同口径
  比较；不能以长网延迟单独证明拥塞，也不能由DRM数量不变推断布线不受影响。

流程完成与165MHz通过分别报告，协调者依据性能、资源、全路径族、拥塞联合决定
采用；本任务不授权其他轮次、全局复制扫描或RTL修改。

## 6. result.md模板

输入HEAD/RTL → 工具/器件/约束/命令/IP → 四角时序/频率 → map/PNR/层次资源与
C07/C08差值 → 全路径族/重点D与CE/扇出/DRM与拥塞 → 阶段耗时/原生位置 →
流程完成、165MHz是否通过、证据范围及未取得项。
