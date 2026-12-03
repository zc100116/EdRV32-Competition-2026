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

ctx_e4017ea669bd提案已完成，协调者核对数学定义与现有边沿，冻结以下联合结构。
只改setup_attr numerator、plus48与新增固定norm48_signed；nb/nc、gradient/anchor
重构、APM原语、unsigned norm48以及后段common/量化不改。

#### 固定signed N48，两沿/II1

新增`edrv32_gpu2_tile_norm48_signed.v`，端口clk_i、frame_sign_i、coeff_i[80:0]、
exp_i[11:0]，输出sign_o、mag_o[46:0]、exp_o[11:0]；无参数、模式、valid或reset。
数学输入为`(-1)^frame_sign * signed(coeff81) * 2^exp`，输出与原normal整数模型
一致，零规范sign0/exp0，半数远离零及舍入进位重规格化保持。

N1组合：n=C[80]，U=C xor {81{n}}，ell=bit_length(U)，z=ctz(C)，C=0时z=81。
真长度L=ell+(n && ell==z)，span=(ell-z<=48)，差值为7位。非零时ell>=z，故此
差值精确；零时span不被消费。负数U=abs(C)-1，仅abs为2次幂时ell=z需长度加1。
C=-1时ell=z=0、L=1，不能以U=0当作输入零。

两个计数网络并行：各10个8bit小编码器及最高bit80处理；函数输入≤8bit、输出
≤4bit，不含宽运算。每类byte valid在0..4和5..9两组各作显式5项优先选择，再
与最高bit合并；leading从高组优先，trailing从低组优先。超过8组不写串行循环，
不使用generate-local unpacked数组切片。leading值和尾零值都不另存寄存器。
N1寄存C81、E12、L7、target_sign=(frame_sign xor n)1、span1，共102位，比原
101位多1；全部数据寄存器不复位。L/span与C均从同一个当前输入同沿捕获。

N2：W=C<<(81-L)，g=W[33]，B47=W[80:34] xor {47{C[80]}}，
carry=C[80] ? (!g || span) : g，rounded=B47+carry，overflow=(&B47)&&carry。
使用一套81位变量左移窗口、一套47位取反/XOR和原宽47位round加法，不加第二套
shifter/宽abs/丢弃位动态mask。L=0输出原规范零；overflow输出2^46、E+L-46；
其余输出rounded、E+L-47，sign使用target_sign。指数12位模语义保持。

负数舍入证明：令m=abs(C)、k=L-47>0，A=floor(C/2^k)。目标幅值由~A加carry
获得；g为C的k-1位。m/2^k的小数分别0、(0,1/2)、1/2、(1/2,1)时，carry依次
为1、0、1、1。span等价于低k-1位全零：非幂时L=ell，条件z>=L-48等价于
ell-z<=48；负2次幂ell=z，span恒真。L<=47时无丢弃、g=0，负数carry1恢复精确
左移幅值。最小signed81的-2^80有ell=z80/L81，不需先在81位signed中形成+2^80。
输出overflow与原一次重规格化相同，不二次独立舍入。

#### numerator与plus接入

numerator保留四APM、两组68位hi/lo重构和原n_exp，在原E7/E8只寄存
signed68 D=P1-P2，删除diff21和68位abs选择；原sign位改为frame=v_r[7]。
送na的是D符号扩展81位及frame；x使用D，y通过frame翻转得到-P1+P2。
signed49×signed18完整积P范围[-2^65+2^17,2^65]，差值绝对值<2^66，signed68
不溢出、不丢低位；b=-2^17不预取负。旧n_mag可重命名n_coeff，不能将符号系数
误零扩展。na用新模块，两沿输出仍E9/E10，valid/bank/meta/APM使能完全不动。

plus第1沿保留对齐Q50/r1、big50、exp和全部零操作数旁路；删除neg_big51，
原a_big/a_sign/b_sign三个FF改为sub1和big_sign1。
sub=a_sign xor b_sign；big_sign由原a_big选择对应输入sign。
第2沿只作52位和：S={00,big50}+({00,Q50} xor {52{sub}})+(sub xor r)。
sub=0得B+Q+r，sub=1得B-Q-r；S52寄存，frame寄存big_sign，其他旁路/exp不变。
B、Q+r均<2^50，同号和<2^51，需要signed52，不能把原unsigned51当signed51。
删除back、borrow、forward选择和宽幅值MUX；第3/4沿使用S符号扩展81位的新N48。
原norm_zero两拍改检测S52==0，全部旁路原样保留（含未正规化mag、sign、exp、len、
两级延迟及syn_srlstyle属性），不能强行正规化旁路非零数。

边沿总表：E7/8 signed D → E8/9 signed-N1 → E9/10 N48结果；gradient E15/16、
anchor E20/21保持；plus E22对齐/E23 signed和/E24 N1/E25输出，再次使用为E27/
E28/E29/E30，common E31与后续32/36/37/41及COMMIT43保持。II1不变，x/y不是空拍。

#### 成本与未采用项

声明FF：numerator0，na span+1，plus删除neg_big−51、控制−1、S51→52 +1，
plus norm span+1，合计−49；实际映射可能已删常量/重复位，不能保证物理减49。
两处signed N48各加10个byte尾零编码器和7位元数据运算，N2各有47位XOR；nb/nc
不加尾零逻辑。APM/RAM增量0，不增加正常/备用两条路径。
父setup C09实测8271LUT/5090FF/18APM，同方法代理11032/5057；目标整体面积和
FF不增长、算术关键级减少，必须完整配对父级，不能只算删掉的运算不计新计数器。
允许实测后否决候选，不能为凑预算改精度/加拍/扫描变体。

保留nb/nc与gradient/anchor：带权cross重排需+12声明FF并延长末级carry，不采用；
也不采用单差后同拍宽取负、排序后减法、APM18bit预取负或postadder模式变更。
新N1的计数/元数据可能成为临界族，符号位分发和barrel中原零常量变为符号扩展
有成本；当前APM单负载2.244ns长网没有先验保证会缩短。需联合PDS检查全族。

## 影响和验证

不改规格/公开接口/已有测试期望；A只改tex_tags，B改setup_attr/plus48并新增
norm48_signed及其小量直接整数参考测试。协调者更新共享filelist，worker更新
setup单元runner的源列表。验证方案见
`docs/testplan/gpu2-codex-c10-testplan.md`。本地严格lint/style；仿真及Yosys只在
sim-vm隔离目录，-j1顺序运行。无需重跑未改tagram单元。

## 状态

A提案由ctx_26033dcc2946完成，协调者核对FIFO所有权、beat预留及stop电平契约后
冻结上述三项；只读报告保留于原shade worker的build/codex173/c09/backpressure-review.md。
A从冻结cc125d75e实施完成a07af08c1，协调者审查集成c819fc3a4；严格RTL lint及
tex/triangle/rect原周期/数值/流量通过，完整tex同轮代理6312→6309LUT6、4293FF
及全部存储/APM不变。B已完成fd8e2b9c7，审查集成cc0faae54；新边界204/16、
setup3048/13450和含A的package/rect原周期通过，完整setup同轮10968→10915LUT6、
5057→5013FF、APM/RAM不变，新增计数成本已包含。物理收益尚未测量；A/B保留，
组合交叉评审ctx_32f844af8535完成，无新增功能/周期缺陷发现；固定C10任务卡
冻结进入一次联合物理测量。证据见
docs/reports/2026-12-03-resource-gpu2-codex-c10.md。
