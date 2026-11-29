# CPU v2 IP 实施方案

| 项 | 内容 |
|---|---|
| 版本/日期/状态 | v0.2 / 2026-11-28 / 草案；S01完成，模块实施待开始 |
| 配套规格 | cpu-v2-spec.md v0.2、fpu-spec.md v0.2 |
| 配套验证方案 | cpu-v2-testplan.md v0.2、fpu-testplan.md v0.2 |
| 依据 | C2-I第四轮、C2-F2第二版；协调者2026-11-27确认仅需五份草稿，FPU任务统一纳入本计划 |

## 1. 目标和完成标准

目标是形成独立可移植CPU v2 IP，并将NONE/F/FD作为同一IP构建配置。完成必须包括已确认规格/接口、实现、独立验证、perf模型对照、技术包装和PDS测量证据；本稿为v0.2审核交付，协调者负责审核和正式文档，不授权本worker实施RTL或改旧规格。

验收必须通过两份验证方案规定的smoke/full/perf适用档位，逐条规格映射完整，风格/lint零告警，架构/逐位/副作用零不一致。150MHz规划和135MHz整片压力目标须由PDS定稿，未测量不得宣称已达标；所有资源和周期估算必须被实测结果替换或明确保留为模型参考。

## 2. 前置条件

接口与配置已按2026-11-28用户决定冻结：CPU仅单发射精简/双发射满配且固定Zba，FPU仅NONE/F/FD固定内部结构；6种配置全部完整回归。五探针已完成，F03/F06/C10的真实整核接受数值仍待后续任务。Linux使用既有Verilator/Spike/GCC15.2环境，Windows使用PDS/ModelSim和PG2L200H-6，厂商IP由用户按创建说明生成。

**首批五项关键路径独立PDS探针已完成**：ID提前地址、TAGE F2、双bank取指拼合、LVT RF、FP32 FMA。探针Task只验证设计假设，不提前开发整核。探针之间可独立执行；完成后协调者根据报告冻结相关接口/延迟并重跑模型，再派发模块RTL和独立验证。

并行模块开发前必须冻结跨模块端口、valid/credit、年龄/取消、提交、FP CSR和LSU双beat契约。rtl/tech、共享文件列表、寄存器描述、fpga脚本/约束/IP说明及正式spec/testplan/plan由协调者负责；各Task归属必须在派发时列明，worker不得跨归属修改。

## 3. 待办清单

执行者缩写：C=协调者Claude（当前会话模型），D=RTL/工具Codex GPT-6.1 Sol、思考强度高，V=独立验证Codex GPT-6.1 Sol、思考强度高，W=用户GUI+Windows Codex。D负责本模块单元测试，V负责模块/SoC测试且不得阅读D的RTL。每行必须展开为一个Orca Task或一张Windows任务卡，实际Task ID/分支由协调者派发时填写；当前引用的是拟任务名，不声称已存在。

### 3.1 首批关键路径探针

| 编号 | 内容 | 执行者 | 依赖 | 验收标准 | 拟Task/任务卡、分支 | 状态 |
|---|---|---|---|---|---|---|
| P00 | 冻结五探针边界、输入/输出寄存和测量条件，编制任务卡/IP说明 | C | 用户规格阶段授权 | 每探针有完整端口、时序约束/器件、产物模板；不改整核功能 | task-cpu-v2-probe-contract / 派发时分支 | [x] 卡 110 已下发； 用户 2026-11-27 同意按 v0.1 做探针；整数四探针合一个 PDS 工程（P-INT），FMA 单独工程（P-FMA） |
| P01 | ID RF/WB→AGU独立探针RTL和单元激励 | D | P00 | 资格规则、RF读/选择/加法边界可仿真，风格/lint0 | task-cpu-v2-probe-id / 派发时分支 | [x] P-INT 完成（04753dba1），四项 smoke 通过 |
| P02 | ID提前地址探针PDS | W | P01 | 最差setup/hold、资源/扇出/路径；与5.736/5.796ns估算对照，原始报告路径齐全 | tasks/win/20261127-110-cpu2-probes（工程A） | [x] 卡 110 第 2 轮：153.5 MHz，见 docs/reports/2026-11-28-timing-cpu2-probes.md |
| P03 | TAGE F2探针RTL，含训练副本和待写前置命中旁路 | D | P00 | 当前行更新/碰撞和四表512端口模型自检，lint0 | task-cpu-v2-probe-tage / 派发时分支 | [x] P-INT 完成（04753dba1），四项 smoke 通过 |
| P04 | TAGE F2探针PDS | W | P03 | 比较/优先、训练副本、单待写旁路和双查询路径实测，RAM碎片计数 | tasks/win/20261127-110-cpu2-probes（工程A） | [x] 卡 110 第 2 轮：153.5 MHz，见 docs/reports/2026-11-28-timing-cpu2-probes.md |
| P05 | 双bank取指拼合探针RTL，含行尾两行、最老taken和owner前置入口 | D | P00 | 任意4B起点、拼合/恢复功能自检，固定头边界明确 | task-cpu-v2-probe-fetch / 派发时分支 | [x] P-INT 完成（04753dba1），四项 smoke 通过 |
| P06 | 双bank取指拼合探针PDS | W | P05 | bank→拼合/owner路径setup/hold和真实宏端口几何 | tasks/win/20261127-110-cpu2-probes（工程A） | [x] 卡 110 第 2 轮：153.5 MHz，见 docs/reports/2026-11-28-timing-cpu2-probes.md |
| P07 | LVT RF探针RTL：4R2W F2候选owner与单发射2R1W，技术包装行为模型 | D | P00 | 同址双写/IB等待owner修正/WB逐口检查，lint0 | task-cpu-v2-probe-rf / 派发时分支 | [x] P-INT 完成（04753dba1），四项 smoke 通过 |
| P08 | LVT RF探针PDS/厂商RAM等价 | W | P07 | 异步读/候选owner/WB更新时序、LUTRAM打包及ASIC等价宏接口记录 | tasks/win/20261127-110-cpu2-probes（工程A） | [x] 卡 110 第 2 轮：153.5 MHz，见 docs/reports/2026-11-28-timing-cpu2-probes.md |
| P09 | FP32 FMA探针RTL及APM包装行为测试 | D | P00 | 完整积和X/Y捕获、4拍链/8拍FMA初值、77位carry/LZA逐拍证据 | task-cpu-v2-probe-fma / 派发时分支 | [x] P-FMA 完成（e1fd27d5c），112 万向量逐位通过；Yosys 参考 E7/E8 超预算，待 PDS |
| P10 | FP32 FMA探针PDS/厂商APM逐拍等价 | W | P09 | X/Y、MULT/P/CPO级联和carry77段实测，setup/hold/资源报告 | tasks/win/20261127-110-cpu2-probes（工程B） | [x] 卡 110：158.5 MHz，2 APM |
| P11 | 五探针评审、修订延迟/资源/频率初值并重放性能模型 | C | P02/P04/P06/P08/P10 | 接口与可实现边界明确；不通过假设有显式修订，更新正式规格需用户确认 | task-cpu-v2-probe-review / 协调者分支 | [x] 卡 110 第 3 轮 165 MHz 约束下整数 168.4 / FMA 179.2 MHz；初值保留，FMA LUT 回收放到 F02 |

### 3.2 接口冻结与验证基础设施

| 编号 | 内容 | 执行者 | 依赖 | 验收标准 | 拟Task/分支 | 状态 |
|---|---|---|---|---|---|---|
| S01 | CPU/FPU v0.2规格、验证/实施方案及逐信号接口冻结；两种CPU×三格式固定结构 | C | P11 | C01–C09及F01/F02/F04/F05、T02/T03/FT01/FT03按用户2026-11-28决定转录；C10/F03/F06仍待测 | task-cpu-v2-spec-freeze / 协调者分支 | [x] 用户2026-11-28确认；v0.2审核草稿已形成 |
| V01 | 按规格trace建立双域64位退休、CSR/FS、异常及逐beat副作用Spike比较器 | V | S01 | 已知正确/故意错误trace验证比较器，覆盖双退休、老退休+年轻异常及FSD部分写 | zc100116/gpu-dev 共用工作树 | [x] 98fe6c2a3（文件随协调者计划提交并入）：六配置 7/7 PASS，250 次仿真含 244 个故意错误流；覆盖边界见 verif/common/cpu2_trace/README.md |
| V02 | 架构测试适配和受约束随机指令环境 | V | S01/V01 | I/M/Zicsr/Zba/F/D集、seed复现，配对/晚执行/提前地址/冲刷交叉生成 | task-cpu-v2-verif-isa / 派发时分支 | [ ] |
| V03 | 建立单/双发射×NONE/F/FD六种固定配置的构建/lint/完整回归档位与性能输入 | V | S01/V01 | 两testplan所有测试项有test.yaml，6种全部full及seed0..9预算、Zba对应trace与perf区间固定 | task-cpu-v2-verif-matrix / 派发时分支 | [ ] |

### 3.3 前端、后端与 LSU/L1

| 编号 | 内容 | 执行者 | 依赖 | 验收标准 | 拟Task/分支 | 状态 |
|---|---|---|---|---|---|---|
| I01 | frontend/predictor/tage/tage_update/fetch/ib：单发射gshare4096无TAGE/BTB64/RAS4/IB4+4预留/64位8B对齐；双发射TAGE4×512+gshare4096/BTB128/RAS8/IB8+4预留/双bank及owner候选 | D | S01/P04/P06/P08 | CV07/CV08单元通过；单发射精简前端全部边界，双发射XOR折叠/训练待写/跨行逐字错误/寄存信用与恢复符合逐信号表 | zc100116/gpu-dev 共用工作树 | [x] 73d171b8f（I01 终端失效后由 I01b 复核提交），六配置 lint/smoke 通过 |
| I02 | decode/issue/rf/id_agu/alu/branch：单发射2R1W与双发射4R2W LVT；程序槽/管线映射、配对、双域记分牌与本地晚操作数等待 | D | S01/P02/P08 | CV02–CV05通过；老A+年轻LSU互换、WAW按槽、early失败不重发、单发射无晚执行 | zc100116/gpu-dev 共用工作树 | [x] b533b26cf，六模块29项Verilator/26项Icarus通过 |
| I03 | mul/div：单MUL全流水，单发射radix-2/双发射radix-4位长提前结束DIV；双发射共享输入按年龄选、单发射单入口 | D | S01 | CV06通过；MUL延迟4/II1，DIV正常单发射L=3+k、双发射L=3+ceil(k/2)/特殊L2、背压保持；回放独立修正拍并更新性能模型 | zc100116/gpu-dev 共用工作树 | [x] 6f801ca84：CV06六配置12项通过；C07回放CoreMark不变，视觉+4686周期，报告 docs/reports/2026-11-28-perf-cpu2-div-schedule.md |
| I04 | completion/commit/csr：NONE4项FF、F8/FD16共享bank；单发射2HPM（3–4）/双发射8HPM（3–10）、CSR/FS、年龄取消、精确中断与重定向 | D | S01 | CV09/CV10/CV14通过；head相对年龄/原子取消/完整提交边界、已捕获CSR源和FS逐事件正确；六配置端口容量一致 | zc100116/gpu-dev 共用工作树 | [x] 1eac54f59 + 评审返工 620f76631（记录瘦身，Yosys参考FF −1440） |
| I05 | lsu/icache/dcache/cache_ctrl：单LSU提前关联、RAM元数据、512组扫描、写缓冲、APB维护、FD两beat准备/授权/done | D | S01/P02/P06 | CV04/CV11/CV12通过；逐tag/beat关联、16组段、done/BUSY、设备头授权及AXI/APB逐信号不变；测维护附加拍数 | zc100116/gpu-dev 共用工作树 | [x] 1f9dee737/76f2d8d63/5d739774d/51625520f，9项smoke通过，维护周期见第4节 |
| I06 | top：单发射精简/双发射满配的NONE核连线集成与独立核级验证 | V | I01/I02/I03/I04/I05/V02/V03 | 单发射+NONE、双发射+NONE均完整CPU smoke/full，固定Zba必测，Spike零不一致 | zc100116/gpu-dev 共用工作树 | [~] 两宽 NONE 55 程序全过；I05b 后 CoreMark 2.957/3.467 CM/MHz（模型 3.740/6.254）；A00 定位 8 项缺陷（263c13b79），规格 v0.3（01177676b）定完成记录 8/16 与可缓存 store 退休沿生效；修复：FE1 完成 6532c3553（D02/D03；冻结后端下 CoreMark 3.071/3.506，frontend+I$ LUT −2985/+1934）、BE1 完成 6cd8b9296/5565f2dad/ec13b1f38/3e08673b5（CoreMark 3.739/5.691，模型 3.740/6.254；W1 DIV 配对比模型快 70 拍接受为模型全局 div_wait 差异；Yosys LUT W1 25075、W2 80383 超预算），PPA-1 完成 f4f4bd7e7（快照三重存储+IB 移位为资源主因，跨级组合链 54/91 级；零增拍候选 A–E，结构选项待用户）、M02 完成（C11=4 项，a2db83def） |
| R1 | 后端按寄存器级微架构重写：snapshot/completion/commit/issue/alu入口/branch/ib/lsu适配，六配置 | D | 3042a97e2 微架构、规格 v0.4 | 微架构第10节逐模块LUT/FF上限、≤7级、三负载与38微基准RTL≤模型、六配置回归 | zc100116/gpu-dev 共用工作树 | [x]（重写和测量完成；**W2 性能和时序未验收**，转后续任务） ctx_5f7efd3bc500 派发；D$读口 M03、IB直通 M04 已定；W2 层次合计 12445（2026-11-29，预算改为目标、合理超出可接受 a8f9bfef5）；W2 视觉 +6.01%（真实参考），miss 返回两核内沿由 M08 补进真实参考（单边沿捕获 12 级，已否决，保留两拍）；2026-11-29 主机内存不足中断，用户同意作废旧 dispatch，R1/M08 分别由 ctx_76edcf714b3d / ctx_feda0fa9d9b6 从未提交改动续做；dd157fda4、79e03350e 的 RTL 已评审（2026-11-29，未发现功能问题；配对表 64 种组合穷举一致）；范围已收尾：LSU 连续访存定向测试与 store 缺失、取指核对后结束，CoreMark 改由 P-CYC 分析；2026-11-29 完成（报告 docs/reports/2026-11-28-perf-cpu2-r1.md，219d6a25d）。W2 比参考模型多 1.12%/3.66%/3.06%（CoreMark/视觉/渲染），Yosys 代理最差路径 17 级。已确认：LSU 受阻一次后为每 3 拍 2 条（设计未规定恢复吞吐，待用户决定）；模型按 load 的实际就绪时间挡 ID，与微架构 6.1、6.3 不符（M-LD 测影响）；**更正（2026-11-29）**：报告中"a/c 的 RTL 行为符合 6.3"只适用于 early 失败后走普通访问；停留范围条款有歧义（6.3"该管线停在本级"、规格 5.1"无全局停顿"、6.1"整组等待"），RTL 会同时挡住两条管线的 EX，多出的 2 拍是否符合设计待定 |
| R2 | 保留模块面积收缩：predictor/tage/frontend/fetch/icache/dcache/csr 按协调者结构与预算；D$ RAM→LSU→完成队列返回控制路径时序重构（R1 实测 W1 24 级/W2 27 级，不加拍） | D | R1 | 单/双发射整核回到估算量级（各模块上限另定） | — | [~] R2-A 完成（90ab82048，只有归因和候选实测，未改 RTL；局部候选最多省 143 LUT，最差级数未降低）。预测器/TAGE 结构见 docs/design/2026-11-29-cpu2-predictor-microarch.md：R2-P 原型完成（aa4bcc001：predictor W1 2400→1734、W2 3213→2415 LUT；TAGE C2 4168→1531 LUT、19/18→7/1 级，Yosys 代理），R2-M 模型评估完成（438198dd7）；用户 2026-11-29 批准 C2，但整核里 frontend 已有一级训练寄存器，原型直接接入会比模型晚 2 拍（获批的是晚 1 拍）；用户随后确认晚 2 拍（C2a，规格 v0.5），正式 RTL 见 R2-T。另外 GHR、TAGE 历史和 BTB 比模型晚 1 拍（`2f8d634df` 起），R2-M 的 S9（W2）为 +0.002%/+0.083%/+0.046%，不是 RTL 与参考差距的主因，修复方案待 R1 归因后定。A、B 节（RAS 只恢复栈顶，不重放 slot0 前缀动作）用户已同意，两种配置相同，规格 v0.6，正式 RTL 见 R2-B。正式 RTL 以及 frontend、dcache、返回路径等 R1 提交后再改 |
| R2-T | TAGE C2a：取消 D 预读，解析后读表，每拍处理一条，另设一个待处理项；清理 frontend/issue/IB/top 的预读接口并更新单元测试；在隔离副本中开发，交付补丁 | D | R2-P、规格 v0.5；合入须等 R1 | CV07 通过，lint 0 告警；TAGE 约 1531 LUT/792 FF（R2-P 的 C2，Yosys 代理），最差 ≤7 级，训练 RAM→行捕获 ≤2 级；受影响的单元测试加 1 个 W2 整核 smoke；三个长程序不在本项跑，合入后统一跑一次（任一比 R1 最终数多 0.05% 以上须查原因，总周期仍须在参考的 0.2% 以内）；F2 预测 RAM 路径（4 级）不在本项范围 | zc100116/gpu-dev 隔离副本 build/r2t | [~] 补丁已完成并经协调者核对（报告 e98b2f092；TAGE 1507 LUT/792 FF，7/1 级，Yosys 代理），单元测试通过；W2 整核 smoke 只有 12 条指令，覆盖不足，由 R2-B 的短程序套件补；等 R1 后与 R2-B 一起合入，再统一测三个长程序；2026-11-29 已合入（47e6b1ae7），整核周期待三个长程序统一测 |
| R2-B | 预测器 A+B：gshare 查询不旁路当拍训练、每组只做一次 RAS 动作、简化 BTB 有效位，RAS 快照只存栈顶、指针和计数；在 R2-T 的改动上叠加，于隔离副本中开发并交付补丁 | D | R2-T、规格 v0.6；合入须等 R1 | CV07 通过，lint 0 告警；predictor 参考 W1 1734、W2 2415 LUT；受影响的单元测试加 W1、W2 各 1 个短的整核 smoke；三个长程序合入后与 R2-T 一起统一测 | 隔离副本 build/r2b | [x] 补丁完成并评审（01e61f324，报告 docs/reports/2026-11-29-perf-cpu2-predictor-ab.md）；c2.patch→ab.patch 已在干净导出上按序打上并与副本一致。predictor W1/W2 1734/2415 LUT（含 LUTRAM），寄存器/RAM 路径 8/7、9/8 级（Yosys 代理），仍超过 7/2 级；W2 恢复→RAS 仍为 11 级；frontend FF 少 352/736。2026-11-29 已合入（0b9a6f279），长程序统一测 |
| R2-E | EX 停留期间用 D$ 已保留的地址重查失败的 early load（只用于 W2）；只在隔离副本中做原型和测量，不改正式 RTL、规格和模型 | D | R1 的定向观察（a–d） | D$/LSU/ALU 受影响的单元测试、a–d 四种情形、W2 短程序套件各一次，W2 视觉一次；ID early AGU→D$ RAM 地址最多增加 1 级且总级数 ≤7（Yosys 代理）；测量结果交用户决定是否改规格 | gpu-dev（build/r2e） | [x] 2026-11-29 派发（ctx_a7c59b709b7b）。同类差值在 CoreMark 为 8 拍、渲染为 466 拍，不能解释这两个程序的主要差距，由 R1 另行归因；测量完成（2026-11-29，报告 69a75e8f1，ctx_a7c59b709b7b 已释放）：W2 视觉 1370560→1347102（−1.71%），a/c 稳定迭代多出的 2 拍消除；Yosys 下 ID AGU→D$ RAM 地址为 8→9 级，超过 7 级上限（基线已超）；flat 全局最差寄存器路径（LUT/进位）31/0→31/2。W1 逐拍一致但 LUT 波动 471，W2 的 −113 LUT 不能算节省。是否采用待用户结合停留范围和 PDS 时序决定。补丁基于 c56765b1c；在 2b49c8b06 上 dry-run 时，probe_tb.sv 有 3 处已存在而跳过，其余文件匹配，合入前须重新生成 |
| P-CYC | 双发射 CoreMark 周期账：先按发射槽统计 RTL 周期去向，再逐类对照规格和微架构规定的代价，最后才与周期模型核对；只分析，不改 RTL、规格和模型 | D | 用户 2026-11-29 的分析方法；R1 冻结的 B 快照 | 发射槽总和等于 2×周期、周期等于 1632908；每类代价都有设计条款或注明"设计未规定"；与模型的差异注明是 RTL、模型还是设计未规定；CoreMark RTL 和模型各跑一次 | gpu-dev（build/pcyc） | [~] 2026-11-29 派发（ctx_42cf5428a465）；第一阶段已评审：损失 809600 槽全部分类（其中 30963 槽未归因），与标记集合相差的 1 槽是窗口边界上的 END。第二阶段已批准：先用已有数据拆开 EX/MEM 的 load_hit 停留（14616/702 槽），再让模型跑一次 CoreMark |
| M-LD | 在模型副本中按微架构 6.1、6.3 处理 load 等待（按命中假设发射，数据未到时停在 EX/MEM），测出对视觉的影响；不改正式模型、RTL、规格和验收线 | D | R1 的 a–d、e/f/g 结果 | 推导先经协调者确认；模型单元测试、定向程序和 38 个微基准各一次，差别逐项归类；W2 视觉一次；是否采用由用户决定 | gpu-dev（build/mld） | [x] 测量完成，**G 不采用，模型和验收线不变**（5d8e4f862，ctx_696de73e47c8 已释放）。G 的 W2 视觉为 1477574 拍，比默认模型多 155402，比 RTL 多 107014，差别未归因，不能作为 RTL 的期望值；默认模型提前知道缺失的影响仍未量化；推导已审（2026-11-29）：主方案 G（更老项前进、更年轻项等待）是解释，不是条款；另用 a、c 小程序对照无依赖项独立前进的变体 P；停留范围最终由用户决定 |
| R2-L | LSU 增加第二个前瞻项，受阻后恢复每拍接收一条；ready 只看寄存状态；只在隔离副本中做原型和测量，不改正式 RTL 和规格 | D | R1 的 e/f/g 结果；用户 2026-11-29 同意做原型 | 冲突分析和逐拍推导；LSU 单元和随机测试、e/f/g（两宽）、ISA 短套件（两宽）、W2 渲染各一次；ready 和 ID 信用路径不增加级数，NONE 约 +80 FF（估算）；数据交用户决定是否改规格和 RTL | gpu-dev（build/r2l） | [x] 2026-11-29 派发（ctx_14169c274fcc）；一轮改写已测完（2026-11-29），**不满足条件，协调者建议不采用，原型封存，不再试新结构**：b−a 为 W1/W2 NONE +240/+275 LUT、两种 FD +428/+345 LUT，W2 NONE 超过 +250；W2 NONE 和两种 FD 的地址路径多 2 级，W1 NONE 的 valid 由 8 变 10 级，最差寄存器路径（普通 LUT）W1/W2 NONE 10→12、W2 FD 11→14。信用锥和 ready 锥不变。单元测试通过，没有跑程序，性能收益未取得。对照版 a1 减少 19～35 LUT，但部分配置的最差路径多 1 级，也不合入。报告 a2df46f11，ctx_14169c274fcc 已释放 |
| F07 | FPU top 集成：请求路由、结果经异步口、FD 第三源 collector 与物理 FP RF 读口绑定，F/FD 整核回归 | D | R1 | 协调者结构说明；F/FD 两宽 full、FPU 测试计划档位 | — | [ ] |

### 3.4 FPU 单元、验证与整数核集成

| 编号 | 内容 | 执行者 | 依赖 | 验收标准 | 拟Task/分支 | 状态 |
|---|---|---|---|---|---|---|
| F01 | fpu_rf与issue源捕获接口：F固定3R、FD固定2R；统一S源副本和未读rs3生产版本 | D | S01/P08 | FV10/FV12通过；F N8/FD N16、单/双发射源数正确；rs3生产者退休同沿不丢值 | zc100116/gpu-dev 共用工作树 | [x] 并入 F04（用户 2026-11-28 要求减少拆分）；fpu_rf 由 F04 实现、核级覆盖 |
| F02 | fpu_fma32/fpu_convert/fpu_short及lz24/lza32：S ADD/MUL/FMA共享尾端、转换与短操作 | D | S01/P10 | FV02/FV04–FV07/FV09/FV11/FV16通过；逐位/flags及F03开发初值拍数报告；回收探针LUT | zc100116/gpu-dev 共用工作树 | [x] 9b99a44cc/8b55b12df：ADD/MUL/FMA 5/7/8、转换3、比较2、符号1；有理数+SoftFloat smoke/full 通过；XC7 代理 LUT 4672，PG2L 留 F06 |
| F03 | fpu_divsqrt：独立基4 S/D recurrence及本地完成/年龄取消 | D | S01/P10 | FV08逐位/flags通过；S19/D35初值按真实准备/迭代/尾端记录，完成背压与取消不丢结果 | zc100116/gpu-dev 共用工作树 | [x] dc05e03ab：FV08 smoke 23790+长随机 617790 向量、543 取消场景通过；实测 S DIV/SQRT 22/23、D 36/37（准备3+迭代+尾端6），II 23/24、37/38，定稿时更新 F03 与模型 |
| F04 | fpu_fma64：D独立12APM完整106位积和D ADD/MUL/FMA共享尾端；只在FD实例化 | D | S01/F02 | FV06/FV07/FV09/FV16 D通过；Δe0/8/16及单次舍入正确，F03 D延迟/II实测输入齐全 | zc100116/gpu-dev 共用工作树 | [x] 4bbb4d2eb/06150ff00/d4c62bb31/5203721ad/142686a3e：fpu_rf + convert/short .D + fma64（D ADD/MUL/FMA 7/18/20、转换3、12 APM）；F05 smoke 与 FMA full 通过 |
| F05 | SoftFloat/TestFloat Release3e RISC-V包装及独立F/D参考/验证程序 | V | S01/V01 | FV01–FV09可运行；FT01 level2与每类seed0..9各10000操作；F仅S、FD S/D、NONE无状态的期望完整 | zc100116/gpu-dev 共用工作树 | [x] 99615ad9a：SoftFloat afdc157e/TestFloat a9c849f1，smoke 向量 F 52300/FD 109779 条，full 生成已实现未跑 |
| F06 | D关键段PDS、APM/RAM逐拍等价和统一源副本资源测量 | W | F03/F04/F01 | carry84/carry57、D级联/尾端全部setup/hold与真实宏碎片；F03/F06未测数值据报告定稿 | tasks/win/20261128-111-cpu2-fma-probes | [~] 卡 111（2b458cb2a）FP32/FP64 FMA 探针 165 MHz 均满足：187.0 / 178.4 MHz（docs/reports/2026-11-29-timing-cpu2-fma-probes.md）；APM/RAM 逐拍等价和源副本资源仍待测 |
| F07 | fpu_top接入top/issue/completion/commit/csr/lsu：FP管线0及程序槽互换、单FP写口、FS、两beat | D | I01/I02/I03/I04/I05/F01/F02/F03/F04/F05 | CV13/FV10–FV15联调通过；F/FD各在单/双发射正确，FSD高错允许低beat副作用，整数RF/D$不增副本 | task-cpu-v2-fp-integration / 派发时分支 | [ ] |
| F08 | 独立F/FD核级/SoC验证并汇总全部六种配置完整回归 | V | F07/F06/I06/V02/V03 | CPU/FPU全部适用full及架构测试、随机预算通过；NONE/F/FD均与两种CPU交叉，flags/FS/部分写符合Spike和内存记分板 | task-cpu-v2-fp-validation / 派发时分支 | [ ] |

FPU任务F01–F05在S01后可按依赖并行于整数模块；F07必须等待整数提交/LSU/前端接口实现，F08必须独立于RTL作者。FP32探针先于FPU RTL，D探针以F04真实结构定稿D延迟；不得把FPU资源增量漏计进最终IP。

### 3.5 性能、整片与交付

| 编号 | 内容 | 执行者 | 依赖 | 验收标准 | 拟Task/分支 | 状态 |
|---|---|---|---|---|---|---|
| A01 | 单发射精简/双发射满配×三格式perf回归、固定Zba输入和DIV新日程模型分项对照 | V | I06/F08 | CV15/FV17通过，程序输出正确，模型/RTL分项差异和F03/FT02阈值有依据 | task-cpu-v2-performance / 派发时分支 | [ ] |
| A02 | CPU+L1+FPU独立PDS及完整SoC接入PDS/上板 | W | A01 | 全部相关域setup/hold报告、实测资源、CoreMark/视觉/LVGL及FP负载结果 | Windows任务卡编号待派发 / win分支待派发 | [ ] |
| A03 | 规格定稿、可移植技术包装交付、审核与里程碑汇报 | C | A02 | 所有待定项有数据/明确取值；用户确认正式规格与合入，保留旧核文档边界 | task-cpu-v2-final-review / 协调者分支 | [ ] |

## 4. 规格定稿项

| 关联ID | 已冻结或开发初值 | 定稿时机和数据 |
|---|---|---|
| C01–C09、F01/F02/F04/F05、T02/T03/FT01/FT03 | 接口冻结记录已决定；单发射精简/双发射满配固定Zba，F3R/N8、FD2R/N16、NONE4项FF，共6种全部full | S01完成；模块按v0.2逐信号及行为实施，不重新开放参数 |
| C07模型差异 | DIV独立修正拍正常L=3+n（单发射n=k，双发射n=ceil(k/2)），特殊L2，接口/日程已冻结 | I03按真实日程回放模型，A01不得把第四轮旧周期当新实现保证 |
| F03 | S5/7/8、D6/18/20、DIV/SQRT19/35、D II4，本体与源捕获分开计 | F02/F03/F04逐拍、F06 PDS后更新模型与验证期望 |
| F06 | 固定源副本资源公式，FPGA/ASIC乘法宏实际打包及等价仍待测 | F06及A02真实宏等价/综合资源替代估算 |
| C10、T01、FT02 | 150规划/135压力、资源±30%/FPU±40%仅预算，perf阈值未批准；维护附加拍数、控制扇出预算待测 | I05测维护周期（2026-11-28实测：无写回范围扫描3N+1拍，N512为1537，预算N+8；全clean干净段32+启动拍；单脏行附加17拍，按AXI模型），定稿时据perf决定是否把扫描流水化到每拍一组；A01测perf分项，A02整片setup/hold/上板后由协调者与用户定稿 |

## 5. 风险和阻塞

| 风险/当前未决项 | 影响 | 处理与责任 |
|---|---|---|
| F2 owner探针已测，整核异步RAM/LVT布线仍待验证 | 双发射整核频率可能变化 | A02测整核路径，C依实际setup/hold明确修订 |
| 双发射TAGE训练副本/单待写项端口和真实RAM碎片 | 表资源和F2时序变化 | I01验证完整容量端口/旁路，A02测实际宏碎片 |
| RAM元数据使I$失效不再旧核一拍完成 | FENCE.I/复位/维护周期变化 | I05按冻结C02实现扫描/填充重叠语义并测维护周期 |
| 长操作、任意项转发和bank冲突本地捕获新增拍 | 依赖/窗口模型偏差 | V01/F05独立检查；实际多拍则更新规格和模型 |
| FD高beat失败允许低beat部分写，合法8B对齐D不跨行 | 内存比较器必须区分退休与实际副作用 | I05/F07/V01按冻结F04逐beat记录，不实现回滚 |
| APM链和77/84/57位carry为结构估算 | FP延迟/II/频率变化 | F02/F03/F04逐拍与F06实测，F03规格更新后再跑A01 |
| 整片拥塞与独立探针差异、模型未完整覆盖错路/miss | 估算性能无法当板上成绩 | A02完整SoC测量，报告全部域setup/hold和软件条件 |

本表列的是待定设计输入，不代表当前实现已经失败。若探针否定初值，协调者必须明确修改规格/模型和Task，不增加备用路径、门禁或未经请求的保护。

## 6. 变更记录

| 日期 | 版本 | 变更 |
|---|---|---|
| 2026-11-27 | v0.1-draft | CPU v2规格阶段实施草稿；先五项PDS探针，再模块/独立验证/集成；FPU统一纳入CPU计划，全部任务未开始 |
| 2026-11-28 | v0.2 | 依据 docs/design/2026-11-28-cpu-v2-interface-freeze.md 已决定状态及更正 C01，冻结接口、行为和两种CPU×三种FPU格式，Zba固定启用，更新模型估算、验证和实施依赖 |
| 2026-11-28 | v0.2 | 按用户决定将单发射固定为精简结构+Zba；双发射满配及NONE/F/FD固定结构不变，同步接口、验证、实施和模型结论 |
