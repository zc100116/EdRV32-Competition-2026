# GPU v2 G 时序收敛结构选择
本文前半保留R2选型历史；最新规则为资源优先、150MHz设计/165MHz实测、代理只参考，最终状态见文末及面积候选R3分母表。
## 背景和问题
卡118（DUT250d7952a+a9ca1e228）PDS前200条均跨batch描述字、post选择与cache异步读，最差17级/69.6MHz；要求整包全部端点收敛，不能仅修前200条。
本轮必须保持完整D1中间256顶点≤37.9拍/顶点、14APM、≤27DRM、G本体≤28600LUT/25000FF；可选减面积项只列，未实施。
PDS层次原文u_geom为28803LUT/23752FF；bin+clear_bbox+draw为28612LUT/23311FF，差额是包顶控制。以下按更严格的整个u_geom目标计，不隐藏包顶。
## 约束
外部接口与DDR字节格式、64项全相联FIFO、14context静态排程、4lane/2SFU保持；G2-05尾块初值为8×1024×36、32位word独立写，偏离需先ask。
异步LUTRAM的地址路径必须穿过寄存器，普通逻辑≤7级、RAM出口≤2级；地址根≤8、叶≤16。现cache地址单网扇出1026。
## 时序方案选择
| 方案 | 结构/资源（估计，非测量） | 周期和风险 |
|---|---|---|
| A：保留LUTRAM cache | 拆成64×16原生叶，读slot地址每叶6FF、64叶，另有区域根/字段选择/响应寄存；写地址在STORE入源阶段预先分发，metadata独立第7字段bank；clip同样分片 | cache读/应答需多级寄存；cache+clip新增地址/控制FF约1500–2000；先将SFU scratch数据捕获retime为5位地址（结构省854FF），再将field/result整组捕获移到三操作数选择之后（结构再省约288FF，保持原边沿），抵消地址复制；额外字段选择LUT须实测 |
| B：尾块4×64位+同步cache（仅候选，须批准） | bin改4×512×72，两个32位word分别放72位的两个36位半字；尾块仍480有效行。腾出4DRM，cache以2×512×72保存512×128，合计DRM28→26；cache的1024个PDS LUTRAM LUT释放，同步输出提供读应答保持 | 96位item恰为一个完整64位字及一个半字。对半字的RMW读安排在既有S_CHECK沿，S_INSERT沿写，与metadata检查重叠，目标不增加append周期；flush两次32B读取和DDR格式不变。整个D1需RTL实测，不以容量/周期估计宣称达标 |
B只使用既有ip_ram_gpu2_sdp72，无byte-enable新IP；半字读改写保留邻字，未使用尾字在flush时仍按原计数补零。
同步cache方案避免对1024个物理LUTRAM地址负载增加大量fabric FF；可复用现有copy_data_r作为统一读回应答寄存，ready/owner由寄存状态驱动。
### B的具体端口安排（msg_02e9ee110934批准，已实施）
每tile列表块64B共16个word；旧8个word bank各用2行/tile，共480有效行，1024×36 IP的一半行未用。合并相邻word为四个64bit bank，仍480行，放入四个既有512×72 IP，容量与字段均足够。
每72bit字的两个36bit半字各放32bit word及4个padding零。原96bit item的三个word分布到两bank，只有一个bank需保留邻word；在既有S_CHECK沿读取该bank的目标行，S_INSERT沿与另外完整word对一起写，使用SDP旧字读语义，不新增append状态。
FRAME_END仍读每tile的两个行，按原8个32bit word重组两拍DDR数据；word15的next/count仍由flush逻辑覆盖，空tile首块/后继先分配/B响应顺序不变。
腾出4DRM，其中2个保存同步cache512×128；其余可用1个SDP72保存bin metadata：block地址低6位、pixel包地址低7位由规格2.2/2.3保证为零，保存26+25+4=55位，共256行，读出补零，无新增校验。
metadata的同步读安排在append接受或seal/ADVANCE交接沿，替代旧的异步读；LOOKUP仍在下一沿捕获。pixel地址比较先分两半捕获匹配标志，CHECK合并，避免RAM出口宽比较；目标不增加原bin lookup/append沿数，需RTL实测。
该分配总DRM由28改为27（尾块−4/cache+2/metadata+1），预期释放cache1024与metadata272个PDS LUTRAM；实际LUT净值含RMW/data mux，不能按释放数直接宣称净节省。
cache同步读后的post运算重排拟放到现有operand FF之后，直接捕获原始vec4再按phase重排W/坐标，避免RAM返回端串联mask、来源、坐标三层选择；保持原算术发射/返回边沿。读请求接受到返回期间固定原operand/pack类别，不能改变已接受的字段。
## 可选减面积清单（只列不做；按估计LUT收益，再列FF收益）
所有候选的节省均为估计上界/区间；PDS实测子单元仅作为输入，不把删子块数字当整包综合净值。周期只列局部结构变化，完整D1均需RTL实测。
| 排序/模块 | 候选 | 估计LUT/FF节省 | 周期代价及审批 |
|---|---|---|---|
| 1 math/SFU | 两个SFU算术engine改一个 | 单个已测1454LUT/1117FF/2APM；加scale/control可能约1600LUT/1200FF，ROM不省 | 当前II4可能变II8，须重排预约/微码；改变既定2SFU结构，用户决定 |
| 2 index | 64个只用row0的16×32 LUTRAM标签改64×32 FF | 释放实测1024LUTRAM LUT，增加2048FF，比较树不省 | 查询/插入边沿可保持；单独做会突破当前FF余量，不能自行实施 |
| 3 front | 四个并行32bit属性选择器串成一个，复用buffer低128位逐word组装 | 约288–480LUT（3×32×3至5个LUT/位），新增约2个计数FF | 每vec4从1次选择变4微步，局部+3拍/向量，DDR RREADY可能延后 |
| 4 math | G专用native输出固定ready，去掉十个16×32返回队列，保留通用probe版本 | PDS队列160LUTRAM LUT（代理80）及估计约100控制/选择LUT；新末级数据/valid162FF减旧指针/计数等129FF，约净增33FF | 可保持12/16边沿；必须重测credit/返回相位，不能改通用FP32背压契约 |
| 5 SFU（FF收益） | 87级ID/op移位按II4相位压成约22级粗粒度历史，加固定相位tap选择 | 数据历史609FF→约154FF，最多约455FF；加tap mux/区域控制后净值较小，估计增加数十LUT | 目标不变II4/各响应延迟；必须逐tap验证，当前未做 |
| 6 post（FF收益） | 删除只写内部metadata、未被消费的Z outcode两位 | 最多28FF及少量选择LUT，需检查flat/快照所有内部消费者 | 目标0新增拍；未实施，不能把未消费假设当已验证结果 |
## 决策
A已实测失败：D1=47.980469拍/顶点。协调者msg_02e9ee110934批准B并修改接口记录G2-05；1279ff08d/bfe293ab2实现B，D1=34.898438，bin旧/新12类延迟完全相同；可选减面积清单仍未批准、未实施。
### clip地址分发（msg_97483a021866批准，已实施）
原8个256×16异步叶拆成4页×8列共32个64×16叶，容量和512代理LR不变；每列8bit读/写根，四个6bit叶地址、四个写使能叶，页选择各2bit。物理根地址每位只驱动4叶FF，叶地址/写使能各驱动16个LUTRAM；地址不经组合逻辑进入物理读口。
读路径为根→叶→既有a_r/b_r，页mux及平面分量mux位于RAM之后两级以内；法向分量选择提前到a_r/b_r低32位捕获，math输入不再选择XYZ。W检查读取b_r，避免RAM出口分类直接驱动FSM。
写地址根→叶，调用者保持原始128bit数据至实际写沿；不增加128bit队列。host读接受/返回握手复用b_r，host写完成握手锁定draw的source owner；copy/intersection推进与真实写入沿一致。
新增FF按地址根128、地址叶384、页16、写使能40、component8、捕获使能16、局部阶段4、parent owner/field8，共604个结构FF；状态机映射差额须实测，不把Yosys合并复制算成物理节省。
批准条件：纳入25000FF/28600LUT/27DRM上限，完整D1≤37.9，全端点统计；新增32三角形中16跨近平面用例，改前36118拍/1128.6875拍每图元，当前R2实测48647拍/1520.21875拍每图元（+34.689075%），完整D1仍35.152344；clip全部端点普通4/RAM2级。
### SFU返回标签切分（已批准并实施）
现有5bit返回ID从SFU队列异步读后，再查G的两份32×16 caller-tag RAM，形成两个串联异步RAM；RF/clip/post数据选择继而超过RAM出口2级。
提议SFU回显完整15bit `{owner, tag14}`，内部32-entry分配ID仍5bit、II4及56/79/102/91拍不变，G外部4.1/4.4/4.5不变。
将G的两份caller-tag RAM搬到SFU内：accept时捕获15bit tag/两份5bit分配ID及两份write-enable，下一沿写；每engine从已寄存complete_id前一stage预取tag并在原scale_tag捕获沿采样，无额外结果拍。
SFU metadata去掉原5bit caller-tag，21→16bit；issue_meta20→15、complete_meta220→165bit，完整tag只走两级scale_tag和47bit返回队列，不随所有中间算术预约移位。
返回队列同native实现预取下一项/寄存队首，三个16bit区域读写地址独立FF；第三区域15bit tag用现有word16代替word5。协调者msg_b35ce9573573已批准结构及tech meta/queue、旧probe、对应IP说明文件归属；b680c9ee1已实施。
实测：两份tag RAM迁移不增加容量，metadata每份省3代理LR、队列每份增加5，净+4代理LR；FD数+216但SRL等效FF−220，整个tag批净−4等效FF，优于原+80–150估计；仍需PDS核实。
替代是保留SFU的5bit回显，在G的第二次tag查找之后再加结果拍；这改变静态返回排程/后续依赖边沿，且RAM地址仍需提前寄存，因此推荐完整tag随队列返回。
## 影响
选择B会偏离G2-05尾块bank初值，修改bin/fields、内部读应答与文件列表/IP实例清单；不改变4.1/4.4/4.5端口或记录/列表分配顺序。
## 状态
B已实施并逐字节通过，冻结7c5aba6fb整包代理0超限、最差7/2；卡118 R3实测162.31MHz，G本体27662LUT/23530FF/14APM/27DRM，满足150MHz设计点，165MHz余9条已知负余量；最终零周期面积版留整GPU测量，见同日geometry时序RTL报告。投影系数的operand/pack异步读口改为两个副本，各读地址由16个分区FF直接驱动；增加两个32×16叶（16代理LR），消除return-ready/context选择到物理RAM读地址的组合路径。

### 最终零周期面积（已批准并实施）
81c4e2e93仅给G使用固定消费的native模块，保留4scalar/3DP与12/16边沿，通用FP32及背压契约保持；native十个queue删去，G的queue仅64个index标签。
a0f9783c8核对完整消费者后清零metadata[102:101]，删除14context各两位Z outcode；Z inside判定仍直接消费phase1结果，DDR布局不变。9c8f70926将被PDS保留的opcode五FF缩为两动态位，同沿拼常量。
最终Yosys相对R3 −259LUT/−77等效FF/−80代理LR，core7492/256、完整8999/256、半裁剪48647/32实测不变；实际净PDS资源和165MHz余量留整GPU。未实施标签FF、属性串行、单SFU，取舍按R3实际分母列于build/grg/area-candidates-r2.md交协调者判断。
