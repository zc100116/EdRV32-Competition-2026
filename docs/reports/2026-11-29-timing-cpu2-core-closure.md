# CPU2 整核时序整改阶段报告（TC1，未闭合）
测量版本：功能 RTL 至 `c12a67440`，性能监视器 `c5b33482c`；两宽 NONE，LUT6 Yosys 代理，含 LUTRAM/探针；不是 PDS 频率结论。
完整超限表：before 为 `build/tc1/closure-audit/before/w{1,2}`，after 为 `build/tc1/id-port-results/w{1,2}` 下 violations-by-endpoint.csv；含模块、起点/端点类、级数和条款；d7a259667 基线已用当前完整算法重审。
提交：`948def1ae` R2-P；`b8df589e3` 去 IB 直通；`34df6e39e` 完整路径工具；`c7a13ce5d` 并行预译码。
提交：`3d5a3c685` ID 立即数；`7d7ac4610` I$ fill 静态预译码/54、108-bit RAM；`35df6e39e` IP 文档。
提交：`901ae4f18` early SQ 比较；`765995c23` 并行 WB owner；`b40ebc001`、`518ba7366` SQ 使能物理副本。
提交：`56c0d6416` 删除 early bank credit；`5f853d455` early cancel 寄存来源；`d62a071c9` RAS 非空预算；`dcc67b4e6` I$ carry 比较。
提交：`9f8a616db` speculative lookup 入队/寄存 miss 回撤；`4f61863b7` early payload 独立选槽；`5b2b61d5f` D$/LSU 寄存状态选载荷。
提交：`2c08cc229` IB owner 预选；`0fe5d68b8` EX 地址直取现有加法器；`9fc167173` D$ carry/响应条件；`0901f8fdb` ALU 异常载荷。
提交：`344690db3` idle 写冲突预算；`667fe2d02` FP CSR 区间位判定；`8a15fe374` 寄存 early miss 重试；`b1945a22b` ALU 区域 hold 副本。
提交：`9eaab59b3` 维护/fence 受理即丢弃 held query；`81cc929a2` 失败上下文一拍重试；`a9ff35687`、`c5b33482c` ROI early miss 计数。
新增提交：`102779c06` 寄存响应资格分解；`df9b4e6f8` early victim 元数据；`39bbda7e1` W1 ALU 配置裁剪；`c039b38f0` NONE 异步载荷裁剪；`a7784ec46` WB/SB 标签匹配共用。
Yosys 总 LUT(含 LUTRAM)/FF：W1 18387/8367，W2 27868/10509；DRM IP 代理 25/39（I$ 扩宽各新增 4 DRM）。
模块实测/预算均为 LUT/FF；ALU 使用协调者批准的临时硬上限（含区域副本）。
|模块|W1 实测（预算）|W2 实测（预算）|
|---|---:|---:|
|ib|459/150 (500/250)|1146/467 (1450/600)|
|snapshot|195/16 (200/30)|342/16 (700/40)|
|decode|211/0 (215/0)|217/0 (350/0)|
|issue|858/283 (900/300)|2269/461 (2300/700)|
|alu|1142/200 (1300/220)|4055/648 (4300/650)|
|branch|147/140 (400/150)|453/251 (1000/300)|
|completion|751/259 (900/260)|1882/439 (2000/450)|
|commit|217/79 (500/120)|288/134 (600/160)|
|lsu|1193/614 (1250/650)|1036/623 (1250/650)|
其余保留模块逐项 LUT/FF 在上述 modules.json；微架构 10 节仅给合计估算，未自行当成逐模块硬上限。
|路径/端点类（普通 LUT）|W1 前→后|W2 前→后|
|---|---:|---:|
|FF→寄存器/端口总最大（限 7）|25→14|34→19|
|非 I$ RAM→寄存器/端口最大（限 2）|16→11|25→11|
|I$ RAM→寄存器最大（限 2）|25→6|34→6|
|early tag→early_grant / word-bank 地址|11→8→无组合路径|5→无组合路径|
`2a6ca2c84`：I$ RAM→IB 全部 bank/头D/CE/计数与回撤捕获端点两宽均≤2；原 instruction/control/owner5–8级已消除，FF不增；IC2/IB2/FE6通过、本地六Wall lint与27文件style零告警。
最新超限 CSV/资源：build/tc1/id-port-results/w{1,2}；按起点/端点类去重 W1 717→517，W2 1071→665；端点类取最大，完整算法含静态CARRY常量传播 a824c6635/008524f11。
卡115：I$→ID AGU→SQ→D$ 端口、I$→issue tag CE/完成的直通链被 IB 头寄存器切断；payload CE 改用寄存占用；头 D 已≤2，F2其他恢复链仍未闭合。
ALU hold 区域副本：W1 +16 FF、W2 +80 FF；同拍同值，无新执行级；Yosys 根最大8，叶最大16/13（原 EX/MEM hold 百级扇出）。
|程序|W1 总周期 / N / N占比|W2 总周期 / N / N占比|
|---|---:|---:|
|vision|2173321 / 12830 / 0.590341%|1433999 / 25946 / 1.809346%|
|render|722494 / 277 / 0.038339%|569732 / 332 / 0.058273%|
|coremark|2617409 / 1 / 0.000038%|1644365 / 0 / 0.000000%|
六程序在81cc929a2各实际运行一次；N 为 ROI 内已受理且允许复用的 early lookup miss；计数器 ROI 周期与 PERF 完全一致；只报数字，不作模型差异归因。
单元：受影响 ALU6、issue6、LSU6、D$6、I$2、IB2、decode3、frontend/predictor 等均通过；最新 D$ 覆盖 early 立即复用、脏 victim、老响应背压与维护/fence 失效。
ISA：W1/W2 各一次、各55程序通过；六配置 --lint-only -Wall 零告警，36 RTL 文件风格零告警，两宽 ROI 监视器 lint 通过。
批准项：I$ 扩宽；删除 early bank credit；a+c miss 回撤/carry 比较；保留现有旁路/late 执行，拒绝 RF/WB-only；ALU 临时上限1300/220、4300/650。
批准项：early miss 寄存后普通 lookup 多1拍，不捕获 victim/LRU 元数据；维护/fence 受理丢弃 held query，最多每次多1拍；F2不加拍，相关残留交 PDS2 核查。
批准元数据 `df9b4e6f8`：全核 ΔLUT −122/+6、ΔFF +26/+27，W2新增8 LUTRAM，无512-bit FF副本；移除 early miss 重试拍。
元数据六单元/六lint/style通过，tag→元数据D为2级，区域根/叶4/7；批准暂合入，继承旧控制FF14/19、RF-RAM9/12须继续闭合。额外视觉各一次：W1 2160530（追回12791），W2 1420953（追回13046）；原始日志 build/tc1/meta-vision。
`c12a67440`：ID AGU→全部存储端点两宽≤2，原RAM→early grant/held/word-bank端口超限消除；同拍同值、同五个SQ/active字比较，W2现有LRU读映像改用同步包装，+1DRM/−8LUTRAM/−1外部FF；AGU6/issue6/LSU6/D$6及W2 LRU三配置通过，六Wall lint/style零告警。
未解：ID fire/credit、D$返回→完成、F2、predictor/RAS及其余高扇出/超限端点；当前FF14/19、非I$RAM11/11仍须整改。965a25299保持W2既有WB物理副本+12FF；新head选择根≤8/叶≤16，本次ID区域根≤8/叶≤16，INV/CARRY为5147/3551、7680/5993。
批准 msg_1605b2bd608d：W1 decode 上限215；返回资格并行原型须0新增FF/≤80LUT、模块预算、扇出8/16及tag RAM捕获2级全部满足才合入并各补一次ISA。
中间原型（build/tc1/late-context-budget-proto）：LUT19201/29234（Δ−54/+14）、FF8367/10498（移除9，无新增）；全部已列模块预算通过，随后由payload-pair覆盖合入。
原型 ALU6/LSU6/D$6/CQ6 单元与六配置Wall lint通过；行号范围315266例等价。tag捕获最差9/9；全核FF15/19、非I$RAM10/13、I$10/12。W2上下文直接扇出≤3而后继节点24/21>16；本阶段ISA随后在payload-pair合入时各补一次。
msg_e65ba36d8861 批准载荷候选对/区域组合叶及 rtl/cpu 固定宽度无状态 helper、三个 CPU2 filelist 必要依赖；仍须全部门限通过才合入。
`8c85a89c7` payload-pair 正式合入：LUT19031/29079（Δ−224/−141）、FF8367/10498（无新增），所有模块预算通过；INV Δ+351/+348、CARRY Δ+326/+325，未作 PDS 频率结论。
正式 ALU6/LSU6/D$6/CQ6、ISA两宽各55通过，六配置Wall lint与40文件style零告警；tag→数据捕获已≤2，但完整tag捕获仍7/7（LSU ready/状态→D$出队等），CQ上下文后继扇出仍24/21；全核FF14/18、非I$RAM10/13、I$10/12。
msg_fdcd31615871 明确放宽严格改进的合入门限，批准上述合入及继续注册ready/H0-H1状态/CQ区域原型；新原型仍须0FF/0拍/不增比较器/≤80LUT、预算、2级及8/16全部达标。
后续 LSU 统一next值原型未合入：六lint/六单元通过，但LUT20624/30466（Δ+1593/+1387）、FF8429/10560（Δ+62/+62），LSU2495/676、2570/685超1250/650；tag仍6/7。反馈携带选择保留了NONE high32、SQ额外24等FF，须放弃该通用结构。
msg_19ba0b797963 限两轮后止损：窄控制/原CE+CQ区域第二轮LUT19413/29143、FF8367/10498，六lint/LSU6/CQ6通过，但tag6/7、LSU1328/1270>1250、W2CQ2059>2000；未合入，返回6/7级残留交PDS2，转IB/ID/predictor/RAS等清单。
状态：未闭合，已列NONE模块硬预算满足，不声明整核满足7/2级及扇出约束；本报告为已测阶段结果，尚未 worker_done，第二轮 PDS 由协调者决定。
