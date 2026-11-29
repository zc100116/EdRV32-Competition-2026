# CPU2 W2 管线独立前进隔离原型

导出 commit：`d37829d091e9725b1b5b7c43e972e57d8645e86d`；源码/推导/补丁均在 `build/r2p/`，正式 RTL、规格、模型未改，未叠加 R2-E。必要源码约 8.5 MiB；目录中既有的其他原型产物保留。
推导 `build/r2p/design.md`（32 行，协调者 msg_2fa48802db7a 确认）：W2 EX 仅受本路源等待、MEM 占用、取消及原 DIV 入口条件限制；MEM 原来已独立 consume。issue 用已有两根 EX fire 消费对应 valid，ID 仍整组等待。
结果沿原本路 completion 写口交付，迟到 load 仍只捕获 async/MEMWB0；不新增前递源、比较器或状态。WAW 按各 tag 的 CQ 按序退休消解；store/设备仍按原提交授权顺序。只改副本 alu/issue/top 及验证文件。
工具：本机单元/lint Verilator 5.020；sim-vm 整核 Verilator 5.051 devel f8fb1d664、Python 3.12、GCC 15.2；Yosys 0.67+94 7defa5186-dirty / Clang 18.1.8。
配置：W2 NONE、CQ16/SQ4、原 banked4 D$/IB 直通；沿用 L-W2 的同一三程序镜像、PERF_ONLY 标记及参数，三程序 RTL 各一次 PASS，未重跑基线或模型。

|程序|给定 L-W2|原型|差值|差值比例|
|---|---:|---:|---:|---:|
|视觉|1370538|1359710|−10828|−0.79005%|
|渲染|552011|551710|−301|−0.05453%|
|CoreMark|1633199|1633035|−164|−0.01004%|

验证：ALU、issue W2 NONE 单元通过；ALU 新增 MEM1 等待时 EX0 独立前进/交付 18，及缺失 EX/MEM0 load 源等待期间取消；issue 新增全局等待期间逐路消费 valid、防重复执行。六配置 `--lint-only -Wall`、三改动 RTL 风格检查均 0 告警。
整核定向最终一次 PASS（开发中修正过激励及同拍退休/异常检查）：四例独立前进发生在 549/572/585/643 拍；覆盖年轻 ALU/WAW 先完成且按序退休、年轻误预测分支/异常先完成但较老 load 消费者正确退休、管线0 store 提前前进且仅按序提交后生效；重定向时快照取消正确。等待项自身取消另由 ALU 单元覆盖。
W2 ISA 55 个短程序各一次 PASS；W1 对照沿用基线刺激，issue 209 端口×62 拍、ALU 132 端口×84 拍逐拍一致，W1 RTL 保留原条件分支。
本机命令均加 `flock /tmp/edrv32-sim.lock` 并限 2 GiB、单任务：`python3 build/r2p/pipe_units.py`、`pipe_lint.py`、`pipe_w1_trace.py`；最终 ALU 日志 `build/r2p/pipe-alu-final.log`。

Yosys XC7 参考（LUT 含 LUTRAM；模块为 hierarchy、整核另列 flat；无具体器件/速度等级/时钟约束，PG2L200H 未运行 PDS）：

|对象|基线 LUT/FF|原型 LUT/FF|Δ LUT/FF|
|---|---:|---:|---:|
|ALU|4017/568|4046/568|+29/0|
|issue|2349/399|2397/399|+48/0|
|top 本层|148/3|148/3|0/0|
|整核 hierarchy|29147/10315|29344/10315|+197/0|
|整核 flat|25159/10016|25060/10016|−99/0|

两种映射方向不同，不据 flat −99 宣称面积降低；改动模块未增加 FF。以下是 hierarchy 按位展开网表、已有 hold/held_ready 控制 FF 起点到指定控制端点的最差普通 LUT/carry 级数（FF 的 D/CE 均计入；不是数据结果寄存器路径）：

|端点|基线 LUT/carry|原型 LUT/carry|Δ LUT|
|---|---:|---:|---:|
|EX fire|3/0|3/0|0|
|issue EX valid FF|17/1|17/1|0|
|MEM valid FF|4/0|4/0|0|
|WB valid FF|4/0|4/0|0|
|ID fire|17/1|17/1|0|

指定路径未增加级数；EX valid/ID fire 的基线 17 级已经超过 common2 的 ≤7 级预算，原型仍未满足该绝对预算。路径起止别名、逐级明细和资源数字见 `build/r2p/pipe-results/{paths,ppa-summary}.json`，原始网表/综合日志留在 sim-vm `/tmp/edrv32-r2p-task403d4e/{pipe-base/,}build/cpu2_backend_ppa/w2/`。
复现：sim-vm 独立目录运行 `python3.12 pipe_remote.py`（定向/ISA）、`pipe_perf.py`（三程序）、`pipe_ppa.py`（基线/原型各 hierarchy/flat）、`pipe_paths.py`（指定路径）；整核编译 `-j 1 --timing -Wall`，脚本及命令 JSON 在 `build/r2p/`。
日志：`build/r2p/pipe-results/` 的 `directed.log`、`isa-build.log`、55 个程序日志、`{vision,render,coremark}/{command.json,rtl.log}`；本机单元/lint/W1 日志为 `pipe-{unit,alu-final,lint,w1-trace}.log`。W2-GAP 保留目录未修改或删除。
补丁：`build/r2p/r2p.patch`（相对上述导出 HEAD，7 文件）；`patch -p1 --dry-run --batch -d build/r2p/pipe-base < build/r2p/r2p.patch` 通过。是否采用由用户结合卡 115 的 PDS 时序决定。
