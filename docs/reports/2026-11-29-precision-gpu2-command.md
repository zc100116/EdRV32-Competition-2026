# GPU v2 命令列表、寄存器和顶点解码（G-M02d）

- 实现 commit：`873678445`；依据 gpu-v2-spec v0.25 §§2.2、2.4、4–6。
- 环境：本机 Python 3.12.3、标准库、功能模型；无器件、频率或性能测量。
- 每条计算命令串行执行，均使用 flock、60 秒 timeout、307200 KiB 虚拟内存限制。
- 原始结果为任务终端 stdout；独立期望在 `selftest_gpu.py`，未生成额外日志。

## 命令（仓库根目录）

```sh
flock /tmp/edrv32-sim.lock timeout 60 bash -c 'ulimit -v 307200; python3 -B -m tools.gpu.model.v2.selftest_gpu'
flock /tmp/edrv32-sim.lock timeout 60 bash -c 'ulimit -v 307200; python3 -B -m tools.gpu.model.v2.selftest_bin'
flock /tmp/edrv32-sim.lock timeout 60 bash -c 'ulimit -v 307200; python3 -B -c "from tools.gpu.model.v2.selftest_geometry import vertex_tests; vertex_tests()"'
flock /tmp/edrv32-sim.lock timeout 60 bash -c 'ulimit -v 307200; python3 -B -c "from tools.gpu.model.v2.selftest_geometry import setup_tests; setup_tests()"'
flock /tmp/edrv32-sim.lock timeout 60 bash -c 'ulimit -v 307200; python3 -B -c "from tools.gpu.model.v2.selftest_tile import test_original_probes; print(test_original_probes())"'
```

## 结果

| 类别 | 数量 | 结果 |
|---|---:|---|
| 指令解码：全部 opcode、字段边界、输出槽 | 863 | PASS，含三源各 256 种 swizzle |
| 常量执行、相对常量循环、平铺指令 | 7 | PASS，两不同常量、negate/absolute、次数 1/8、stride 2/8 |
| 寄存器、两列表、内存装载、错误和帧状态 | 78 | PASS |
| 真实命令列表场景 | 4 | PASS，单色 strip、插值 strip、索引纹理、分段载入 |
| 独立图像期望逐像素比对 | 2176 | PASS，每场景 1–2 tile，零差异 |
| 上述新增检查合计 | 3128 | PASS |
| 原 G-M02c 几何/bin | 473 | PASS，原手算记录、分配、裁剪和 FIFO 结果不变 |
| 原 M5/M6 顶点语料 | 3585 次比较 | PASS，14 变体×128 样本及物理寄存器版本，逐位不变 |
| 原 geometry setup 探针/恒等式 | 7918 / 780 | PASS，624 源记录逐位不变 |
| 原 tile M5/M6 探针/恒等式 | 7918 / 780 | PASS，返回 `(7918, 780)` |

新增图像参考直接使用像素中心的 Fraction 仿射平面、UNORM8 量化和手算纹素。
矩形 strip 的两个三角形共有同一 x/y 颜色平面；面积为二次幂。
清屏区域保留手算 RGBA8；索引含 uint16 高字节；DRAW_ARRAYS 使用非零 first。
第二段只覆盖 scissor 区域，其他像素必须与第一段写出的目标逐位相同。
图像期望未调用 geometry/tile/setup 的实现函数，也未以被测结果生成期望。

## 模型边界及确认项

协调者确认：DOORBELL 抽象为瞬时接收并完成译码，LIST_READY 仅按未完成列表数 <2。
run() 真正按提交顺序串行执行；两条列表分别递增 DONE_COUNT，第三次提交被忽略。
同步 FRAME_END 完成渲染后再继续命令，因此合法槽复用及 FENCE 自然等待先前工作。
协调者确认固定 CAPS=0x23：全部目标格式、256 纹理、cache 字段 0、QUAD/AA 关闭。
ABORT 放弃全部列表和槽；未定义 opcode（含 0x22）停止取命令并上报 ERROR。
六个修改/新增 Python 文件均通过 py_compile、100 列、Tab 检查；git diff --check 通过。
Verilog 风格检查与 Verilator lint 不适用于纯 Python；未运行 RTL 或 Yosys。
未做：排程控制字段、cache/周期/AXI 错误模拟、线和点光栅、后处理 AA。
PROGRAM 只读取每行前 8 B，TEX_INVALIDATE 无 cache 动作；没有新增保护检查或兜底。
