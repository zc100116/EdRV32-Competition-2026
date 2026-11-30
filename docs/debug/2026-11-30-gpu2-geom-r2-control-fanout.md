# GPU v2 G 第2轮控制扇出与跨单元路径
## 现象
卡118 R2：RTL7c5aba6fb，PDS2022.2-SP6.1/PG2L200H-6，4.545ns下WNS−2.448ns、143.0MHz；代理全部65215端点0超限，仍不能据此宣称物理收敛。
最差200条起点post161、intersect37、vector2；intersection一热state[12]输出259/260负载，经过运算选择、LZ与指数carry，最差10个PDS级。
## 复现
卡118分支9817955b9；卡121只读网表补充分支df3a5d55d；路径tasks/win/20261130-118-gpu2-geom-probe/artifacts与20261130-121-gpu2-geom-netinfo/artifacts。
Linux命令python3 verif/block/gpu2_geom/resources.py edrv32_gpu2_geom，再运行timing.py、fanout.py；SFU和FP32逐位测试及包级命令见主测量报告。
## 观察
N0_0：顶层GTP_INV，输入nt_rst_n_i，综合网表本层526负载主要为探针LFSR/控制复位；映射后988，含跨层合并的复位负载，不能全算G本体控制。
u_clear_bbox/N2：LUT2 INIT1101，I0=rst_n、I1=stop，即!rst_n || stop；综合本层6个复位负载，映射后同函数复位合并为938。
N145：顶层read_pending && !read_valid，258负载为探针读响应数据CE；不是G内部输入捕获逻辑。
intersection[11]→[12]→[13]→[14]一热链同用CE=N440、C=N57，ADS抽为SRL2；源码未显式写移位寄存器。日志没有独立抽取/合并消息，不能把没有消息当未发生。
## 根因
旧timing.py只计逻辑级与RAM出口，未计CE/异步复位/数据选择的物理负载；XC7和ADS的FSM、SRL、逻辑融合及副本合并结果不同。
PDS路径级数包含carry单元，旧代理普通LUT数不包含carry延迟；因此7级普通LUT不等于165MHz保证。SRL视作时序边界本身正确，但不能预测ADS的状态抽取与高扇出路由。
flow_probe_gpu2.tcl关闭-dc_duplication，仅表示P&R不自动复制，不证明Compile是否合并等价FF。
ADS手册印刷页103支持具体寄存器syn_srlstyle=registers；页91 syn_preserve保留寄存器，但未承诺防等价合并；页83 syn_keep插入keepbuf保留net，映射后仍须核对。
## 修复
7aa77311f：E1只捕获原始指数与LZ，E2扣LZ并产生乘积/加数指数；不新增FF或算术边沿，截断选择→LZ→指数carry串联。
a4fb82da7：在已有selected/raw descriptor捕获沿保存phase分类，context更新不再串联四位phase译码与descriptor选择；结构增加13个分类FF，按使用位裁掉无用分类。
8c670bffa：SFU按固定接受相位每四拍留一个ID/op历史项，87×7→22×7位，另加11组2bit局部相位；理论净省433FF，不增加预约/返回边沿。
交点在原状态沿并行捕获opcode及四个32bit区域选择，state与区域选择显式syn_srlstyle=registers；只保留实际失败路径上的分发，不按代理门限扩大到其它模块。
## 防回归
10157标量、2048向量、2850对齐、59508归一化及SFU768/4411预约通过；原TB对已废弃20bit E1 shift布局的内部断言移除，端到端逐位/固定边沿比较保留。
首批124命令/11帧/8612写beat/3679AR逐字节通过，core7492/256、完整D1 8999/256、半裁剪48647/32不变；四区域交点最终回归同样通过，core/D1/半裁剪逐周期未变；165MHz PDS第三轮实际结果仍待测。
## 同类排查与范围
fanout.py补充所有mapped输入负载，包含CE/复位、RAM地址物理宽度权重；这是XC7参考，不预测ADS保留副本结果，也不作为运行门禁。
按用户新原则6f765ae65，165MHz PDS slack为准；front/vertex/write只为降低扇出数字的未提交缓冲已撤回并留在build/grg/*-r3-fanout-only.v，未改变其生产RTL。
N0/N2等非实测失败setup路径不继续插复制；若第三轮仍失败，再依据实际路径处理，不按代理超过7或16预防性扩展。

## 第三轮结果与余量处置
646bb59d2证实四份32bit选择与post预译码都保留，u_geom27662LUT/23530FF，162.31MHz；150MHz设计点满足，165MHz余9条−0.100..−0.011ns。
RS终点并非RTL同步清零分支；scalar与SFU prepare中的LZ数据FF无复位，ADS从正常数/乘法零加数分类抽出RS控制。把等价条件改写成D侧选择并不能保证不被重新推断；没有可靠零资源小修，按协调者要求保留，留整GPU复核。
R3 operation_r实际保留5个GTP_DFF含三常量，9c8f70926只保留两个动态位并在端口拼常量，同沿同编码省3结构FF；不是新增时序保护。
