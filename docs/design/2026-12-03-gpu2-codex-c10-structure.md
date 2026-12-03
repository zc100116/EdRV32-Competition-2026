# C10：setup算术与texture背压整族优化

## 背景和问题

C09 RTL1c1cb9f18、物理88559a5f4及数据弧校正59ff848aa：PNR30588LUT/23904FF，
22DRM/47APM，原性能周期不变，6.061ns实际约束全部通过但Slow WNS显示0.000ns。
setup n_mag宽算术族66条最差0，tag QB→forward CE102条最差+0.071ns、QB→miss
RAM WE62条最差+0.131ns；reserved→rect pair CE最差+0.082ns、布线4.515ns。
前轮front/p1与插值族改善，保留C09为本轮起点。证据见C09资源测量报告。

## 约束

外部功能、source48精度、吞吐、首延迟及所有接受/输出边沿不变，不扩展width1。
DRM22/APM47不增加，不迁移存储，不增加队列容量/防御状态/检查或数据reset。
本轮统一选结构、组合验证和物理评估；不做单端点PDS循环或全局复制扫描。

## 方案与决策

### A：tex_tags三项组合，结构冻结

只改`rtl/gpu2/edrv32_gpu2_tile_tex_tags.v`，外部及公共FIFO接口不变。

1. 四bank共152位forward set/tag数据的原更新资格从`leave && miss[g]`改为
   `leave && t1_need[g]`。四位fwd_valid原reset/sweep清零及`old|miss`完全保持。
   原tag RAM仍只在sweep或miss时写，8×30bit及4×8bit相等比较不改。
2. miss FIFO仍仅`leave && |miss`逻辑入队，指针/预取/head和数据/地址不改。
   miss RAM物理WE使用`leave && miss_ready`，无miss时也可写未发布tail，绝不
   在full时写。公共FIFO的原wr_en输出接明确unused连线，不接虚假消费者，不改
   公共FIFO。原miss_wr_addr/data直接连接RAM，不新增MUX/数据寄存器。
3. 公共`go`从`pass_ready && miss_ready && reserved<=56`改为
   `pass_ready && reserved<=56`。miss_ready仍用于FIFO内部接受及物理RAM写。
   reserved位宽7、margin56、原加reserve减beat_pop、真实pass_ready保持。

forward等价依据：miss时与原相同；forward hit复制相同身份；RAM hit时当前身份
已经安装，可以成为最近forward记录。同沿load下一pass时仍保存旧T1的set/tag。
如果本次hit B替代原forward A，下一read A发生在B退休沿，已经晚于A写入沿，
无需旧forward修复。unused bank不改；stall无leave不改；valid为0时只更新不可见
数据，不能制造valid。sweep原清valid优先级保持。

tail所有权依据：FIFO full比较write与read的wrap位，非满时write_bin指向未被
队列占用的槽。fetch只读取fetch_bin!=write_bin的已发布项，因此hit物理写不被
消费；真正miss随后覆盖并发布。非满时read与tail不同址。满时tail可与head同址，
所以物理WE保留miss_ready，不能借同沿pop改成可写满槽。

冗余ready证明：正常工作期令Qm为miss FIFO未pop项数（含prefetch/head），R为
reserved。每项至少预留1beat；最后一条AR装入寄存器才pop，未pop项至少仍有一条
AR未装入，其beat不可能被beat_pop消费。不同项对应独立预留，因此Qm≤R。
go要求R≤56，推出Qm≤56<64，miss_ready恒真；R>56旧新go均假。此结论不适用于
pass FIFO：全hit能使R=0且pass FIFO满，所以pass_ready必须保留。

reset清R和FIFO指针。flush首沿使用正常期旧值；之后T1/A5清valid，leave=0，
old/new free均为1，虽清R后drain期间不再有Qm≤R，也不发生新退休。既有gpu_stop
电平契约要求排空后释放，tile_quiet依赖tex_idle及旧FIFO/总线排空，下一epoch从
Qm=R=0开始。本方案不新增调用方前提，不支持未定义的提前撤销stop。

成本：新增FF/RAM/APM/DRM均0；保留全部比较器、数据寄存器、FIFO容量及流水级。
移除go中的一项full依赖并改三个CE/WE条件，不承诺综合一定保留指定网表形态。
hit时多做空闲tail物理写，可能增加开关活动；没有功耗测量，不能声称功耗下降。
C09 tex实测5467LUT/4811FF、tags793/684，原同方法周边代理6328/4293。
目标不增加父模块面积，FF/存储保持；逻辑目标是移走forward/RAM WE的DRM比较
依赖及reserved→全局go的一层依赖。真实tag WEA、miss数据/写指针、reserved D
依然依赖miss，advance1347与rect step278负载也不会凭条件简化自动消失。

不采用：盲打一拍ready会改变满/空边界；注册next-ready会加FF并加深已有QB→
reserve算术；hit入miss FIFO会制造无效AR；不分bank写forward会破坏身份；相同
控制复制可能被合并且不消除根部链；先选tag再比较会增加宽MUX和串联深度。

### B：setup宽算术/归一化

只读结构提案ctx_e4017ea669bd进行中，尚未冻结或授权实施。结合既有流水边界、
双向减法/绝对值与归一化结构分析资源及时序，不为n_mag单条路径加额外输出延迟。

## 影响和验证

不改规格/公开接口/测试期望；A只改tex_tags一个RTL文件。验证方案见
`docs/testplan/gpu2-codex-c10-testplan.md`。本地严格lint/style；仿真及Yosys只在
sim-vm隔离目录，-j1顺序运行。无需重跑未改tagram单元。

## 状态

A提案由ctx_26033dcc2946完成，协调者核对FIFO所有权、beat预留及stop电平契约后
冻结上述三项；只读报告保留于原shade worker的build/codex173/c09/backpressure-review.md。
A从冻结cc125d75e实施完成a07af08c1，协调者审查集成c819fc3a4；严格RTL lint及
tex/triangle/rect原周期/数值/流量通过，完整tex同轮代理6312→6309LUT6、4293FF
及全部存储/APM不变。物理收益尚未测量；A保留，B提案继续，组合完成前不启动
下一轮PDS。证据见docs/reports/2026-12-03-resource-gpu2-codex-c10.md。
