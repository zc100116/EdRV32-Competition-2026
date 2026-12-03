# CPU v2：设备 store 之后的可缓存 load 提前命中，越过 cache 维护

## 1. 现象
最小 SoC 全程序仿真中，TEST 9 cache_maint 失败，W1/NONE 和 W2/FD 都失败。MS-V4 W1 的 UART 原文：
- `range clean: expected=0x22222222 actual=0x11111111 FAIL`
- `range clean invalidate: expected=0x44444444 actual=0x22222222 FAIL`
- `all clean: expected=0x66666666 actual=0x55555555 FAIL`

同一测试的 invalidate 两项通过。三项失败都是"维护命令之后用非缓存地址读 DDR，读到的是写回之前的旧值"。

## 2. 复现
- 提交：开发检出 f289f9f1e，加上未提交的 fence.i 修复（2026-12-03-cpu2-fencei-dropped-req.md）和 TEST 4 事件 16 循环修改。
- 命令：`python3 verif/soc/min_soc/run.py --w1-none`。全程序仿真，镜像 `build/sw/min_soc_board_sim/w1_none/sram.hex`。
- 仿真器：仿真主机上的 Verilator。
- MS-V4 跟踪日志：`build/ms-v4/result/build/min_soc/w1_none/cache_maint_trace.log`。

## 3. 观察
- `sw/bsp/cache.c` 的 `cache_operation()` 依次执行：
  1. 写 OP_ADDR、OP_SIZE、OP_CMD（APB 设备 store）；
  2. `cache_wait()`：读一次 SRAM_BASE。这是可缓存 load，依靠"可缓存请求延迟至维护结束"来等待维护完成；
  3. `fence`。
- 跟踪中，cache_ctrl 在 505316227.881 ns 发出维护请求（`MAINT cmd=2`）。20 ns（3 拍）后，`cache_wait` 的 load（pc 10002628）退休，此时维护还在进行。
- 之后的非缓存读（`DC AR addr=c0000000`）先于维护写回到达 DDR，读到旧数据。

## 4. 根因
- `cache_wait` 的 load 在写 OP_CMD 的设备 store 还停在 W 级、等待写响应时，就已经在 E 级（提前地址）或 M 级命中，并锁存了完成标志：
  - `edrv32_cpu2_backend.v` 的 `em_done_r`、`mw_done_r`；
  - `edrv32_cpu2_backend2.v` 的 `em0_done_r`、`mw0_done_r`。

  设备 store 收到 B 响应、退休之后，这条 load 直接带着已完成的结果进入 W 并退休。D$ 收到维护请求时，这条 load 已经不再访问 D$，所以没有被延后。
- 违反的规格：
  - cpu-v2-spec 5.2：设备或维护冲突时，load 必须按普通事务完成；
  - cpu-v2-spec 5.5：可缓存请求必须延迟到维护结束（沿用旧 cache-spec 5.4）。
- D$ 还有两处缺口，单独出现也会违反 5.5：
  - `e_hit_o`、`m_hit_o` 只用 `maint_active_r` 屏蔽，而 `maint_active_r` 在进入 S_MDRAIN 的下一拍才置位。从维护请求挂起到 S_MDRAIN 的第一拍，命中照样生效。
  - `maint_req_ready_o` 在有任何 W 请求时都为 0，所以等待中的可缓存 W 请求会先于维护被服务。

## 5. 修复
1. 两个后端：M 或 W 级有设备访问（访存且不可缓存）时，E 级提前命中不置完成；W 级有设备访问时，M 级 load 命中也不置完成。这样的 load 改走 W 级普通访问（`dev_in_m_w`、`dev_in_w_w`）。
2. `edrv32_cpu2_dcache.v`：`maint_req_valid_i` 有效时和 S_MDRAIN 状态下，`e_hit_o`、`m_hit_o` 为 0。
3. `edrv32_cpu2_dcache.v`：`maint_req_ready_o` 只被设备 W 请求挡住。S_IDLE 状态下，维护命令先于等待中的可缓存 W 请求执行。

时序上的保证：维护请求寄存器在 APB 写 OP_CMD 的下一拍置位，B 响应不会早于这次 APB 写，所以写 OP_CMD 的 store 退休时，D$ 已经看到维护请求。这条 load 最早在下一拍以 W 请求的形式到达 D$，这时维护已在执行或排在它前面。

不改规格，也不改 BSP。只有设备访问之后的 load 多走一次 W 级访问；CoreMark 只在读定时器时有设备访问。

## 6. 防回归
`verif/soc/min_soc` 全程序模式（`--w1-none`、`--w2-fd`）的 TEST 9 就是这个场景，同时覆盖范围 clean、invalidate、clean+invalidate 和全 clean。

## 7. 同类排查
- FLD/FSD：成对访问中途不接受维护（`w_pair_i`），维护就绪信号仍然排除这种情况。
- 设备 store 退休到维护被接受之间的可缓存 store：这个窗口里 D$ 处于 S_IDLE，维护在接收当拍就被接受，`sq_full_r` 从下一拍起挡住提交，不会有更年轻的 store 进入 store 队列。
- 提前地址的 store：store 不提前（5.2），不受影响。

## 8. 验证结果
MS-V5 在仿真主机上运行，代码为 f289f9f1e 加本修复：
- 全程序 W1/NONE：`SUMMARY pass=12 fail=0`，TEST 9 六项明细全部 OK，墙钟 839 s。
- 全程序 W2/FD：`SUMMARY pass=13 fail=0`，墙钟 1274 s。
- ISA 套件（含 fence_i）：W1/NONE、W2/NONE 各 82/82 通过。
- CoreMark 周期（MS-V3 同一程序）：W1 2,559,118，W2 1,663,187，与修复前差值都是 0。
- 日志：`build/ms-v5/`。
