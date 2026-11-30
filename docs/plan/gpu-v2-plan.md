# GPU v2 实施方案

| 项 | 内容 |
|---|---|
| 版本 / 日期 | v0.1 / 2026-11-27 |
| 状态 | 草案；探针G-P01～P04已有PDS数据，G-P05并行度已由用户确认；G-M02a/G-M03a已派发；完整RTL尚未开始 |
| 对应文档 | docs/spec/gpu-v2-spec.md、docs/testplan/gpu-v2-testplan.md v0.16 |
| 决策依据 | 用户批准进入规格阶段；GPU v2架构M-9最终推荐及M-8/M-6单元结论 |

## 1. 目标和完成标准

交付可复现、可验证的GPU v2 IP、Python逐位参考、PC模拟器、ES 1.1 Common驱动与驱动内桌面GL 1.x兼容层。默认必须采用tile64×64/W256/64B十一属性顶点/无DDR平面表、vec4 FP32/C14、四池十在途setup、双lane、分时双纹理与64KiB cache、双帧槽、RGB565/D16/S8；quad/后处理AA默认关闭，对象功能迁至驱动。

完成必须满足：规格行为定稿、配套验证方案smoke/full/perf通过；D1无背压150MHz顶点≥5M/s和11属性setup≥5M次/s；1k/5k/10k实际帧时间、DDR/cache统计、资源和PDS/上板结果可复现。不得把5M顶点或setup次/s改称任意独立三角形5M/s。对未达到的目标必须如实记录，由协调者推动修订与用户确认。

任务状态以第3节各行为准；列出任务不表示已经获准实现/合入。每行对应一个Orca Task或Windows任务卡；具体Task五项内容由协调者按该行展开，编码/共享接口必须先冻结再派并行实现。

## 2. 前置条件

- 协调者必须审核三份草稿，并提交用户确认规格；正在上板的gpu-spec v0.6保持独立，不在本阶段追改。
- Linux环境必须具有仓库规定的Verilator5、Python标准库、C11/交叉工具链；参考模型入口为tools/gpu/model/，PC模拟器现有入口为tools/gpu/emu/。不得直接把研究脚本当完整v2模拟器。
- Windows探针必须使用用户创建的PDS工程和真实PG2L200H-6器件、APM/DRM包装；任务卡必须锁commit和PDS版本。Linux不得模拟PDS结果。IP创建说明、寄存器描述、filelists、约束/脚本和docs/spec由协调者维护。
- Mesa与piglit必须具备真实ES1构建/上下文；piglit源码枚举已在验证方案列出，但尚未编译/运行。
- mem_xbar P3必须提供256位边界并支持SoC约定背压；BSP cache一致性、DISP和PLIC契约必须可用于SoC联调。
- 所有资源/吞吐/帧预算初值必须沿M-9计费；完整q/双面字段、索引/段头字节、银行端口和调度待定项必须在对应单元Task前收敛，不得由worker静默补接口。

## 3. 待办清单

执行者模型按CLAUDE.md §11.9：实现、工具、测试使用Codex GPT-6.1 Sol，思考强度medium（用户2026-10-31决定，取代§11.9的high）；协调者负责规格/共享文件/评审，Windows用户负责GUI，Windows Codex负责任务卡允许的命令行与结果收集。独立模块/SoC验证worker不得阅读被测RTL。任务名为拟派发标识，不是已经存在的Task ID或分支。

### 3.1 先做PDS小探针

四探针必须先于大规模模型/RTL实施，探针需要的最小Python向量生成可随探针编写。探针之间可独立派发；每项内部必须包含Linux逐位验证和Windows真实PDS结果，不以结构估算结案。

| 编号 | 内容 | 执行者（角色/模型） | 依赖 | 验收标准 | 分支或任务卡初值 | 状态 |
|---|---|---|---|---|---|---|
| G-P00 | 协调者确认探针接口/指标，准备最小IP说明、约束、导入与四张卡 | 协调者Claude；Windows用户+Codex Sol/medium | 规格草稿评审 | 输入commit/器件/版本/完整操作/产物/通过判据齐全；仅探针所需源文件 | tasks/win/<日期>-<号>-gpu-v2-probes | [~] 探针约束 220 MHz（4.545 ns），两组 worker 已派；四张子卡在 RTL 完成后由协调者合并为一张 |
| G-P01 | vec4 FP32 MUL/FMA与staged DP3/DP4探针，原生4lane、两APM/尾数乘积、独立加法树 | RTL Codex Sol/medium；Windows用户+Codex Sol/medium | G-P00 | 对Python位参考含抵消样本一致；报告12/13拍预算、II、200/150MHz时序、LUT/FF/APM；不得以融合DP替代 | task-gpu-v2-probe-fp32；Windows子卡fp32 | [~] 卡 112：116 MHz（WNS −4.078 @220）；GP-C2 已切拍 84083a20e（vec4 12/DP 16 拍、DP 信用 32）；卡 113：207.1 MHz（WNS −0.284 @220），待 G-P05（docs/reports/2026-11-29-timing-gpu2-retime-probes.md）；GP-C3 完成（0abdc0aff）；卡 114：212.1 MHz（WNS −0.169 @220，docs/reports/2026-11-29-timing-gpu2-align-probes.md）；GP-C4 完成（1d8cabae3、f48616072，不加拍）：标量 E8 与 DP 加法器第 1 级，逐位测试通过，PDS 待下一张探针卡复测。Yosys 0.70 代理：整模块标量 2173→2411 LUT、+53 FF，E8 去掉 1 条进位链，未改的 E9 由 7 级变 9 级；局部锥 +95 LUT，E8 由 8 级 LUT+1 条进位变 6 级 LUT+2 个 MUXF；每个加法器 +17 LUT，FF 不变 | 
| G-P02 | 小表SFU、II4混合预约、setup独立RCP表读口探针 | RTL Codex Sol/medium；Windows用户+Codex Sol/medium | G-P00 | M5/M6原语料逐位、512混合无预约冲突；实测延迟/时序、1DRM映射与scratch端口/资源 | task-gpu-v2-probe-sfu；Windows子卡sfu | [~] 卡 112：137.8 MHz；GP-C2 已切拍 RCP/RSQ/LOG/EXP 56/79/102/91（II4）；卡 113：204.8 MHz；卡 114：214.5 MHz（WNS −0.118 @220，剩余违例都在共用标量 E8，见 GP-C4），待 G-P05 |
| G-P03 | source48 setup规格化/49×33完整积/60位整数重定位探针 | RTL Codex Sol/medium；Windows用户+Codex Sol/medium | G-P00 | area1/近共线/抵消/64边界与Python一致；完整积低位保留；200/150MHz资源与时序 | task-gpu-v2-probe-setup-arith；Windows子卡setup | [~] 卡 112：114.5 MHz（N48 首拍 27 级）；GP-C2 已切拍 N48 4 拍；卡 113：249.8 MHz，220 MHz 约束满足 |
| G-P04 | RF/常量/program与setup72×92 bank的DRM映射/读写捕获探针 | RTL Codex Sol/medium；Windows用户+Codex Sol/medium | G-P00 | 单写入点、真实IP延迟/同址语义、最坏并发读写和bank冲突trace；实测DRM/CLMS/FF；核实C12行宽初值 | task-gpu-v2-probe-banks；Windows子卡banks | [x] 卡 112：DRM 版 243.8 MHz/159 DRM，LUTRAM 版 259.9 MHz/15 DRM+3312 LR；同址旧值 ModelSim PASS；映射待 G2-08 |
| G-P05 | 审核四探针、修订延迟/资源/频率及算法/端口定稿项 | 协调者Claude | G-P01..04 | 原始报告与commit齐全；G2-01/06/07/08写入已确认结论或明确剩余待定，不删除失败样本 | task-gpu-v2-probe-review | [~] 评审记录 docs/design/2026-11-29-gpu-v2-probe-review.md，重算脚本 tools/gpu/study/p05_latency.py。按实测延迟，12上下文/9在途在150 MHz下为顶点4.986M、setup 4.644M次/s，均低于5M；用户2026-11-29确认14上下文/10在途（5.000M/5.020M），规格和验证方案已改为v0.2。GP-C4待PDS复测；G2-07/08未关闭 |

### 3.2 Python模型与PC模拟器升级

| 编号 | 内容 | 执行者（角色/模型） | 依赖 | 验收标准 | 分支或任务卡初值 | 状态 |
|---|---|---|---|---|---|---|
| G-M01 | 冻结原生命令、状态包、全属性顶点/bin/目标格式与单元接口 | 协调者Claude，模型/驱动接口评审Codex Sol/medium | G-P05 | 逐字段编码可生成，一般q/双面完整性明确；列表流量更新；G2-02..06关闭到可实现版本 | task-gpu-v2-contracts | [~] 2026-11-29 协调者开始（docs/design/2026-11-29-gpu-v2-contracts.md）：用户已确认64 B主记录加按draw状态的32 B扩展（规格v0.3）；tile列表直接存顶点地址，顶点布局同时确定（规格v0.4）；尾块缓冲和cache组织仍待逐拍核对，G2-03 已确认一条命令列表（规格v0.7）、忙时提交方案A（规格v0.8，最多两条未完成列表、LIST_READY）、中途读回分段（规格v0.9，删除MATERIALIZE）、状态包拆分（规格v0.10，像素包128 B）、mip连续存放和TEX_INVALIDATE（规格v0.11）、删除cache对象版本（规格v0.12）；结构选择已全部确认；逐位布局经用户确认，G2-03 在规格v0.15定稿（docs/design/2026-11-29-gpu-v2-encoding.md） |
| G-M02 | Python v2逐位模型：顶点/SFU/clip/source48与完整图元覆盖 | 模型Codex Sol/medium | G-M01 | VT04–11的逐位向量、M5/M6全部原语料与780恒等式；特殊值/负分母按定稿契约 | task-gpu-v2-model-geometry | [~] G-M02c 完成（a1b83cece、报告 31f935760，ctx_c37b8e8d8f15 已释放）：几何侧取数、7种图元装配、裁剪、投影、剔除、记录分配和 tile 列表写入，473 项检查通过，协调者逐行评审通过；裁剪输出顺序补入规格 v0.24。指令体编码已写入规格 v0.25；G-M02d 完成（873678445、报告 11366e29e，ctx_17729456a97a 已释放）：指令解码、常量直接作源、命令列表和寄存器、4 个真实命令列表场景，新增 3128 项通过，原结果逐位不变，协调者评审通过；排程控制字段仍为 G2-06，线和点等 G2-09 |
| G-M02a | G-M02中不依赖命令/顶点格式的部分：FP32、SFU、顶点指令执行、source48 setup/重定位、三角形覆盖；裁剪/投影/特殊值只比较候选 | 模型Codex Sol/medium | 规格已唯一确定的算法，不依赖G-M01 | selftest_geometry通过；M5/M6/M8语料零差异；docs/reports/2026-11-29-precision-gpu2-geometry.md | 共用gpu-dev，只改归属文件 | [x] 模型和报告已提交（dd68c62aa，ctx_12030af2b059 已释放），自检零差异；评审发现规格2.6把0的指数也算进公共指数，属性含0时插值错误（docs/debug/2026-11-29-gpu2-setup-zero-exponent.md）。用户2026-11-29确认规格v0.5；G-M02b已修正模型并补独立精度测试（f8ebfa6b9、66c7e71e2，已评审，ctx_d66852545caf已释放）：旧模型在新测试中失败12008项，修正后全部通过；原有624条记录和7918个探针不变。裁剪、投影和特殊值的候选仍归G2-07 |
| G-M03 | Python v2逐位模型：cache语义、双纹理/env/fog/像素/目标/双槽 | 模型Codex Sol/medium | G-M02 | VT12–18定向期望、所有枚举/顺序、ReadPixels布局；模型自检通过 | task-gpu-v2-model-pixel | [~] G-M03c 完成（b189f0e1c、报告 6267f02c0，ctx_d7d1e75307b9 已释放）：从 DDR tile 列表画目标，含 COMBINE、BlendFunc、雾、输出量化、PolygonOffset、纹理 64 B 块读取；旧回归不变，新增各类 Fraction 独立测试全部通过，协调者评审通过。剩余：线和点（G2-09）、纹理 cache 与 TEX_INVALIDATE、双槽和命令列表 |
| G-M03a | G-M03中不依赖目标记录格式的部分：纹理解码/寻址/过滤、像素测试/logic/mask、已确定的env；其余env/雾/blend/量化只比较候选 | 模型Codex Sol/medium | 规格已唯一确定的算法，不依赖G-M01、G-M02 | selftest_pixel通过；docs/reports/2026-11-29-precision-gpu2-pixel.md | 共用gpu-dev，只改归属文件 | [x] 模型和报告已提交（cce617f3d、882355b72，ctx_f39de4466ec5 已释放），自检通过。协调者对照 ES 1.1.12 核对了纹理过滤、mip 选级、env 以及 alpha/模板/深度/混合条款，发现规格 2.8 的 A8 展开 (1,1,1,A) 与表 3.14 的 (0,0,0,A) 不符，只影响 COMBINE；用户2026-11-29确认规格v0.6，G-M03b已修改并评审（9c654c34a、5d40cb201，ctx_80f4761f6c1a已释放）：独立表2816例中，旧模型只有A8的256例失败，修改后全部通过；COMBINE读取颜色的测试待G2-11；G2-10/G2-11 的舍入选择等用户决定 |
| G-M04 | PC C模拟器升级v2，接统一格式/命令与API fixture回放 | 模拟器Codex Sol/medium | G-M03 | 同命令/DDR输入与Python最终目标/读回逐位一致；C11 -Wall -Wextra -Werror；旧入口不被误当v2 | task-gpu-v2-emu | [x] 37adfff8f，报告 efaa2ff85（docs/reports/2026-11-29-precision-gpu2-emu.md）：新增 737 个 CLI 场景逐字节零差异，原 Python 自检全部通过，SFU 448380 请求逐位一致；线/点（G2-09）遇到即报错停止；ctx_3c01aef26fae 已释放 |
| G-M05 | Mesa ES1环境、piglit PG01–04与API/帧fixture、容差校准 | 验证Codex Sol/medium | G-M04 | 真ES1+软件renderer证据、源码目标实跑、M分类误差与边界报告；V2-01/02由协调者冻结 | task-gpu-v2-api-reference | [ ] 推迟到驱动开发（用户 2026-11-29），G-V01 的 API 层出图对比届时再做 |
| G-M06 | v2事件/周期与DDR/cache trace模型，重算三档和1k/5k/10k预算 | 模型Codex Sol/medium | G-M04 | M9原点复现；v/f/λ实数、扩展记录/输入索引/列表状态项和未填满块/分段写回和载入字节完整，lower/planning/serial分列；不得宣称已板测 | task-gpu-v2-cycle-model | [x] 取消（用户 2026-11-29：结构已定，不建周期模型；性能以 RTL/PDS 实测为准，待定项由协调者在 RTL 任务书中给初值）；ctx_fb966220fb4f 只留下已撤回的 trace 提交 |

### 3.3 按单元拆RTL Task

本阶段必须在G-M01接口冻结、G-M02..06模型/模拟器基础完成后启动。下表各实现Task必须包含所属单元TB、相应smoke/full与lint/风格0告警；共享文件改动由协调者独立处理。独立验证Task可与实现Task同时开始，依据冻结规格写TB。

| 编号 | 内容 | 执行者（角色/模型） | 依赖 | 验收标准 | 分支或任务卡初值 | 状态 |
|---|---|---|---|---|---|---|
| G-R01 | 顶点vec4引擎、C14 RF、常量/程序加载、静态排程与ISA | RTL Codex Sol/medium | G-M04 | VT04/05与Python逐指令；D1≥5M顶点/s@150预算；所有已公布状态程序容量可装入 | task-gpu-v2-vertex | [—] 并入三包（用户 2026-11-29），见 G-RG/G-RT/G-RP |
| G-R02 | SFU小表、混合请求/标签/scratch、共享setup倒数读口 | RTL Codex Sol/medium | G-M04 | VT06，II4与真实延迟、源端口/返回写口冲突覆盖，表1DRM | task-gpu-v2-sfu | [—] 并入三包（用户 2026-11-29），见 G-RG/G-RT/G-RP |
| G-R03 | 六视锥+一用户面clip、投影、flat/双面、点中心裁剪 | RTL Codex Sol/medium | G-M04 | VT07/10，共享边反向逐位、全属性传递与标准六面 | task-gpu-v2-clip | [—] 并入三包（用户 2026-11-29），见 G-RG/G-RT/G-RP |
| G-R04 | 四池/十在途setup、field banks、source48与整数重定位 | RTL Codex Sol/medium | G-M04 | VT09/10/22；11属性≥5M次/s@150、首包与16属性单列；逐位跨tile无跳变 | task-gpu-v2-setup | [—] 并入三包（用户 2026-11-29），见 G-RG/G-RT/G-RP |
| G-R05 | bin、输入/tile顶点cache、64B及定稿扩展打包、W256 DMA | RTL Codex Sol/medium | G-M04 | VT08/13，真实字节/聚合、draw身份、顺序与无DDR平面表 | task-gpu-v2-bin | [—] 并入三包（用户 2026-11-29），见 G-RG/G-RT/G-RP |
| G-R06 | 双lane三角形覆盖、width1线/点smooth/sprite覆盖 | RTL Codex Sol/medium | G-M04 | VT11/22，共享边/端点与Python一致、lane尾部/helper正确 | task-gpu-v2-raster | [—] 并入三包（用户 2026-11-29），见 G-RG/G-RT/G-RP |
| G-R07 | 两投影纹理透视/2×2 LOD和helper流水 | RTL Codex Sol/medium | G-M04 | VT10/12，一般q、负/零分母按定稿语义、各舍入节点逐位 | task-gpu-v2-perspective | [—] 并入三包（用户 2026-11-29），见 G-RG/G-RT/G-RP |
| G-R08 | texture格式/地址/过滤/两遍反馈、64/128/192KiB四bank cache | RTL Codex Sol/medium | G-M04 | VT12/13/22，冷/热输出相同，miss/evict/更新身份正确、服务率实测 | task-gpu-v2-texture | [—] 并入三包（用户 2026-11-29），见 G-RG/G-RT/G-RP |
| G-R09 | env/COMBINE、雾、coverage alpha、全部像素运算 | RTL Codex Sol/medium | G-M04 | VT14/15/22全枚举、alpha0、Da=1、logic旁路、连续RMW正确 | task-gpu-v2-pixel | [—] 并入三包（用户 2026-11-29），见 G-RG/G-RT/G-RP |
| G-R10 | tile load/store、RGB565/D16S8与可选目标、分段载入/ReadPixels支持 | RTL Codex Sol/medium | G-M04 | VT16，保留D/S/clear mask、多区间、目标最后B完成 | task-gpu-v2-target | [—] 并入三包（用户 2026-11-29），见 G-RG/G-RT/G-RP |
| G-R11 | 原生命令/APB寄存器、双槽控制、状态版本、完成/中断/ABORT | RTL Codex Sol/medium；共享定义协调者 | G-M04 | VT01/02/17/18，两个边界错误，无内部额外检查；退休与所有权严格正确 | task-gpu-v2-command | [—] 并入三包（用户 2026-11-29），见 G-RG/G-RT/G-RP |
| G-RG | 几何包：几何命令执行、顶点引擎、SFU、裁剪/投影/剔除、bin（原 R01/R02/R03/R05） | RTL Codex Sol/medium | G-M04、包间接口冻结（docs/design/2026-11-29-gpu-v2-unit-interfaces.md） | 包级测试与 Python 逐字节一致；D1 顶点稳态周期报告；Yosys 参考对分配额；随后包级 PDS 探针 | gpu-dev（build/coord/grg.md） | [~] 2026-11-29 派发（ctx_4d72309b6eeb） |
| G-RT | tile 侧包：列表遍历、setup、光栅（含点线）、透视/LOD、纹理（原 R04/R06/R07/R08） | RTL Codex Sol/medium | 同上；点线依赖 G-M07 | 包级片元流与 Python 逐位一致；setup 服务率、片元率、G2-08 气泡、cache miss 实测；随后包级 PDS 探针 | gpu-dev（build/coord/grt.md） | [~] 2026-11-29 派发（ctx_56c28f8f7cfa） |
| G-RP | 命令/像素包：APB、命令、双槽、tile 调度、像素运算、tile 缓冲、AXI 仲裁、GPU 顶层（原 R09/R10/R11） | RTL Codex Sol/medium | 同上 | 包级目标字节/寄存器/IRQ 与 Python 一致；像素吞吐；三包完成后顶层冒烟；随后包级 PDS 探针 | gpu-dev（build/coord/grp.md） | [x] 完成（0258f487b，整 GPU 三包冒烟 8926 拍通过；卡 117 第二轮 202.1 MHz、本体约 7658 LUT/8693 FF；点线待 G-M07/T）|
| G-M07 | 功能模型补齐点线（diamond-exit、smooth 距离查表 TP/TL），C 模拟器同步 | 模型Codex Sol/medium | 规格 v0.26 G2-09 | 推导经协调者确认；Python/C 点线场景逐字节一致；表和运算顺序写入规格附表 | gpu-dev（build/coord/gm07.md） | [x] 完成（0a42a0c99，813 场景 C/Python 零差异；规格 v0.34 附表 A）|
| G-V01 | 独立GPU模块/SoC TB与API fixture适配 | 独立验证Codex Sol/medium，不读被测RTL | G-M04、冻结接口 | 按VT01–25实现计划内测试和字段映射；模块比较Python，SoC含P3/PLIC/BSP | task-gpu-v2-block-verif | [ ] |
| G-I01 | RTL集成与独立TB联调、默认档回归、参数构建 | 集成Codex Sol/medium；协调者审查 | G-R01..11、G-V01 | smoke/full/perf、所有逐位比较；失败分RTL/测试/规格归因，规格歧义先问 | task-gpu-v2-integrate | [ ] |

### 3.4 最后实现驱动与兼容层、整片验证

| 编号 | 内容 | 执行者（角色/模型） | 依赖 | 验收标准 | 分支或任务卡初值 | 状态 |
|---|---|---|---|---|---|---|
| G-D01 | 原生命令提交、内存/状态快照、双槽、BSP一致性、中途读回分段/退休 | 驱动Codex Sol/medium | G-I01 | VT02/08/16/17/18的PC与SoC相同输入结果；无过早复用/错误吞掉 | task-gpu-v2-native-driver | [ ] |
| G-D02 | ES1.1 Common状态/API/矩阵栈/数组/VBO/灯/纹理/mip/palette/错误 | 驱动Codex Sol/medium | G-D01 | F01–F19入口和最小限制覆盖、VT03/19/25、Mesa帧与Python比较；微码全部状态可装入 | task-gpu-v2-gles11 | [ ] |
| G-D03 | 桌面GL1.x兼容集合、对象运动/碰撞迁驱动 | 驱动Codex Sol/medium | G-D02 | VT20/21；公布函数逐个与等价ES流相同；CPU对象成本/状态副作用单列 | task-gpu-v2-desktop-compat | [ ] |
| G-D04 | 可选quad/后处理AA实现与集成（仅范围确认后派发） | RTL/驱动Codex Sol/medium | G-D03、G2-12可选范围定稿 | VT20开启/关闭，AA halo与原图邻域正确；默认构建仍为关闭 | task-gpu-v2-options | [ ] |
| G-W01 | 全GPU及整片PDS/上板卡，150/200MHz、P3竞争和真实cache trace | 协调者卡；Windows用户+Codex Sol/medium | G-D03；启用可选项时加G-D04 | 资源/时序按CLAUDE10.5，1k/5k/10k/读回场景原始数据，实际freq/B/λ/v/f，VT23/24 | tasks/win/<日期>-<号>-gpu-v2-board | [ ] |
| G-F01 | 依据回归/PDS/板测关闭待定项、审核定稿与用户验收 | 协调者Claude | G-W01 | G2-01..12/V2-01..03逐项决议；规格/验证/方案同步，未达标明确报告，用户确认后合入/tag | task-gpu-v2-finalize | [ ] |

G-D04为可选功能待办，若用户决定本版关闭且不实施，协调者必须在正式方案中移除该Task并保留关闭构建验收，不把未实现标成完成。任何条目实施前都必须限定文件归属；并发worker必须用独立worktree，共享文件只由协调者修改。

## 4. 规格定稿项

| 规格/验证编号 | 定稿内容 | 时机/任务 | 依据/负责者 |
|---|---|---|---|
| G2-01 | FP32/SFU/setup切拍、实际频率、W256η及GPU带宽份额 | G-P05初定，G-W01最终 | 探针与整片PDS、共享DDR板测；协调者/用户 |
| G2-02 | 最小限制、point/sprite范围、viewport、桌面兼容函数集合 | G-M01 | API状态清单/ES1要求/驱动支持范围；协调者/用户 |
| G2-03 | 原生头/负载/状态、APB/错误/AXI身份 | G-M01；G-R11前冻结 | 模型与驱动接口逐字段评审；协调者 |
| G2-04 | 64B主记录与双面32B扩展已定稿（v0.4），禁止FP16 | G-M02实证逐位精度；G-R05前冻结 | 全状态输出标量计数、逐位精度、DDR重新计费；协调者/用户 |
| G2-05 | 列表格式已定稿（v0.4）；尾块缓冲bank和端口、顶点cache组织、真实流量 | G-M01 | 真实DDR字节和顺序trace；协调者 |
| G2-06 | 1024行指令/静态控制宽度、C14派生、灯循环 | G-P04/05、G-M01/02；G-R01前冻结 | 最坏状态可装入与发射/返回冲突、DRM端口；协调者 |
| G2-07 | FP32特殊值、clip/透视舍入、SFU返回延迟 | G-P05、G-M02；G-R01/02/03/07前冻结 | 每节点位结果、M5/M6压力和PDS延迟；协调者/用户 |
| G2-08 | setup bank字段/端口与tile侧setup/双槽调度 | G-P04/05；G-R04/05/11前冻结 | 逐拍bank预约/真实DRM返回，不能只用理想DAG；协调者 |
| G2-09 | 点线 diamond 覆盖、smooth 距离查表（用户 2026-11-29 选定，规格 v0.26）；剩表内容与运算顺序 | Python 模型补点线后；G-R06前冻结 | Python/C 逐位一致；协调者 |
| G2-10 | texture存储/cache配置、MIN/MAG门限 | G-M03/05/06；G-R08前冻结 | tap/过滤逐位、真实trace、带宽/资源；协调者 |
| G2-11 | env/COMBINE整数表、PolygonOffset量化 | G-M03/05；G-R09前冻结 | ES公式与解析向量/Mesa；协调者 |
| G2-12 | 三档/可选功能、AA halo和资源/帧估算 | 协调者初值；G-D04派发前决定功能，G-W01最终测量 | 明确目标格式/属性负载、整片CLMA/CLMS与板测；协调者/用户 |
| V2-01/02 | 锁Mesa/piglit环境、分类容差 | G-M05；G-V01前冻结 | 真ES1软件renderer、定向帧/边界差异；协调者 |
| V2-03 | 验证期望与全部规格待定同步 | 各对应Task前；G-F01闭合 | 条款→VT映射逐项完整，不能以SKIP代替必需项；协调者 |

对规格范围的选择由用户最终决定；协调者应一次提问一项，给推荐和可审查数据。不能把未决格式作为实现worker自行选择的自由度，也不能增加额外防御检查或自动降级来绕过未决项。

## 5. 风险和阻塞

| 风险/当前未决事实 | 应对工作与归属 |
|---|---|
| 顶点记录和列表格式已定稿，但还没有完整的数值验证和真实流量 | G-M02实证逐位精度，G-M06用真实trace重新计费；不得用FP16 |
| Task旧1024×96与M8 C12行宽不同 | 已获协调者确认用64位指令+待定控制，规格v0.2为14上下文、176有效位/5DRM；G-M02验证压缩可能性 |
| setup 29.878平均模型依赖80 bank真实地址/端口，M9改为每tile重建 | G-P03/04验证、G-M06按tile消费侧调度；G-R04报告均值/首包/尾部与实际气泡 |
| 顶点5M/s不等于源三角形5M/s，cold mesh普通setup上限约3.089Mtri/s | G-M06/G-W01分开报告v/f/λ与pixel；不选未批准的专用setup替代四池方案 |
| 完整ES一般q、双面、smooth点线、特殊值尚未端到端数值证明 | G-M02/03/05及独立VT，先冻结算术再实现；所有原压力样本保留 |
| W256提高接口能力不提高物理DDR；高miss/保留D/S/读回会破坏理想交叠 | G-M06/G-V01/G-W01真实合计流量与序列；模型三种口径分列 |
| PDS资源±40%估算、CLMS列拥塞；满配纹理/目标额不含所有附加逻辑 | 探针优先，整片结果由G-W01收敛；不得用容量余额宣称可布线 |
| piglit现有GLES1覆盖窄；Mesa真实ES1环境尚未建成 | G-M05建环境并自有fixture补足；未公布扩展只记录不适用 |
| Windows PDS/IP/用户GUI排期是外部依赖 | G-P00明确卡和产物，协调者安排执行；没有报告时明确未取得，不编造测量 |

以上是规格/实施数据未决项，不引入运行时门禁、检查/校验和、watchdog、重试或兜底。当前仅起草文档，没有实施失败或实测资源结论。

## 6. 变更记录

| 日期 | 版本 | 内容 |
|---|---|---|
| 2026-11-27 | v0.1 | 初稿；顺序为PDS四小探针→Python/PC模型→单元RTL与独立验证→驱动/兼容层→整片/上板；所有Task为[ ]；登记G2/V2定稿时机 |
| 2026-11-29 | v0.1 | G-P05按探针实测延迟重算吞吐并形成评审记录；从G-M02/M03中拆出不依赖格式的G-M02a/G-M03a提前派发，G-M02/M03剩余部分和全部RTL的依赖不变 |
| 2026-11-29 | v0.1 | 用户确认14上下文/10在途，规格和验证方案升级到v0.2；G-M01开始 |
| 2026-11-29 | v0.1 | 顶点记录大小已确认，规格和验证方案升级到v0.3；tile列表格式待确认 |
| 2026-11-29 | v0.1 | tile列表和顶点布局已确认，规格和验证方案升级到v0.4；开始整理G2-03 |
| 2026-11-29 | v0.1 | 用户确认setup零值规则，规格和验证方案升级到v0.5；派发G-M02b |
| 2026-11-29 | v0.1 | 用户确认A8展开规则，规格和验证方案升级到v0.6；派发G-M03b |
| 2026-11-29 | v0.1 | 用户确认使用一条命令列表，规格和验证方案升级到v0.7；忙时提交下一条列表的规则待确认 |
| 2026-11-29 | v0.1 | 用户确认忙时提交方案A，规格和验证方案升级到v0.8；下一项为区间模型 |
| 2026-11-29 | v0.1 | 用户确认中途读回分段方案A，规格和验证方案升级到v0.9；下一项为状态包拆分 |
| 2026-11-29 | v0.1 | 用户确认状态包拆分方案A，规格和验证方案升级到v0.10；下一项为mip和纹理缓存失效 |
| 2026-11-29 | v0.1 | 用户确认mip连续存放和整个纹理cache失效，规格和验证方案升级到v0.11；G2-03结构选择全部确认 |
| 2026-11-29 | v0.1 | 用户确认删除纹理cache对象版本，规格和验证方案升级到v0.12；开始逐位编码 |
| 2026-11-29 | v0.1 | 用户确认列表按提交顺序完成、DONE_COUNT按列表计数，规格和验证方案升级到v0.13；逐位编码见 docs/design/2026-11-29-gpu-v2-encoding.md |
| 2026-11-29 | v0.1 | 逐位布局初值写入规格v0.14：FRAME_END合并封存和渲染、两个128 B状态包、目标描述符、clear记录、私有寄存器，7种图元改由硬件装配；等用户整体评审 |
| 2026-11-29 | v0.1 | 用户确认逐位布局，G2-03 定稿（规格v0.15）；下一步 G2-07、G2-11 数值规则 |
| 2026-11-29 | v0.1 | 数值规则写入规格v0.16（docs/design/2026-11-29-gpu-v2-numeric-rules.md）：G2-11 关闭，G2-07 只剩 SFU 时序初值；裁剪改为每边一次 RCP 的逐级 FP32 |
| 2026-11-29 | v0.1 | 规格 v0.17–v0.20 补齐纹理块排列、目标像素字、几何确定化规则和颜色量化点；派发 G-M03c 像素侧和 G-M02c 几何侧模型，两者以 DDR 格式为接口并行 |
| 2026-11-29 | v0.1 | G-M02c 完成并评审，规格 v0.21–v0.24 补点的像素、按图元查索引缓存、交点 +0、裁剪输出顺序 |
| 2026-11-29 | v0.1 | G-M03c 完成并评审；几何侧和像素侧功能模型都已能以 DDR 格式衔接 |
| 2026-11-29 | v0.1 | 规格 v0.25 写明 64 位顶点指令体（依据 M-5 全部微码的源位置统计）；派发 G-M02d |
| 2026-11-29 | v0.1 | G-M02d 完成并评审：Python v2 功能模型已能从一条命令列表画到目标 |
| 2026-11-29 | v0.1 | 用户决定不建 GPU 周期模型：G-M06 取消、G-M05 推迟到驱动开发；RTL 项只依赖 G-M04 和冻结接口，待定参数由协调者在任务书中给初值，性能以 RTL/PDS 实测为准 |
| 2026-11-29 | v0.1 | 包间接口冻结（规格 v0.27）；G-R01～R11 合并为 G-RG/G-RT/G-RP 三包并派发；新增点线模型 G-M07 |
| 2026-11-29 | v0.1 | 规格 v0.28–v0.30：viewport ≤4096；MIN/MAX 的 NaN 输出规范值；setup 内部累加改为 signed62、tile 差 7 位（G-RT 用反例证明 signed60 会溢出）。G-RG 前端合批不加 DRM，改为按引用安排替换时机；G 包资源超分配额，已要求分解 |
| 2026-11-29 | v0.1 | G-RP 完整像素通路（3679ca1bb）回归通过；卡 116 第二轮下发（79c5be7e4，ctx_e08f970bfb00），测完整像素通路，含 3 种 IP |
| 2026-11-29 | v0.1 | 卡 116 第二轮完成（dc2e6625c）：完整像素通路 4247 LUT/4246 FF/28 APM/5 DRM，178.6 MHz@220 约束；fog_valid_r 锥、APM 比额度多 1、两 lane env 不对称三项交给 G-RP |
| 2026-11-29 | v0.1 | 用户决定 G 保留 4 lane/2 SFU。原 geometry 额度漏算了已批准的算术探针，等 G 包 PDS 探针出结果后重定硬上限，再逐项减面积。G-RG 完整路径 D1 为 622.9 拍/顶点（核心 29.3），要求流水重叠修正 |
| 2026-11-29 | v0.1 | 规格 v0.31–v0.33：SOFT_RST 只作用于寄存器和命令侧，目标平面 64 B 基址/32 B pitch；G-RG 完整路径改为 F/V/B 三段流水（+2 DRM）；G-RT 透视保留 2 pixel/拍，等 PDS 再定额度；卡 116 第三轮下发（8146f8065，ctx_fc93bb3a5bdf，被测 63d8937e8） |
| 2026-11-29 | v0.1 | 卡 116 第三轮 158.1 MHz（env 选择跨 lane 进 APM）；第四轮（47ccc70a0，被测 5b875edc6）217.0 MHz、4416 LUT/4887 FF/28 APM/5 DRM，违例只在探针激励上，像素通路探针收尾（776c45f0a） |
| 2026-11-30 | v0.1 | G-RP 整 P 包完成（04f92067e、89c763f29 整 GPU 顶层、8e98ebfe6），等 T 顶层后做整 GPU 冒烟；卡 117 整 P 包 PDS 探针下发（4f506a714，被测 214bb27f5，ctx_1040d8e95c55）；G-RG A 流水完成（250d7952a，完整 D1 37.9 拍/顶点），G 探针准备中 |
| 2026-11-30 | v0.1 | 卡 117 完成（6ae5bf581）：整 P 包 185.8 MHz、本体约 8028 LUT/8697 FF/28 APM/5 DRM，在额度内；clear/片元流进像素通路的控制交 G-RP 修，之后发第二轮。卡 118（G 探针，64522362c，ctx_d81a6c3ffd1c）进行中 |
| 2026-11-30 | v0.1 | 卡 118 完成（2aa11a481）：G 整包 69.6 MHz（F/V/B 批次/ready 组合控制 17 级、LUTRAM 读地址扇出 1026），G 本体约 28.6k LUT/约 24k FF/14 APM/28 DRM；资源按实测冻结为硬上限，G-RG 做整包时序收敛和减面积候选清单。卡 119（T cache 探针，3cb3dc197，ctx_3a3722d12fb9）下发；卡 117 第二轮（951346666）排队 |
| 2026-11-30 | v0.1 | 卡 119 完成（f869882fa）：T 纹理 cache 152.2 MHz、6670 LUT/2533 FF/16 DRM，超 texture 硬上限；G-RT 先完成 T 顶层，再给 cache 结构方案（目标约 3000 LUT）。卡 117 第二轮下发（ctx_d31da743e3d4） |
| 2026-11-30 | v0.1 | 卡 117 第二轮完成（a9a499a81）：整 P 包 202.1 MHz、本体约 7658 LUT/8693 FF；剩余 RAM 出口 7 级等四项交 G-RP，在整 GPU 集成后一起复测 |
| 2026-11-30 | v0.1 | G-RT T 三角形顶层交付（ff0fe3ac5，包级 203 项片元比较通过，双线性 2/三线性 1 pixel/拍）；G-RP 开始整 GPU 三角形冒烟；T 整包探针准备中。G-RG 尾块 4×64 bank 获批（G 27 DRM） |
| 2026-11-30 | v0.1 | 整 GPU 三包真实冒烟通过（0258f487b：单纹理三角形一帧 8926 拍，5376 字节/88 寄存器/64 PERF/4 IRQ 与模型一致）；G-RP 结项；G-M07 派发（ctx_3ac74f2656db） |
| 2026-11-30 | v0.1 | G-M07 完成：点线模型与 C 模拟器（0a42a0c99），线覆盖改按 d² 只用共享 RCP；规格 v0.34 附表 A 写入 TP/TL 和运算顺序，§2.5 点线 bbox 扩 16 Q4；已通知 T 接入覆盖发生器、G 实现 bbox |
| 2026-11-30 | v0.1 | G 包时序代理收敛并冻结（RTL 7c5aba6fb，报告 1dc8ef8fd）：65215 端点普通 >7 级 0、RAM 出 >2 级 0，D1 35.15 拍/顶点，Yosys 代理 34680 LUT/20952 等效 FF/14 APM/27 DRM；卡 118 第 2 轮已推送（40a59e0cf），排在卡 120 之后 |
| 2026-11-30 | v0.1 | 卡 120 T 探针（327274f90）：布局后 WNS -14.4 ns，布线 4.6 h 停止；LUT 127391，其中 setup_math 自身 65.4k，交 G-RT 定位；用户允许 Windows 最多 3 个 PDS 工程并行，卡 118 第 2 轮（ctx_5e38474daf4a）在独立 worktree 运行 |
| 2026-11-30 | v0.1 | 卡 118 r2（9817955b9）：G 143.0 MHz（r1 69.6），LUT 28135/FF 25163（超 163）/14 APM/27 DRM；关键为 intersection 状态寄存器 SRL 加 260 扇出 → vector 指数，以及 post 的 phase 选择；物理扇出普遍远超 8/16，交 G-RG 继续收敛 |
| 2026-11-30 | v0.1 | 用户选 T setup 结构 B①（两拍一属性固定流水，估 10–13k LUT/6–8k FF/30 APM/7 DRM，11 属性 30 拍）；G2-08 与 setup 额度改写；卡 121 网表补充完成（df3a5d55d）|
| 2026-11-30 | v0.1 | 用户决定 GPU 按 150 MHz 设计（spec v0.36），探针约束统一 165 MHz（6.061 ns），不再追 200/220；整改每轮须提频且不超额，两轮无进展停下报结构 |
| 2026-11-30 | v0.1 | 卡 118 r3（646bb59d2，165 MHz 约束）：G 162.3 MHz（WNS -0.100，9 条负余量），u_geom 27662 LUT/23530 FF/14/27，在额度内；150 MHz 设计点已满足 |
| 2026-11-30 | v0.1 | G-RG 结项（81c4e2e93/a0f9783c8/9c8f70926，报告 a898ded3f）：零周期面积 -259 LUT/-77 FF，R3 实测 G 162.3 MHz、27662 LUT/23530 FF/14/27；9 条 ≤0.1 ns 余量留整 GPU 探针；属性串行、单 SFU 待用户取舍 |
| 2026-11-30 | v0.1 | 用户决定：T 纹理 cache 用全局两 line 查重（跨 line 双线性恢复全速，+467 LUT）；G 保留 2 SFU、属性选择不串行；T 量化窄窗口零周期接入（-1473 LUT） |
| 2026-11-30 | v0.1 | 卡 120 r2（48150e200，165 MHz）：T 40013 LUT/33596 FF/94 APM/24.5 DRM（第 1 轮 127391 LUT），116.2 MHz，最差路径全部出自 cache tag_mask_r→slot tap state（16 级）；GPU 三包合计约 75.2k LUT，超 57k 名义额 |
