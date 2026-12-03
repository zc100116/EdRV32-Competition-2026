# C09控制优化验证方案

## 1. 对象

gpu-v2-spec v0.44的同功能T包。C09设计记录A的shade寄存预译码，无新功能/级数。
当前仅冻结A，其余结构明确后再补充相应必要测试，不预先扩大回归。

## 2. 环境

本地Verilator严格-Wall整T lint和RTL风格；sim-vm隔离快照，-j1、顺序运行。
复用现有独立模块测试，不编写镜像RTL的控制状态单元或额外断言。

## 3. 测试项

| 项 | 行为 | 执行与判据 |
|---|---|---|
| A09 | 所有插值数值、stall/refill/empty、单/双unit及flush | 原triangle package full三个变体，逐字段比较和原停止/吞吐检查 |
| B09 | rect与triangle共享下游、混合job及背压 | 原rect_package full RC06–08，数值、首片元、steady周期不变 |
| R09 | 代理结构成本 | 同条件C08/C09 shade父模块配对，所有FF类型及RAM/APM宏分别统计 |

命令：

```sh
python3 tools/regress.py full --path verif/block/gpu2_tile/package -j 1
python3 tools/regress.py full --path verif/block/gpu2_tile/rect_package -j 1
```

## 4. 参考与覆盖

使用原tools/gpu/model/v2及package fixtures，测试和模型不改。代码评审核对译码与
新s同边沿、q_take优先、q_done保持、双unit s4 held-base及emptyquad更新。
不为不可达状态/未定义初始RAM增加检查或保护。

## 5. 通过判据

triangle周期24242/14295/14295，首268，dense1792对单unit3584/双unit7168拍；
rect15jobs/62groups/8880pixels/9327cycles、warm143/142、nearest1792对1792拍/
linear1792对3584拍。全部字段正确且周期不变，本地严格lint/风格零告警。
资源代理注明黑盒内部未计，真实全T WNS和净资源变化留给最终联合PDS。

## 6. 待定与变更

A/B验证采用full档位。2026-12-03建立；其余整族方案及最终联合回归范围待结构冻结。
