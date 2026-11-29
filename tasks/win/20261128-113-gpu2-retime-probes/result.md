# 卡 113 结果

三组均完成布局布线和时序分析。Setup 满足 220 MHz，FP32 与 SFU 的建立裕量分别为 −0.284 ns 和 −0.339 ns。

| 项 | 值 |
|---|---|
| 测试提交 | `3a2d347ec14bb8701790694c896668edd21e014f` |
| 工具 | PDS 2022.2-SP6.1 build 138931，ADS 综合 |
| 器件及约束 | Logos2 PG2L200H-6 FBB676，单时钟 4.545 ns（PDS 220.022 MHz） |
| 工程 | 卡 112 的 FP32、SFU、Setup 三个 PDS 入口，复用 IP 和 ROM 初始化 |
| P&R 设置 | 三组均为默认策略 0，实际命令 `pnr` |

## 布线后汇总

Slow Corner，裕量单位 ns，Fmax 为 PDS 估算。资源取布线后层次合计，control set 取 ADS 综合。

| 工程 | WNS / TNS | WHS / THS | Fmax MHz | LUT / FF | DRM / APM / 分布式 RAM / I/O | CLMA / CLMS | Control sets | P&R 墙钟 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| [fp32](artifacts/fp32) | -0.284 / -1.529 | 0.116 / 0.000 | 207.0822 | 8,291 / 6,968 | 0 / 8 / 160 / 34 | 2043 / 770 | 84 | 0h:2m:23s |
| [sfu](artifacts/sfu) | -0.339 / -7.678 | 0.144 / 0.000 | 204.7502 | 4,939 / 5,113 | 15 / 4 / 60 / 34 | 1417 / 438 | 53 | 0h:1m:51s |
| [setup](artifacts/setup) | 0.542 / 0.000 | 0.182 / 0.000 | 249.8126 | 1,428 / 1,587 | 0 / 6 / 0 / 4 | 449 / 113 | 6 | 0h:0m:59s |

## 对比卡 112

同器件、同 4.545 ns 约束、默认 P&R 策略。资源差值为卡 113 减卡 112。

| 工程 | WNS ns | WNS 改善 ns | Fmax MHz | Fmax 增量 MHz | ΔLUT | ΔFF | ΔDRM / APM / 分布式 RAM | ΔCLMA / CLMS | ΔControl set |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| fp32 | -4.078 → -0.284 | +3.794 | 115.97 → 207.08 | +91.11 | +50 | +1,923 | +0 / +0 / +80 | -3 / +38 | +1 |
| sfu | -2.712 → -0.339 | +2.373 | 137.80 → 204.75 | +66.95 | +393 | +1,251 | +0 / +0 / +0 | +180 / +95 | +11 |
| setup | -4.188 → +0.542 | +4.730 | 114.51 → 249.81 | +135.30 | +91 | +225 | +0 / +0 / +0 | +63 / +17 | +1 |

FP32 返回队列改用双 bank，相同的 16×32 IP 实例总数从 5 增至 10，布线后分布式 RAM 从 80 增至 160。SFU 的 DRM 数仍为 15；Setup 的 APM 数仍为 6。

[卡 112 报告](https://github.com/zc100116/EdRV32-Competition-2026/blob/107d2511/tasks/win/20261128-112-gpu2-probes/result.md)

## 最差路径和重点段

- **fp32** 最差为 -0.284 ns，18 逻辑级，逻辑 / 布线延迟 2.550 / 1.919 ns。起点 `u_fp32/g_lane[0].u_scalar/s5_product_shift_r[15]/opit_0_srl/CLK`，终点 `u_fp32/g_lane[0].u_scalar/s7_forward_r[55]/opit_0_AQ_perm/CIN`。 [路径明细](artifacts/fp32/setup_top20_detail.txt) · [IP 消息](artifacts/fp32/ip-messages.txt)
- **sfu** 最差为 -0.339 ns，10 逻辑级，逻辑 / 布线延迟 2.286 / 2.345 ns。起点 `u_sfu/g_engine[0].u_arithmetic/u_arithmetic/product_exp_r[2][3]/opit_0_AQ_perm/CLK`，终点 `u_sfu/g_engine[0].u_arithmetic/u_arithmetic/s3_c_shift_r[36]/opit_0/D`。 [路径明细](artifacts/sfu/setup_top20_detail.txt) · [IP 消息](artifacts/sfu/ip-messages.txt)
- **setup** 最差为 +0.542 ns，3 逻辑级，逻辑 / 布线延迟 1.091 / 2.686 ns。起点 `u_probe/u_normalize/s2_magnitude_r[81]/opit_0_AQQ_perm/CLK`，终点 `u_probe/u_normalize/truncated_r[1]/opit_0_L6Q_perm/I5`。 [路径明细](artifacts/setup/setup_top20_detail.txt) · [IP 消息](artifacts/setup/ip-messages.txt)

| 工程 | 重点段 | Slow Corner setup 裕量 ns |
|---|---|---:|
| fp32 | FMA 高位移位与正反向加法，E7 结果 | -0.284 |
| fp32 | DP E1 输入比较与拆分 | +0.081 |
| fp32 | DP E2 对齐和加减 | +0.208 |
| fp32 | DP E3 前导零与粗规格化 | +0.329 |
| fp32 | DP E4 低位移与舍入，写队列或结果寄存器 | +0.126 |
| fp32 | APM 原语间级联 | +2.733 |
| sfu | DRM 读出到字段／结果捕获 | +0.528 |
| sfu | 捕获寄存器到操作数选择与前导零 | +0.042 |
| sfu | 输入前端的前导零与指数拆分 | +0.777 |
| sfu | APM 原语间级联 | +2.733 |
| setup | N48 第 1 拍，取绝对值 | +1.048 |
| setup | N48 第 2 拍，前导零 | +0.770 |
| setup | N48 第 3 拍，移位 | +0.542 |
| setup | N48 第 4 拍，舍入 | +0.856 |
| setup | APM 原语间级联 | +2.734 |

重点段按实际映射寄存器起点或终点筛选，参数、原报告和日志随附。每组 200 条 setup 路径均为不同终点，汇总与 GUI 原报告一致。

## 高扇出

统计口径为 Device Map 四表。计数包含 CE 超过 16 的所有报告网和 Other 表中能按名称识别的使能网。SFU 两条超过 16 的 CE 网都是常量网。各组另附前 50 个网络和原始分栏。

| 工程 | 卡 112 >16 使能网 | 卡 113 >16 使能网 | 卡 113 CE 表最大网 / 扇出 |
|---|---:|---:|---|
| fp32 | 0 | 0 | 未列 CE 网 |
| sfu | 2 | 2 | `_$$_GND_$$_` / 30 |
| setup | 0 | 0 | 未列 CE 网 |

## 问题与偏离

- PDS GUI 最终 Compile 实际命令的 include 参数为空。三组均从工程目录读取卡 113 对应的 edrv32_build_mode.vh，Compile 至 Report Timing 已完成。工程配置、原始阶段日志和 APM／DRM／LUTRAM 相关消息均保留在各组附件。
- 本轮使用卡 112 已生成的 IP。流程停在布线后时序报告。
