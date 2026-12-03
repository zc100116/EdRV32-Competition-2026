# C10阶段证据：tag控制解耦与setup算术候选

A+B已集成cc0faae54，组合源码与worker已测fd8e2b9c7的rtl/verif/fpga/tools一致。
全部原周期/数值保持，交叉评审ctx_32f844af8535完成、无新增功能/周期缺陷发现；
尚无C10物理测量结果。

## A：完成并集成

冻结输入cc125d75e136f8aa06feb6753edda10b6f518e1e；worker提交
a07af08c1601c9ac15def53c8b8b55a6b361093b，协调者审查集成
c819fc3a465635e4a19d30deac369bb8cef95e9e。只修改tex_tags，三项与C10设计冻结
一致：needed-bank forward数据写、未发布tail物理写、go去掉冗余miss-ready。
fwd_valid、逻辑miss push、公共FIFO、容量、所有原边沿保持，未加FF/存储/宽MUX。
审查未发现偏离冻结证明或新增防御路径；源码证据充分，不重复worker单项回归。

本地Verilator5.020完整T严格-Wall lint、RTL风格、git diff --check均通过。
sim-vm隔离/tmp/gpu2-codex-c10-tags：Verilator5.051 devel v5.050-99-gf8fb1d664、
Python3.8.16、Yosys0.67+94 7defa5186-dirty，编译-j1，全部顺序运行。

```sh
python3 verif/unit/gpu2_tile_tex/run.py 1 4000
python3 tools/regress.py full --path verif/block/gpu2_tile/package -j 1
python3 tools/regress.py full --path verif/block/gpu2_tile/rect_package -j 1
python3 build/codex173/c10/tags/estimate.py
```

| 验证 | 结果 |
|---|---|
| tex seed1 | 4000requests/3963results/10164cycles/1326misses/2383beats，PASS |
| triangle三个变体 | 4975/4303/4303片元，24242/14295/14295拍，首片元均268 |
| triangle dense1792对 | 单unit3584拍，双unit7168拍 |
| rect | 15jobs/62groups/8880pixels/9327cycles，warm143/142 |
| rect steady1792对 | nearest1792拍，linear3584拍 |

triangle/rect各1PASS/0FAIL、28s/19s，全部原数值/周期/流量保持C09。
原tex bench13条MULTIDRIVEN保留、未扩大抑制，逐条位置信号见worker报告。
tex单元flush恒0；stop/sweep由原package场景和源码证明覆盖，不声称占用边界穷举。

## A：完整tex同轮资源代理

同源filelist和C04 bb，synth -flatten -noabc、abc -lut 6、opt_clean。
基线仅将tex_tags换为1c1cb9f18原版，其他输入相同；只运行这一轮配对。

| 完整tex周边 | 同轮C09基线 | C10-A | 增量 |
|---|---:|---:|---:|
| LUT6 | 6312 | 6309 | −3 |
| 所有FF类型 | 4293 | 4293 | 0 |
| RAM64x32包装 | 19 | 19 | 0 |
| SDP36包装 | 20 | 20 | 0 |
| APM包装 | 18 | 18 | 0 |

RAM/APM内部资源不包含在代理LUT/FF中。声明FF/存储增量也为0；整T沿用22DRM/
47APM。历史代理6328与本轮基线6312差16，原因未作单因子定位，只报告同轮−3，
没有重跑以凑历史数。两侧Yosys均成功，59条常规memory-to-register转换提示与
Verilator RTL零告警分别记录。未综合其他未改父模块。

完整报告/脚本/统计和原日志在
`/home/workspace/orca/workspaces/EdRV32-Competition-2026/task-gpu2-codex-c08-shade/build/codex173/c10/tags/`，
含result.md、estimate.py、baseline/candidate.ys/.log/.txt及resources.json、
tex-unit.log、package-detail.log、rect-package-detail.log。完整网表在上述sim-vm
隔离目录相同相对路径；基线导出命令和全部FF分类见result.md。

## 限制和后续

主要目的为缩短forward CE、miss RAM WE与公共go依赖，不把−3代理LUT当物理收益。
hit周期增加未发布tail物理写，开关活动可能增加；未测功耗。tag真实WE、miss数据/
逻辑写指针、reserved D仍依赖比较；全局advance扇出不会自动消失。
setup整族实施已完成，结果如下；尚无C10 PDS结果。

## B：signed numerator/plus/N48完成并集成

输入02640a5dd311a0d11f1112613a48686454516775，已含C10-A。
worker提交fd8e2b9c7f92908f3c4cc87c3d23d530fbd27368，审查集成
cc0faae54b895e520562bc3b1c70458c60c02069。八个授权源/测试文件，未改原fixtures/
model/期望、unsigned norm48、nb/nc/gradient/anchor、APM或存储。

numerator signed68单差、frame=x0/y1；plus单signed52和、big_sign frame；两处新
signed N48各有并行10个leading/10个trailing byte编码、5+5组选择，N1保存C/E/
L/sign/span，N2一窗口/一47位round。名义−49声明FF，不等于映射FF。完整边沿
及范围/半值证明见C10设计；协调者源码审查未发现偏离冻结结构或新增兜底。

本地Verilator5.020整T严格-Wall、三份RTL风格和diff通过；新bench严格lint仅
时钟BLKSEQ获允许，旧setup bench46条继承告警单列。远端仍Verilator5.051 devel/
Yosys0.67+94/Python3.8.16，独立/tmp/gpu2-codex-c10-signed，编译-j1顺序运行：

```sh
python3 tools/regress.py full --path verif/unit/gpu2_tile_norm48_signed -j 1
python3 verif/unit/gpu2_tile_setup_attr/run.py 1 3000
python3 tools/regress.py full --path verif/block/gpu2_tile/package -j 1
python3 tools/regress.py full --path verif/block/gpu2_tile/rect_package -j 1
python3 build/codex173/c10/signed/estimate.py
```

N10精确冻结集合102系数×两frame=204向量，S10固定16组，均直接用原normal/plus
整数参考，分别2/4沿II1检查通过。F10原3048图元/13450属性通过；triangle三变体
24242/14295/14295拍、首268、dense3584/7168，rect8880像素/9327拍、warm143/142、
steady1792/3584及全部流量/字段不变。这些package已经包含A+B；协调者确认源码
一致后复用其证据，未另跑重复组合回归。

首次新bench远端编译因clock声明initializer产生PROCASSINIT；改为initial初始化
后严格编译通过，未加抑制/改变期望，原日志unit-procassinit.log保留。

| 完整setup周边代理 | 同轮C09基线 | C10-B | 增量 |
|---|---:|---:|---:|
| LUT6 | 10968 | 10915 | −53 |
| 所有FF类型 | 5057 | 5013 | −44 |
| APM / RAM32x32包装 | 18 / 5 | 18 / 5 | 0 / 0 |

完整父级包含新增计数/XOR/metadata，未重复加总na/plus子级。基线仅从1c1cb9f18
导出setup_attr/plus48，两侧同filelist/bb/工具，基线的新模块定义不被实例化。
FF变化DFF_P−28、SDFF_PN0−15、SDFF_PP0−1，其他类型不变。两侧Yosys各59种/
82条已有数组lowering提示，没有新encoder告警或残留算术/内部RAM黑盒外实例。
历史11032与本轮10968差64，未隔离原因；当前源码上下文及新未使用定义不同，
不能把具体原因归为工具随机性，也不按11032−10915作为收益。未跑变体凑数。

两部分不同父级同轮代理增量合计−56LUT6/−44FF，只是结构成本证据，不代表
Pango净资源。新N1编码/metadata、符号分发和APM低扇出长网仍需全族物理评估。

原始报告/版本/全部FF统计/脚本及日志位于
`/home/workspace/orca/workspaces/EdRV32-Competition-2026/task-gpu2-codex-c08-fixed/build/codex173/c10/signed/`，
含result.md、estimate.py、setup-baseline/candidate.ys/.log/.txt，unit/setup/package/
rect.log及*-detail.log、baseline导出源码。远端同相对路径，未修改他人快照。

## 已准备的联合物理任务与代理复现

任务卡tasks/win/20261203-c10-gpu2-codex-signed/task.md已冻结进入下发阶段。
组合交叉源码评审ctx_32f844af8535 / task_9ea5851f6052完成，无具体新增功能/周期
缺陷发现：覆盖tag forward/tail所有权、Qm预留守恒与stop契约，signed68/frame、
signed52/旁路、signed N48编码/舍入/符号扩展/指数模语义、2/4沿II1，以及新单位
测试独立整数期望和依赖。原报告保留于
`/home/workspace/orca/workspaces/EdRV32-Competition-2026/task-gpu2-codex-c08-tag/build/codex173/c10/review.md`。
评审未重复运行lint/仿真/代理；新N1及背压路径的物理效果仍待测量。
该卡src保存原代理脚本副本；在具有相应源码提交的sim-vm隔离检出复现：

```sh
mkdir -p build/codex173/c10/tags build/codex173/c10/signed/baseline/rtl/gpu2
git show 1c1cb9f18:rtl/gpu2/edrv32_gpu2_tile_tex_tags.v > build/codex173/c10/tags/baseline-tex-tags.v
git show 1c1cb9f18:rtl/gpu2/edrv32_gpu2_tile_setup_attr.v > build/codex173/c10/signed/baseline/rtl/gpu2/edrv32_gpu2_tile_setup_attr.v
git show 1c1cb9f18:rtl/gpu2/edrv32_gpu2_tile_plus48.v > build/codex173/c10/signed/baseline/rtl/gpu2/edrv32_gpu2_tile_plus48.v
python3 tasks/win/20261203-c10-gpu2-codex-signed/src/estimate_tex.py
python3 tasks/win/20261203-c10-gpu2-codex-signed/src/estimate_setup.py
```

A原代理在a07af08c1、B在fd8e2b9c7运行；组合源码重跑属于新上下文，不能假称
原配对结果。这里仅保存复现命令，未为文档再次运行代理。
