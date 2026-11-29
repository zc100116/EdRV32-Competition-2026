# GPU v2 G 时序收敛测量（2026-11-30）
基线RTL250d7952a+a9ca1e228；PDS卡118 ea7751963，汇总2aa11a481；当前轮尚在开发，不宣称完成/通过。
PDS PG2L200H-6、4.545ns，G整包u_geom为28803LUT/23752FF/14APM/28DRM；含探针29251/24988；WNS−9.825ns、69.6MHz。
Yosys 0.67+94，原34371LUT/19223FF/14APM/28DRM；新工具verif/block/gpu2_geom/timing.py读取该次mapped JSON，不生成或比较周期模型。
端点枚举包含FD的D/CE、同步RAM/APM输入、包输出；异步RAM将rd_addr依赖传到rd_data，同时另追RAM数据出口；CARRY4按逐输出位的真实低位依赖传播，不把高位输入错误连到低位输出。CLK/异步reset不计组合setup级数。
正式基线：63920端点，普通LUT>7为8113个，RAM出口>2为4019个，最差25级/10级。第一版粗CARRY传播曾为8114个，差1为工具粒度修正，不计作RTL改进。
复现：在原基线源生成资源JSON后运行python3 verif/block/gpu2_geom/timing.py；原始timing-before-pin.{json,tsv}/log在build/grg/remote中。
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
首轮全G代理34411LUT/18309FF/14APM/28DRM（比原+40LUT/−914FF）；61182端点，普通>7为6515，RAM>2为3732，最差17/8级，仍未通过。
原始首轮日志及timing.{json,tsv}保存在build/grg/remote/r2-stage1；复现resources.py edrv32_gpu2_geom，再运行timing.py。代理不替代PDS资源/频率。
原生FP32返回队列的下一项预取/队首寄存：2048混合请求及随机背压通过，12/16拍不变；结构新增160数据FF和10个16位区域选择FF，切断队列RAM到RF/clip/post的跨模块路径；整包107命令/9帧逐字节及0告警lint通过，D1仍9678拍。
当前只完成控制第一步，cache/LUTRAM物理读口复制、clip、其余math内部超限端点尚未修完；所有新增拍/寄存及最终资源/D1将随实际结果补齐。
结构选择及只列未做的math/SFU/index/post/front减面积清单：docs/design/2026-11-30-gpu2-geom-timing-convergence.md；尾块bank初值的变更须先ask。
