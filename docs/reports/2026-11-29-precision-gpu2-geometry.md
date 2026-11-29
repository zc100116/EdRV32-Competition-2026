# GPU v2 几何数值参考模型 G-M02a

- 版本：本报告所在提交；输入基线 `1ea7cd6fda8e92f0cf1ed3bc1e276f501623e416`，规格 v0.1 §2.4–2.7、testplan §4.1。
- 环境：`sim-vm`，Python 3.9.25，16 核；启动时 available 12538 MiB；最多两个单进程 Python，无 RTL/综合任务。
- 正式模型：FP32 位模式算术、M6 固定表 SFU、内存指令解释、source48/整数重定位、三角形 top-left 覆盖；仅 Python 标准库。
- 总验收：`PATH=/usr/bin:$PATH python3 -B -m tools.gpu.model.v2.selftest_geometry` 输出 `PASS`。
- 本机仅 AST/100 列/无 Tab 小检查（flock），7 个 Python 文件通过；纯 Python 无适用的 Verilog lint。

## 逐位结果

- FP32：200000 组三元随机输入，600000 次 ADD/MUL/FMA；1350 组定向输入；20000 组 DP3/DP4；独立 Fraction 参考零差异。
- 定向含次正规、溢出、抵消、中点和零符号；M-8 staged 抵消为 `0`，单 FMA 为 `0xa8800000`（−2^-46）。
- SFU：原始 M5/M6 与 gpu2_sfu 单测参考共 448380 个请求，全部逐位一致，无删样本、无 clamp。
- 保留 RCP/RSQ/EXP 各 20000、LOG 20254 的原始流及全部复合/顶点调用；额外补回 M6 原汇总跳过的 12405 对 underflow、49620 请求。
- M6 pow：narrow 20000 normal；broad 7595 normal / 12405 underflow，分别保留；这里只判断参考间逐位相等，不宣称整体表达式 1e-5 界。
- 输出分类：EXP 非零指数 129898、次正规/零 43670；LOG 非零指数（含 Inf）171838、零 1470；RCP 47168、RSQ 54336 为非零指数。
- 顶点：14 变体×128，种子 20261127；1792 组输入及物理寄存器版本、额外 loop 共 3585 次比较，与 M-8 staged 零差异。
- 原程序实际覆盖 LOAD_ATTR/LOAD_CONST/STORE_VERTEX/END、MOV/ADD/MUL/FMA/MIN/MAX/SELECT、DP3/DP4、RCP/RSQ/LOG2/EXP2。
- M5 的 CMP 和双源 SSA MOV 仅在自检适配器降为普通 ADD/SELECT/MOV，不增加正式 ISA；loop/相对常量、mask/modifier 另与手算期望比较。
- setup：39 三角形、两分母、7918 边界/helper 探针、624 源属性记录、780 整数恒等式，全部零差异。
- 相邻 tile 的源 (S,gx,gy,e) 相同；signed60 重定位、逐行/逐 lane 增量等于直接整数求值；补测反向顶点排序也零差异。
- N48 中点/进位、FP32 属性转换、D16/D24/RGBA8 输出量化与独立 Fraction/手算期望一致。
- 覆盖：189375 个独立展开边函数探针零差异；随机矩形两种对角剖分的 40794 像素均恰好覆盖一次，含退化、细长图元。

## 待定候选（仅 study；不替规格定稿）

- 命令：`python3 -B -m tools.gpu.study.g2_geometry_options > options.json`；种子 20261129；JSON 包含全部特殊值表及最坏输入。
- clip 12000 条跨面边：完整分子/分母后一次商 RNE / 分别 FP32 乘减及分母 RNE / 单边 FMA 分子；与反向遍历比较。
- 三候选相对精确商的最大绝对误差为 31.8499552 / 90.2186757 / 89.3898655；最大非零相对误差 5.88567e-8 / 4.35426e-6 / 8.20028e-6。
- 与精确商一次 RNE 差异为 0 / 4560 / 4185；反向逐位差异 0 / 0 / 2498；因此不推荐非对称 FMA 分子。
- 最大绝对误差输入 (a,b,da,db)：wide `(4636757c,4e4bee20,c59764ad,405d1962)`；staged `(ce438a7e,c4fd3340,c7586d5b,4a970bd6)`；FMA `(4e4a005a,4b5e02a0,bc04d280,448bac48)`。
- 成本：wide 为 2 完整积+2 完整差+1 RNE 除法；staged 为 2 MUL+2 ADD+除法；FMA 为 1 MUL+1 FMA+1 ADD+除法。
- 推荐保留对称完整中间量再商 RNE；wide 的指数对齐宽度和除法资源须另评估，本次无硬件面积结论。
- 投影 13548 组（12000 随机+1548 中点/邻点）：SFU RCP 后分别 MUL/ADD、先 ADD 再 FMA、折叠视口 FMA。
- 三候选最大 Q4 前绝对误差 0.00318045 / 0.00247401 / 0.00234175；Q4 差异 48 / 46 / 45，最坏均 1 个 Q4 单位；精确中点自身差异均 0。
- 最坏输入 (X,W,VPx,VPw)：`(48a857fb,48d2887f,706,1805)` / `(411557c3,41288fa3,856,1813)` / `(3fba4a47,3ff99ef7,799,1966)`。
- 以上 Q4 按半数远离零候选比较；精确值的 RNE/远离零量化在 260 例不同。Y 对 −Y 使用同一表达式。
- 不含共享 RCP 的成本：2 MUL+2 ADD / 1 MUL+1 ADD+1 FMA / 1 MUL+1 FMA；推荐折叠 FMA，scale/bias 每视口预计算。
- MIN/MAX：qNaN/sNaN/±0/±1 全交叉 36 对×2 操作；NaN 传播 / 优先数字 / 有序比较取第二源三候选，成对差异 32 / 42 / 26。
- SELECT：比较有序 >=0、仅符号位、NaN 传播三候选；−0 分别选 true/false/true，正 NaN 分别 false/true/NaN；完整输出在 JSON。
- 推荐 MIN/MAX 优先数字且 min(−0,+0)=−0/max=+0，SELECT 有序 >=0；成本为比较+分类+选择，尚未定稿。
- 规格需明确：“交点分子与分母各在哪些位置舍入，商是否正确 RNE，以及中间位宽”；“投影 SFU/MUL/FMA 次序及 Q4 中点规则”。
- 规格需明确：“MIN/MAX/SELECT 的 qNaN payload、sNaN quieting、零符号与条件比较规则”；目前只对 IEEE 初值报告，特殊值最终契约不记 PASS。

## 复现与未做

- 从仓库根目录运行上述两个命令；VM 独立目录 `~/gm02a-task-e6c69d4e961d`；本机原始日志/JSON 在 `build/gm02a/`，不提交。
- 最终增量复核命令：`python3 -B -c 'from tools.gpu.model.v2.selftest_geometry import setup_tests; setup_tests()'`；vertex_tests 同法，仅复核新增排序/SSA 降低。
- 不做 §2.6.9 T/e→UV、点线、64 位指令编码、静态排程/上下文定稿、命令/状态/顶点/bin/DDR 字节格式。
