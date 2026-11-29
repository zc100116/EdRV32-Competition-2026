# GPU v2 G 时序收敛测量（2026-11-30）
基线RTL250d7952a+a9ca1e228；PDS卡118 ea7751963，汇总2aa11a481；当前轮尚在开发，不宣称完成/通过。
PDS PG2L200H-6、4.545ns，G整包u_geom为28803LUT/23752FF/14APM/28DRM；含探针29251/24988；WNS−9.825ns、69.6MHz。
Yosys 0.67+94，原34371LUT/19223FF/14APM/28DRM；新工具verif/block/gpu2_geom/timing.py读取该次mapped JSON，不生成或比较周期模型。
端点枚举包含FD的D/CE、同步RAM/APM输入、包输出；异步RAM将rd_addr依赖传到rd_data，同时另追RAM数据出口；CARRY4按逐输出位的真实低位依赖传播，不把高位输入错误连到低位输出。CLK/异步reset不计组合setup级数。
工具更正：synth_xilinx把固定抽头流水链压成SRL16E；旧工具把D→Q当组合边，误串多拍逻辑。现把SRL视作时序边界；各存档网表的SRL抽头地址全部为常量。旧8113/4019及6515/3732、7663/3520、5225/1337计数作废，不计作RTL收益。
正确基线：65744端点，普通LUT>7为6024、RAM出口>2为3895，最差21/10级；用保存的同一JSON重算，不改RTL或周期。
复现：python3 verif/block/gpu2_geom/timing.py edrv32_gpu2_geom build/grg/before-r2/edrv32_gpu2_geom；省略第二参数则读取build/grg/resources当前网表。原始timing-r2-srl-{before,native,tag}.log及各JSON/TSV在独立仿真目录中，交付时归档build/grg/remote。
修改后全端点数：待实现完、重新Yosys测量；目标两类超限均为0。当前仍未通过，不能只用PDS前200条或新post单元代替整包。
必要切分：post请求先注册已选context/phase/slot，单独寄存native/RCP可就绪状态；消除raw_grant和下游ready到context优先选择的组合串联；RCP请求仍独立队列。
利用每批FIFO miss槽连续的既有规则，post起始捕获first_slot，slot=first_slot+context（mod64），删除14份重复slot寄存和descriptor重读；不改变FIFO替换/引用寿命。
不执行未启用的tex向量MUL，字段打包仍写规定零；未增加算术/缓存，数值数据源和外部接口不变。
SFU RSQ种子索引的8bit除3改成base16分解：高nibble除3及余数，再将余数拼低nibble做6bit除3；只取原来使用的商低6位。三张≤6输入的小逻辑表，两层LUT，无新增FF/延迟。
每个新增控制FF及抵消：selector payload16FF、native eligible14FF；RCP eligible取代原issued位。post slot84FF替换为first/pack/stream三个6bit游标，另删init5与batch2，共净减约43FF（RTL结构计数，综合后核对）。
首轮仅寄存选择、原SRAM组织：完整D1中间256=9686拍/37.835938，107命令/9帧/8278写beat逐字节通过；RCP及独立纹理后续重排版本9678拍/37.804688，仍通过。
first_slot去重及native/SFU独立操作数选择：107命令/9帧/8278写beat/3585读beat通过；完整D1中间256=9678拍，37.804688拍/顶点。
生产post逐位单测416算术/128交点/48投影/512bbox通过；SFU768请求/4411预约通过，II4和56/79/102/91拍不变。
SFU scratch捕获由32位数据+32位前推移到5位读地址，14bank结构省854FF；field/result整组捕获移到三操作数选择之后，metadata地址提前，结构再省约278FF；均不增加边沿。
已提交：0de9f7ea9（RSQ除3）、6200ddeaf（SFU切分）、b504da60b（post控制与独立math数据选择）。
首轮全G代理34411LUT/18309个FD/14APM/28DRM（比原+40LUT/−914FD）；早先端点统计未正确处理SRL，不能用来宣称收敛。
原始首轮日志及timing.{json,tsv}保存在build/grg/remote/r2-stage1；复现resources.py edrv32_gpu2_geom，再运行timing.py。代理不替代PDS资源/频率。
原生FP32返回队列的下一项预取/队首寄存：2048混合请求及随机背压通过，12/16拍不变；结构新增160数据FF和10个16位区域选择FF，切断队列RAM到RF/clip/post的跨模块路径；整包107命令/9帧逐字节及0告警lint通过，D1仍9678拍。
正确口径各批次（普通>7 / RAM>2）：a75c888de原生队首为4720/3396，b680c9ee1完整SFU caller-tag为4321/1213，分别保存mapped JSON后用同版工具重算。
caller-tag结构经msg_b35ce9573573批准：G两份tag RAM迁入SFU，用寄存complete_id预读，在原scale边沿取15bit tag；metadata21→16、issue20→15、complete220→165，队列47bit用三个既有32×16 IP及寄存队首，不改物理IP几何/名字，II4及各返回边沿不变。
SRL等效FF另报：基线19223FD+2236=21459；native18481+2193=20674；SFU tag18697+1973=20670，SFU这一批净−4等效FF。不能把FD数直接当PG2L最终FF，也不能只凭代理差额宣称PDS预算通过。
SFU批代理34333LUT/18697FD/14APM/28DRM，41个word16、0个word5，2776代理LR；768/4411预约及107命令完整字节回归通过，G与旧SFU探针lint均0告警。
2c4e71696在V/B空闲或交接沿预捕获描述字，绕过当沿front seal；三个FIFO delta分类ready寄存及B_QCLASS隔离metadata仲裁。首版额外启动等待曾使D1=38.003906，已消除；现D1=9693/256=37.863281，107命令/寿命回归通过。
该批加byte比较初版代理34242LUT/18852FD；64435端点，3997/1548，最差14/8；普通较SFU批减324而RAM增335，仍失败。byte比较的全局共享预解码仍拉长RAM出口，正在改保留3bit相等项后按6项归并，恢复每tag两个match FF，删除新增128FF。
保留3bit项的index单元代理1703LUT/317FF/512代理LR；3251端点，0/0、最差2/2级；全G该版本仍在测，不能用独立index代替整包。
bf547639b的FMA/MUL末级指数改为在原指数FF位置预计算8bit bias及overflow/max两个标志，位数仍10，避免尾拍串联10bit加一、8bit加bias和overflow比较。10157标量/2048向量/2850对齐/59508归一化及SFU768均过；完整107命令仍通过，D1=9693拍。
71a4336ed保留比较项并恢复两份match FF；与指数bias合并全G为33720LUT/18724FD+1973SRL等效=20697FF/14APM/28DRM；64051端点，3541/1243，最差14/7；较byte初版减少456/305，仍未通过。
A的真实cache读实现：8字段×8列的64个新64×16 LUTRAM、两级地址分发与返回捕获、每byte字段选择。结构新增cache648FF、parent phase/owner/mask12FF及post请求类别2FF；写地址分发尚未接，不宣称A已完成。
首测write8的sx错误：旧post请求/授予是当拍接口，接受后类别仍可从operand切到pack；现接受时锁定类别，并在共享reciprocal端口被pack占用时持有已捕获的数据。增加在途slot/field稳定性检查，修复后107命令/9帧/8278写beat逐字节及寿命检查全部通过，lint0告警。
A修复后的完整D1中间256=12283拍，47.980469拍/顶点；整DRAW75616/1536=49.229167，明确不满足37.9上限。增加写地址分发前读延迟已超限，不能据此宣称可接受。
未锁类别的中间网表（不作为功能通过版本）34902LUT/18880FD+1973SRL=20853FF/14APM/28DRM；端点1539/1039、最差12/6；锁类别后的当前网表及逐位单测仍在测。独立fields1422LUT/148FD，0/0、最差2/2；PDS保留区域复制时fields结构648FF，Yosys合并同值地址后148FD，不能把差500算作物理节省。
9700d63e8锁类别版本最终代理34949LUT/18882FD+1973SRL=20855FF/14APM/28DRM；65782端点，1493/1062、最差13/6。相对前一功能通过版3541/1243，减少2048/181，仍未达0/0；LUT增加1229，D1失败，未获接受。生产post单测416/128/48/512全部通过。
日志resources-r2-cache-lock.log/timing-r2-cache-lock.log及该网表的timing.{json,tsv}已归档build/grg/remote/r2-srl-fixed；A为失败实验，随后由下述获批B取代。
当前只完成控制第一步，cache/LUTRAM物理读口复制、clip、其余math内部超限端点尚未修完；所有新增拍/寄存及最终资源/D1将随实际结果补齐。
结构选择及只列未做的math/SFU/index/post/front减面积清单：docs/design/2026-11-30-gpu2-geom-timing-convergence.md；尾块bank初值的变更须先ask。
B经msg_02e9ee110934批准：尾块四个64×480行复用4个SDP72，元数据55bit复用1个SDP72，cache复用2个SDP72，总27DRM；接口记录G2-05已由协调者修改。
1279ff08d实现tail半字RMW、元数据预读；bin_perf用320请求/160个模型DDR beat，对比9700d63e8与新实现，12类latency分布逐项完全相等，未增加bin周期；日志bin-perf-B.log。
bfe293ab2实现cache同步单拍返回及请求/返回重叠，post保存10bit在途描述；native、SFU、短通路独立仲裁，同拍可分别服务V/B，仍只用既有14APM。短通路独立tag增加45FF，防止不同端口同拍请求相互覆盖tag。
完整107命令/9帧/8278写beat/3585读beat逐字节通过；D1中间256=8934拍/34.898438，满足37.9上限；core仍7492/256=29.265625、5.125467M/s@150。
datapath416/交点128/生产投影48/bbox512及全部顶点ISA回归通过；新增三通路同拍请求与12/56拍重合返回逐位/tag检查通过；lint0告警。日志{block,datapath,vertex,perf,lint}-r2-B-ports.log。
B ports代理33604LUT/18708FD+2039SRL等效=20747FF/14APM/27DRM/1432代理LR；63907端点，2074/1504超限，最差13/7。相对A减少1345LUT/108等效FF/1DRM，但RAM超限增加442，不宣称时序通过；网表存档build/grg/r2-B-ports。
d756379ab把PROGRAM RAM先捕获opcode/index八位再译码/启动；post reciprocal复制为operand/pack两个32×32读口，16个区域读地址FF直接驱动物理端口；增加16代理LR，消除return-ready到读地址组合路径。用户面距离32bit+context4+valid捕获后分类，不再延伸RAM出口。
aa1b52041把DP加法器低三位对齐移至E1、LZ移至E2、全归一化/指数分类置E3、E4仅RNE，保持4拍；10157标量/2048向量/2850对齐/59508归一化及生产datapath均通过。
这批完整107命令逐字节通过，D1=8938/256=34.914062；代理33749LUT/18806FD+2039=20845等效FF/14APM/27DRM；64242端点1038/875，最差12/6。相对上一批普通超限减1036，RAM超限减629；仍失败。网表build/grg/r2-add-user，日志*-r2-add-user.log。
裁剪重场景：32独立三角形中16个顶点跨近平面，原1128.6875拍/图元（36118拍）；32叶+host握手首版1519.125拍/图元（48612拍），增加34.592%。112命令/10帧/8570写beat/3643读beat逐字节通过，D1仍8938拍。
clip首版独立代理1896LUT/834FD/512代理LR，3579端点0/64、最差4/3；64条超限是user da/db的RAM/数学返回合并，已改为从捕获后a_r/b_r取数复验中。结构新增604FF，综合会合并同值区域复制，不能将代理834FD当作PDS真实开销。
3e94b879c最终112命令仍全部通过，D1/裁剪重场景数字不变；全G33826LUT/18841FD+2039=20880等效FF/14APM/27DRM，64889端点564/574、最差11/6，相对前批减474/301。网表build/grg/r2-clip-final；日志*-r2-clip-final.log。
用户面da/db改从a_r/b_r之后，剩64条超限移到a_r/b_r低32位，原因是ABC跨越page/component mux重组为三层；保留page输出组合边界后，独立clip3579端点0/0、最差4/2。该属性不改变仿真值/周期，日志timing-r2-clip-keep.log；全G最终仍需复验。
