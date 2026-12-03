# GPU v2 Codex 独立实现计划

日期：2026-12-03。状态：用户已授权开始；卡 173 路径定位和 LOD 恢复验证完成。

最新任务：用户在暂停后授权C08整体资源优化，同时要求避免大量DRM导致拥塞。
当前分支zc100116/gpu2-codex-c08，以9167a9193/C07为基线，独立保存width1在制工作。
设计docs/design/2026-12-03-gpu2-codex-c08-area.md，验证docs/testplan/gpu2-codex-c08-testplan.md。

| C08子任务 | 执行者 | 依赖 | 验收 | 状态 |
|---|---|---|---|---|
| A：每平面共享组/像素步进加法器 | Codex Sol high | 冻结C08结构 | 严格lint、配对代理，原package周期不变 | [x] 76637423f审查通过，集成f4df6bf8f；代理−705 LUT6/FF不变 |
| B：定点转换尾零舍入判定 | Codex Sol high | 冻结C08结构 | B08/B09、严格lint、配对代理 | [x] e48b2300b验证完成；父模块−8 LUT6/+14 FF，本轮不纳入 |
| C：仅四个tag bank替换现有DRM | Codex Sol high | 冻结C08结构 | tex4000、RAM时序、严格lint、+4DRM清单 | [x] 716b037a4审查通过，集成0a61e7fe4；tex周期不变，代理周边−154 LUT6 |
| D：组合候选评审/整包/物理测量 | 协调者/Windows worker | A/B/C产物 | C07同条件性能、资源、时序与拥塞联合比较 | [x] 94fcabac结果集成2879c9615；PNR−270LUT/−496FF、+4DRM，WNS−0.106未过165MHz，未采用 |
| E：插值整族控制/共享结构复核 | 原A Codex Sol high | C08物理证据 | 只读推荐方案，明确信号/寄存器/周期/资源，不跑流程 | [x] ctx_3fa3e67d04d6完成，剩余层次−56LUT；19FF分组提案存在等价合并缺口 |
| E2：预译码分组等价合并复核 | 原A Codex Sol high | E提案及已有PDS文档 | 比较7FF单份/真正不同的消费者控制/局部保留依据，无代码或流程 | [x] 复核完成，撤回19位副本，推荐单份7位；C09-A已冻结 |
| H：C09-A单份7位预译码实现 | 原A Codex Sol high | E2及C09设计/测试冻结 | 原package周期/数值、严格lint、配对代理 | [x] 210199f96审查集成26eac3540；周期保持，代理9554→8455/+6FF，历史基线差46待解释 |
| F：front/setup选择和编码整族复核 | 原B Codex Sol high | C08物理证据 | 只读方案，保持原周期/数值并比较复制/retime成本 | [x] ctx_a8cf3b249759完成；选择跨p1搬顶点重排+局部signed9+三并行比较 |
| G：原生物理证据补全 | 原Windows worker | C07/C08已有报告 | 同口径层次剩余资源、D/CE族拆分、修正组数，无PDS重跑 | [x] a1430ee6集成fa148b480；178族，全部直接子项扣除剩余3312→3256LUT，两版全路由 |
| I：C09-B front/setup重排实现 | 原B Codex Sol high | F及C09-B接口/结构/测试冻结 | 旧3000+48mapping图元、原package周期、严格RTL lint及联合代理 | [x] b2434c9ac审查集成1c1cb9f18，3048/13450通过，原周期不变，代理+114LUT6/−7FF |
| J：C09组合验证/物理测量 | 协调者/Windows worker | H/I/K | 原package/rect同周期、整体资源/四角/全路径族联合判断 | [x] 88559a5f4已集成049e1e2ea；PNR30588/23904、6.061ns约束全部通过且Slow WNS显示0.000，原周期保持 |
| K：C09组合源码交叉评审 | 原C Codex Sol high | H/I源码 | 只读复核状态/映射/数值/边沿，无额外仿真 | [x] task_9a173d53137e / ctx_a5d7272c6676完成，无具体缺陷发现，worker保留 |
| L：setup宽算术/归一化整族结构提案 | 原B Codex Sol high | C09物理族与固定RTL | 同周期代数/边沿/资源推导，只读不跑流程 | [x] ctx_e4017ea669bd完成，协调者审查后冻结单向差/单和+两处signed N48，名义−49FF、0新增APM/RAM |
| M：tag/texture至shade背压整族结构提案 | 原A Codex Sol high | C09数据/CE与扇出证据 | 同周期全链路、局部控制/算术成本，明确真实复制可行性 | [x] ctx_26033dcc2946完成，协调者核对forward/tail所有权及Qm≤reserved证明，C10-A三项组合冻结，0新增FF/RAM/APM |
| N：DRM数据launch分类和时序口径校正 | 原Windows worker | C09已有报告 | 逐级数据弧纠正，不重跑PDS | [x] 59ff848aa集成b73fb03e6；QB→fwd CE102条、miss RAM WE62条、tag WEA2条；worker保留 |
| O：C10-A tex_tags同周期控制解耦 | 原A Codex Sol high | M及C10设计/验证冻结 | tex/triangle/rect原周期/字段、严格lint、完整tex配对代理，0新增FF/存储 | [x] a07af08c1审查集成c819fc3a4；原tex/package/rect周期和流量保持，代理6312→6309LUT6/4293FF不变，存储不变；B已冻结派实施，尚无C10 PDS |
| P：C10-B signed算术/两拍归一化实施 | 原B Codex Sol high | L及C10结构/测试冻结 | N10/S10边界、F10原3048图元、P10/R10原周期、完整setup代理 | [x] fd8e2b9c7审查集成cc0faae54；204/16边界、3048/13450与含A组合回归通过，原周期保持，setup代理−53LUT6/−44FF |
| Q：C10组合源码交叉评审 | 原C Codex Sol high | O/P | signed数值/2与4沿、tag所有权与预留守恒，源码审查 | [x] task_9ea5851f6052 / ctx_32f844af8535完成，无新增功能/周期缺陷发现；worker保留 |
| R：C10联合物理测量 | Windows worker | O/P/Q | 一次固定完整T资源/四角/所有路径族/扇出/拥塞 | [~] 组合回归与评审完成，固定任务卡冻结进入下发 |

三项从c602046b6并行派发，同属run_d24f29cbc0b0；task分别为task_5d3e7941586a、
task_0083510aa11d、task_7f25ed613e82。回执launch.effective均确认gpt-6.1-sol/high。
仿真/代理使用sim-vm的/tmp/gpu2-codex-c08-shade、-fixed、-tag隔离目录。
A/B/C完成保留，Windows复用固定C10测量。C09作为低资源后续
优化起点，C07保留为有正时序余量的比较基线；未合main，未启动下一轮PDS或width1。
C09设计docs/design/2026-12-03-gpu2-codex-c09-control.md，验证docs/testplan/gpu2-codex-c09-testplan.md。
C10设计docs/design/2026-12-03-gpu2-codex-c10-structure.md，验证docs/testplan/gpu2-codex-c10-testplan.md。
已回收的证据见docs/reports/2026-12-03-resource-gpu2-codex-c08.md。

## 1. 目标与比较条件

用户要求 Codex 与会话 `da687ca3-ebf0-4d89-af0a-5ac22f83d1ec` 的 Claude
从相同已有进度独立推进，最终比较结果，由用户选择。保持规格性能，减少资源消耗，
改善时序。依据 `gpu-v2-spec.md` v0.44 和重写微架构记录；旧实施方案中的旧版
完成状态、5M 顶点指标不代表重写版状态。

比较使用相同功能、数值定义、场景负载、cache/目标格式、器件、PDS 版本和约束。
同时报告吞吐/帧时间、WNS/TNS/WHS/THS、LUT/FF/DRM/APM/分布式 RAM 和
CLMA/CLMS；以 PDS 实测判定面积和时序，Yosys 只作估算。整 GPU 目标
为不超过 45k LUT，设计 150 MHz、探针 165 MHz。不得以降低性能换取好看的面积。

用户 2026-12-03 明确：微架构各模块资源数字是设计预估，不是必须压到的硬上限。
资源、时序和性能必须在同一候选版本上综合评价，不分成“先时序后面积”或相反的
两阶段。不得仅因超过预估值暂停测量；保留估算与实测差异，用实际电路和负载寻找
更少资源、更好时序的实现。真正涉及规格性能或架构取舍时才交用户决定。

## 2. 起点和隔离

- 分支：`zc100116/gpu2-codex`，基础提交 `3a95a8731667648e288c83a6505f7078753aa666`。
- 来源：`gpu2-rw` 工作区；创建时复制其三项未提交的在制文件：
  `edrv32_gpu2_tile_lod.v`、`edrv32_gpu2_tile_fetch.v`、`edrv32_gpu2_tile_rect.v`。
- LOD 是待验证的恢复延迟修改；fetch/rect 是未接通的矩形路径，不算完成。
- Claude 的工作区、分支和构建目录保持独立；之后不自动同步双方修改。
- 本分支不合入 main，不改 Claude 的会话状态；后续 Windows 卡使用独立卡名、
  工程目录和结果分支，不能复用正在运行的工程目录。

## 3. 实现与验证原则

只实现规格和任务需要的电路，先明确位宽、运算单元数量、存储端口和流水级。
不添加防御性检查、兜底、重试、哈希、门禁、无要求的参数或断言；出错明确报告。
复用现有逐位参考和相关测试，只补新功能必要的覆盖及具体缺陷的复现用例。
不为小改动重跑全仓回归，不以通过测试为理由增加规格外行为。
规格语义或性能取舍需用户决定。

## 4. 执行环境

- 本地：读写 RTL、文档、lint/风格检查；不在本机跑大仿真或大型 Yosys。
- 仿真/资源估算：SSH `sim-vm`。准备时连接成功，16 逻辑核、约 16 GB 内存，
  主机有 Verilator、Yosys、Python。使用 git bundle 传送指定提交到独立目录；
  不写其他会话的检出或 build。按空闲资源安排，同构建目录的种子串行，编译 `-j 1`。
- Windows：Orca 配对环境 `windows`，共享仓库 `G:/orca/EdRV32-Competition-2026`。
  PDS 2022.2-SP6.1，PG2L200H-6 FBB676；任务卡冻结被测提交。
- 工程布局沿用卡 173：独立根目录内并列 `EdRV32-Competition-2026` 和
  `EdRV32-FPGA/gpu2_tile`，保证 Tcl 的 `../../EdRV32-Competition-2026` 有效。
  在工程目录运行 `pds_shell.exe`，driver 设置顶层、工程路径和 IP 名称后 source
  `fpga/scripts/flow_probe_gpu2.tcl`。流程是 IP 生成、compile、synthesize、map、
  pnr、时序报告；探针不生成 bitstream、不上板。
- 当前 T 的 IP 依据卡 173：16x32/32x32/64x32 LUTRAM、SDP36、p18 ROM；
  复制已确认的 IDF 配置到自己的工程再生成，ROM 初始化文件随工程放置，APM 用原语。
  导入脚本头部仍有旧版 IP 数量注释，不能用作本轮数量依据。
- 全 Windows 同时最多三个 PDS 工程；派卡前查看其他会话占用。结果提取包括
  前 200 条 setup、前 20 条 setup 详情、前 20 条 hold、模块资源及原始报告路径。
  准备阶段未启动仿真、综合、PDS 或 worker。

## 5. 执行顺序（持续推进）

1. 读取卡 173 的真实路径详情，定位总 WNS 的起终点；审阅继承的 LOD 修改，
   用现有 LOD 测试与 T 包 dense 吞吐测试确认功能和周期恢复。
2. 按整 T 数据/控制结构和路径族联合优化；对同一候选同时测周期、资源和时序。
   包括运算/选择化简、高扇出信号按使用区域复制、跨区布线分析；复制已由用户
   明确允许，必须报告增量和收益。内部可切分逻辑、增加流水，但必须同时评价
   吞吐、首片元延迟、总周期及资源；不逐个端点打补丁，不为追估算值牺牲性能。
3. 完成矩形 front/shade/output 路径和必要模型对比；核对点线功能缺口。
4. 推进 G/P 独立实现，落实提前深度/模板测试、COPY_RECT 和 GUI 扩展。
5. 同步 C 模拟器、独立验证和整 GPU 集成；之后实施驱动、场景与板测。

第一阶段只验证 LOD 功能、T 包吞吐及对应时序路径，不先扩大为全 GPU 回归。
最终比较在相同功能完成度下进行，不能把旧版 G/P 的成绩记入新版结果。

## 6. 进度

- [x] 卡 173 实际最差路径定位：探针宽度输入经 fetch 地址运算到 first_addr。
- [x] LOD 修复提交 `2cafb4520`：30000 组数值、package 三变体和吞吐通过；
  新增的现有场景吞吐比较在卡 173 原版上明确失败。
- [x] fetch 首地址计算拆到现有两个寄存边界，提交 `5337f66c4`；
  package 三变体通过，首片元、总周期、稳态吞吐和读请求数均不变。
- [x] fetch/LOD 同条件 Yosys 对照：C01 驱动合计 +45 LUT、−115 FF（代理估算）。
- [x] C01 同时测量新版 LOD/fetch 的 PDS 资源和时序，作为综合优化基线。
  用户已澄清按实测综合优化，不把 T 的 20500 LUT 预估当成停止派卡的硬限制。
  Orca Run `run_d24f29cbc0b0`，Dispatch `ctx_91da872de329`；报告及路径分类修正已回收。
  探针 24938 LUT/21796 FF，slow WNS/TNS −0.194/−0.300 ns，165 MHz 未通过。
  LOD 1188 LUT/884 FF；两个确切 fetch 首地址路径不在 slow 前 2000 条范围内。
- [x] C02 `0f68a3a19`：setup/perspective 分组编码与指数化简，逐位和 package
  回归通过，Yosys +11 LUT/−9 FF；Dispatch `ctx_32a36ad0753b` PDS 完成：
  探针 25011 LUT/21784 FF，slow WNS/TNS −0.057/−0.103 ns，仍未过 165 MHz。
  对 C01 为 +73 LUT/−12 FF、WNS 改善 0.137 ns；报告补齐并核对，保留为后续基线。
  p1_ep 入站最差 +0.023 ns；两个负端点移至乘积结果合成 n_mag。
  Dispatch `ctx_5182a3605152` 已完成整 T 路径族和非时钟高扇出网提取，支持整体优化。
- [x] 矩形前端 `083933454`：RC01–RC05 共 520 例/346 作业通过；修复 scissor
  signed 位宽和空记录遗留 Z 运算。
- [x] 矩形接通 `4faf85302`：原三角形 package 三变体、步进单元20组通过；独立
  RC06–RC08（Dispatch `ctx_1b24837ff8be`，测试 `06c0a0644`）15 jobs/8880像素
  通过，NEAREST/LINEAR 中间1792对为1792/3584拍。完整 T 物理测量见C03-B。
- [x] C03-B，RTL `4faf85302`：报告 `e31fd6647` 回收，slow WNS/TNS
  −0.137/−0.473 ns，10个负端点（纹理地址6、setup p1_ep 2、矩形walk 2），
  hold通过，原生估算161.3424 MHz。探针map 27662 LUT/23851 FF，47 APM/18 DRM；
  post-PNR site LUT31429，CLMA7940/CLMS2789。报告分类/CLMA文字已按原文修正（1c24e2276）。
- [ ] C03-D未运行：用户要求先停下核清方向，已停止后续轮次；原先关/开比较未完成，
  不恢复实验。C03-B沿用原固定流程的复制关闭设置。
- [x] C04 `67ef98174`：CN01–CN04通过，setup代理+74 LUT/+1 FF。
  Dispatch `ctx_0a1bcc683818` 原有流程完成，报告 `e8631d807` 已回收；
  slow WNS/TNS −0.584/−2.519 ns，map 27637/23879，post-PNR 31706/23906 LUT/FF。
  比 C03-B 时序退化、post-PNR 资源增加，不采用该组合，不恢复 C03-D。
- [x] 完整 T 结构复核：对照 C03-B 前 2000 条家族摘要、前 20 条逐级报告及 RTL，
  确认纹理地址运算/长布线、front 高扇出选择、矩形数据到握手反馈三类负路径，
  同时纳入正裕量的 raster 串联加法、norm48、共享控制/存储分发；不将布线占比
  当作拥塞证据。结论见 `../design/2026-12-03-gpu2-codex-joint-optimization.md`。
- [x] C05 整体候选 `14081c66c`：纹理 A1p（worker `ctx_d9af832227e4`，
  提交8ed4ba730，集成331acbfa8）、矩形 pair 槽、front 共享lane选择/vertex分发、
  raster步长预加。保留norm48化简、移除C04扇出提示。轴6000组、纹理4000请求、
  rect_walk20例/两种flush、三角形三个变体及矩形8880像素全部通过。
  稳态吞吐保持；矩形包总周期+0.50%、暖首片元+2–3拍。配对代理净+48 LUT/+550 FF，
  RAM/APM不增。详见 `../reports/2026-12-03-perf-gpu2-codex-c05.md`。
  只读评审 `ctx_0e85a00210bf` 无发现，保留该worker供必要的后续审查。
  仿真目录 `/tmp/gpu2-codex-c05`，worker隔离目录 `/tmp/gpu2-codex-c05-tex`。
- [x] C05 Windows测量：`tasks/win/20261203-c05-gpu2-codex-pipeline/task.md`，
  源冻结14081c66c，使用C03-B固定流程，一次性比较整体路径族、资源、四角时序。
  下发9da4fd3a8已推送；Dispatch `ctx_5c9743be63eb`、Task `task_cd76daf6f603`
  由原C04 Windows worker执行，独立工程 `G:/orca/gpu2-codex-c05/EdRV32-FPGA/gpu2_tile`。
  结果d54d0c6eb已集成28b97cb26：slow WNS/TNS −0.027/−0.027 ns，1个负端点，
  原生频率164.2576MHz；map27153/24393、PNR30916/24393 LUT/FF。相对C03-B
  LUT减少509/513，FF增加542，RAM/APM不变。保留为继续优化基线，165MHz未通过。
- [x] C06握手与读地址结构：预先寄存纹理pass结束标志，以及shade坐标/job队列、
  output payload队列的后继指针；后到的ready/pop只选择地址，不参与地址进位链。
  配对Yosys合计+91 LUT/+16 FF、RAM/APM不变，无数据缓冲/接口拍数变化。
  既有texture4000请求、三角形三个变体和矩形8880像素全部通过，周期与C05相同。
  严格RTL lint/风格零告警，独立评审ctx_d20fff7fa672无发现，保留该worker。
  证据 `../reports/2026-12-03-perf-gpu2-codex-c06.md`，sim-vm `/tmp/gpu2-codex-c06`。
- [x] C06固定PDS测量：已下发 `tasks/win/20261203-c06-gpu2-codex-readaddr/task.md`，
  与C05比较整个握手/读地址家族和近临界族，同时评价map/PNR资源。
  RTL冻结f54a1f8f8，下发3cfb72f93已推送；Dispatch `ctx_96b1f3204aa8`、
  Task `task_9f2cf3c61853`复用C05 Windows worker，新工程
  `G:/orca/gpu2-codex-c06/EdRV32-FPGA/gpu2_tile`，仅一次固定流程。
  worker状态回报：已完成report_timing，PDS进程已结束；初值162.2060MHz，
  Slow WNS/TNS −0.104/−0.115ns、2个负端点，hold +0.139/0ns，
  map27417 LUT/24409 FF。相对C05为+264 LUT/+16 FF且WNS退化0.077ns，
  不采用C06整体；保持C05基线。完整结果80231288b已集成263b932ca，PNR31206 LUT/
  24409 FF。坐标RAM读地址族+0.422ns，负路径转为front→setup p1_ep，
  q1_shift和shade plane RAM共享控制也接近临界。Windows worker保留供后续测量。
- [x] C07结构化简：保留C06末pass/坐标后继6位，撤回job/output后继10位；
  setup subnormal直接偏置编码、末端公共指数并行比较，shade plane RAM预读
  脱离当拍握手。setup3000图元/13354属性（含24组边界）和完整三角形/矩形包
  均通过，整包周期与C05一致；严格lint/风格零告警，独立评审ctx_c0c54b369eb2无发现。
  配对Yosys相对C05 +30 LUT/+6 FF，RAM/APM不变；证据见C07 perf报告，
  sim-vm隔离目录 `/tmp/gpu2-codex-c07`。保留评审worker。
- [x] C07固定PDS测量：已下发 `tasks/win/20261203-c07-gpu2-codex-exponents/task.md`，
  以C05为主基线，联合比较setup指数、plane共享读地址、其他近临界族及资源。
  RTL冻结4f593b861，下发d7ef99aed已推送；Dispatch `ctx_10b16e25e57f`、
  Task `task_7ac87576da9c`复用C06 Windows worker，新工程
  `G:/orca/gpu2-codex-c07/EdRV32-FPGA/gpu2_tile`，仅一次固定流程。
  结果0d3637cf4已集成f6499cfcc；耗时文档修正a3c99eb37已集成0ffa98bac，无重跑。
  Slow WNS/TNS +0.128/0ns、0负端点，原生168.5488MHz；slow hold+0.121ns、
  fast setup+2.484ns/hold+0.099ns，四角通过。map27660/24399、PNR31414/24399。
  相对C05 PNR +498 LUT/+6 FF、周期不变；相对完整矩形C03-B PNR −15 LUT/+548 FF。
  采用C07为本分支三角形/矩形165MHz基线，保留C05面积对照；不代表main或全GPU验收。
  报告 `../reports/2026-12-03-timing-gpu2-codex-c07.md`。Windows worker保留。
- [~] width1点线端到端结构准备：确认front仅识别矩形、geom仅三角形、输出coverage
  固定255，setup点线单元测试不等于整包已支持。只读设计评审Dispatch
  `ctx_630ed5ae49f1`、Task `task_487db8ba0987`梳理上下文/作业/载荷字段、
  已定数值规则和硬件复用；不修改C07、不启动PDS。大点G2-13属于后续G侧，分开处理。
- 证据：`docs/reports/2026-12-03-timing-gpu2-codex-card173-lod.md`。
