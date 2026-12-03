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

### B：front/setup跨p1搬移顶点重排（已冻结，可实施）

选择复核中的F1及三并行比较器：不增加级数，保持3个32位8:1字选择器、3套FP32
译码和9个byte编码器。将原p1之前的3个32位3:1顶点重排移到p1→p2，p1按物理
顶点保存，p2恢复原逻辑顺序。不改变读口、VRAM、APM、meta/valid/bank、issue节奏
或COMMIT=43。后段n_mag、norm48、common/量化全部保持，不能为p1改善挪占其边界。

内部接口冻结如下，外部tile端口与规格不改；不保留旧/新双接口或兼容模式：

| front输出 / setup输入（tile同词干wire） | 宽度 | 含义/采样 |
|---|---:|---|
| attr_raw0/1/2_o / _i | 各32 | 物理顶点0/1/2的当前FP32原字，未flat/swap |
| attr_vertex0/1/2_o / _i | 各3 | 逻辑顶点0/1/2分别选择哪个物理顶点的one-hot |
| attr_flat_o / _i | 1 | 本次为flat颜色属性 |

删除原attr_f0/1/2及front九位vertex_sel寄存器；lane_sel八位仍在b_read边沿捕获。
front的mapping在issue相位由issue_tag_r（不是已推进的next_tag_w）、flags_r[7]、
b_prov_r、b_swap_r形成：flat仅RGBA tag1..4，三个sel均选原列表provoking；非flat
sel0=001，sel1/2按swap取010/100或100/010。raw0/1/2直接取selected_w三个32位字，
不在front重排。back-color的beat/lane选择保持原实现。

setup在原p1捕获边沿同时保存9位mapping和1位flat（数据寄存器无reset/valid副本）。
原front九位移到这里，保守控制成本净+1FF。R读边沿→I=R+1 issue/p1→I+1 p2→
I+2 p3全部保持。I边沿后的b_bank释放、下一属性读等不得改变本属性p1 mapping。

输入段局部范围（包括所有8位E模式的保守电路范围，不扩展规格数值域）：

- er=max(E,1)−150，范围[−149,105]；ep的normal为E−173，subnormal为L−196，
  zero仍编码−196，总范围[−196,82]。p1_er/p1_ep均改为signed9载体，三套译码不变。
- eligible[j]=!p1_zero[j] && (!p1_flat || p1_vertex0[j])。flat必须排除非provoking
  顶点，即便它们指数更大；所有eligible为0时common=0。其余最大值对swap不变。
- 三个signed9比较ge01/ge02/ge12并行，再用eligible和比较形成one-hot winner，
  同值按物理0/1/2优先；common9由三项与或选择。不得串行扫描winner。
- p1后的mag24/er9/sign1/zero1各按mapping做3:1，三顶点共105个位函数；不重排ep。
  必须先选择ordered_er，再计算ordered_er−common；不能先算三个physical_shift。
- 被选择的非零项有common≥er+L−47，所以shift≤46，下界≥−231；零的er=−149
  也满足此界。因此p2_shift用signed9。flat的未选择物理项不满足这个上界，不能
  错把它的shift窄化后再选。p2_e仍10位，由common9符号扩展；p3对齐入口将shift9
  明确符号扩展为原11位参与right计算/符号判断，原舍入和48位输出不改。

范围化简名义少12位数据FF，mapping迁移后新增flat1位，合计声明净−11FF，但工具
可能早已优化冗余符号位，保守成本按+1控制FF评价。3:1位函数96→105，比较器由
2×10位串行变3×9位并行；不把这些结构数字当作净LUT承诺。front+setup配对代理
目标接近或低于C08合计13008LUT6/5883周边FF，允许为明确减少一层输入mux付出小量
逻辑，但必须完整报告差值，不隐藏在单模块或黑盒统计中。RAM/APM新增0。

原生C08补充证据a1430ee6（本地fa148b480）确认输入族回退含logic/skew和后续网段
变化；C07/C08最终均全路由，未证明DRM引起拥塞。C09暂保留四个tag DRM，不进一步
迁移存储。A/B合并验证后才下发一次固定PDS，关注p1全部字段、p2映射/shift/zero、
n_mag/norm/common/量化、插值D/CE和tag路径族，不仅看新最差端点。

## 影响和验证

涉及shade内部控制及front/setup/tile内部连线，不改外部规格、端口和周期。
验证见gpu2-codex-c09-testplan.md。
所有仿真/Yosys在sim-vm隔离目录、-j1，本地仅lint/风格。沿用原独立package与rect
package，禁止改模型/期望来适配实现。新候选是联合物理评估的输入，不是采用结论。

## 状态

2026-12-03：A完成210199f96，审查后集成26eac3540；原package/rect数值与周期保持，
净控制+6FF。同轮代理9554→8455LUT6/+6FF，基线比历史9600少46、原因未定位；
不把代理当物理收益。B完成b2434c9ac并集成1c1cb9f18，代理front/setup合计
+114LUT6/−7FF，接受为移走输入级顶点MUX的候选成本，待整族物理验证；原周期
保持。组合package/rect回归各1PASS/0FAIL，交叉源码评审完成且无具体缺陷发现；
冻结一次固定C09联合物理测量，复用Windows worker，实际面积/时序结论仍待取得。
测量证据见
docs/reports/2026-12-03-resource-gpu2-codex-c09.md。

### C09物理结果后的选择

固定结果88559a5f4已集成049e1e2ea。相对C07，PNR减少826LUT/495FF，代价仍为
C08引入的4DRM；相对C08再减556LUT，DRM不增。原全部周期不变，实际6.061ns约束
All Constraints Met，Slow显示0.000ns。不能将0.394ps的165MHz约束取整差当明确
违例，也不把显示零余量称为精确165MHz有可靠余量。

采用C09作为后续优化起点，保留C07作正裕量基线；这不等于全GPU/main验收。
这次front输入族和插值族均改善，保留A/B结构；不回到全局复制开关扫描，也不为
名义频率尾数单独更改约束重跑。剩余问题一起从三类机制评估：

- setup产品重构/双向宽减/绝对值选择串联，以及APM到逻辑的低扇出长网；
- tag DRM出数后的宽比较、miss写使能与forward/queue控制；
- reserved/ready跨texture、shade和rect_walk的高扇出背压传播。

先并行形成同周期整族结构提案，明确寄存器/算术/选择成本、真实数据弧和边沿，
再统一选择下一批实现；无方案冻结前不启动下一轮物理测量。DRM维持22，不增加
容量或额外保护状态。报告中的CLKB launch分类只校正既有证据，不新增测量。
