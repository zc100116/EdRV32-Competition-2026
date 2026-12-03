# C09控制优化验证方案

## 1. 对象

gpu-v2-spec v0.44的同功能T包。C09设计记录A的shade寄存预译码，无新功能/级数。
冻结A的shade控制及B的front/setup重排。外部行为不变，只补内部mapping新契约的
必要边界，保留原独立package和rect fixtures不改。

## 2. 环境

本地Verilator严格-Wall整T lint和RTL风格；sim-vm隔离快照，-j1、顺序运行。
复用现有独立模块测试，不编写镜像RTL的控制状态单元或额外断言。

## 3. 测试项

| 项 | 行为 | 执行与判据 |
|---|---|---|
| A09 | 所有插值数值、stall/refill/empty、单/双unit及flush | 原triangle package full三个变体，逐字段比较和原停止/吞吐检查 |
| B09 | rect与triangle共享下游、混合job及背压 | 原rect_package full RC06–08，数值、首片元、steady周期不变 |
| R09 | 代理结构成本 | 同条件C08/C09 shade父模块配对，所有FF类型及RAM/APM宏分别统计 |
| F09 | setup新raw/mapping接口和局部signed9范围 | 原seed1的3000图元/13354属性用identity mapping，保留原RNG及24组subnormal边界；追加下述48图元/96属性 |
| G09 | front→setup全链路 | 原triangle三变体与rect RC06–08，保持字段、tag、周期/首延迟；不修改fixture或期望 |
| S09 | front/setup联合资源 | C08/C09各自完整输入的front和setup_attr配对代理，报告两者之和及所有FF/APM/RAM，不以单块收益代替总量 |

命令：

```sh
python3 tools/regress.py full --path verif/block/gpu2_tile/package -j 1
python3 tools/regress.py full --path verif/block/gpu2_tile/rect_package -j 1
```

## 4. 参考与覆盖

使用原tools/gpu/model/v2及package fixtures，测试和模型不改。代码评审核对译码与
新s同边沿、q_take优先、q_done保持、双unit s4 held-base及emptyquad更新。
不为不可达状态/未定义初始RAM增加检查或保护。

B定向用例只追加48个三角形：6组物理FP32三值，每组分别smooth无swap、有swap及
flat三个provoking位置×两种swap（8种）。三值固定为：
`(0,0x80000000,0)`、`(1,0x3f800000,0x7f7fffff)`、
`(0x007fffff,0x00800000,0x00800001)`、`(0x80000001,0xbf800000,0x3f800000)`、
`(0x3f000000,0,0x80000000)`、`(0x00800000,0x00000100,0x00010000)`。
每图元连续发一个RGBA属性和一个非flat fog属性，交换或重复provoking值后交给原
source48/fixed_plane参考计算，不镜像RTL的common/shift算法。两种swap使用正/负
定向面积的真实几何上下文，保留原参考的逻辑正序；flat只影响颜色。fog在下一属性
恢复identity/swap，检查flat/mapping不会沿用前一属性。交替context bank沿用原bench。
原3000向量仅追加显式identity/flat0字段，不改数值或RNG；追加部分用物理raw值及
one-hot mapping，合计3048图元/13450属性。
单/双unit、front/back、issue_tag与下一tag不同的串行场景仍由原package覆盖及源码
评审核对，不能把setup独立测试当作front连线证明。

## 5. 通过判据

triangle周期24242/14295/14295，首268，dense1792对单unit3584/双unit7168拍；
rect15jobs/62groups/8880pixels/9327cycles、warm143/142、nearest1792对1792拍/
linear1792对3584拍。全部字段正确且周期不变，本地严格lint/风格零告警。
资源代理注明黑盒内部未计，真实全T WNS和净资源变化留给最终联合PDS。

## 6. 待定与变更

A/B/F/G验证采用full档位。2026-12-03建立并追加B的48个mapping边界图元。
联合候选A+B完成后由协调者跑一次原package/rect组合回归，再做固定PDS。
