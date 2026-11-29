# GPU v2 几何数值参考模型 G-M02a/G-M02b

- 版本：代码 `f8ebfa6b9`，旧 setup `dd68c62aa`；规格 v0.5 §2.4–2.7、testplan v0.5 §4.1/VT09；仅 Python 标准库。
- 环境：sim-vm，Python 3.9.25，16 核，启动 available 13060 MiB；完整自检单进程；无 RTL/综合/整帧任务。
- `python3 -B -m tools.gpu.model.v2.selftest_geometry` 完整 PASS；末次增量仅复核补齐的旧语料位宽断言，setup_tests PASS。
- 本机仅 flock 下 AST/100列/无Tab/git diff --check 及新测试每类12样本，通过；纯 Python 无适用的 Verilog lint。

## 独立精度测试与先验验收界

- `setup_precision_tests`：FP32 位模式直接转 Fraction，Q4 原顶点的精确有向面积给出重心权重，精确值为三原属性加权和；参考不调用 setup 算术或 M5/M6 系数。
- 随机种子20261129，每类3000三角形；Q4坐标 x∈[0,20480)、y∈[0,11520)，|A|≥4096；属性为 FP32(±uniform(.5,1)×2^randrange(-20,8))，零/常数替换规则同原 study。
- 每个三角形测重心附近像素及其 x+64 像素（先 relocate），共24000随机探针；按重心权重非负区分内/外，误差除以 M=max|原FP32属性|。
- 以下界先由舍入规则推导，再逐输入比较；表中界是公式在该输入集的最大值，绝非测得误差的倍数或统一放宽阈值。
- N48及属性对齐误差取 u=2^-46：N48绝对误差≤u|输入|，对齐误差≤Mu；带3保护位加法误差≤2u(|a|+|b|)。
- 倒数：中点64项FP32种子归一残差 r0<1/127；Q31内/外舍入令 r_next≤r²+2^-29（y<1.01）。
- 两轮后 r2≤((1/127²+2^-29)²+2^-29)；加面积Q31规格化相对误差≤2^-32及交叉项，总相对误差 ρ<2^-27。
- 令 Lx=16(|dy1|+|dy2|)/|A|，Ly=16(|dx1|+|dx2|)/|A|；全宽分子相减后仅一次N48，故梯度误差 Ex=MLx(4ρ+16u)、Ey=MLy(4ρ+16u) 为保守上界。
- h 为源锚点中心至顶点0的像素距离绝对值，p 为待测像素至锚点的整数距离绝对值；Gx=2MLx+Ex，Gy=2MLy+Ey，C=M+hxGx+hyGy。
- 两局部乘积、局部加法和最终加法的N48/对齐误差合并：E0=Mu+hxEx+hyEy+16uC；公共指数量化每字段误差≤P=u·max(C+E0,Gx,Gy)，含进位后重新量化。
- 整数重定位/像素累加无舍入，最终验收界 B=(E0+pxEx+pyEy+(1+px+py)P)/M；使用精确 Fraction 逐输入断言 error/M≤B。
- 全零另断言记录 `(0,0,0,0)`；常数另断言 gx=gy=0 且每点值精确等于原FP32常数，不使用相对误差界替代这些判据。

| 类别（每类3000） | 旧最大误差 内/外 | 新最大误差 内/外 | 先验界最大值 内/外 |
|---|---|---|---|
| 无0 | 3.46614e-9 / 2.45580e-7 | 3.46614e-9 / 2.45580e-7 | 2.57488e-4 / 2.05829e-3 |
| 一个0 | 0.949826 / 25.2315 | 2.68622e-9 / 6.48527e-8 | 1.05253e-4 / 1.11394e-4 |
| 两个0 | 0.898417 / 963.233 | 2.35164e-9 / 3.67194e-7 | 3.23054e-5 / 9.44036e-4 |
| 常数 | 0 / 0 | 0 / 0 | 精确相等 |

- 零值顶点0/1/2计数：一个0为981/990/1029；两个0为1988/1993/2019，均覆盖三个位置；源S/gx/gy signed48、e signed10、重定位S及像素累加 signed60 全通过。
- 定向三角形(160,160)/(1600,320)/(320,1760)，像素(40,40)及(104,40)：属性(0,.25,1)的旧/新最大归一误差0.256882/8.13228e-11，(0,.5,.5)为1.22978/2.17823e-10。
- 同三角形全0物理误差旧/新均0，但旧记录指数−47不符全零记录规则；FP32(1.2345×2^-32)、FP32(1.2345×2^-60)常数旧误差2.41412e-6、1，新误差均0。
- 旧模型新测试退出1（12008项失败），修复后全通过；只改§2.6第3、5条零值指数选择，plus原处理未改，study脚本已删除。

## 保留的逐位验收与原研究结果

- 原M5/M6/M8自检和语料全部保留：setup 39三角形×两分母、624源记录、7918探针、780整数恒等式与旧结果零差异；无受影响旧用例，无需替换期望值。
- 以前的零差异没有覆盖含0的FP32输入；整数属性语料不能证明小数平面的独立精度。反向排序、整数重定位/行/lane增量、N48中点/进位和输出量化仍通过。
- FP32独立Fraction：200000组随机、600000次ADD/MUL/FMA、1350定向、20000组DP，零差异；含次正规/溢出/中点/零符号，staged抵消0而FMA为−2^-46。
- SFU原M5/M6/unit共448380请求逐位一致，含12405对underflow补回的49620请求；broad pow 7595 normal/12405 underflow保留，不以clamp隐藏误差。
- SFU输出分类：EXP非零/次正规零129898/43670，LOG非零含Inf/零171838/1470，RCP47168、RSQ54336；不宣称复合pow整体1e-5界。
- 顶点14×128，种子20261127，共3585比较，与M8 staged零差异；CMP/SSA MOV仅自检降为ADD/SELECT/MOV，loop/相对常量/mask/modifier另手算。
- 光栅189375展开边函数探针零差异；两种矩形对角剖分40794像素恰覆盖一次；含退化、细长。以上本次完整自检均PASS。
- 原G-M02a候选研究（基线1ea7cd6，seed20261129，未重跑）：clip12000，wide/staged/FMA最大绝对误差31.8499552/90.2186757/89.3898655，最大相对误差5.88567e-8/4.35426e-6/8.20028e-6。
- clip与精确商一次RNE差异0/4560/4185，反向差异0/0/2498；成本2积2差1除/2MUL2ADD1除/1MUL1FMA1ADD1除；推荐对称完整中间量，未定稿。
- 投影13548组，SFU后分步/先ADD再FMA/折叠FMA：最大Q4前绝对误差.00318045/.00247401/.00234175，Q4差异48/46/45，最多1单位，中点差异0；RNE/远离零有260差异。
- 投影不含RCP成本2MUL2ADD/1MUL1ADD1FMA/1MUL1FMA，推荐折叠FMA；MIN/MAX三候选成对差异32/42/26，推荐优先数字及有序SELECT>=0，均仍study候选。

## 复现与未做

- VM独立目录 `~/gm02b-task-f66e77e5` 已清理；原始日志及旧模型在本机 `build/gm02b/{before,after,widths}.log`、`setup_before.py`，不提交；旧脚本历史复现见调试记录§2。
- 新测试：上述完整命令；增量 `python3 -B -c 'from tools.gpu.model.v2.selftest_geometry import setup_tests; setup_tests()'`；原候选 `python3 -B -m tools.gpu.study.g2_geometry_options`，历史JSON在build/gm02a。
- 旧测试先 `git show dd68c62aa:tools/gpu/model/v2/setup.py > build/gm02b/setup_before.py`，再 `python3 -B -c "import importlib.util as i,sys; from tools.gpu.model.v2 import selftest_geometry as t; s=i.spec_from_file_location('tools.gpu.model.v2.before','build/gm02b/setup_before.py'); m=i.module_from_spec(s); sys.modules[s.name]=m; s.loader.exec_module(m); t.setup=m; t.setup_precision_tests()"`，预期失败。
- 未做§2.6.9 T/e→UV、clip/投影/特殊值契约定稿、点线、64位指令编码、排程/上下文定稿、命令/状态/顶点/bin/DDR字节格式及硬件资源时序；候选不写入正式模型。
