# GPU v2 G 时序收敛测量（2026-11-30）
基线RTL250d7952a+a9ca1e228；PDS卡118 ea7751963，汇总2aa11a481；R2冻结RTL7c5aba6fb；全G代理0超限，实际PDS未测。
PDS PG2L200H-6、4.545ns，G整包u_geom为28803LUT/23752FF/14APM/28DRM；含探针29251/24988；WNS−9.825ns、69.6MHz。
Yosys 0.67+94，原34371LUT/19223FF/14APM/28DRM；新工具verif/block/gpu2_geom/timing.py读取该次mapped JSON，不生成或比较周期模型。
端点枚举包含FD的D/CE、同步RAM/APM输入、包输出；异步RAM将rd_addr依赖传到rd_data，同时另追RAM数据出口；CARRY4按逐输出位的真实低位依赖传播，不把高位输入错误连到低位输出。CLK/异步reset不计组合setup级数。
工具更正：synth_xilinx把固定抽头流水链压成SRL16E；旧工具把D→Q当组合边，误串多拍逻辑。现把SRL视作时序边界；各存档网表的SRL抽头地址全部为常量。旧8113/4019及6515/3732、7663/3520、5225/1337计数作废，不计作RTL收益。
正确基线：65744端点，普通LUT>7为6024、RAM出口>2为3895，最差21/10级；用保存的同一JSON重算，不改RTL或周期。
复现：python3 verif/block/gpu2_geom/timing.py edrv32_gpu2_geom build/grg/before-r2/edrv32_gpu2_geom；省略第二参数则读取build/grg/resources当前网表。原始timing-r2-srl-{before,native,tag}.log及各JSON/TSV在独立仿真目录中，交付时归档build/grg/remote。
最终全G65215端点：普通>7=0、RAM>2=0、最差7/2；这是完整网表检查，不能用单元结果代替。实际频率、物理扇出与资源须由第二轮PDS核实。
必要切分：post请求先注册已选context/phase/slot，单独寄存native/RCP可就绪状态；消除raw_grant和下游ready到context优先选择的组合串联；RCP请求仍独立队列。
利用每批FIFO miss槽连续的既有规则，post起始捕获first_slot，slot=first_slot+context（mod64），删除14份重复slot寄存和descriptor重读；不改变FIFO替换/引用寿命。
不执行未启用的tex向量MUL，字段打包仍写规定零；未增加算术/缓存，数值数据源和外部接口不变。
SFU RSQ种子索引的8bit除3改成base16分解：高nibble除3及余数，再将余数拼低nibble做6bit除3；只取原来使用的商低6位。三张≤6输入的小逻辑表，两层LUT，无新增FF/延迟。
每个新增控制FF及抵消：selector payload16FF、native eligible14FF；RCP eligible取代原issued位。post slot84FF替换为first/pack/stream三个6bit游标，另删init5与batch2，共净减约43FF（RTL结构计数，综合后核对）。
首轮仅寄存选择、原SRAM组织：完整D1中间256=9686拍/37.835938，107命令/9帧/8278写beat逐字节通过；RCP及独立纹理后续重排版本9678拍/37.804688，仍通过。
first_slot去重及native/SFU独立操作数选择：107命令/9帧/8278写beat/3585个AR事务通过；完整D1中间256=9678拍，37.804688拍/顶点。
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
完整107命令/9帧/8278写beat/3585个AR事务逐字节通过；D1中间256=8934拍/34.898438，满足37.9上限；core仍7492/256=29.265625、5.125467M/s@150。
datapath416/交点128/生产投影48/bbox512及全部顶点ISA回归通过；新增三通路同拍请求与12/56拍重合返回逐位/tag检查通过；lint0告警。日志{block,datapath,vertex,perf,lint}-r2-B-ports.log。
B ports代理33604LUT/18708FD+2039SRL等效=20747FF/14APM/27DRM/1432代理LR；63907端点，2074/1504超限，最差13/7。相对A减少1345LUT/108等效FF/1DRM，但RAM超限增加442，不宣称时序通过；网表存档build/grg/r2-B-ports。
d756379ab把PROGRAM RAM先捕获opcode/index八位再译码/启动；post reciprocal复制为operand/pack两个32×32读口，16个区域读地址FF直接驱动物理端口；增加16代理LR，消除return-ready到读地址组合路径。用户面距离32bit+context4+valid捕获后分类，不再延伸RAM出口。
aa1b52041把DP加法器低三位对齐移至E1、LZ移至E2、全归一化/指数分类置E3、E4仅RNE，保持4拍；10157标量/2048向量/2850对齐/59508归一化及生产datapath均通过。
这批完整107命令逐字节通过，D1=8938/256=34.914062；代理33749LUT/18806FD+2039=20845等效FF/14APM/27DRM；64242端点1038/875，最差12/6。相对上一批普通超限减1036，RAM超限减629；仍失败。网表build/grg/r2-add-user，日志*-r2-add-user.log。
裁剪重场景：32独立三角形中16个顶点跨近平面，原1128.6875拍/图元（36118拍）；32叶+host握手首版1519.125拍/图元（48612拍），增加34.592%。112命令/10帧/8570写beat/3643个AR事务逐字节通过，D1仍8938拍。
clip首版独立代理1896LUT/834FD/512代理LR，3579端点0/64、最差4/3；64条超限是user da/db的RAM/数学返回合并，已改为从捕获后a_r/b_r取数复验中。结构新增604FF，综合会合并同值区域复制，不能将代理834FD当作PDS真实开销。
3e94b879c最终112命令仍全部通过，D1/裁剪重场景数字不变；全G33826LUT/18841FD+2039=20880等效FF/14APM/27DRM，64889端点564/574、最差11/6，相对前批减474/301。网表build/grg/r2-clip-final；日志*-r2-clip-final.log。
用户面da/db改从a_r/b_r之后，剩64条超限移到a_r/b_r低32位，原因是ABC跨越page/component mux重组为三层；保留page输出组合边界后，独立clip3579端点0/0、最差4/2。该属性不改变仿真值/周期，日志timing-r2-clip-keep.log；全G最终仍需复验。
44b20da47把SFU三操作数选择分成保留的三项乘积组和最终OR，最多两级RAM出口；LOG归一化沿并行捕获两个sticky前缀位，基址在各opcode索引选择前相加，残差正/负差并行。前端512和整机768请求/4411预约全部逐位通过，II4/返回边沿不变；独立SFU11254端点1/0、最差8/2，剩一条FMA末级。
ddb6e2133的DP加法器对指数差0/1并行计算精确抵消LZ；较远指数无需深抵消，LZ只由sum顶三位决定。主sum仍完整jam对齐，四拍/逐位结果不变；新增一条28bit整数加减路径，不增APM，近远flag额外1FF。
90d07ab84的FMA在E9完成六位归一化，E10只RNE/pack，删除4个sticky FF、16个低shift FF及8个direction FF，固定十拍内部返回不变。标量10157/向量2048/对齐2850/归一化59508及SFU768全过。
最终独立scalar3644端点0/0、最差7；2230LUT/1086FD+115=1201FF/2APM。独立add898端点0/0、最差7；510LUT/274FD+6=280FF；日志*-r2-normal*及timing-r2-near-raw.log。独立结果不能替代全G输入选择路径检查。
metadata判定在已有all_inside FF后推进，单图元多一个决策状态；reciprocal pack读口自由捕获32FF，program next END/LOOP在context12预译码两FF；消除RAM出口分类/跨stage选择，不改微码发射/依赖排程。112命令全过，D1=8999/256=35.152344，裁剪重场景48648/32=1520.25。
该批（尚未包含90d末级重排）全G33874LUT/18850FD+2039=20889等效FF/14APM/27DRM；64915端点522/402、最差10/3，相对前批减少42/172；仍未通过。日志*-r2-meta-math.log，网表build/grg/r2-meta-math。
4f53b3220按v0.35使用几何w12[17]的POINT_SMOOTH副本，不读像素包、不改STATE；bbox原S3用smooth点/全部线的−9/+8偏移，原五拍不变，新增两个模式FF。512 bbox逐位通过，跨64像素边界四种点线列表场景通过；CLEAR使用三点矩形范围，保持原不扩展语义。
7c7a20e81将FMA E9归一化改为三组二位选择，E9只保存24bit尾数/舍入位，E10执行24bit RNE/pack；在E1捕获六个特殊值分类，E2完成分类结果。ce8488cea以字节组界定近消去编码，并保留单个受控加减器；延迟及APM数不变。
5bae888af用原first-position FF捕获已解析属性/索引地址；57cb26b76在SFU原scale首沿捕获四个sticky前缀，第二沿只高位移位/RNE。均不添加算术流水拍；10157/2048/2850/59508与SFU768/4411预约均通过。
整包bbox35网表317/402超限、最差11/3，34993LUT/21038等效FF；paired为120/128、9/3，34529LUT/20859FF；source-select为77/125、9/3，34434LUT/20844FF；prefix为76/128、10/3，34919LUT/20854FF。四批均14APM/27DRM，均尚未通过。
encoded批把stage/cache/clip在原operand_a捕获沿用二位编码直接选择，保留选择系数和输出边界；未新增128bit数据队列。metadata直接读取必写field7，viewport在已有深度ADD返回沿捕获符号/绝对值46FF并删未使用temporary高64位，结构净减18FF。
encoded整包64936端点，普通>7为72、RAM>2为0，最差9/2；34786LUT/18857FD+1997SRL=20854等效FF/14APM/27DRM/1448代理LR。完整124命令/11帧/8612个32B写beat/3679个AR事务逐字节通过，新增负viewport偏移亦过；D1=8999/256=35.152344，半裁剪48647/32=1520.21875。
短通路控制直连V后，整包64912端点96/0超限，最差9/2；34315LUT/18839FD+2012SRL=20851等效FF/14APM/27DRM，短通路超限已消除，余量仍在native/SFU。完整124命令再次通过，D1及半裁剪周期不变；日志*-r2-short.log，网表build/grg/r2-short。
onehot批仍失败：64912端点133/1超限、最差10/3；34521LUT/18839FD+2012SRL=20851等效FF/14APM/27DRM。独立add898端点0/0、最差7与scale359端点0/0、最差4不能替代整包；完整124命令/生产datapath逐位均过，D1及半裁剪不变。网表build/grg/r2-onehot，日志*-r2-onehot.log。
0d32b588c的add改六位计数组/成对移位/并行jam位归并；b2f6ed2ae的SFU用biased exponent直接缩放，必舍零分类离开移位控制；两者不加算术边沿，vec2048及SFU scale2048/prepare512/整机768均过。integer的+150提前进原8bit指数FF；PROGRAM wait在原context12提前沿捕获8FF。两个raw选择mask各添8个副本FF，将16个数据叶与新增选择系数分开；该批全G结果随后列于sixbit行。
466f9695c实现next-wait预取；f733a1e22实现encoded raw来源、16个选择系数副本、viewport捕获与SFU integer预bias。sixbit整包64936端点87/0超限、最差10/2；34741LUT/18847FD+2012SRL=20859等效FF/14APM/27DRM。SFU与全部RAM端点已无超限，剩87均为三个DP加法器；完整124命令/生产datapath均过，core7492/256、完整D1 8999/256、半裁剪48647/32未变。
c136545ae把低两位对齐提前至E1的两个候选后选择，E2只做4/8/16位jam对齐，近/远计数分存；E3先做两种低位左移，再选择指数cap，只剩三个高位移位。四拍不变；高移位控制−8FF、预对齐使原常量低位变数据+3FF、近远分类/计数+3FF，物理结构每adder净−2FF，三份净−6；Yosys合并区域副本后反而每份+4等效FF，不能混为物理收益。
该adder独立661LUT/278FD+6SRL=284等效FF，910端点0/0、最差7；vec2048/生产datapath全部通过，完整124命令及D1/半裁剪再次逐字节/逐周期测量一致；该批整包结果随后列于c136545ae行。最终G及探针lint均0告警，30个生产/探针RTL风格0告警；日志*-r2-prealign.log。
c136545ae整包最终64972端点119/0超限、最差9/2；34400LUT/18859FD+2012SRL=20871等效FF/14APM/27DRM，96 DP与23 SFU仍失败。独立math19151LUT/8874FD+2011SRL=10885FF、最差7仍不能代替整包。下一批near只计算异号27bit差、far按0/1/2位独立归一化，scale用8位严格carry分类；尚在测量。
6db16363c实现纯减near及独立far归一化，近/远选择三份FF分别驱动两组14bit数据叶和metadata，far两份2bit控制各驱动14bit；ccbc04a99实现scale严格carry分类。新增12个点积边界（次正规、深消去、指数差1/2、有符号零），合计vec2048通过；SFU2048 scale/768预约及124命令均过，core7492/256、完整8999/256、半裁剪48647/32不变。
该批整包64972端点89/0超限、最差8/2，34667LUT/18859FD+2012SRL=20871等效FF/14APM/27DRM；88 DP与1 scale sticky仍失败。独立adder704LUT/284等效FF、最差7；scale196LUT/109FF、最差5。原始*-r2-pure-near.log及网表build/grg/r2-pure-near。
下一批E1捕获27bit指数阈值mask，E2并行捕获cap、复用现有lz56平衡树，只保存非零计数低5位；cap FF替换旧LZ零值位，物理控制FF每adder净+27、三份+81，每mask位仅一负载。far直接27bit/24bit比较，不等待jammed sum的carry；scale正常数guard恒零，sticky改从未分类delta低3位选前缀，不增FF/边沿。该批结果见随后cap-mask行。
1707acb8b/56627c3ff整包65215端点40/0超限、最差9/2；34853LUT/18940FD+2012SRL=20952FF/14APM/27DRM。余40全部在三个adder E1的31bit幅值排序→hidden/指数mask；独立adder761LUT/311FF、最差7。124命令及全部逐位/预约、core/完整D1/半裁剪均过；网表build/grg/r2-cap-mask。
2d0800d5e用独立8bit原始指数排序及两指数OR生成hidden；整包34782LUT/20952FF/14APM/27DRM，65215端点19/0、最差8/2。剩指数mask及far低位carry；完整124命令、vec2048通过，D1仍8999拍；网表build/grg/r2-exp-route。
e8dbecc4c把指数阈值改为两个原始指数各自比较后OR，far拆为高24bit大于/等于及低3bit非零；整包34958LUT/20952FF/14APM/27DRM，65215端点50/0、最差8/2。math/SFU全部无超限，50条均为front burst→vector_bytes→next_offset→stage_fire→RREADY控制锥；124命令/逐位通过。网表build/grg/r2-leading-test。

a73b6abb3将24bit sticky_prefix与17bit log_sticky函数等价展开为组合case，遵守CLAUDE5.5的小函数限制，不添FF/边沿；prepare512、scale2048、SFU768/4411预约逐位通过。
cae64093a删除burst属性长度重复mux，并使RREADY只依赖STREAM/buffer/port状态与next_offset，RVALID有效时接受条件与原式等价；不添FF/周期。全G34907LUT/20952FF/14APM/27DRM，65215端点32/0、最差9/2；原50条front控制全消，重映射为29条short与3条DP shift。完整124命令与core/完整D1/半裁剪周期不变。
7c5aba6fb将MIN/MAX改为符号/31bit幅值并行排序，DP对齐高距离改由8bit指数排序选择（同指数两个距离均零）；没有新增比较旁路/FF/边沿。vec2048、生产datapath、124命令逐字节通过，core7492/256、完整8999/256、半裁剪48647/32未变。
front-ready网表全部异步RAM地址位443个由FF直接驱动、260个常量，无组合地址；verif/block/gpu2_geom/timing.py读取mapped JSON，复制被代理合并不作为PDS物理扇出证据。
最终7c5aba6fb整包34680LUT/18940FD+2012SRL=20952等效FF/14APM/27DRM/1448代理LR；65215端点0/0、最差7/2。相对初始34371LUT/21459等效FF/14APM/28DRM，代理+309LUT/−507FF/−1DRM；不能据此推算PDS净变化。网表build/grg/r2-order，日志*-r2-order.log。
冻结网表重跑timing.py地址来源统计：443个FF/260个常量/0个非FF；与0/0、7/2级数结论一致。该工具只输出测量，无新增运行门禁。
35020ca65仅给时序工具增加异步RAM地址FF/常量/非FF计数，不改综合和延迟。冻结RTL独立math19308LUT/10966等效FF、31009端点1/0、最差8/2（ROM地址）；独立draw33533LUT/19378FF/14APM/22DRM，60334端点1/0、最差8/2（DP far控制）；完整G仍0/0，不把父子表或独立映射混为整包。
最终叶单元：fp32_add803LUT/305FD+6SRL=311FF、991端点0/0、最差7；scale195LUT/109FF、359端点0/0、最差5；prepare747LUT/400FD+39SRL=439FF、1403端点0/0、最差7。资源/级数日志resources-r2-order-units.log，完整G的最终JSON与全部测试日志已归档build/grg/remote/r2-current。

## 卡118第三轮：只整改实测路径
用户最新规则6f765ae65及后续更正：150MHz设计/165MHz约束（6.061ns），资源优先，Yosys级数/扇出只作参考；不采用固定3%/10%自动取舍，性能换资源由协调者综合判断。
R2 PDS原文9817955b9：u_geom27687LUT/23926FF/14APM/27DRM，143.0MHz；探针整体28135/25163不是G本体预算口径，不能据此称G超163FF。
卡121 df3a5d55d补充：N0_0=探针顶层!rst_n，N2=clear_bbox的!rst_n||stop，同函数复位映射时合并；N145为探针读应答CE，不能全算G控制。ADS一热交点state[11..14]同CE被抽SRL2；syn_srlstyle=registers有正式支持，syn_preserve未保证防等价合并。
63a808bd9移除TB对R2前20bit内部shift布局的断言，最终数值/边沿scoreboard保留；7aa77311f把指数LZ扣除移到E2，原E1/E2边沿、APM与结果不变。
a4fb82da7在selected/raw descriptor原捕获沿预译码phase分类，增加13结构FF；8c670bffa把87×7历史压为22×7，加11份2bit局部phase，结构净省433FF。
9695652a3在交点原状态沿捕获四个32bit区域选择44FF与2个动态opcode FF，禁止相关状态/选择的SRL抽取；没有新增事务或算术拍。原八个16bit区域方案已减半，未按旧16负载门限保留过量复制。
front/vertex/write纯扇出缓冲全部撤下，原样留build/grg/*-r3-fanout-only.v；这些模块生产RTL保持R2，未为了代理超限继续拆拍。fc25e2d9f新增fanout.py，报告含CE/reset与Pango RAM地址权重的XC7负载参考，不作门禁或PDS预测。
最终逐位回归：FP32 10157/2048/2850/59508，SFU768请求/4411预约、首512密集II4、56/79/102/91边沿，生产datapath416/交点128/投影48/bbox512均过。
最终包级124命令/11帧/8612写beat/3679AR逐字节通过；core7492/256、完整D1 8999/256、半裁剪48647/32，与R2一致；所有30个生产/探针文件style0、G与probe lint0警告。
R3独立intersect678LUT/449FF、1721端点0/0、最差3；post3113/1995、6954端点0/0、7/1；scalar2257LUT/1061FD+107SRL=1168FF/2APM、3569端点0/0、最差5；SFU6573/3176FD+740SRL=3916FF/4APM/1DRM、11235端点0/0、7/2。
原始日志*-r3-final.log/resources-r3-units.log，完整资源/时序/扇出参考归档build/grg/remote/r3-final；实际165MHz频率与区域副本保留情况待卡118第三轮。
最终9695652a3整包34815LUT/19075FD+1472SRL=20547等效FF/14APM/27DRM/1448代理LR；相对R2 34680/20952为+135LUT/−405FF。65270端点1/0、最差8/2，余1为DP pair23 far-count，该组未列入本次PDS失败整改范围，按新规则不继续切拍。
独立math19096LUT/9060FD+1471SRL=10531FF/12APM/1DRM，30978端点0/0、最差7/2。完整G异步读地址443个FF、260常量、0非FF，与R2一致。
fanout.py参考66829个net、1091个>16、最大700（reset），含代理合并的clip地址副本，不能当PDS实际扇出；完整TSV保留所有负载，第三轮核对具体保留状态和失败路径即可。
冻结源码及所有最终回归/资源小JSON、完整G mapped JSON已归档build/grg/remote/r3-final；165MHz实际slack及G本体资源待协调者卡118第三轮，未宣称物理通过。
面积候选更新在build/grg/area-candidates-r2.md，逐项给LUT/FF/DRM/APM绝对值、R2子模块与器件容量比例，以及D1/core/目标负载代价；未按已撤回的固定比例自动采用方案。

## 第三轮后零周期面积
卡118 R3原文646bb59d2：G本体27662LUT/23530FF/14APM/27DRM，162.31MHz；WNS−0.100ns@165，满足150MHz设计点。状态4/opcode5/区域44及post7+6全部保留，不能再把syn_preserve视作已裁常量。
剩9条：8条交点选择/active→LZ（多处RS），1条vec_data[89]→post outcode。检查scalar/prepare的LZ寄存器均是无复位数据捕获，RS为ADS映射推断；没有可靠的零资源、零拍RTL改法，按协调者指示保留已知余量，整GPU再测，不另派PDS卡。
81c4e2e93新增G专用geom_native，四个scalar和三DP加法器不变，原head捕获沿直接收结果，vec/DP有效为12/16沿；删除十个queue及信用/读写指针/区域地址/forwarding选择。通用edrv32_gpu2_fp32原文件和任意合法背压契约保持。
a0f9783c8删除post14context各两个Z outcode FF：inside/needed在phase1直接使用Z符号与零分类；metadata[102:101]置零。draw只消费地址/XY/inside，快照字段7只复制，clip数值运算止于field6、交点元数据置零，DDR不含这些高位；生产逐字节回归验证不变。
9c8f70926将交点operation_r从5缩至2，只捕获动态bit0/bit3，其余3位直接常量；R3原文有五个GTP_DFF，结构省3个保留常量FF；Yosys此前已裁，不重复计代理收益。
新单测python3 verif/unit/gpu2_geom_native/run.py：Python v2独立数值期望2048请求，前1024连续II1，严格12/16拍，155次vec/DP同拍返回，全过；python3 verif/unit/gpu2_fp32/run_vec.py原通用2048背压用例全过。
最终生产datapath416/交点128/投影48/bbox512及三请求/三同拍返回通过；ISA98 STORE/14148拍、core1792 STORE/13184拍，D1窗口7492/256未变；包级124命令/11帧/8612写beat/3679AR逐字节通过，完整D1 8999/256、半裁剪48647/32与R3逐周期一致。
最终9c8f70926整包34556LUT/18974FD+1496SRL=20470等效FF/14APM/27DRM/1368代理LR；对R3 34815/20547/14/27为−259LUT/−77等效FF/−80代理LR，均不增加周期。64694端点0/0、最差7/2，403个FF直驱异步读地址/260常量/0组合地址。
独立native11320LUT/5419FD+470SRL=5889FF/8APM，无RAM；math18692LUT/8987FD+1495SRL=10482FF/12APM/1DRM/LR304；post3050/1967（比R3−63LUT/−28FF）；intersect673/449（−5LUT、代理FF不变），皆0超限；级数只作参考。
仅queue宏74→64（index保留64），SDP36/SDP72/ROM/word16/clip64实例数17/9/1/43/32不变，APM14/DRM27不变，无新IP。删宏物理容量160LR不等于整包PDS净LUT；最终面积版尚未PDS，实际资源/165MHz margin留整GPU探针。
31个生产/探针文件style0，G及probe lint -Wall均0；全部最终日志/完整G mapped JSON及单位小JSON在build/grg/remote/area-final，工具版本仍Verilator5.051 devel/Yosys0.67+94。
后续三个取舍族（标签FF两种、串行属性、单SFU）未实施；build/grg/area-candidates-r2.md已按R3实际index2401/765、front4232/2238、SFU4877/4448及器件159800/319600/415/740给绝对值/模块与器件比例及core/D1/密集负载影响，交协调者汇总判断，不套固定比例。
更新含交点子模块的clip父级：1916LUT/851FF/512代理LR，3626端点0/0、最差4/2；没有把R3前的旧交点子块资源沿用为最终clip值。
