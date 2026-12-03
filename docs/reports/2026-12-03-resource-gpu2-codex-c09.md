# C09阶段测量：控制预译码与front/setup重排

当前只有A完成验证和代理测量；B实施中，尚无组合回归或C09 PDS结果。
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

## 后续

B的front/setup内部接口、signed9范围及并行common仍按冻结任务实施。待回收、
审查并集成后，在sim-vm执行一次组合package/rect回归，再冻结单次固定PDS任务。
