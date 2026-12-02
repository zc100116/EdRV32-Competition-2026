# W3 等待表写入被残留 ROB 号取消，load 丢失

## 1. 现象

`tools/cpu/run_cpu23_kernels.py` 在 W3 上运行 `tools/cpu/eval/cpu3/k.c` 的查找树程序（K=1，`MEM_LAT=0`），约第 724 万拍后连续 20000 拍没有退休。ROB 已满，头部是 `80000082: lw a3,8(a2)`；访存队列、等待表和访存流水中都没有这条 load。ISA 测试、Spike 比对和 CoreMark 都没有触发。

## 2. 复现

- 提交 a8a1cd05f（第 12 轮），旧提交 4306a168b 同样出现（第 11 轮），所以不是第 2 轮时序修改引入的。
- 命令：仿真虚拟机上 `build_sim()`，`run_cpu23_kernels.build_kernels('w3')[1]` 生成 tree，运行 `Vtb +MEM_HEX=<image> +TOHOST_ADDR=<tohost> +PERF_BEGIN=<begin> +PERF_END=<end> +MEM_LAT=0`。随机种子不影响（`STALL_MAX` 未开）。

## 3. 观察

testbench 卡住时打印的访存事件（a8a1cd05f 新增的 EV 环形记录）：

```
7240139 rr rob=114 mark=1
7240140 ag rob=114 live=1
7240142 m2 rob=114 live=1 kind=2
7240143 cf rob=114 live=1 kind=2 rp=0 idx=15
7240143 fail
7240143 redir rob=0
```

rob 114 是 ROB 头部。它在确认级未命中（kind=2），应写入等待表；同一拍 EX 对更年轻的 rob 0 发出重定向。之后等待表全空，这条 load 再也没有出现。

## 4. 根因

`rtl/cpu3/edrv32_cpu3_lsu.v` 等待表表项的有效位：

```
valid_r <= !kill_w && (set_w || ...);
kill_w   = walk_i || (redir_valid_i && younger(rob_r, redir_rob_i));
```

写入的那一拍，`rob_r` 还是这个空表项上一条 load 的 ROB 号（新号在同一个时钟沿才写入）。残留的号恰好比重定向的指令年轻，`kill_w` 为 1，新写入被丢掉。

## 5. 修复

写入不再经过取消判断：`valid_r <= set_w || (valid_r && !kill_w && !free)`。写入来自确认级的 `cf_wait_w`，它已经由 `cf_live_w` 排除了本拍被取消（重定向或 walk）的 load，所以不需要再判断；取消只作用于已有表项。写入路径上也少了 EX 重定向这一晚到的信号。

## 6. 防回归

`tools/cpu/run_cpu23_kernels.py`（6 个程序 × W2/W3 × 两种内存延迟）在修复后运行，作为这个问题的复现测试；运行约 2 分钟，归入 full 档，不进 smoke。

## 7. 同类排查

检查了 `rtl/cpu3` 中所有"写入和取消在同一个有效位表达式里"的地方：store 队列 `alloc_r <= a_w || b_w || (alloc_r && !kill_w ...)`、整数和访存发射队列 `valid_r <= we_w || (valid_r && ...)` 都是写入优先，不受残留字段影响。只有等待表有这个问题。
