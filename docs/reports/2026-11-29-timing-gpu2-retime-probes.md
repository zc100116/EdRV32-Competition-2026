# GPU v2 切拍后算术探针布局布线（卡 113）

220 MHz 约束下，setup 探针满足（估算 249.8 MHz）；FP32 和 SFU 的 setup 裕量为负（估算 207.1、204.8 MHz）。三组均无 hold 违例。

- 源码 `3a2d347ec`；结果分支 `win/20261128-113-gpu2-retime-probes`（`d225a632e`），原始报告在该分支 `tasks/win/20261128-113-gpu2-retime-probes/artifacts/{fp32,sfu,setup}/`。
- 工具：PDS 2022.2-SP6.1 build 138931，ADS 综合，PG2L200H-6 FBB676，默认 P&R（策略 0）；单时钟 4.545 ns；Slow Corner；复用卡 112 的 IP。

| 探针 | WNS / TNS ns | WHS ns | Fmax MHz：卡 112 → 113 | LUT / FF | DRM / APM / 分布式 RAM | CLMA / CLMS | Control set |
|---|---:|---:|---:|---:|---:|---:|---:|
| fp32（vec4+DP） | −0.284 / −1.529 | +0.116 | 116.0 → 207.1 | 8291 / 6968 | 0 / 8 / 160 | 2043 / 770 | 84 |
| sfu | −0.339 / −7.678 | +0.144 | 137.8 → 204.8 | 4939 / 5113 | 15 / 4 / 60 | 1417 / 438 | 53 |
| setup（N48/49×33/60） | +0.542 / 0 | +0.182 | 114.5 → 249.8 | 1428 / 1587 | 0 / 6 / 0 | 449 / 113 | 6 |

与卡 112 相比的资源变化（LUT / FF）：fp32 +50 / +1923，sfu +393 / +1251，setup +91 / +225。fp32 返回队列改为双 bank，分布式 RAM 由 80 增至 160。

## 负裕量路径

统计自各组 `setup_top200.txt`，负裕量终点都在这 200 条以内。

| 寄存器到寄存器 | fp32 条数 / 最差 ns | sfu 条数 / 最差 ns |
|---|---:|---:|
| `product_exp_r → s3_c_shift_r` | 3 / −0.023 | 37 / −0.339 |
| `product_exp_r → product_shift_r` | 0 | 3 / −0.110 |
| `s5_product_shift_r → s7_forward_r` | 6 / −0.284 | 4 / −0.132 |
| `s5_product_shift_r → s7_reverse_r` | 5 / −0.179 | 3 / −0.148 |
| `s6_product_partial_r → s7_forward_r` | 2 / −0.153 | 0 |
| `s7_forward_r → s8_shift_r` | 0 | 10 / −0.128 |
| 其余（`s9_partial_r → result_o` 2 条、`result_capture_r → special_r` 1 条） | 0 | 3 / −0.054 |
| 合计 | 16 | 60 |

表中前六类寄存器名都在两组共用的 `rtl/gpu2/edrv32_gpu2_fp32_scalar.v` 中。`rtl/gpu2` 自 `3a2d347ec` 以来没有改动。

其余重点段的裕量：fp32 DP E1～E4 为 +0.081～+0.329 ns；sfu DRM 读出到捕获 +0.528 ns，操作数选择与前导零 +0.042 ns；setup N48 四拍为 +0.542～+1.048 ns；三组 APM 级联约 +2.73 ns。
偏离：Compile 的 include 参数为空，三组从工程目录读取对应的 `edrv32_build_mode.vh`；流程止于时序报告。
