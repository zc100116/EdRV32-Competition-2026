# CPU v2 FP 程序性能基准（FV17，fpu-spec 7.3）

| 项 | 内容 |
|---|---|
| 提交 | b9aa6941（第 22 轮）；与第 20 轮的 ea23bbc9 逐行相同 |
| 程序 | `tools/cpu/eval/workloads/fp` 的 matrix、vertex、physics、Whetstone；NONE 用软浮点（ilp32），F 用 ilp32f，FD 用 ilp32f（单精度）和 ilp32d（双精度）；GCC 15.2，`-O2 -ffp-contract=fast -fno-math-errno` |
| 命令 | `python3 verif/block/cpu2_core/run.py perf` |
| 条件 | Verilator 核级仿真，无随机延迟，含 L1；RAM 行为模型在同沿同址读写时返回错误数据（cpu-v2-testplan v0.11）；周期从 `start_time` 计到 `stop_time`。40 次运行的校验和都与同一 ELF 在 Spike 上的结果一致 |
| 主机 | 用户提供的仿真主机（环境不记录），2026-12-02 |

用户 2026-12-02 确认以本报告的 40 个周期数作为 fpu-spec 7.3 的基准：之后的修改使任何一次运行比基准慢 1% 以上，必须先经用户确认。

## 周期

### 单精度（24 次）

| 程序 | W1/NONE | W1/F | W1/FD | W2/NONE | W2/F | W2/FD |
|---|---:|---:|---:|---:|---:|---:|
| matrix | 683100 | 39917 | 39917 | 446674 | 39540 | 39540 |
| vertex | 273765 | 17961 | 17961 | 175018 | 16912 | 16912 |
| physics | 1941790 | 128253 | 128253 | 1260841 | 124147 | 124147 |
| Whetstone | 1382809 | 97732 | 97721 | 941103 | 91146 | 91136 |

### 双精度（16 次，F 不运行）

| 程序 | W1/NONE | W1/FD | W2/NONE | W2/FD |
|---|---:|---:|---:|---:|
| matrix | 1106979 | 61395 | 682845 | 60596 |
| vertex | 499839 | 27433 | 319027 | 26347 |
| physics | 3158375 | 195850 | 1863956 | 187651 |
| Whetstone | 2143115 | 138877 | 1388792 | 131897 |

## 与上一次测量比较

与 docs/reports/2026-12-01-perf-cpu2-fp.md（单精度，第 8 轮）和 2026-12-01-perf-cpu2-fd.md（双精度，第 14 轮）相比，只有双精度 Whetstone W2/NONE 1388752 → 1388792、W2/FD 131641 → 131897（+0.19%）不同，来自同址读写修复（cpu-v2-spec v0.19，docs/design/2026-12-02-cpu2-ram-same-address.md）。相关等待、写回冲突等分项见这两份报告。
