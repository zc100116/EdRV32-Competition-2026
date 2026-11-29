# CPU v2 FP32/FP64 FMA 探针布局布线（卡 111）

两组在 165 MHz 约束下 setup 和 hold 都没有违例：FP32 估算 Fmax 187.0 MHz，FP64 为 178.4 MHz。

- 源码 `2b458cb2a`；结果分支 `win/20261128-111-cpu2-fma-probes`（`a0d40744b`），原始报告在该分支 `tasks/win/20261128-111-cpu2-fma-probes/artifacts/{fma32,fma64}/`。
- 工具：PDS 2022.2-SP6.1 build 138931，ADS 综合，PG2L200H-6 FBB676，默认 P&R（策略 0）；单时钟 6.061 ns；Slow Corner。

| 项 | FP32 | FP64 |
|---|---:|---:|
| WNS / TNS ns | +0.714 / 0 | +0.457 / 0 |
| WHS / THS ns | +0.196 / 0 | +0.141 / 0 |
| Fmax MHz（PDS 估算） | 187.0 | 178.4 |
| LUT / FF | 2548 / 1832 | 5375 / 6589 |
| DRM / APM / 分布式 RAM LUT | 0 / 2 / 0 | 0 / 12 / 0 |
| CLMA / CLMS | 659 / 185 | 1805 / 611 |
| Control set（综合报告） | 119 | 455 |
| 最差 setup 路径逻辑级 | 6 | 7 |
| 最差 setup 逻辑 / 布线延迟 ns | 1.411 / 3.657 | 1.834 / 3.558 |
| APM 最差级联 setup 裕量 ns | +4.254 | +4.222 |

- 最差路径：FP32 `e5_c_r[60] → e6_reverse_count0_r[4]`；FP64 `u_product/u_term11` 的 APM 输出 → `t1_magnitude_r[0]`。
- 已报告的 `advance_copy_r` 最大扇出为 16；CE 表仍有其他网络超过 16，最大为 FP32 104、FP64 200。
- 与上一版本对比（FP32，卡 110 第 3 轮，同约束）：Fmax 179.2 → 187.0 MHz，LUT 3111 → 2548，FF 1097 → 1832。FP64 为首次测量。
- 偏离：初次 Compile 的 include 范围为空，恢复 `rtl/include` 后完成；`clk_i`、`rst_n_i`、`seed_i`、`observe_o` 未绑定 IO 位置。流程止于时序报告，没有生成 bitstream。
- 本报告只覆盖独立探针；APM/RAM 逐拍等价和整核时序没有在本卡测量。
