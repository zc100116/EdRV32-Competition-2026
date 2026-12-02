# CPU v3 三发射第一版：性能、资源和时序（2026-12-02）

| 项 | 内容 |
|---|---|
| RTL | `zc100116/cpu3-dev` 8a1103e6（规格 v0.7）；PDS 卡 146 用 86fbdcb9（RTL 相同） |
| 仿真 | 第 15 轮，Verilator（仿真主机），`tools/cpu/run_cpu3_core.py`、`run_cpu3_spike.py`、`run_cpu23_kernels.py` |
| PDS | 2022.2-SP6.1，PG2L200H-6 FBB676，独立探针顶层，约束 165 MHz（6.061 ns），默认种子 |
| 原始数据 | 仿真主机结果在 worker 报告（/tmp/w3-sim15-report.txt，本机，不入库）；PDS 产物在 `origin/win/20261202-146-cpu3-3wide-probe` 的 `tasks/win/20261202-146-cpu3-3wide-probe/artifacts/` |

## 1. 正确性
87 个程序两种停顿模式 174 次全部通过；与 Spike 比对 163 个程序 326 次、367300 条提交全部一致；W2/W3 对比 28 次仿真全部通过。第 14 轮的两处错误（load 寄存器 bank 映射）见 `docs/debug/2026-12-02-cpu3-3wide-bringup.md`。

## 2. 性能（周期，第 15 轮）
CoreMark 10 次迭代 1355547 拍、2425399 条，7.377 CoreMark/MHz（二发射 6.376，W2 6.013）。

同频相对 W2（W2 周期 / W3 周期，MEM_LAT 0）：hash 1.790、copy 1.478、CoreMark 1.227、lz 1.117、interp 0.991、tree 0.827、qsort 0.804。MEM_LAT 40：hash 1.555、lz 1.249、CoreMark 1.222、copy 1.191、interp 0.991、tree 0.912、qsort 0.835。

## 3. 时序和资源（卡 146）

| 项 | 卡 143（二发射 w3a） | 卡 146（三发射） |
|---|---:|---:|
| WNS / TNS | −0.196 / — | −2.391 / −6261.227 ns，7445 个违例端点 |
| 估算频率 | 159.82 MHz | 118.32 MHz |
| u_core LUT / FF | 13134 / 7035 | 18686 / 8289 |
| DRM / APM | 27.5 / 4 | 30.5 / 4 |
| CLMA / CLMS 占用 | — | 18% / 19% |

按模块 LUT/FF（卡 143 → 卡 146）：align 561/393 → 1294/617，exec 2760/1196 → 3278/1362，fetch 1622/972 → 1765/1047，icache 76/131 → 140/256，iq 2246/1119 → 4378/1603，lsu 1924/1321 → 1919/1321，prf 385 → 1048，rename 1730/573 → 2778/739，rob 290/109 → 531/121；csr、dcache、cache_ctrl 不变。

最差 200 条（−2.391 至 −1.863）里 198 条在整数队列：
- `g_int.unit_r`/`req_r` → 年龄选择 → 广播寄存器号（扇出 46）→ 源比较 → `req_r`/`wait_r`/`mark_o`：−2.391，8～10 级，布线占 72%～77%；
- DP 写入时与本拍广播比较 → 按 bank 选源 → 新项的 `req_r`：−2.253，10 级；
- `g_mem.valid_r` → 访存 bank 选择 → `dp_ready` → 重命名接收 → `g_map.map_r` CE：−2.389，9 级。

另两条：D$ 数据 → `u_exec/ex1_a_r`（load M2 旁路）−1.896，6 级；`u_lsu/m2_fwd_idx_r` → `u_exec/ex2_b_r` −1.877，8 级。

## 4. 与 W2 对比
CoreMark × MHz：W3 三发射 7.377 × 118.3 = 873；W2 6.013 × 165.7 = 996（卡 130）；二发射 W3 6.376 × 159.8 = 1019。要与 W2 持平需约 135 MHz，150 MHz 时为 W2 的 1.11 倍。LUT：W2 8732，W3 三发射 18686（2.14 倍）。
