# GPU v2 纹理与像素数值参考（G-M03a/G-M03b）

- 规格：gpu-v2-spec v0.6 §2.8/2.9/2.10、testplan v0.6 VT12/§4.1；原候选比较代码 commit `cce617f3d`，本次修正代码 commit `9c654c34a`。
- 环境：sim-vm，Python 3.8.16，16 核，开始时 available=12384 MiB；独立目录、最多两个 nice=10 计算进程；无 RTL/整帧仿真或综合。
- 原始逐候选结果：`build/gm03a-c5e3fd097433/study.jsonl`（不提交）；254 项、48,869,760 组输入，包含每项完整误差直方图、最坏输入、结果和算术次数。
- 自检复现：检出对应代码 commit，从仓库根目录运行 `flock /tmp/edrv32-sim.lock python3 -B -m tools.gpu.model.v2.selftest_pixel`；原 G-M03a 在 VM，G-M03b 在本机。
- 候选复现：`python3 -B tools/gpu/study/g2_pixel_options.py > study.jsonl`；二输入均穷举 65536 组，多输入均全边界笛卡尔积加至少 200000 随机组，种子 20261129（维度/深度位宽派生见脚本）。
- Python AST、100 列/无 Tab 检查、`git diff --cached --check` 均通过；仅 Python 文件，RTL lint 不适用。
- G-M03b：A8 改为 `(0,0,0,A)`；原自检与旧规格同用错误的 `(255,255,255,A)`，所以此前未发现。其他格式及已有位复制测试不变。
- 新增独立 ES 1.1.12 表3.14 五行期望表：A8/L8/LA88/RGB8/RGBA8 共2816例；逐通道穷举0..255，其余通道取互不相同的固定值，期望不调用 decode。
- 旧代码提取：`git show cce617f3d:tools/gpu/model/v2/texture.py > build/gm03b/texture_before.py`；仅保存于 build/gm03b/。
- 前后对照命令：`flock /tmp/edrv32-sim.lock env PYTHONPATH=. python3 -B build/gm03b/check_base_formats.py <texture路径>`；旧路径为上行，新路径为 tools/gpu/model/v2/texture.py。
- 对照结果：旧代码仅A8失败，256/256不符，其他2560例全通过；修正后2816例全通过；日志 build/gm03b/{before,after}.log。
- 本机 Python 3.12.3 加 flock 跑一次上述 selftest_pixel：PASS，base_formats=2816/formats=264448/texture=28944/env=983040/pixel=52064；8.30秒、峰值15488 KiB；日志 build/gm03b/selftest.{log,time}；未重跑候选比较。
- COMBINE 舍入仍待 G2-11 定稿，未加入 env.py；读取 A 纹理颜色及反相 operand 测试留待定稿后实现；传统 env 测试通过。

## G2-10

- 正式 texture：8 格式解码及 base format 通道展开、完整 mip 尺寸、逐级 wrap、nearest/linear、Q8 跨级混合；base format 是 env 的独立输入；采样接收逐级 Q8 坐标和 signed Q8 λ。
- VM 自检 PASS：格式 264448 例（4 种 16 位格式各 65536，加各 8 位通道全值）；纹理 28944 例，独立位串复制与 Fraction 权重公式零差异。
- 覆盖 1×1、8×2、2×8、4×4 完整链；两轴两 wrap 的负值/边界；全部 6 MIN×2 MAG；c、mip 中点及相邻 Q8，输入坐标故意逐级独立。
- c 的特殊值为 Q8 128，其他为 0；先比较未夹 λ；mip-nearest 为 ceil(λ+0.5)−1，恰好中点选低级；这些仍为 G2-10 初值，未替用户定稿。

## G2-11

- 正式 env 只含 REPLACE/MODULATE/ADD；5 种 base format×3 模式×65536=983040 例零差异，另测非一致通道；d 源自 v0.6 `arithmetic.py:d` 和 v2 §2.9，对 U8 乘积恰好等于 R(product/255)。
- 正式 pixel 的计数用例 52064 全通过，另含比较/logic 真值表、depth 开关/写 mask、连续两次 RMW；8 比较、6 stencil op、全部 256 read/write mask、16 logic、16 RGBA mask 均覆盖；alpha=0 可通过、Da=1、RGB565 A mask 无效。
- pixel 的 source_color/blended_color 已量化到目标通道；blend、输出量化及 smooth/fog 数值不混入正式模型；logic 绕过 blended_color，RGB565 读回位复制且 A=255。
- 精确参考用 Fraction；下列误差单位为目标 LSB，相对未舍入精确值；δ 直方图相对该精确值一次 R（半数远离零）。常规输入为(a,b[,f])、Blend 为(s,d,Sa,Da)；按同公式合并行，逐 scale/因子/候选数据全在原始结果中。
- 额外 ES 条款：[ES 1.1.12 全文](https://registry.khronos.org/OpenGL/specs/es/1.1/es_full_spec_1.1.pdf) §3.7.12 env/operand/scale、§3.8 fog、§3.9 coverage、§3.5.2 offset、§4.1.7/Table4.1 合法 BlendFunc、§2.12.8 输出转换；不把 ES 浮点表达式解释为已冻结的整数舍入。
- env 候选 A=完整求和及 scale 后一次 R/夹取；B=各乘积或未 scale 结果先 R，再 scale/夹取；C=完整未 scale 结果 R/夹取到 U8，再 scale/夹取；逐步骤位宽见脚本头部。

| 项目 | 最大误差（A/B/C 或具名） | δ 分布摘要及最坏输入 |
|---|---|---|
| REPLACE/ADD/SUBTRACT，scale1/2/4 | 全候选 0 | 全部 δ=0；最坏任意零输入；算术分别 0M0A/0M1A/0M1A |
| MODULATE，scale1/2/4 | A≤127/255；B/C≤508/255 | scale4 B=C：δ[-2,-1,0,1,2]=[4847,9559,36585,9734,4811]；最坏(1,127) |
| ADD_SIGNED，scale1/2/4 | A≤1/2；B/C≤2 | scale4 B=C：δ[0,1,2]=[55264,192,10080]；最坏(0,128) |
| INTERPOLATE，scale1/2/4 | A≤127/255；B≤1016/255；C≤508/255 | scale4 B：δ0=173438/200216、范围±4；C：δ0=173987、范围±2；B 最坏(19,236,208) |
| DOT3_RGB/DOT3_RGBA，scale1/2/4 | A≤127/255；B≤492/85；C≤508/255 | 每模式 scale4 B：δ0=218719/246656、范围±6（18 例达±6）；C：δ0=220881、范围±2；B 最坏(96,159,96,82,88,82) |
| BLEND/DECAL_RGBA | A=127/255；B=254/255 | 各 200216 组；B δ[-1,0,1]=[24494,150890,24832]；B 最坏(1,254,127) |
| DECAL_RGB、4 种 operand 选择/反相 | 两候选均 0 | 每项 65536；δ=0；反相 255−x 与 xor255 等价；alpha 仅后两种 operand；scale 后夹取由上述全域运算覆盖 |
| fog UNORM8 factor，final/staged | 62869/65535、30266/21845 | δ[-1,0,1]=[8292,384344,8048]/[50956,299196,50532]；最坏(251,7,9121)/(3,246,11431) |
| fog Q8/Q12/Q16 factor，final | 20857/21845、134/255、32851/65535 | δ[-1,0,1]=[15547,366967,18170]/[850,398750,1084]/[26,400620,38]；最坏分别(10,253,53117)/(9,248,26728)/(237,8,37346) |
| 全部 BlendFunc：9 source×8 destination×RGB/alpha/Da=1 | final≤127/255；staged≤254/255 | 43479936 组；final δ0 全部；staged δ[-1,0,1]=[2164024,39135983,2179929]；最坏 DST_COLOR/SRC_COLOR，RGB (1,127,0,0) |
| 输出 U5：直接 R / R 到 U8 后再 R / R 到 U8 后截高位 | 32512/65025、36322/65025、59272/65025 | 各 200216；δ0=[200216,194205,165215]，后两者范围±1；第三项最坏(255,247,16) |
| 输出 U6：同上 | 3612/7225、4459/7225、6244/7225 | δ0=[200216,188332,170214]，后两者范围±1；第三项最坏(8,1,91) |
| 输出 U8：直接 R / 两次 R / floor | 127/255、127/255、254/255 | 前两项 δ0 全部；floor δ[-1,0]=[97489,102727]；floor 最坏(0,1,1) |
| coverage×alpha：nearest/floor | 127/255、254/255 | 65536；nearest δ0 全部，floor δ[-1,0]=[31770,33766]；floor 最坏(1,254) |
| D16 offset：fused/staged/binary-r | 1/2、3/2、8193/16384 | 265610；fused δ0 全部；staged δ[-1,0,1]=[3877,255624,6109]；binary-r=[1752,263298,560] |
| D24 offset：fused/staged/binary-r | 1/2、3/2、1/2 | 265610；fused δ0 全部；staged δ[-1,0,1]=[3510,256468,5632]；binary-r δ[-1,0]=[1158,264452] |

- offset 两位宽 staged 最坏均为 (Z_Q16,dx_Q16,dy_Q16,factor_Q16,units_Q16)=(32768,−65536,−65536,32768,32768)；D16 binary-r 最坏(32768,−262144,−262144,1,−262144)。条件：Z 含半 LSB 邻域及全深度随机值，其他输入 Q16∈[−4,4]，不宣称域外全局误差界。
- 运算次数为通用算术估算，M 包括常数乘，A 不含除法/舍入增量网络：MODULATE 1M0A；ADD_SIGNED 0M2A；INTERPOLATE/BLEND/DECAL/fog 2M2A；DOT3 3M8A；BlendFunc 2M(1..3)A，SATURATE 另 min；输出 3M2A；coverage 1M0A；offset fused/staged/binary-r 为 2/2/3M、均 2A。
- 舍入位置数：env A=1、B 为乘积数（或单结果 1）、C=1；blend final/staged=1/2；fog 含输入因子量化为 2/3；输出=1/2/1（U8 floor=0）；offset=1/3/1；精确选择/加减可消除恒等 R。未做 RTL 综合，不能据此宣称时序/面积结果。
- 推荐 env/BlendFunc 的完整求和、scale 后单次 R：同乘法次数、一次舍入，代价是保留 U17/S19 等更宽求和；误差优于分项 R，依据是精确 ES 公式及全域/样本数字，不是与 v0.6 一致。
- 雾推荐 Q12/Q16 final 进入硬件比较：对应乘积全宽 U21/U25，Q16 只有 64/400684 次 δ≠0，Q12 为 1934 次；最终精度由规格选择。factor 参考输入为 UNORM16，未测顶点 EXP/EXP2 近似和插值误差。
- 输出推荐在约定输出点向目标位宽一次 R；已是 U8 时 nearest 到 565 优于截高位；U8 floor 还违背 §2.6 的最近舍入。coverage 推荐 R；offset 推荐初值 r=1/(2^D−1)、保留分数 Z 后 fused R，均仅为候选建议。
- 规格需写清：“env 每个表达式及 scale 的 R/夹取位置和 tie；DOT3_RGBA 广播 alpha、忽略独立 alpha；operand 反相在 U8 精确执行”；source 选择是精确 mux，DOT3 广播不增加数值运算。
- 规格还需写清：“fog 输入因子位宽/端点编码；BlendFunc 两乘积是否先各自 R、SATURATE alpha 因子=1；目标量化点/round；coverage 乘入时点及 R；PolygonOffset 的 r、输入精度、与 Z 一起量化及夹取次序”。
- 未做：cache/tile/双槽/load-store/DDR/命令记录格式、透视除法和 LOD 求导、未定义的 L/LA/A DECAL、FP32 特殊值定稿、RTL/面积/时序；全部 G2-10/G2-11 待定选择仍交协调者和用户确认。
