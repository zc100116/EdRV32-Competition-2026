# CPU v2 D$：FENCE.I 请求在 D$ 忙时丢失，CPU 永久停住

## 1. 现象
最小 SoC W1/NONE 上板（卡 155，比特流 min_soc_w1_none_r2.sbit）：串口打印到 `TEST 3 int_ops PASS` 之后再无输出，TEST 4 csr_counters 没有结果行。

## 2. 复现
- 提交：开发检出 cd39b9bc8 加未提交的详细输出测试程序（之后提交为 f289f9f1e）。
- 命令：`python3 verif/soc/min_soc/run.py --w1-none`。全程序仿真，clk_sys 6.667 ns，clk_mem 8 ns；镜像 `build/sw/min_soc_board_sim/w1_none/sram.hex`。
- 仿真器：仿真主机上的 Verilator。
- 仿真同样卡在 TEST 4，400 ms 超时退出。

## 3. 观察
- 最后一条退休指令：`10001304 csrw mcountinhibit, s3`，时刻 301777738 ns。
- 停在 W 级的指令：`10001308 fence.i`，fencei_state=1，即已发请求、等待 D$ 完成。
- D$ 状态 S_IDLE；fencei 的 D_req=0、D_done=0；I$、D$、mem 各通道都没有挂起的握手。
- UART 最后一行：`HPM event 4: run`。这一项的程序依次执行 cache_clean_invalidate（APB 维护操作，等待方式是读 SRAM）、csrw mcountinhibit、fence.i。

## 4. 根因
- `rtl/cpu2/edrv32_cpu2_backend.v:911` 和 `edrv32_cpu2_backend2.v:1381`：`dc_fencei_req_o` 只在 `fencei_st_r == 0` 的那一拍有效。随后状态无条件进入 1（等待完成），没有接收握手。
- `rtl/cpu2/edrv32_cpu2_dcache.v` 只在 `state_r == S_IDLE` 时接收 `fencei_req_i`。如果那一拍 D$ 还没回到 S_IDLE（例如前面等待用的 SRAM 读还在完成填充），请求被丢弃，`fencei_done_o` 永远不会出现。
- 以前的 ISA、arch 和随机测试中，fence.i 到达 W 时 D$ 恰好都是空闲的，所以没有暴露。

## 5. 修复
- 在 `edrv32_cpu2_dcache.v` 中增加 `fencei_pend_r`：D$ 不在 S_IDLE 时收到的请求先保存下来，回到 S_IDLE 后与新到的请求同样处理（进入 S_MDRAIN）。
- `maint_req_ready_o` 和 `maint_enter_w` 改用 `fencei_req_i || fencei_pend_r`，APB 维护命令仍然不会抢在 FENCE.I 前面。
- 后端不改，W1 和 W2 共用这个修复。
- 后端在请求后被冲刷时（flush_all），D$ 仍会执行一次整 cache 写回，`fencei_done` 被后端忽略。这只多一次写回，不影响正确性。
- 规格行为不变（cpu-v2-spec 的 FENCE.I 语义），不改规格。

## 6. 防回归
- `verif/soc/min_soc` 的全程序模式（`--w1-none`，以及 W2/FD 全程序）是这个场景的回归测试：TEST 4 在 APB 维护和 SRAM 读之后紧接着执行 fence.i。
- 修复后的验证：MS-V3，结果见第 8 节。

## 7. 同类排查
- 检查了后端发给 D$ 和 I$ 的其他单拍请求：
  - I$ 作废请求 `ic_inv_req_o = fencei_st_r == 2`，是持续电平，等 `ic_inv_done_i`，不受影响；
  - 维护请求走 valid/ready 握手，不受影响。
- 第 8 节的 CoreMark 周期对比用来确认修复不改变 D$ 空闲时的时序。

## 8. 验证结果
在仿真主机上运行 MS-V3，RTL 为本修复，未改后端：
- 全程序 W1/NONE：TEST 4 不再卡住，一直跑到 SUMMARY 行。另有两项失败：
  - TEST 4 的 W1 事件 16 计数为 0。这是测试程序的问题，原因是循环里的分支被预测器学会了，已改成交替跳转的 jalr。
  - TEST 9 cache_maint。这是另一个问题，见 2026-12-03-cpu2-dev-load-maint-order.md。
- 全程序 W2/FD：结果与 W1 相同，TEST 4 不再卡住。
- ISA 套件（含 fence_i）：W1/NONE 82/82 通过，W2/NONE 82/82 通过。
- CoreMark 周期：W1 2,559,118，W2 1,663,187，与修复前同一程序完全相同。
