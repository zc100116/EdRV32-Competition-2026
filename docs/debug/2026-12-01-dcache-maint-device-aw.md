# D$：维护写回与设备 store 同时发 AW，地址选错

1. **现象**：APB 启动 D$ 维护后，核心接着执行设备 store，程序可能卡死。W1、W2 都有。移植后台写回前复查 AXI 通道时发现，用定向测试确认。
2. **复现**：RTL 970e387bb（修复前），Verilator 5。运行 `verif/block/cpu2_core/env/maint_device.S`：两种配置在不等待、`STALL_MAX=0`、`12` 下都卡死（20,000 拍没有退休）；`STALL_MAX=40` 时 W1 卡死，W2 通过。命令：`python3 tools/cpu/build_cpu2_tests.py --suite isa`，然后 `python3 tools/cpu/run_cpu2_core.py --width 1`（或 `2`）。
3. **观察**：只改根因一节的三个选择信号，两种配置的四种等待设置就都通过。没有逐拍查看波形。
4. **根因**：`edrv32_cpu2_dcache.v` 中，`AWVALID` 允许设备序列器在 `D_ADDR` 发出，写回则在 `S_WBAW` 等待设备空闲。但 `AWADDR`、`AWLEN`、`AWSIZE` 只看 `state_r == S_WBAW`。维护进入 `S_WBAW` 时设备序列器可能刚到 `D_ADDR`，因为它启动时维护还在 `S_WBRD`，`fsm_axi_write_w` 还是 0。这时设备 store 会带着写回行的地址和 4 拍长度发出，却只送一拍数据，总线一直等待其余数据。可缓存访问的缺失和设备访问都由 W 级发起，不会同时出现，只有维护会触发。
5. **修复**：AW 三个信号改为按 `dev_aw_w` 选择，设备 store 占用 AW 时用设备的地址和长度。写回本来就等设备空闲才发 AW，顺序不变。
6. **防回归**：新增 `maint_device`，扫描命令与设备 store 之间的 16 种间隔，从非缓存别名核对内存，并检查维护写回和替换写回出错时的 IRQ_STAT、ERR_ADDR。testbench 增加设备窗口：写 0x40008000 起的字转为 cache APB 写，STATUS、IRQ_STAT、ERR_ADDR 可读回；写 0x40009000、0x40009004 选择写、读出错的行。同时新增 `evict`，测连续脏替换，改前也能通过。修复后两种配置的 61 个程序在不等待和 `STALL_MAX=12` 下都通过；`maint_device` 另在 `STALL_MAX=0` 和 `40` 下通过；CoreMark 周期不变（W1 2,597,794，W2 1,774,501）。没有跑 NES、Spike 比对、Yosys 和 PDS。
7. **同类排查**：检查了 D$ 的 AR 和 W 通道，没有发现同类问题：维护不发 AR；进入 W 阶段前设备已空闲，设备启动条件又排除了写回状态。旧核 `edrv32_dcache.v` 按 `device_bus_active_w` 选择地址和长度，没有同样的选择错误（只看了这段代码，没有仿真）。
