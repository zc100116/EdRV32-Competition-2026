# CPU v2 FPU 验证方案

| 项 | 内容 |
|---|---|
| 版本/日期/状态 | v0.8 / 2026-12-02 / 已确认（v0.4 由协调者按规格 v0.5 更新；v0.5 的F full档范围和v0.7的D full档范围由用户 2026-12-01 确认；v0.8 的性能容差由用户 2026-12-02 确认） |
| 对应规格 | fpu-spec.md v0.8；集成同时对应cpu-v2-spec.md v0.18 |
| 关联文档 | cpu-v2-testplan.md、cpu-v2-plan.md；docs/design/2026-12-01-cpu2-fpu-integration.md |

## 1. 验证对象和范围

必须验证F/FD全指令、五舍入、特殊值/flags/boxing、算术逐拍流水、FP RF、等待和写回。单元层负责数值和局部接口；核层负责按序架构状态、CSR、FS、取消和双beat；SoC层负责真实总线/中断、上下文和软件负载。NONE必须验证无FP状态可见。整数ISA和L1完整维护测试由cpu-v2-testplan负责，FPU相关交叉仍必须在本方案检查。

## 2. 验证环境

单元必须在verif/unit/下使用Verilator5 --timing，输入由Berkeley TestFloat Release3e生成，SoftFloat Release3e提供逐位参考，辅以RISC-V语义包装。核级verif/block/必须有Spike退休比对、AXI可变等待/错误模型；SoC级verif/soc/必须使用完整SoC、既有存储器模型及CLINT/PLIC。厂商APM/RAM逐拍等价必须通过Windows ModelSim，时序/资源必须通过PDS任务卡。

数值参考和向量必须独立于被测RTL。test.yaml必须记录配置、程序/向量、seed、模型版本、顶层/files.f、档位和超时；软件使用GCC15.2.0，核级tohost、SoC SIM_EXIT=0及UART日志。参考模型和DUT必须使用同一ELF/输入。

## 3. 测试项清单

U/B/S为单元/核/SoC；每族必须包含表内全部子场景，每条适用S/D均执行；F只检查S、FD检查S/D，NONE检查无FP状态与非法访问。

| 编号/层级 | 对应规格 | 内容 | 激励方法 | 检查方法 | 档位 |
|---|---|---|---|---|---|
| FV01 U/B | 1、2.1、2.4、6.2 | 全opcode、f0可写、源=目的、F/FD/NONE可见性、RV32不支持指令、FS Off | 指令定向、riscv-arch-test F/D、随机寄存器 | Spike、架构签名 | smoke/full |
| FV02 U/B | 2.2、4.1 | 五种静态/动态舍入、正负tie/邻ULP、动态frm有序采样、精确不置NX | TestFloat、定向边界、CSR交叉 | SoftFloat结果+flags、Spike | smoke/full |
| FV03 B | 2.2、4、6.2 | 静态rm101/110非法；动态frm101/110/111非法；写frm/fcsr保留编码本身不陷阱；不使用rm操作不误报 | 逐编码短程序、CSR与长FMA排序 | Spike逐条比对、cause2/mtval、无结果/flags提交 | smoke/full |
| FV04 U/B | 2.2、6.1 | 最小/最大subnormal、最小normal、单/双/三源非规格化、精确/非精确渐进下溢、舍入后tininess | TestFloat、边界构造 | 逐位UF/NX、零软件陷入/FTZ | smoke/full |
| FV05 U/B | 2.1、2.2 | qNaN/sNaN每源/payload、±0/∞、min/max单/双NaN与零符号、FEQ和FLT/FLE差异、FCLASS十类 | 定向特殊值交叉、随机编码 | RISC-V包装参考、flags逐位 | smoke/full |
| FV06 U/B | 2.1、2.2、5.2 | 四FMA单次舍入、精确消去、低积改变tie、积溢出加数抵消、0×∞+qNaN | TestFloat、fused与非fused不同反例 | 完整FMA参考；含S(1+2^-23)(1-2^-23)-1=-2^-46 | smoke/full |
| FV07 U/B | 2.1、2.2 | ADD/MUL原opcode特殊值、转换每方向、整数范围端点/越界/NaN、OF/UF/NX/NV优先 | TestFloat及定向饱和值 | 结果与flags、Spike | smoke/full |
| FV08 U/B | 2.2、5.2、5.3 | DIV/SQRT 0/0、∞/∞、有限/0、负sqrt、sqrt(-0)、digit各值、精确/非精确余数、困难舍入 | TestFloat、定向残数边界、随机 | SoftFloat逐位，逐拍recurrence完成时序 | smoke/full |
| FV09 U/B | 2.3、2.1、5.5 | 正确/错误boxing，FLW/窄结果上部全1，FSW/FMV.X.W保低位，FSGNJ保payload、S/D转换、FLD/FSD原样 | 原始64位图案和上下文往返 | 位精确参考与Spike | smoke/full |
| FV10 B | 3、5.1、5.4 | FP RAW/WAW的全部距离和各类运算（含FLW、FSW数据、FCVT.W、比较）；三源在EX同拍读出和写回旁路；等待寄存器为1时同组较老整数一起等待；双发射整数配对、单发射单管线；整数↔FP转换与DIV、整数相关 | 定向依赖距离、随机指令 | Spike逐条和FP写回比对，定向程序检查周期 | smoke/full |
| FV11 U/B | 3.1、5.2–5.4、6.3 | 写口和共用尾端的每种冲突组合：不同延迟的运算、FLW、FCVT.W、DIV/SQRT等待写口；各种冲突下连续发射；W级因冲突等待时到达的中断和异常 | 控制发射间隔、随机 | 每条已提交运算只写回一次，Spike比对 | smoke/full |
| FV12 U/B | 5.3、5.4、6.3 | 固定延迟流水不停顿；M级停顿时第一段保持；W级停顿和冲刷时未提交的运算不进入第二段；DIV/SQRT提交前被取消、提交后完成并写回 | 控制提交信号、随机停顿和冲刷 | 向量结果、逐拍时序，未提交项不写回 | smoke/full |
| FV13 B/S | 4.1、4.2、6 | fflags粘滞OR/清写别名、frm/fcsr排序、FS Dirty/SD、MRET/上下文保存、FS Off错误；访问fflags/frm/fcsr/mstatus前有各类未返回的FP指令，陷阱程序中读fcsr/mstatus | 程序、CSR与长算术交错 | Spike CSR/FS逐条比对 | smoke/full |
| FV14 U/B/S | 3.2、5.5、6.2 | S一beat、D低/高两beat、行尾24/28、非缓存/设备、第一/第二拍错误、对齐异常、两拍之间的IRQ和cache维护请求、FLD/FSD与较年轻指令同组（含分支和预测错误）、store队列满 | AXI延迟/错误注入、定向程序 | 两拍都成功后才写FLD结果、单指令退休、副作用契约 | smoke/full |
| FV15 B/S | 1.2、5.1、5.4、6.3 | FDIV/FSQRT和长运算期间整数推进；EX分支冲刷、老load fault、IRQ时，未提交FP/store取消，已提交FP完成 | 约束随机FP/整数和异常交叉 | Spike逐条比对 | full |
| FV16 U | 5.2、5.3、7.1 | S的2颗APM链；D的3颗APM分4拍：X保持、Y换段、逐行累加、连续MUL/FMA的4拍间隔、W级停顿；完整积/对齐寄存、X/Y直接采样、MULT/P/CPO拍数 | 极值+随机无符号积、厂商逐拍等价 | 完整48/106位积，逐级延迟 | full |
| FV17 B/S | 7.2、7.3 | F、FD的matrix/Whetstone/vertex/physics，NONE软浮点对照 | 同源码GCC15.2编译、固定输入 | 程序数值输出，RTL周期和7.3的分项 | perf |
| FV18 U/B | 2.4、7、8、9 | NONE/F/FD三种格式、两种CPU集成6种配置完整回归、lint、控制复位、FP32 FMA及D关键段PDS | 固定配置编译/定向、Windows探针 | 零告警、功能矩阵、setup/hold与资源 | full/perf |

## 4. 参考模型

SoftFloat必须设置tininess-after-rounding，精度和舍入必须与指令一致；必须包装canonical NaN、minimumNumber/maximumNumber、比较NV、FCLASS、符号/搬移、NaN-boxing及RV32转换饱和值。不得直接把通用IEEE库当全部RISC-V参考，也不得用宿主float计算期望。

FT01：参考必须使用SoftFloat Release3e、TestFloat Release3e（TestFloat3系列对应版），以实际导入上游commit记录，不预造尚未导入的commit。必须记录生成选项、seed、精度/舍入；F的full必须按已实现的opcode×适用五舍入分类（不含FLW/FSW，共76类），比对结果和flags，范围如下：①FMA四个opcode使用完整level1流（每类6133248组，20类共122664960组），不运行level2：每类14512627712组，20类约2.9e11组；②其他由TestFloat生成的运算使用完整level2流（48类共172699416组）；③每类的全部定向用例；④每类seed=0..9，每个seed用水塘抽样从该类所用level的完整流中抽10000组，TestFloat没有的运算用10000组随机原始位（共7600000组）。四项合计每种模式303014118组。向量必须边生成边比对，不得落盘；每一类都必须分别以连续发射和随机停顿/冲刷两种模式运行。报告必须写明FMA的level2没有运行。上面的两种模式规则适用于F，以及FD的S运算；FD的S运算用F的向量（带boxing，共76类，另加boxing的定向用例，每种模式303018582组）。FD的D运算（含FCVT.S.D和FCVT.D.S，不含FLD/FSD，共84类）中，FMA使用完整level1流，其他由TestFloat生成的运算使用完整level1和level2流；定向用例和抽样方法与F相同，抽样使用该类的最高level（FMA为level1，其他为level2）。连续发射模式运行全部向量，共1059465715组；随机停顿/冲刷模式不运行level2流，其余都运行，共132205851组。报告必须写明D的随机停顿/冲刷模式没有运行level2流。FD合计：连续发射1362484297组，随机停顿/冲刷435224433组。smoke使用level1流的抽样。RMM、NaN、tininess-after-rounding必须按RISC-V包装；搬移/boxing/非法编码必须用定向位模型及Spike。每类固定边界必须全部运行，F/FD各自固定结构必须全部运行，NONE必须验证非法FP访问；F的D指令必须非法。厂商IP版本必须由Windows任务卡给出，算术正确性不得依赖其近似模型。

Spike必须比较退休PC/编码、rd/domain、原始32/64位结果、每次退休后的累计fflags/fcsr、FS、陷阱和访存地址/store数据；每条flags由单元级SoftFloat/TestFloat向量逐条验证（Spike日志在粘滞位已置时无法恢复每条flags）；load原始数据按rd值的低size字节一致性检查；逐beat外部副作用（含FSD部分写）用AXI/BFM检查。FP写回按目的寄存器与Spike的退休顺序配对。F/D架构测试必须使用仓库riscv-arch-test实际commit和适配说明。I/M/Zicsr/Zba与F/D混合必须同时经过CPU验证，不只验证纯FP程序。

性能用RTL测量（FV17），不使用周期模型。

## 5. 覆盖目标

| 规格范围 | 对应测试项 |
|---|---|
| 1全部 | FV01、FV15 |
| 2.1 | FV01、FV05–FV09 |
| 2.2 | FV02–FV08 |
| 2.3/2.4 | FV09/FV01+FV10+FV18 |
| 3全部 | FV10、FV11、FV14 |
| 4全部 | FV02、FV03、FV13 |
| 5.1 | FV10、FV15 |
| 5.2 | FV06–FV08、FV11、FV16 |
| 5.3 | FV08、FV10、FV11、FV16 |
| 5.4 | FV10–FV12、FV15 |
| 5.5 | FV09、FV14 |
| 6全部 | FV01、FV03、FV04、FV13–FV15 |
| 7/8 | FV16–FV18/全部测试族 |
| 9/10 | FV18和对应族随定稿核对；变更记录为文档审核项 |

每条规格条款必须至少对应一个测试项，细化不得遗漏强制语句。必须覆盖每指令×S/D×适用五舍入、输入十分类、所有flags单bit及可达组合、正确/错误boxing、每FMA变体单次舍入反例、每转换边界、DIV/SQRT digit/余数修正。流水必须覆盖每种等待原因、尾端和写口的每种冲突、写回旁路、每类冲刷源×EX/MEM/W和已提交状态、两beat每阶段错误/中断。有限随机不得宣称穷举全浮点空间。

## 6. 通过判据和回归档位划分

smoke必须覆盖F、FD的全部指令短例、五舍入、非法rm/frm、subnormal、boxing、CSR、单次舍入和写回冲突；每单项约60秒内。full必须运行FT01规定的TestFloat范围、架构测试、全部定向、10个序列种子和长随机及厂商等价。perf必须固定FV17的软件负载和NONE/F/FD。

格式回归必须只有NONE/F/FD三种；F和FD必须各跑全部单元算术、核级CSR/取消/适用双beat及架构回归，NONE必须验证无FP状态。三格式必须与单发射/双发射（cpu-v2-spec v0.7 起单发射为满配结构）交叉共6种配置，全部完整回归，预算必须沿CPU T02。

FT03：FV10–15的FS变化按fpu-spec 4，逐beat错误和部分写按fpu-spec 5.5。FV14必须覆盖低错、高错、每beat反压、中断等待、FD行尾24/28；S非4B/D非8B对齐必须在发总线前报错。合法D不会跨32B行，不制造合法D跨行场景。

通过必须为零逐位结果/每条flags/架构状态不一致、架构签名通过、合法subnormal零软件陷入、未提交项零副作用、零丢失/重复写回，所有功能覆盖必须达到。失败必须打印原始输入、操作/舍入、期望/实际结果与flags、PC/周期/seed后结束。lint/风格必须零告警。PDS必须报告全部setup/hold WNS/TNS/WHS/THS、资源及宏等价，不把探针通过写成整核通过；F03/F06/C10未批准的延迟/II/资源/频率接受数值仍为待测，性能容差仍见FT02。

## 7. 待定事项与变更记录

待定事项：无。

| 日期 | 版本 | 变更 |
|---|---|---|
| 2026-11-27 | v0.1-draft | 配套FPU第二版结构；加入协调者确认的保留rm/frm非法测试FV03 |
| 2026-11-28 | v0.2 | 依据 docs/design/2026-11-28-cpu-v2-interface-freeze.md 已决定状态及更正 C01，冻结接口、行为和两种CPU×三种FPU格式，Zba固定启用，更新模型估算、验证和实施依赖 |
| 2026-11-28 | v0.2 | 按用户决定将单发射固定为精简结构+Zba；双发射满配及NONE/F/FD固定结构不变，同步接口、验证、实施和模型结论 |
| 2026-11-28 | v0.2 | Spike比较范围按其日志能力收窄：每条flags移至单元级SoftFloat，核级比累计fflags；副作用对BFM；实现相关字段做一致性检查（V01提问） |
| 2026-12-01 | v0.3 | 按fpu-spec v0.4更新：删除完成队列、tag、2读口和周期模型测试，增加FP等待、写口与尾端冲突、写回旁路、提交前后取消和FP CSR等待 |
| 2026-12-01 | v0.4 | 对应规格版本更新；核级比对方法：FP写回不按程序顺序，按寄存器逐个与Spike的写入顺序比对，数量也必须相同 |
| 2026-12-01 | v0.5 | FT01、第6节：按用户 2026-12-01 的决定确定F的full档范围。FMA的level2每类14512627712组，无法跑完，改为完整level1加10个种子的抽样；其他运算仍跑完整level2；向量边生成边比对，不落盘；D的范围列为FT04待定 |
| 2026-12-01 | v0.6 | 按fpu-spec v0.7更新：FV14增加两拍之间的cache维护和同组指令，FV16改为D的3颗APM分4拍 |
| 2026-12-01 | v0.7 | FT01：按用户 2026-12-01 的决定确定D的full档范围（原FT04，已删除）。连续发射运行完整向量，随机停顿/冲刷不运行level2流，因为level2主要检查数值，随机停顿/冲刷主要检查流水控制 |
| 2026-12-02 | v0.8 | 删除待定事项FT02：单元定向时序必须与fpu-spec 5.3一致；FV17的完整负载与fpu-spec 7.3的基准（docs/reports/2026-12-02-perf-cpu2-fp-baseline.md）比较，任何一次慢1%以上必须先经用户确认 |
