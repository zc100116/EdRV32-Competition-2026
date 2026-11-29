# GPU v2 DDR tile 像素模型（G-M03c）

- 实现 commit：`b189f0e1c`；规格 v0.20（协调者确认的目标/纹素布局及固定 UNORM8 颜色流水）。
- 环境：`ssh sim-vm`，Python 3.8.16，标准库；无 RTL、器件或频率测量。
- 开始时 16 核、可用内存 13068 MiB；只运行一个测试进程。
- 运行目录 `/tmp/gm03c-task-ecdfaf`；日志转存 `build/gm03c-task-ecdfaf/{pixel,tile}.log`。
- 整数/FP32 位模式执行 setup 与透视；Fraction 执行像素精确有理数运算，无隐式 FP64。

## 命令

将 v2 Python 文件复制到上述独立目录后，在 sim-vm 执行：

```sh
cd /tmp/gm03c-task-ecdfaf
python3 -B -m tools.gpu.model.v2.selftest_pixel
python3 -B -m tools.gpu.model.v2.selftest_tile
python3 -B -c 'from tools.gpu.model.v2.selftest_tile import test_original_probes; print(test_original_probes())'
```

原 7918 探针重放在场景通过后补入，并用第三条命令单独通过；无需重跑已通过项。
本机仅用 `flock /tmp/edrv32-sim.lock` 执行短语法/100 列/Tab 自检；通过。
`git diff --check` 通过；Verilog 风格及 Verilator lint 不适用于本次 Python 文件。

## 结果

| 类别 | 数量 | 结果 |
|---|---:|---|
| 旧 base format / packed decode | 2816 / 264448 | PASS，原结果不变 |
| 旧 sampler / env / pixel RMW | 28944 / 983040 / 52064 | PASS，原结果不变 |
| 完整 COMBINE、BLEND、DECAL | 109032 | PASS，Fraction 独立公式 |
| 全合法 9×8 BlendFunc、两目标输出 | 7568 | PASS，精确和直接到目标位宽 |
| 雾 Q12、coverage、输出中点、D16/D24 offset | 5258 | PASS，Fraction 独立公式 |
| 透视零值/负分母/中点、全 log 表、LOD | 792 | PASS，Fraction/高精度 Decimal log |
| 八格式 64 B 块、非方形、小 mip 地址及纹素 | 3488 | PASS，独立顺序块遍历 |
| clear/scissor/mask、全 load/store 位、目标边界 | 769 | PASS，包含四 tile 与独立 D24/S8 字节写出 |
| 三角形插值、共享边、跨块、状态切换、flat/双面 | 53 | PASS，含线/点明确异常检查 2 项 |
| 两独立 q、mip 链、COMBINE、雾、scissor | 8 | PASS，含 q0=0 与负分母 |
| alpha/stencil/depth、blend/logic/mask、offset 场景 | 48 | PASS，覆盖 565/RGBA8、D16/D24 |
| 原 M5/M6 39 三角形×两分母 boundary/helper | 7918 | PASS，四 helper UV/Q8/LOD 逐位一致 |
| 原整数跨 tile 恒等式 | 780 | PASS，零差异 |

源锚点、source48、relocate/evaluate 复用只读 v2 实现；颜色场景与 Fraction 屏幕插值再按规定 PRIMARY/目标两量化点比较。
原探针只复制整数激励，不 import 旧 v0.6 模型；期望 UV/LOD 使用独立 Fraction 归一化与差分。
线和点覆盖仍属 G2-09，遇到即抛出规定的 NotImplementedError；cache/TEX_INVALIDATE 不属于本功能模型任务。
