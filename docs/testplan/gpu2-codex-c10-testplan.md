# C10整族优化验证方案

## 1. 对象和范围

gpu-v2-spec v0.44 §§2.8/2.11/7及unit-interfaces §4.4；C10设计A冻结的tex_tags
内部forward/tail写/ready逻辑，以及B的signed numerator/plus与两拍norm48_signed。
外部功能、容量、精度、周期不变，B数值依据gpu-v2-spec §2.6及原整数normal/plus。

## 2. 环境

本地Verilator5.020整T严格-Wall lint和verilog_style；仿真/代理在sim-vm隔离
`/tmp/gpu2-codex-c10-tags`，Verilator5.051 devel/Yosys0.67+94，顺序编译-j1。
B用独立`/tmp/gpu2-codex-c10-signed`；新单位bench严格-Wall，仅时钟产生允许BLKSEQ。

## 3. 测试项

| 编号 | 验证行为 | 命令及判据 |
|---|---|---|
| T10 | tag命中/碰撞/forward、单双unit、split/过滤/填充流量 | 原tex seed1 4000，结果/流量/周期保持C09 |
| P10 | 全链路数据、背压、四个stop窗口及invalidate | 原triangle package full三变体，所有字段和周期不变 |
| R10 | rect/triangle混合、背压、warm cache吞吐 | 原rect_package full，所有字段/首延迟/steady周期不变 |
| A10 | 同轮完整tex周边成本 | 固定C09/C10两侧仅替换tex_tags，完整所有类型FF和存储/APM黑盒，目标无面积增长、0新增FF/存储 |
| N10 | signed N48正负/长度/尾零/舍入与2沿II1 | 新小量定向整数normal参考集，见下节，无随机扫描 |
| S10 | plus内部signed和、零旁路/抵消与4沿II1 | 同一新单位测试的16组plus参考向量，见下节 |
| F10 | setup完整数值/valid/bank/tag | 原seed1 3048图元/13450属性，保留全部F09向量/期望 |
| B10 | 完整setup及新N48成本 | 同轮完整setup父级配对，全部FF类型及APM/RAM，子块不重复加总 |

```sh
python3 verif/unit/gpu2_tile_tex/run.py 1 4000
python3 tools/regress.py full --path verif/block/gpu2_tile/package -j 1
python3 tools/regress.py full --path verif/block/gpu2_tile/rect_package -j 1
python3 tools/regress.py full --path verif/unit/gpu2_tile_norm48_signed -j 1
python3 verif/unit/gpu2_tile_setup_attr/run.py 1 3000
```

## 4. 参考与覆盖

原fixtures/model/bench/期望不改。tex单元flush恒0，不将其当作stop证明；原独立
triangle package的四个stop窗口、invalidate后DDR内容改变承担系统契约覆盖。
FIFO空闲tail与Qm≤reserved采用C10设计中的源码所有权/资源守恒证明，不增加RTL
断言、镜像实现的测试或对未定义stop提前撤销的测试。原seed未覆盖的极端占用
不声称穷举通过。tagram行为与包装不变，不重复其单元测试。

B新单位目录`verif/unit/gpu2_tile_norm48_signed/`只包含run.py、tb.sv、files.f、
test.yaml。一个bench顺序喂norm与plus两组固定向量，分别逐拍检查2/4边沿和II1，
不做宽随机矩阵。Python只调用原setup.normal/plus/BF生成期望，不镜像ell/z/span。

N10系数集合按以下规则取并集、去重并排序；每个系数测试frame=0和1，指数按
系数序号在(-196,-47,0,128)循环，不做指数笛卡尔积：

- 0、±1、最小signed81系数-2^80；最小值只测试新模块明确的signed81契约，
  不给setup不可达产品差造测试或检查。
- k∈{7,8,45,46,47,48,65,79}，取±(2^k-1)、±2^k、±(2^k+1)。
- k∈{1,2,18,33}，对m=(2^46+1)*2^k+2^(k-1)，取±(m-1)、±m、±(m+1)；
  对进位边界m=2^(47+k)-2^(k-1)也取同样六值，覆盖半值两侧及重规格化。
- 对z∈{16,17,18}取±(2^64+2^z)，覆盖负数ell-z=49/48/47的span边界。

S10定义h=2^46，以(a.m,a.e,b.m,b.e)固定下列16组，b始终正规或零；参考直接
plus(BF(a.m,a.e),BF(b.m,b.e))，len用abs(ref.m).bit_length()：

```text
(0,0,h,-10)       (3,-7,0,0)        (0,0,0,0)
(h,0,-h,0)       (-h,0,h,0)        (h,0,h,0)       (-h,0,-h,0)
(3,0,h,-46)      (3,0,-h,-46)
(h,0,-h,-3)      (h,0,h,-4)        (h,0,-h,-50)
(h,0,h,-51)      (h,0,-h,-52)
(h,-4,-h,0)      (-h,-4,h,0)
```

零旁路保持未正规化a=3；两个非零抵消分别检查两种符号。原unsigned norm48未改，
不重复它的全部单元。F10原bench仅增新模块源依赖，vectors/model/期望不改。
B完成后原P10/R10再验证整个接口链，之后与A统一做组合评审和必要组合回归。

## 5. 通过判据和档位

tex4000requests/3963results/10164cycles/1326misses/2383beats保持；triangle
4975/4303/4303片元、24242/14295/14295拍、首268、dense1792对单unit3584拍/
双unit7168拍；rect15jobs/62groups/8880pixels/9327cycles、warm143/142，1792对
nearest1792拍/linear3584拍。full档位。RTL严格lint/style零新告警；旧tex bench
13条MULTIDRIVEN逐项单列，不扩大抑制。代理黑盒不含内部资源，不能冒充PDS收益。
下一轮联合PDS同时评估全族D/CE、tag WE/写指针、reserved D和整包资源/布线。

## 6. 待定和变更

A/B结构与测试冻结。B新增归一化算法的有限边界集是必要功能验证，不是附加保护。
现有worker证据充分时不重复
单项回归；A/B组合后仅做必要的一次组合验证，再决定联合物理测量。
