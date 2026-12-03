# C10：signed算术与tag/背压结构的联合物理测量

## 1. 目标

一次固定完整T测量，同时评估原性能不变条件下的面积、全路径族时序、扇出及布线。
保留22DRM/47APM，不扫描参数、复制开关或单项变体。资源目标是估算，不作停跑门禁。

## 2. 输入和Linux证据

RTL完整提交`cc0faae54b895e520562bc3b1c70458c60c02069`，从协调者下发消息给出的
完整冻结HEAD建立`win/20261203-c10-gpu2-codex-signed`。冻结HEAD只追加本卡/文档，
记录实际完整HEAD。规格gpu-v2-spec v0.44 §§2.6/2.8/2.11/7；依据：

- docs/design/2026-12-03-gpu2-codex-c10-structure.md
- docs/testplan/gpu2-codex-c10-testplan.md
- docs/reports/2026-12-03-resource-gpu2-codex-c10.md

A：forward数据资格miss→needed，valid不改；miss FIFO逻辑push不改，RAM可写
未发布空闲tail；go删除由预留量保证的冗余miss-ready，pass-ready保持。0新增FF/
存储/算术宽度，不改变容量或边沿。B：numerator单向signed68差，plus单signed52
和，两处固定两沿signed N48；nb/nc/gradient/anchor/原语模式及旁路保持。名义
−49声明FF，实际代理−44FF。无width1，无新增DRM或APM。

B提交fd8e2b9c7从含A的冻结02640a5dd实施。整T严格lint/style通过，N10=204/
S10=16、F10=3048图元/13450属性均PASS，原triangle三个变体24242/14295/14295拍、
首268、dense3584/7168；rect8880pixels/9327拍、warm143/142、steady1792/3584保持。
因此该回归已是A+B组合证据，不重复跑相同回归。协调者git对照确认集成代码与该
测试提交rtl/verif/fpga/tools无差异；交叉源码评审ctx_32f844af8535完成，无新增
功能/周期缺陷发现，报告记录已补齐。
Windows不重跑Linux测试。

sim-vm Yosys0.67+94的完整一级父模块周边代理（黑盒内部LUT/FF不计）：

| 一级模块 | 同轮基线LUT6/FF | C10 LUT6/FF | 增量 |
|---|---:|---:|---:|
| setup_attr | 10968/5057 | 10915/5013 | −53/−44 |
| tex | 6312/4293 | 6309/4293 | −3/0 |
| shade，未改 | 8455/5723 | 8455/5723 | 0/0 |
| front，未改 | 2090/819 | 2090/819 | 0/0 |
| output，未改 | 396/567 | 396/567 | 0/0 |
| fetch，未改 | 586/667 | 586/667 | 0/0 |
| VRAM，未改 | 387/768 | 387/768 | 0/0 |
| geom，未改 | 1735/1335 | 1735/1335 | 0/0 |

setup候选fd8e2b9c7，tex候选a07af08c1；两侧分别只替换改动父级源码，基线取
1c1cb9f18。其他估算沿用C09/C08/C07卡引用；二级rect_walk1201/927、raster984/491、
tex_addr2894/1332均含于父级，不重复相加。无遗漏预计超过5k LUT的二级模块。
setup仍18APM/5个RAM32x32黑盒，tex仍19个RAM64x32/20个SDP36/18APM，shade
69个RAM16x32/2个RAM32x32/1ROM/4APM。全T存储容量与C09相同。
setup历史11032与本轮10968差64，tex历史6328与本轮6312差16，未隔离原因；只用
同轮差值，不把历史数相减夸大收益。三处新增编码/XOR成本已在完整父级中计入。
本轮净−56代理LUT6/−44FF不等于PDS收益，不对子块重复分摊。原20500LUT预算差异
已经用户明确要求按实测联合优化，不用其拦截下发。

| 原生基线 | C07 | C09 |
|---|---:|---:|
| RTL | 4f593b861 | 1c1cb9f18 |
| map probe LUT/FF | 27660/24399 | 26673/23904 |
| map T LUT/FF | 27516/22991 | 26529/22496 |
| post-PNR LUT/FF | 31414/24399 | 30588/23904 |
| 分布RAM/APM/DRM | 2882/47/18 | 2386/47/22 |
| Slow setup WNS/TNS ns | +0.128/0 | +0.000/0 |
| Estimated MHz | 168.5488 | 164.9893 |

C09满足6.061ns实际约束且显示零余量；精确165MHz周期仅短约0.394ps，不能将
约束取整差当物理违例，也不证明有精确165MHz余量。C07保留正余量比较基线。

## 3. 环境、IP和归属

复用Windows worker。PDS2022.2-SP6.1 build138931，PG2L200H-6 FBB676，6.061ns，
工具`G:/Program/pango/PDS_2022.2-SP6.1/bin/pds_shell.exe`。
独立工程`G:/orca/gpu2-codex-c10/EdRV32-FPGA/gpu2_tile`，同根
`EdRV32-Competition-2026` junction指向worker检出。全局最多3个PDS，满额等待，
不停止其他任务。只修改/提交本卡result.md和artifacts；不改RTL、脚本、IP配置、
约束、旧工程或main。不生成bitstream。

原IP配置在`G:/orca/p173/EdRV32-FPGA/gpu2_tile/ipcore/<IP>/<IP>.idf`子目录：
ip_lutram_gpu2_tile_16x32、ip_lutram_gpu2_tile_32x32、ip_lutram_gpu2_tile_64x32、
ip_ram_gpu2_sdp36、ip_rom_gpu2_tile_p18。按fpga/ip对应说明复制/生成，缺失直接
报告，不替换。ROM用fpga/ip/gpu_recip_p18.dat，INIT_FORMAT=HEX、INIT_FILE=
gpu_recip_p18.dat；APM仍原语。工程/IP/完整原始报告留本地，不入库。

## 4. Windows Codex操作步骤

全部已授权命令行执行，无逐步GUI确认。

1. 完整阅读CLAUDE和本卡，fetch下发HEAD，建立结果分支，记录HEAD/工具/并发。
2. 准备工程、junction及上述IP。run_tile.tcl：

   ```tcl
   set edrv32_probe_top edrv32_fpga_probe_gpu2_tile_top
   set edrv32_project_dir {G:/orca/gpu2-codex-c10/EdRV32-FPGA/gpu2_tile}
   set edrv32_ips {ip_lutram_gpu2_tile_16x32 ip_lutram_gpu2_tile_32x32 ip_lutram_gpu2_tile_64x32 ip_ram_gpu2_sdp36 ip_rom_gpu2_tile_p18}
   source {G:/orca/gpu2-codex-c10/EdRV32-Competition-2026/fpga/scripts/flow_probe_gpu2.tcl}
   ```

3. 在工程cwd执行并保存run_tile.log：

   ```powershell
   & 'G:/Program/pango/PDS_2022.2-SP6.1/bin/pds_shell.exe' -file run_tile.tcl -work_dir G:/orca/gpu2-codex-c10/EdRV32-FPGA/gpu2_tile -project_name gpu2_tile
   ```

   固定IP→compile→synthesize→dev_map→PNR→report_timing，不修改以下命令：

   ```tcl
   pnr -plc_decongestion 4 -slack_weight 10 -pin_cost_increasing_speed 600 -logic_optimize_lut6d_combing_strategy 0 -dc_duplication FALSE -dump_router_congestion_plot TRUE -report_timing -generate_bitstream FALSE
   report_timing -force_to_run -delay_type min_max -max_path 2000 -nworst 1 -input_pins TRUE
   ```

4. 阶段失败保留原文并报告，不擅自改参数/重试。成功后复用已校正的C09提取方法，
   不因top-2000缺族另跑变体。启动console与最终阶段证据均保留，不静默忽略错误。
5. 提交result/artifacts，推送本卡win分支；worker_done给完整commit及关键数字。

## 5. 产物和判据

- 四角setup/hold、负端点数、Requested/Estimated频率/周期、route slack；setup
  前200列表、前20逐级、hold前20；阶段命令/耗时/原生位置。报告实际约束达成和
  显示余量，不机械将164.9893MHz称为165MHz物理失败。
- map probe/T、post-PNR、CLMA/CLMS各自单元数量及LUT/FF，分布RAM/APM/DRM/
  IO/PLL。一级全部层次及setup/na/nb/nc/offset/plus/u_norm、shade各子块、tex
  tags/addr/data/filter/tag banks；与C09/C07同口径比较，父子不相加，probe单列。
- 所有Slow top-2000按模块/寄存器族分组，count/worst/逻辑级数/logic/route/skew。
  C09共209族；重命名n_mag→n_coeff、plus s2_mag→s2_coeff明确映射，不当作旧族
  消失。正裕量族也保留，所有缺失仅限该窗口，不推断全族裕量。
- setup重点：APM→产品重构→n_coeff所有位及frame；signed N48两实例N1 coeff/
  length/span/sign/exp入路径和N2 round/exp输出，尤其leading/trailing及符号
  分发新族；plus E1 q/r及bypass、E2 coeff、两次使用对齐；nb/nc/gradient/anchor/
  common/q1/量化/s_held保持对照。不只看旧最差n_mag消失。
- tag重点：QB clock-to-output→forward D/CE、miss RAM WE与逻辑write指针、
  tag WEA、reserved D，区分data/control端点。CLKB起点后QB出数是数据launch，
  不误归时钟网。needed→forward CE、leave/ready→空闲tail WE及全局go→advance/
  rect pair/step全族，检查是否只是把压力移到RAM数据或指针。
- 保留front p1/p2、插值D/CE、LOD/persp/texture坐标、plane/job/output读地址。
  每族选窗口内真实最差，不用泛路径替代目标。非时钟/复位网逐位fanout与net
  delay、sink族：新signed符号/length/span、advance/step、forward/miss写控制。
- 直接记录原生拥塞/未布线/overused、完整routed、DRM相关net证据；不以快照数
  或长网延迟单独证明拥塞。新结构hit时增加空闲tail写，未测功耗不声称功耗改善。

流程完成和时序达成分别报告，协调者基于原性能、资源、整族时序与布线共同决定
采用。本卡不授权下一轮PDS、复制扫描或RTL修改。

## 6. result.md模板

输入HEAD/RTL → 环境/约束/IP/固定命令 → 四角/频率/显示余量 → map/PNR/层次资源
及C09/C07差值 → 全族/重点D-CE-WE/扇出/拥塞 → 耗时/原生位置 → 流程结果与限制。
