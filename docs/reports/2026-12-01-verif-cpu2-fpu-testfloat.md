# F 运算单元 TestFloat full 档结果

| 项 | 内容 |
|---|---|
| 提交 | dae4a897（F 运算单元的 RTL 与卡 131、132 相同，之后的 ffb71c77 没有修改它） |
| 依据 | fpu-testplan v0.5 FT01（F 的范围由用户 2026-12-01 确认） |
| 参考 | SoftFloat / TestFloat Release 3e（RISC-V 特化，舍入后判断 tininess） |
| 主机 | 用户提供的仿真主机（环境不记录），2026-12-01，第 9 轮，`PARALLEL=16` |

## 结果

| 测试 | 结果 | 耗时 |
|---|---|---:|
| smoke | 两种模式都通过 | 39.36 秒 |
| full | 76 类，连续发射（LATENCY）和随机停顿/冲刷（STRESS）两种模式各 303,014,118 组，全部通过 | 2,506.71 秒 |

每个结果逐位比较。异常标志按批累加后比较，一批最多 4 条运算，部分批次会再与后一批合并；没有逐条单独比较。没有发现不一致，也没有编译告警。

| 来源 | 组数（每种模式） |
|---|---:|
| FMA 完整 level 1（20 类） | 122,664,960 |
| 其他 TestFloat 运算完整 level 2（48 类） | 172,699,416 |
| 抽样或随机（76 类 × 10 个种子 × 10,000） | 7,600,000 |
| 定向 | 49,742 |

**没有运行 FMA 的 level 2。** 它每类有 14,512,627,712 组，20 类约 2.9e11 组。FLW/FSW 不在向量中，由 testbench 生成。

实测的相关间隔与 fpu-spec 5.3 的 N + 1 一致：FLW 3、FSGNJ 3、FADD 6、FMUL 8、FMADD 9、FCVT.S.W 6、FDIV 20、FSQRT 20。

## `checked` 计数

每组应有 4 次检查：3 次 FLW 写回和 1 次运算结果。LATENCY 模式每类另加 9 次。

- 写 FP 寄存器的各类运算，两种模式的计数都与此完全一致。
- FEQ/FLT/FLE、FCLASS、FMV.X.W 和 FCVT.W[U] 的计数偏少，例如 FEQ 的 7,597,153 组在 LATENCY 模式少 2,568,018 次。

testbench 用多条 `checked <= checked + 1` 非阻塞赋值计数，同一拍有两次检查时只加 1。这些运算的整数结果可能与 FP 写回同拍检查，所以会少计。比较语句与计数无关，每次都会执行，出错就立即停止，因此不影响结论。计数已改为按同一拍的检查次数累加（2aa30091 已包含）。smoke 共有 52,174 组，应检查 STRESS 208,696 次、LATENCY 208,705 次。第 10 轮用 2aa30091 实测，两个数完全一致；commits、cycles、flushes、conflicts 和 waits 与第 9 轮相同，说明只改了计数。full 没有用修复后的计数重跑。

## 复现

- `python3 verif/unit/cpu2_fpu/run.py smoke`
- `python3 verif/unit/cpu2_fpu/run.py full`
