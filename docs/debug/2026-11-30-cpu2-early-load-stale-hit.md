# CPU2：W 级停顿期间发出的提前 load 读到旧数据

## 现象
W2 首次跑 CoreMark：周期、指令数和 CRC 都正确，但串口少了 24 个字符（例如 "Total time (secs): 0" 后没有换行）。同一镜像在 W1 上输出完整。由退休 trace 重建的输出也缺这些字符，所以是执行错误，不是 testbench 漏记。第一个错误的退休是 `10004ed8: lbu a0,0(s3)`：应读到 0x0a，实际为 0x10。

## 复现
- 基线提交 b138a419e（W1）和当时未提交的 W2a，Verilator 5.020，无随机种子。
- `verif/block/cpu2_core/env/stall_load.S`。修复前 W1、W2 都报 `FAIL tohost=00000005`。
- 命令：`python3 tools/cpu/build_cpu2_tests.py --suite isa`，然后 `python3 tools/cpu/run_cpu2_core.py --width 1`（或 2）`--program stall_load`。

## 观察
- 出错 load 之前是一条写设备地址的 store，它在 W 级走慢路径，其间 `dc_hold_o=1`。
- store 后面的跳转误预测，重定向清空 E 级。目标处的 load 在停顿期间到达 D 级，并以提前 load 发出。

## 根因
`edrv32_cpu2_dcache.v` 在 `hold_i=1` 时不读 RAM（`rd_en_w = !hold_i || rd_fsm_w`），查询地址寄存器 `lk_addr_r` 也不更新。但 `e_fresh_r` 只看 `d_go_i`，仍然置 1。于是 `e_hit_o`、`e_data_o` 给出上一次查询的命中和数据，提前 load 把它当成自己的结果。`d_port_ok_o` 也没有排除停顿。W1 和 W2 共用这个 D$，所以 W1 同样有此错误，包括卡 123 第 1–5 轮的 RTL；原有 55 个程序和 W1 的 CoreMark 没有触发。

## 修复
`d_go_i` 有效时改为 `e_fresh_r <= !hold_i`。停顿期间发出的提前 load 在 E 级算未命中，到 W 级由慢路径取数。没有把 `hold_i` 加入 `d_port_ok_o`，避免 W 级停顿信号进入 D 级的 `d_go` 路径。

修复后 W1 CoreMark 2,597,794 拍、NES 12 帧 17,778,610 拍，与修复前相同。卡 123 第 5 轮的 167.0 MHz 是修复前测的；修复只给 `e_fresh_r` 的输入加了 `hold_i`，还没有重新做 PDS。

## 防回归
新增 `stall_load`，列入 `build_cpu2_tests.py` 的程序清单。每轮更换 `jr` 目标使它总是误预测，store 与跳转之间隔 0、1、2 条 nop。修复后 W1、W2 的 56 个程序全部通过，并与 Spike 逐条一致（PC、指令、目的寄存器和值；每种宽度 17,854 条退休）。

## 同类排查
- 普通访存在 E→M 时用 `m_fresh_r <= !rd_fsm_w && !hold_i && !tag_change_w`，已经考虑停顿。
- 停顿期间 FSM 读 RAM 时，`rd_fsm_w` 会清除两个 fresh 标志；`d_port_ok_o` 也已排除 `rd_fsm_w`。
