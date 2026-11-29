# GPU v2 点线精度回归（G-M07）

- 实现 commit：`0a42a0c99d5d611b513a9ed48a038803aff003ce`。
- 依据：gpu-v2-spec v0.33；Orca `msg_501b71af40cb` 确认的 bbox、平方距离表与插值规则。
- 功能模型；无器件、时钟或 RTL 测量；仅修改 Python v2、C emu2 和本报告。
- 工具：sim-vm Python 3.8.16、GCC 11.5.0；C11 `-Wall -Wextra -Werror -O2` 零告警。
- 推导：`build/gm07/design.md`（40 行）；规格附录文本：`build/gm07/spec_appendix.md`（15 行）。
- 原始日志：`build/gm07/compile.log`、`build/gm07/regression.log`；临时远端目录 `/tmp/gm07-model`。

diamond-exit 以 Q4 的 u=x+y、v=x−y 开区间求交；内部扰动为 (−ε,+ε²)，
比较有理参数的常数/ε/ε²系数，整数交叉乘法精确处理边界；排除终点所在菱形。
主轴 |dx|≥|dy| 选 x；smooth 只扩展 aliased 已有主轴位置；零长线不出片元。
strip/loop 各段半开，不新增跨图元去重；同主轴同向无重复，转角真实覆盖允许重叠。
点先按中心裁剪；aliased 单像素，smooth bbox 中心±16 Q4；线 bbox 两轴扩16 Q4。
Z/RGBA/fog 沿屏幕线性，线参数为正交投影；source48 乘加/锚点/重定位沿用已有规则。
纹理插 s/w、t/w、q/w 后透视恢复，helper/LOD 沿用原路径；sprite 两单元独立替换。

两表由 `tools/gpu/model/v2/coverage_tables.py` 生成：半径0.5圆盘、宽1无限线带与单位方形相交。
距离格左端均为 sqrt(k)/8 像素；方向 [0,π/4] 作1024中点平均；圆盘再作1024横截面中点积分，
线带裁方形后鞋带求面积；最后 `floor(255*平均面积+0.5)`。每表64×8位，C 常量同步。
TP[0,16,32,63]=[200,95,50,6]；TL[0,16,32,63]=[240,128,70,8]。
点 q=dx²+dy² 为 Q4 整数距离平方，q<256 查 TP[q>>2]。
线 S=dx²+dy²，s=RN(S/256)，r=RCP(s)；e=RN(E/256)，d2=MUL(MUL(e,e),r)，逐操作 FP32 RNE。
d2≥1 不发片元；其余尾数/指数移位向下取整 k=floor(d2*64)，查 TL[k]；env→fog 后 alpha=R(alpha*c/255)。

对照 [ES 1.1.12 §§3.3–3.4](https://registry.khronos.org/OpenGL/specs/es/1.1/es_full_spec_1.1.pdf) 手算：
1. Q4 (8,8)→(56,8)：穿过中心的菱形，覆盖 (0,0)/(1,0)/(2,0)，终点 (3,0) 排除；反向覆盖 x=3/2/1。
2. (0,0)→(64,0)：原线经过菱形顶点；扰动 y=+ε² 选择内部第0行，覆盖 x=0..3，第−1行无覆盖。
3. smooth 点 (16,16)：四个邻近中心各 dx/dy=±8，q=128，TP[32]=50；实际四分之一圆盘面积 π/16，8位取整亦为50。

复现（按 emu2/README 同步依赖到独立目录；串行运行）：
```sh
ssh sim-vm 'cd /tmp/gm07-model && timeout 120 make -j1 -f tools/gpu/emu2/Makefile && timeout 1800 python3 -B -u tools/gpu/emu2/selftest.py'
```
最终完整回归各阶段一次通过；前置定向运行定位过旧 bbox 断言，已按确认规则更新。
- 新点线自检148例：28手算/有理 diamond、108渲染、12插值/纹理；涵盖全部要求的方向、边界、strip/loop、scissor、smooth、跨 tile 和 sprite。
- 原737 CLI场景保留，新增76点线场景，共813；比较43,937,988 B，零差异。
- 原命令3129检查、geometry/bin477检查、clear/load/store769、三角形51、双纹理8、流水48全部通过。
- 原 FP32 600000操作/20000点积/1350定向、SFU448380请求、source48精度和全部像素/环境自检通过。
- C/Python累计2683 DDR快照（19,637,075,968 B）、25770源平面、139891 UV、16082 LOD、1117658环境结果零差异。
- 旧两例 G2-09 abort 负例由成功点线场景替代；DDR越界明确失败检查保留通过。
- Python AST、100列/Tab 和 git 空白检查通过；Verilog style/lint 不适用于纯 C/Python 修改。
