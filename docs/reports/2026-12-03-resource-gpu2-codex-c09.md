# C09阶段测量：控制预译码与front/setup重排

当前A/B均完成验证和代理测量；组合提交1c1cb9f18严格lint/风格通过，
组合回归与交叉评审完成，尚无C09 PDS结果。
C07仍为通过165MHz的物理基线；C08 WNS−0.106ns的失败结论没有改变。

## A：单份插值预译码

输入cc67ee7661ca39620065c8eeca038b2187de295a，worker提交
210199f96ba40943370b2bb59e4669c53d4dd11d，协调者集成26eac3540。
只修改shade。新增七位控制，删除q_first一位，净声明+6FF；删除死op连线，数据
寄存器/存储/APM不变。协调者审查q_take优先、新s同沿译码、stall/q_done保持、
refill旧控制消费、emptyquad和T1 held-base，未发现偏离已冻结结构。

本地Verilator5.020严格整T-Wall lint、改动RTL风格及diff检查均通过。
sim-vm：Verilator5.051 devel、Python3.8.16、Yosys0.67+94，隔离目录
`/tmp/gpu2-codex-c09-shade`，顺序仿真、编译-j1。

```sh
python3 tools/regress.py full --path verif/block/gpu2_tile/package -j 1
python3 tools/regress.py full --path verif/block/gpu2_tile/rect_package -j 1
python3 build/codex173/c09/shade/estimate.py
```

两项回归各1 PASS/0 FAIL，28s/20s。三个triangle变体片元4975/4303/4303、周期
24242/14295/14295、首片元268；dense1792对单unit3584拍/双unit7168拍。
rect15jobs/62groups/8880pixels/9327cycles，warm143/142，nearest1792对1792拍，
linear1792对3584拍。全部字段正确且与C07/C08周期一致；测试/模型未改。

配对流程与C08 estimate_shade.py相同，synth -flatten -noabc、abc -lut 6、opt_clean。
只替换baseline shade为0a61e7fe4版本，两侧同源/同blackbox，统计所有映射FF类型。

| shade周边代理 | 本轮C08基线 | C09-A | 差值 |
|---|---:|---:|---:|
| LUT6 | 9554 | 8455 | −1099 |
| 所有FF类型 | 5717 | 5723 | +6 |
| RAM16x32 / RAM32x32包装 | 69 / 2 | 69 / 2 | 0 / 0 |
| ROM-DRM / APM包装 | 1 / 4 | 1 / 4 | 0 / 0 |

本轮C08基线9554与历史9600相差−46，具体原因未定位。已核对冻结提交间源码/
filelist/blackbox无差异、方法和工具版本相同；不能把未确认的随机性/升级作为原因。
只报告同轮差值−1099，不用9600−8455作为收益，也未为凑数重跑。代理不含RAM/APM
内部资源；控制仍向全插值族分发，没有物理fanout或净LUT/频率保证。

原始报告、展开脚本、日志、基线和统计在本机工作区
`/home/workspace/orca/workspaces/EdRV32-Competition-2026/task-gpu2-codex-c08-shade/build/codex173/c09/shade/`，
远端同相对目录；完整网表留远端。原仿真日志在远端
`build/regress/full/block/gpu2_tile/{package,rect_package}/verilator/run.log`。

## B：跨p1顶点重排

输入28d284a84，worker提交b2434c9ac9f9e905c22ab63f09bf5a829f024e1e，集成
1c1cb9f18。修改front/setup/tile内部接口和setup单元bench/vectors，旧转换器候选
未带入，shader/tag/公共模型/package fixtures未改。原read/issue/p1/p2/输出边沿
保持，3个物理FP32译码及mapping在p1同沿捕获，flat common排除非provoking，先选
ordered_er再减common，局部signed9与原对齐入口的显式符号扩展保持数学范围。

本地整T严格lint和3份RTL style均零告警、diff通过。setup原bench仍为46条继承
告警，无新告警/抑制。sim-vm `/tmp/gpu2-codex-c09-front`，工具版本同A，-j1顺序
运行setup→triangle→rect，最终结果：

- setup seed1：3048图元/13450属性通过；旧3000/13354的全部原字段、RNG保持，
  仅追加identity/flat0字段。新增48图元/96属性为冻结的6组raw×8映射，RGBA后fog。
- 原triangle三个变体24242/14295/14295拍、首268，dense3584/7168保持；
  rect8880pixels/9327cycles、warm143/142和steady1792/3584保持。
- 首次快照漏ROM造成的失败已补入冻结ROM后重跑，未改RTL/模型/期望；最终版本
  已完整验证，首次日志保留在worker报告目录package-missing-rom.log。

```sh
python3 verif/unit/gpu2_tile_setup_attr/run.py 1 3000
python3 tools/regress.py full --path verif/block/gpu2_tile/package -j 1
python3 tools/regress.py full --path verif/block/gpu2_tile/rect_package -j 1
python3 build/codex173/c09/front/estimate.py
```

| 同轮周边代理 | C08 LUT6/FF | C09-B LUT6/FF | 差值 |
|---|---:|---:|---:|
| front | 2147/828 | 2090/819 | −57/−9 |
| setup_attr | 10861/5055 | 11032/5057 | +171/+2 |
| 合计 | 13008/5883 | 13122/5876 | +114/−7 |

18APM与5个RAM32x32黑盒不变；所有FF类型逐项统计。三并行比较、105个重排位函数
的净代价不是单个单元资源分摊，不能直接由位数换算LUT。候选front新增mapping/
flat输出均保持可观察，setup输入未绑identity或悬空。单模块代理的mapping是独立
输入，未附真实front one-hot/swap关系，新旧函数输入空间不同，不声称两块之和
等于全T flatten或Pango面积差。A/B代理差值合计−985LUT6/−1FF仅作结构估算，
保留A基线差46及B输入假设限制。

本地原始证据：
`/home/workspace/orca/workspaces/EdRV32-Competition-2026/task-gpu2-codex-c08-fixed/build/codex173/c09/front/`，
包括result.md、estimate.py、四组*.ys/*.log/*.txt、完整FF统计、回归原始日志。
远端同相对目录；仿真最终日志在标准build/regress/full/block/gpu2_tile路径。

## 组合验证与后续

1c1cb9f18集成A+B，整T严格lint及4份RTL style零告警。sim-vm隔离目录
`/tmp/gpu2-codex-c09`从该HEAD导出rtl/tools/verif及原ROM，顺序执行：

```sh
python3 tools/regress.py full --path verif/block/gpu2_tile/package -j 1
python3 tools/regress.py full --path verif/block/gpu2_tile/rect_package -j 1
```

两项分别1PASS/0FAIL，28s/20s，原始日志在远端标准regress目录，本地副本
`build/codex173/c09/combined/{package,rect_package}.log`。
组合triangle三个变体4975/4303/4303片元、24242/14295/14295拍、首片元268，
dense1792对单unit3584拍/双unit7168拍；rect15jobs/62groups/8880pixels/9327拍，
warm首143/142、steady1792对nearest1792拍/linear3584拍，全部与C07保持。
交叉源码评审ctx_a5d7272c6676完成，未发现具体功能/周期或新增PDS数组语法缺陷。
评审覆盖q_take/s+1、stall/empty/refill/held-base、issue_tag与provoking、p1同沿
mapping/raw、flat eligible、signed9范围/扩展、COMMIT及tile接线。所选数组声明
于模块层，不违反generate内部unpacked数组部分选择限制。
原报告保留于本机worker工作区
`/home/workspace/orca/workspaces/EdRV32-Competition-2026/task-gpu2-codex-c08-tag/build/codex173/c09/review.md`。
这份源码评审不代表物理扇出或时序达标；固定PDS任务卡535ec8c2871c4f137edf5e5ac2423ad80f8f8206已推送并下发
ctx_669ac6272269（task_8eed7f13514e），尚无物理结果。
C07仍为通过165MHz的物理基线。

## 代理复现准备

在具有上述基线提交的sim-vm隔离检出中执行。脚本副本入库本卡src，原脚本工作
目录/输出约定保持；下列准备只导出git基线，不引入哈希或额外检查。

```sh
mkdir -p build/codex173/c09/shade build/codex173/c09/front/baseline/rtl/gpu2
git show 0a61e7fe4:rtl/gpu2/edrv32_gpu2_tile_shade.v > build/codex173/c09/shade/baseline-shade.v
git show 0a61e7fe4:rtl/gpu2/edrv32_gpu2_tile_front.v > build/codex173/c09/front/baseline/rtl/gpu2/edrv32_gpu2_tile_front.v
git show 0a61e7fe4:rtl/gpu2/edrv32_gpu2_tile_setup_attr.v > build/codex173/c09/front/baseline/rtl/gpu2/edrv32_gpu2_tile_setup_attr.v
git show 0a61e7fe4:rtl/gpu2/edrv32_gpu2_tile.v > build/codex173/c09/front/baseline/rtl/gpu2/edrv32_gpu2_tile.v
python3 tasks/win/20261203-c09-gpu2-codex-decode/src/estimate_shade.py
python3 tasks/win/20261203-c09-gpu2-codex-decode/src/estimate_front.py
```

原配对分别在A、B冻结提交执行；组合提交上执行是联合源码条件的另一次测量，
不能冒充原配对结果。已有证据足够，本轮没有为复现准备再运行Yosys。
