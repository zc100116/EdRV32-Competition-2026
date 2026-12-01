# D$：提前 load 在 W 级停顿期间读到旧数据

1. **现象**：store 后访问设备，再 load 同一个字，load 可能得到 store 之前的值，没有任何报错。W1、W2 都有。分析 D$ 慢路径时复查 RTL 发现，没有程序触发过，用定向测试确认。
2. **复现**：RTL cf35a3d9e（修复前），GCC 15.2，Verilator 5。测试 `verif/block/cpu2_core/env/drain_load.S`，两种配置都报 `tohost=5`。命令：`python3 tools/cpu/build_cpu2_tests.py --suite isa`，然后 `python3 tools/cpu/run_cpu2_core.py --width 1`（或 `2`）。
3. **观察**：W1 在 `sw; sw(设备); addi; lw` 处应读 0x1002，实际读到 0x1001。W2 在两条 store 之间没有填充、设备 store 后有 3 条 `addi` 时应读 0x1004，实际读到 0x1003。读到的都是上一次写入的值。
4. **根因**：`edrv32_cpu2_dcache.v` 的 `e_fresh_r`。提前 load 在 D 级末读阵列，旧 store 可能在同一沿从队列写入阵列，读到的是旧值。这个冲突只由 `last_drain_valid_r` 记录一拍。如果此时 W 级因设备访问停顿（`hold_i`），E 级不能前进，阵列也不重读，`e_fresh_r` 保持有效；下一拍冲突标记消失，E 级离开时就把旧值当作命中。如果 store 在读阵列时还在队列中、在停顿期间才写入，也会这样（由代码推出，没有单独复现）。普通 load 在离开 E 级时才读阵列，并把冲突存入 `m_conflict_r`，没有这个问题。
5. **修复**：E 级发现同字旧 store（`conflict_w`）时清除 `e_fresh_r`。不能离开 E 级的提前 load 因此不再算命中，改走 W 级慢路径（先等 store 队列排空）。旧 store 在 load 进入 E 级的第一拍必然在 M、W、队列或 `last_drain` 中，所以第一拍就能发现冲突。
6. **防回归**：新增 `drain_load`，扫描 5×5 种填充组合，每种执行 4 遍。修复前两种配置都失败，修复后都通过；两种配置各 58 个程序全部通过。CoreMark（W1 2,597,794、W2 1,774,501 拍）和 NES（W1 17,778,610、W2 14,598,047 拍）都没有变化。没有跑 Spike 比对、随机总线等待、Yosys 和 PDS。
7. **同类排查**：`stall_load`（ecff66e86）修的是停顿期间没有读阵列却沿用上次结果的问题，与本问题不同。`m_fresh_r` 在访问离开 E 级时设置，冲突同时存入 `m_conflict_r`，后面不会丢失。没有排查其他模块。
