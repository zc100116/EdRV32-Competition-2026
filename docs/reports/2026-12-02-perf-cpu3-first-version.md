# W3 第一版：性能、时序和资源

| 项 | 内容 |
|---|---|
| 对象 | CPU v3（W3）第一版整核 `edrv32_cpu3_top`，RV32IMC + Zicsr/Zicntr/Zifencei/Zba/Zbb |
| RTL 提交 | 仿真 a35e9bc5b（第 5 轮）；PDS 187727030（卡 141，RTL 与 a35e9bc5b 相同） |
| 工具 | 仿真：Verilator（仿真虚拟机）、Spike；综合布局布线：PDS 2022.2-SP6.1 build 138931 |
| 器件 | PG2L200H-6 FBB676，约束 165 MHz（6.061 ns），默认种子，各一次 |

## 1. 正确性

第 5 轮（`build/coord/w3-sim-5.md`，命令 `tools/cpu/build_cpu3_tests.py --suite isa`、`run_cpu3_core.py`、`run_cpu3_spike.py`）：

- 定向测试和 riscv-tests 共 87 个程序，无等待和 `+STALL_MAX=12` 两种总线各一次，174 次全部通过。
- Spike 逐条比对 163 个程序、326 次、367300 条提交全部一致（含 riscv-arch-test I/M/C/B/Zifencei，跳过需要 Zcb 的 11 个）。

## 2. 性能

CoreMark（`build_cpu3_tests.py --suite coremark`，W2 的编译选项，10 次迭代；`run_cpu3_core.py --no-build --program coremark`）：

| 提交 | CoreMark/MHz | PERF cycles | instructions | IPC |
|---|---:|---:|---:|---:|
| 397c4c91b（时序修改前） | 6.395 | 1563811 | 2425399 | 1.551 |
| a35e9bc5b（第 1 轮时序修改） | 6.382 | — | — | — |

第 4 轮 STATS：mispredict 10436，load_fail 207，icache_miss 569，dcache_miss 131。第 1 轮时序修改中 ROB/store 队列余量提前一拍判断，CoreMark 少 0.2%。

## 3. 时序和资源

| 卡 | RTL | WNS | TNS | 违例端点 | 估算频率 | u_core LUT/FF | DRM/APM |
|---|---|---:|---:|---:|---:|---:|---:|
| 140 | a903f2f6a（第一版） | -0.784 | -194.075 | 1051 | 146.09 MHz | 12610 / 6764 | 27.5 / 4 |
| 141 | 187727030（第 1 轮时序修改） | -0.413 | -24.550 | 254 | 154.46 MHz | 12998 / 6890 | 27.5 / 4 |

卡 141 剩余最差路径：BTB DRM → I$ 数据/tag RAM 地址（-0.413，5 级，下一地址回路：DRM 输出 1.62 ns、tag 比较、taken 扇出、两级下一地址选择、1.26 ns 布线）；Align → CSR `redir_pc_o`（-0.391，已在 b966cf406 改为寄存串行译码，未上 PDS）；发射队列 → 访存队列（-0.269）；执行 → D$ 状态 CE（-0.259）；BTB → `ras_top_r`（-0.221）。

原始数据：`win/20261202-140-cpu3-core-probe`、`win/20261202-141-cpu3-timing-probe` 的 `tasks/win/*/artifacts/w3/`；仿真报告由 worker 汇总，未入库。

## 4. 与 W2 对比

W2 取卡 130 的 `w2_s0`（Zbb 合入，默认种子）：165.70 MHz，u_core 8732 LUT / 5316 FF，DRM 24.5；CoreMark 6.013/MHz（cpu-v2-spec v0.15）。

| | CoreMark/MHz | 频率 | CoreMark × MHz | LUT | FF | DRM |
|---|---:|---:|---:|---:|---:|---:|
| W2 | 6.013 | 165.70 | 996.4 | 8732 | 5316 | 24.5 |
| W3（卡 141） | 6.382 | 154.46 | 985.8 | 12998 | 6890 | 27.5 |
| W3 / W2 | +6.1% | -6.8% | **-1.1%** | +48.9% | +29.6% | +3 |

第一版的 IPC × 频率比 W2 低 1.1%，LUT 多 49%。频率由 BTB → I$ 的下一地址回路限制；W2 的 BTB 在 LUTRAM 中。
