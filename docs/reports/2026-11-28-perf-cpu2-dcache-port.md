# CPU2 D$ 读口周期评估（M03）

单读口相对 ideal 最多慢 1.968%（CoreMark W2），只能解释该点 RTL 差距的 19.92%；vision/render W2 仅解释 1.09%/0.14%。两 bank/四 bank 将 CoreMark W2 开销降至 1.010%/0.471%，理想双口相对四 bank 再省 7529 拍；W1 升级读口收益≤0.025%，单口争用不是这批 RTL 差距的主要来源。

测量代码：`f92dc9e5585dc52af1e24896a885813b4f486a9c`；Python 3.12.12、xPack GCC 15.2.0/objdump 2.45，仿真主机六进程；目标 PG2L200H，本项只测模型周期。
配置逐项复用 `tools/cpu/run_model_conformance.py:model(directory,width,None)`，输入为 `build/cpu-v2/isa/zba/{coremark,vision,render}`；未改其他默认值。原始结果：`build/m03/dcache-port.jsonl`，日志：`build/m03/run.log`；RTL 参考：`build/be1/results/tables/workloads.csv`；CoreMark no-early 复用 `build/cpu2_ppa_closure/early-replay.jsonl`。

表 1：周期（相对 ideal 的增幅）；ideal 在本配置下对应理想双读口，CM/MHz = 10⁷/周期。

| 负载/宽度 | ideal | single | banked2 | banked4 | no-early |
|---|---:|---:|---:|---:|---:|
| coremark W1 | 2673925 (+0.000%) | 2673925 (+0.000%) | 2673925 (+0.000%) | 2673925 (+0.000%) | 2736452 (+2.338%) |
| coremark W2 | 1599073 (+0.000%) | 1630536 (+1.968%) | 1615222 (+1.010%) | 1606602 (+0.471%) | 1674515 (+4.718%) |
| vision W1 | 2005575 (+0.000%) | 2005575 (+0.000%) | 2005575 (+0.000%) | 2005575 (+0.000%) | 2406542 (+19.993%) |
| vision W2 | 1174627 (+0.000%) | 1177620 (+0.255%) | 1174684 (+0.005%) | 1174684 (+0.005%) | 1187117 (+1.063%) |
| render W1 | 606296 (+0.000%) | 606447 (+0.025%) | 606447 (+0.025%) | 606447 (+0.025%) | 623640 (+2.861%) |
| render W2 | 421068 (+0.000%) | 421268 (+0.047%) | 421169 (+0.024%) | 421208 (+0.033%) | 436016 (+3.550%) |
| CoreMark W1 CM/MHz | 3.73982 | 3.73982 | 3.73982 | 3.73982 | 3.65437 |
| CoreMark W2 CM/MHz | 6.25362 | 6.13295 | 6.19110 | 6.22432 | 5.97188 |

表 2：single 与 RTL 的差距；解释比 = (single−ideal)/(RTL−ideal)。

| 负载/宽度 | RTL | RTL−ideal | single−ideal | RTL−single | 解释比 |
|---|---:|---:|---:|---:|---:|
| coremark W1 | 2674632 | 707 | 0 | 707 | 0.00% |
| coremark W2 | 1757049 | 157976 | 31463 | 126513 | 19.92% |
| vision W1 | 2106684 | 101109 | 0 | 101109 | 0.00% |
| vision W2 | 1448242 | 273615 | 2993 | 270622 | 1.09% |
| render W1 | 694229 | 87933 | 151 | 87782 | 0.17% |
| render W2 | 562736 | 141668 | 200 | 141468 | 0.14% |

表 3：退休测量窗内存活 load 的 early 查询被读口挡住次数；no-early 不发起查询。被挡后按普通 load 延迟执行，W2 同组消费者的配对判断也使用该延迟。

| 负载/宽度 | ideal | single | banked2 | banked4 | no-early |
|---|---:|---:|---:|---:|---:|
| coremark W1 | 0 | 48271 | 11035 | 6555 | 0 |
| coremark W2 | 0 | 103569 | 36689 | 19043 | 0 |
| vision W1 | 0 | 2022 | 789 | 732 | 0 |
| vision W2 | 0 | 322746 | 53269 | 47600 | 0 |
| render W1 | 0 | 1717 | 409 | 283 | 0 |
| render W2 | 0 | 2867 | 849 | 669 | 0 |

限定：① 写访问未计入；参考配置未启用 D$ miss 探针，加入写排空/重填占用和 miss 后会改变读口/bank 收益判断。② bank 模式的 tag 按每读口一份处理，未测面积/时序，会改变 bank 与双口的 PPA 选择。③ 表 3 不含取消查询，不能直接与 RTL 全查询事件 131190 对齐，会改变事件级归因判断。

复现（仿真主机，仓库根目录，PATH 使用上述 xPack 工具）：
```sh
python3.12 tools/cpu/eval/test_pipe_model.py
python3.12 tools/cpu/eval/run_dcache_port.py
```
验收：102 项测试通过；JSONL 共 30 行，六个 ideal 周期与 workloads.csv 的 model_cycles 逐一相等；`python3 -m py_compile tools/cpu/eval/{pipe_model,run_dcache_port,test_pipe_model}.py`、`git diff --check` 通过；未改 RTL。
