# CPU v3 三发射第 1 轮联调

基线：`4a8f2ba3`；规格 v0.7，设计依据为 2026-12-02-cpu3-3wide 第 1、6 节。
全部仿真通过 `ssh sim-vm` 在新建隔离目录运行；归档展开完成后才启动构建。
CoreMark 源码从本机已有工作树复制；未改测试程序、期望、工具脚本或模块接口。

## 根因一：忙表的 load bank 编号仍为双发射布局

- 现象：基线 core 回归复现 174 次运行失败 40 次；load_stream 无退休，
  ROB 头 25、PC 0x80000170，整数队列仅 1 项，src1 等待 ps=229，访存队列为空。
  CoreMark 同样卡死，ROB 头 14 的 store 等待已经提交的 ALU2 ps=128。
- 根因：`rtl/cpu3/edrv32_cpu3_busy.v:35` 将 load 两半映射到 bank 2/3，
  但实际清忙端口已是 bank 3/4，bank 2 已归 ALU2。
  load 分派污染 ALU2 的忙位；load 自己的置忙与清忙也落在不同 bank。
  消费者在广播/流水观察窗口以后分派时，就会等待一个以后不再广播的寄存器。
- 修复：load idx[5]=0/1 分别选 bank 3/4；ALU0–2 仍选 bank 0–2。
  提交 `e84a6b0d` 同时保留整数队列各项及 ROB 头完成位的卡死打印。
- 复现：基线运行 `python3.12 tools/cpu/build_cpu3_tests.py --suite isa`，
  再运行 `python3.12 tools/cpu/run_cpu3_core.py`；CoreMark 用下列第 4、5 条。
- 隔离观察：只修忙表后，174 次运行剩 37 次失败，全部为 tohost 数据错误，
  不再出现无退休；其中 load_stream 从卡死变为 tohost 非通过值。

## 根因二：PRF 读选择仍为双发射的 load bank 编号

- 现象：rv32ui-lbu、sb、sh 数据错误；arch-C-cebreak-01 在 0x800004e4
  的 sub t1,t1,s0 写回 0xffffe1fc，Spike 要求 0xc。
  只修忙表后，cebreak 的两个总线延迟配置仍在第 148 条记录出现同一差异。
- 根因：`rtl/cpu3/edrv32_cpu3_prf.v:32` 的 load 读选择仍是 bank 2/3，
  实际 load 写入 bank 3/4；离开 EX/WB 旁路窗口的操作数读成 ALU2 或另一半 load。
  该错误同时影响整数操作数、地址源和不使用旁路的 store 数据读取。
- 修复：8 个读口的 load 低/高半部分别选 bank 3/4；不改写口、旁路或流水。
- 复现：上述 core 回归及 `python3.12 tools/cpu/run_cpu3_spike.py`，
  Spike 中 arch-C-cebreak-01 覆盖原始错误写回；CoreMark 覆盖实际混合访存流。
- 同类排查：核对 busy、PRF、旁路、广播、分派寄存器组编码；
  旁路与广播已按 group=3 区分 load，发现的旧 bank 映射只有以上两处。

## 防回归与验收命令

不改软件测试；保留既有 87 个 core 程序和 Spike 逐提交比较作为回归。
本机每次提交前运行风格检查和整核 Verilator lint，要求均为 0 告警。
最终顺序（前三条和第 5 条要求全通过，第 7 条输出完整对比表）：

```sh
python3.12 tools/cpu/build_cpu3_tests.py --suite isa
python3.12 tools/cpu/run_cpu3_core.py
python3.12 tools/cpu/run_cpu3_spike.py
python3.12 tools/cpu/build_cpu3_tests.py --suite coremark
python3.12 tools/cpu/run_cpu3_core.py --no-build --program coremark
python3.12 tools/cpu/build_cpu2_tests.py --suite coremark
python3.12 tools/cpu/run_cpu23_kernels.py
```

前五条最终结果：ISA 构建 87 个程序通过；core 87 程序 / 174 次运行全通过；
Spike 163 程序 / 326 次运行 / 367300 条提交全部匹配；CoreMark 构建及运行通过。
CoreMark/MHz=7.377096；PERF cycles=1355547 instructions=2425399。
