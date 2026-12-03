# C10整族优化验证方案

## 1. 对象和范围

gpu-v2-spec v0.44 §§2.8/2.11/7及unit-interfaces §4.4；C10设计A冻结的tex_tags
内部forward/tail写/ready逻辑。外部功能、容量、精度、周期不变。B待结构提案完成。

## 2. 环境

本地Verilator5.020整T严格-Wall lint和verilog_style；仿真/代理在sim-vm隔离
`/tmp/gpu2-codex-c10-tags`，Verilator5.051 devel/Yosys0.67+94，顺序编译-j1。

## 3. 测试项

| 编号 | 验证行为 | 命令及判据 |
|---|---|---|
| T10 | tag命中/碰撞/forward、单双unit、split/过滤/填充流量 | 原tex seed1 4000，结果/流量/周期保持C09 |
| P10 | 全链路数据、背压、四个stop窗口及invalidate | 原triangle package full三变体，所有字段和周期不变 |
| R10 | rect/triangle混合、背压、warm cache吞吐 | 原rect_package full，所有字段/首延迟/steady周期不变 |
| A10 | 同轮完整tex周边成本 | 固定C09/C10两侧仅替换tex_tags，完整所有类型FF和存储/APM黑盒，目标无面积增长、0新增FF/存储 |

```sh
python3 verif/unit/gpu2_tile_tex/run.py 1 4000
python3 tools/regress.py full --path verif/block/gpu2_tile/package -j 1
python3 tools/regress.py full --path verif/block/gpu2_tile/rect_package -j 1
```

## 4. 参考与覆盖

原fixtures/model/bench/期望不改。tex单元flush恒0，不将其当作stop证明；原独立
triangle package的四个stop窗口、invalidate后DDR内容改变承担系统契约覆盖。
FIFO空闲tail与Qm≤reserved采用C10设计中的源码所有权/资源守恒证明，不增加RTL
断言、镜像实现的测试或对未定义stop提前撤销的测试。原seed未覆盖的极端占用
不声称穷举通过。tagram行为与包装不变，不重复其单元测试。

## 5. 通过判据和档位

tex4000requests/3963results/10164cycles/1326misses/2383beats保持；triangle
4975/4303/4303片元、24242/14295/14295拍、首268、dense1792对单unit3584拍/
双unit7168拍；rect15jobs/62groups/8880pixels/9327cycles、warm143/142，1792对
nearest1792拍/linear3584拍。full档位。RTL严格lint/style零新告警；旧tex bench
13条MULTIDRIVEN逐项单列，不扩大抑制。代理黑盒不含内部资源，不能冒充PDS收益。
下一轮联合PDS同时评估全族D/CE、tag WE/写指针、reserved D和整包资源/布线。

## 6. 待定和变更

A结构与测试冻结；B结构和对应必要验证尚待提案。现有worker证据充分时不重复
单项回归；A/B组合后仅做必要的一次组合验证，再决定联合物理测量。
