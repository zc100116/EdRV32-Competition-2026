# C10阶段证据：tag控制解耦与setup算术候选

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
setup整族提案已审查冻结，02640a5dd下发ctx_27d0f4aeb116实施；输入包含已完成A，
其原package/rect回归将作为A+B组合证据。尚无C10-B测量或C10 PDS结果。
