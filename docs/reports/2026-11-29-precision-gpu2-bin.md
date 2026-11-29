# GPU v2 几何与 bin 逐位模型（G-M02c）

- 实现 commit：`a1b83cecead6a91b5ad57f722bed2996fb714ed7`。
- 依据：gpu-v2-spec v0.20，含协调者确认并写入 v0.21–v0.23 的补充规则；VT03/07/08。
- 环境：Python 3.12.3、标准库、功能模型，无器件/时钟约束。
- `ssh sim-vm 'free -m; nproc'` 返回 `Connection closed by 100.119.4.9 port 22`。
- 协调者批准全部自检改在本机执行，串行，限制 60 秒及 300 MB 虚拟内存。
- 结果来自本任务终端 stdout；期望值位于 `tools/gpu/model/v2/selftest_bin.py`。

命令（仓库根目录）：

```sh
flock /tmp/edrv32-sim.lock timeout 60 bash -c 'ulimit -v 307200; python3 -m tools.gpu.model.v2.selftest_bin'
flock /tmp/edrv32-sim.lock timeout 60 bash -c 'ulimit -v 307200; python3 -m py_compile tools/gpu/model/v2/geometry.py tools/gpu/model/v2/binner.py tools/gpu/model/v2/selftest_bin.py'
git diff --cached --check -- tools/gpu/model/v2/geometry.py tools/gpu/model/v2/binner.py tools/gpu/model/v2/selftest_bin.py
```

最终自检 473 项断言全部通过；语法编译、空白检查通过，代码无超 100 列和 Tab。
仓库风格脚本及 Verilator lint 只针对 Verilog，本次纯 Python 不适用。

| 类别 | 断言数 | 结果 |
|---|---:|---|
| 七图元，输入数量 0–7，顺序及 provoking | 56 | PASS |
| 主/扩展记录、取数、裁剪分配、flat | 34 | PASS |
| FIFO 命中、淘汰、DRAW 清空、loop 闭合 | 9 | PASS |
| 六面/用户面、角、共享边、运算次序、点线、W | 301 | PASS |
| 投影、RNE 半数、DepthRange、viewport | 17 | PASS |
| 退化、CW/CCW、正/背/双面剔除 | 17 | PASS |
| bbox/scissor、状态、clear、5/6 项块、seal | 39 | PASS |

共享边包含 256 组固定种子反向逐位检查，以及精确零、三角形共边定向样例。
记录和块逐字节对照手算值，检查扩展只写 96 B、padding 不写、地址不重复写。
补充规则：点中心像素为 `sx//16,sy//16`；装配后逐图元按最终顺序查缓存，
不足组成图元的尾部不变换；交点属性的 ±0 统一写 +0。

未做：PROGRAM/CONSTANTS DDR 解码、命令列表及寄存器模型；未调用像素侧渲染。
未跑 RTL、Yosys、Mesa/API 一致性或性能测量；不存在既有 geometry/bin 实现可作性能对比。
