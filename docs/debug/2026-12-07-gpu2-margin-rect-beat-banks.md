# GPU v2 T：余量改造后矩形行偏移与纹理 bank 不足

## 1. 现象

提交 97dbd3a4e（时序余量第一批）的包级测试 `verif/block/gpu2_tile/package` 三遍都在 fragment index=236 失败：一个矩形对片元的期望是 x=2/3、y=1、只有 lane 1 有效，RTL 输出 x=0/1，纹理值也不同。单元测试 9/9 通过。修好之后，本地又发现 dense 稳态吞吐变成 3691/7385 拍，规定值是 3584/7168。

## 2. 复现

提交 97dbd3a4e，仿真主机执行 `python3 tools/regress.py full --path verif/block/gpu2_tile/package -j 1`。本地用 Verilator 5.020 编译同一个 tb，加了调试打印（副本在 `build/claude-dbg/tb.sv`）后复现。

## 3. 观察

- 矩形发生器写出的 payload 序列是 12080/13084/13088/1108c，即 x/2 = 0,1,2,3；期望从 x/2=1 开始，整行左移了一对。失败的矩形在一个状态包之后，新状态的 scissor x0=1，正好是 RTL 给出的起点，说明矩形左边界读错后被 scissor 钳住。
- 打印 front 的 `u_rect`：第二个矩形在 S_HEAD..S_DELTA（状态 2–5）读的是 beat 2（扩展），不是 beat 1，读出全 0。
- dense 窗口内，shade 的 q 级因 `bank_free_w=0` 停了 112 拍（单单元）和 335 拍（双单元），与吞吐损失对应。

## 4. 根因

1. `edrv32_gpu2_tile_rect.v`：改成"每拍都读"之后，beat 选择写成了 `(unit_r || read_unit1_w) ? 2 : 1`。但 `unit_r` 在上一个矩形用到单元 1 后保持为 1，要到本矩形的 S_DELTA 才清零，所以 S_HEAD 之后读到了 beat 2。原来带读使能的写法只在 S_READ、S_HEAD 和 read_unit1 三个时刻读，所以 unit_r 的旧值没有影响。
2. `edrv32_gpu2_tile_shade.v`：新增的平面级 P 让每个纹理 bank 从分配（q 级）到请求发完的占用时间多了 1 拍。8 个 bank 原来正好够用，现在少一个。这是改延迟时没有按规则 A6 核对下游缓冲。

## 5. 修复

1. beat 2 只在单元 1 的 S_LOAD/S_UNIT/S_WRITE（`unit_r` 为 1）和 read_unit1 那一拍选择；其余时间选 beat 1，S_READ 选 beat 0。
2. 纹理 bank 从 8 个改为 16 个：指针 4 位，u/v 字缓冲由 32×32 换成 64×32 LUTRAM，bank 状态数组加倍（约 +150 FF，几十个 LUT）。

## 6. 防回归

包级测试本身覆盖了这两处：矩形在启用单元 1 的矩形之后出现（index 236），dense 吞吐按 3584/7168 拍判定。本地三遍全部通过，dense 3584/7168 拍。

## 7. 同类排查

- 改成"每拍都读"的其他 RAM：vram 的 front 一侧按 setup 的 phase 寄存器选择行（A 读只在 `!attr_ready` 时发生，B 读只在 `attr_ready` 时发生），数据在发出读的下一拍被捕获，没有跨拍保持的需求；tex_data 的读结果只在 R0/R1 有效时使用；job RAM 和平面 RAM 的地址只在取用和取第一个 quad 时变化。
- 其他增加了延迟的环路：tex 结果 FIFO 的信用覆盖 issue 到 pop 之间的全部结果，与延迟无关；payload 信用为 32 项，dense 窗口内 `pay_ok` 停顿为 0；tex 地址流水由统一的 advance 推进，没有环路。
