# C09：控制预译码与整族路径优化

## 背景和约束

C08组合保住了功能和周期，但165MHz WNS−0.106ns，PNR仅减少270LUT/496FF并增加
4DRM，未替代C07。shade扣除四个直接子树后的剩余层次只减少56LUT，且s_r/q_row
扇出升高。C09沿用同功能、同吞吐/首延迟、同数值精度、同存储容量，不扩展width1。
基于C08源码形成候选，最终仍与已通过165MHz的C07比较，不把C08失败当作可接受基线。

## 可选方案和决定

19位三组等价FF可被合并到7位；已有PDS资料不能保证保留三个物理驱动。
按真实消费者时段分为12位控制会增加D/CE逻辑，且不可消费周期的不同状态仍不保证
物理分区。当前选择单份7位预译码，不用keep/preserve/maxfan或全局复制开关。
不声称此选择必然改善扇出；它把重复比较移到既有状态边沿，并简化宽操作数选择。

### A：shade单份预译码（已冻结，可实施）

保持全部s_r/q_take/q_done/proceed更新、upd/out0/out1使能、12组b/r/out/exp、plane
RAM、预读/slot/job/payload时序不变。增加单份7位控制，p=s[1:0]：

| 控制 | 有效状态函数 | 负载 |
|---|---|---|
| rsel | p==0 && row | 12平面lhs的r选择 |
| bsel | p==2 或(p==0且非row) | 12平面lhs的b选择 |
| ysel | p==2 或(p==0且row) | 12平面梯度选择 |
| double | p==0 | 梯度左移1位/原值 |
| start | s==0 && first | start/sum选择 |
| row_write | first或row | 原upd下r写资格 |
| held | s==4 | 仅texture unit1三个平面的out选择 |

q_take优先：与原s装0同沿，用quad_row和旧first_next产生新的选择。否则仅
proceed且非q_done时根据s+1更新选择，row使用当前q_row。stall和q_done无refill均
保持。row_write只在q_take装入，quad内保持；start在推进时清零；held在新s=4时为1。
reset/flush与s同优先级，bsel/double=1，其余0；不增加数据复位。不得直接
ctrl<=decode(s_r)造成一拍滞后。若q_first_r/op_w替换后无消费者，删除死声明和赋值，
不为保留冗余状态编造消费者；q_row保留供下一状态选择。

所有运算仍为原位宽模2^W，fixed为42/26/26/26/26/31，texture为6×62：

```text
lhs = rsel ? r : (bsel ? b : out)
gradient = ysel ? gy : gx
rhs = double ? {gradient[W-2:0],0} : gradient
sum = lhs + rhs
base = start ? initial_plane_value : sum
原upd: b<=base; if row_write: r<=base
原out0: fixed与T0 out<=base
原upd_out: T1 out<=held ? b : base
```

每平面一个原位宽加法器，lhs最多两层mux、rhs梯度与移位各一层。start已包含
pass0/op0，所以F/T0无需再由op选择base/sum。T1单unit1时仍在pass0，dual pass1
s4只读旧b，不重复base更新。emptyquad仍在s0更新全部base，输出仍由原empty使能
禁止。refill同沿旧控制完成旧quad，新的控制供下一周期，不加bubble或capture级。

资源目标：相对C08新增控制FF不超过7位，数据FF/RAM/APM增量0；若删去死状态，
报告净声明增量与工具实际FF差值。shade周边LUT6尽量不高于C08的9600，但不是硬门禁；
代理仅筛查结构代价，不能再把代理下降当作Pango收益。每级仍一条宽carry，不串联
两个宽运算；当前数据操作数选择不得依赖晚到的proceed/ready。必须报告FF与选择器
代价及所有既有周期，不擅自改成12/19位或新增复制提示。

### 其他整族改动（尚未冻结）

front/setup选择/编码复核及原生D/CE/DRM证据补全仍在并行进行。tag存储暂保留C08
作为候选输入，不新增DRM。待回收这些证据后决定其余联合结构，不因A完成立即跑PDS。

## 影响和验证

只涉及shade内部结构，不改规格、端口和周期。验证见gpu2-codex-c09-testplan.md。
所有仿真/Yosys在sim-vm隔离目录、-j1，本地仅lint/风格。沿用原独立package与rect
package，禁止改模型/期望来适配实现。新候选是联合物理评估的输入，不是采用结论。

## 状态

2026-12-03：A结构和测试冻结，准备复用原shade worker实施；其他部分仍在分析。
