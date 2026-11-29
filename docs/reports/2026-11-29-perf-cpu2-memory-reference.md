M07 真实存储参考周期（原 N0→真实，W1/W2）：CoreMark 2,676,361→2,679,248 / 1,606,602→1,610,941；视觉 2,006,211→2,139,628 / 1,174,684→1,292,881；渲染 611,173→716,619 / 421,208→532,141。RTL−真实为 W1 CoreMark −830、视觉 31,080、渲染 1,323，W2 视觉 178,825；其余 W2 RTL 待 R1 更新。原参考参数保持不变，未逐拍覆盖项及估计上界见下。

|负载|宽度|原参考 N0|真实存储参考|当前 RTL|RTL−原参考|RTL−真实参考|M08 修正后|
|---|---:|---:|---:|---:|---:|---:|---:|
|CoreMark|1|2,676,361|2,679,248|2,678,418|2,057|−830|2,679,618|
|CoreMark|2|1,606,602|1,610,941|待R1更新|—|—|1,614,826|
|视觉|1|2,006,211|2,139,628|2,170,708|164,497|31,080|2,168,952|
|视觉|2|1,174,684|1,292,881|1,471,706|297,022|178,825|1,322,172|
|渲染|1|611,173|716,619|717,942|106,769|1,323|718,999|
|渲染|2|421,208|532,141|待R1更新|—|—|535,599|

条件：基线 commit `aad0c36bb` + 本次工具修改，RV32IM_Zba、FPU NONE，Python 3.12.3（本机，主机连接中断后按 common2 退回）；纯模型，无器件/速度等级/时序约束。
输入为 `build/cpu-v2/isa/zba/{coremark,vision,render}` 的同一 ELF/Spike trace；原始结果为 `build/m07/*-w?.json`，运行及测试日志为 `local-final.log` / `tests-local.log` / `defaults-local.log`（同目录）。
原参考取 `build/coord/r1_run_workloads.py` 的既存 reference 表；本次重放 W1 视觉 2,006,211 拍与之吻合。
RTL 测量 commit 未取得，数字由协调者转述 R1 最新测量：W1 三项及 W2 视觉；W2 其余两项尚未取得，未据旧结果补填。

参数及源码：
- I$/D$ 各 32 KiB、2 路、32 B 行、512 组；优先无效 way0/way1，否则一位 LRU，命中/填充后另一 way 为 LRU；D$ 写回、写分配。
- I$：`rtl/cpu2/edrv32_cpu2_icache.v:191`（替换）、`:419`（AR/FILL）、`:499`（填充 LRU）；D$：`edrv32_cpu2_dcache.v:453`、`:858`、`:1088`。
- `verif/block/cpu2_core/tb.sv:19` 的两个独立 AXI64 memory 共享 byte 数组，`:235` 关闭 random_stalls、delay_max=0；协调者确认不人为串行 IC/DC。
- `verif/common/edrv32_axi64_memory.sv:53` AR 接受后下一拍置 RVALID，再下一拍握手；`:81` 连续 R 拍，32 B 为 4×8 B。
- `edrv32_axi64_memory.sv:110` 最后 W 后 write_delay=1，下一拍置 BVALID、再下一拍握手；D$ `:868` 每 W 前读一次 RAM。
- 因此 cache 请求接受→hit 响应 1 拍、clean miss 响应 8 拍；dirty miss 19 拍（多 11 拍写回），未用每次 miss 加 1 的旧近似。
- early load 未命中只在下一拍普通 EX 请求启动填充；完成窗口沿用 registered done→下一拍退休；C11 store 队列 4 项，W1 N8、W2 N16。

未逐拍覆盖且未补常数近似：tag/LRU RAM 同拍读写、取消与 refill 同拍、响应背压及下述 M08 之外的 LSU/提交握手；每个相关 D 访问最坏由 hit 变成 dirty miss，多 18 拍，另留 2 拍握手，上界估计 20D；I$ 两请求队列与 RAM 冲突上界估计 8F（D/F 为相关数据/取指请求次数）。
错误路径数据访存没有架构地址，未生成虚构访问；每次控制纠正最多 N 个在途访问，额外串行传输上界估计 20NB（B 为控制纠正次数，N=8/16）。
本描述对象覆盖 cacheable 访存；ROM/MMIO 时序及 cache 维护未实现，本表仅适用于 SRAM 长负载区间；fence.i 扫描未计，单次遗漏上界 512 拍；这些界限为保守估计，不是已测误差。

复现：加载 edrv32 env 后，`flock /tmp/edrv32-sim.lock env PYTHONPATH=tools/cpu python3 -c 'from pathlib import Path;from run_model_conformance import model;from memory_system import MemorySystem;print(model(Path("build/cpu-v2/isa/zba/vision"),1,8,memory_system=MemorySystem())["cycles"])'`；替换负载名，W2 将 `1,8` 改为 `2,16`；原参考删去 memory_system 参数并将 N 改为 0；批量脚本为 `build/m07/measure.py`。
常规 conformance 命令不变；新增 `model_w1_memory` / `model_w2_memory` JSON 和周期列，旧参考参数及列保留。
验证：`flock /tmp/edrv32-sim.lock python3 tools/cpu/eval/test_pipe_model.py`：108 项通过（含 clean miss 8 拍、early miss 9 拍、dirty miss 19 拍）；四个默认点完整输出及逐拍 timeline 与提交前一致（load_store：W1 N0/N4=131/132，W2=130/131）。
检查：四个修改/新增 Python 文件 `py_compile`、`git diff --check` 通过；无 RTL 改动，Verilator lint 不适用。

M08 变更（重放起点 `a2fecd797` + 本次工具修改）：按后端微架构 §6.3/§7，miss 及错过 MEM 固定交付槽的 load（排队命中、store 等待后重试、双拍 load） 对依赖者增加异步写口寄存、等待操作数捕获共 2 拍；early/MEM 固定槽交付不变。完成窗口仍按原完成沿写 done、下一拍退休，不把等待捕获再计入无依赖 miss 退休；已退休但待捕获的生产 tag 保留到结果可用沿。
M08 验证：`test_pipe_model.py` 110 项通过，含 R1 的 64 次 stride=1024 普通 lw→add 定向流及无消费者 miss；R1 原 ELF/trace 与独立测试均得 W1/W2=899/771，对 RTL 898/770 残差各 +1（按协调者确认的段首测量边界差记录，每段 ≤1 拍，不调模型行为）。逐条退休对照中 W1 首条 ALU 已晚 1 拍且保持，W2 load 退休对齐、消费者晚 1 拍；原始记录 `build/m08/audit_timing.py` 及 R1 `build/cpu2-miss-audit/{results.json,w?.trace}`。
M08 长负载重放：加载 edrv32 env 后执行 `flock /tmp/edrv32-sim.lock python3 build/m08/measure.py <coremark|vision|render> <1|2>`，结果及日志 `build/m08/*-w?.{json,log}`；表中旧列及 RTL 差值均保留 M07 口径，新增末列为本次修正。
原参考 `memory_system=None` 六点逐拍不变（W1/W2）：CoreMark 2,676,361/1,606,602，视觉 2,006,211/1,174,684，渲染 611,173/421,208；默认 load_store 四点的完整结果及 timeline 对比亦一致，见 `build/m08/defaults.log`，110 项测试日志见 `build/m08/tests.log`；本次 Python 编译及 `git diff --check` 通过，未改 RTL，Verilator lint 不适用。
