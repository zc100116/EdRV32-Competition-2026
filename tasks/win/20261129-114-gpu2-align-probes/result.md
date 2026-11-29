# 卡 114 结果

两组均完成布局布线和时序分析。FP32 与 SFU 的 Slow Corner WNS 分别为 −0.169 ns 和 −0.118 ns，均比卡 113 改善，仍有 setup 违例。FP32 全局最差路径落在 DP 配对加法器第 1 级，标量 E8 最差为 −0.158 ns。SFU 全局最差路径落在标量 E8。

| 项 | 内容 |
|---|---|
| 实测分支 / 源码 HEAD | `win/20261129-114-gpu2-align-probes` / `1a0332887640bff50ba5f5fd27912dec6266853c` |
| RTL 修复 | `0abdc0aff`，FP32 标量的移位和 sticky 位处理，任务卡 GP-C3 |
| PDS / 器件 | 2022.2-SP6.1 build 138931，ADS，PG2L200H-6 FBB676 |
| 约束 | 单时钟 4.545 ns，PDS 请求频率 220.0220 MHz，默认 P&R strategy 0 |
| A 工程 | `G:/codex_project/EdRV32-FPGA/gpu2_probe_fp32/gpu2_probe_fp32.pds` |
| B 工程 | `G:/codex_project/EdRV32-FPGA/gpu2_probe_sfu/gpu2_probe_sfu.pds` |
| 实际 scalar 源码 | 两组均为 `G:/codex_project/edrv32-card113/rtl/gpu2/edrv32_gpu2_fp32_scalar.v` |
| 实际头文件 | 各工程根目录的 `edrv32_build_mode.vh`，内容与源码 HEAD 相同，宏为 `FPGA_MODE` |

## 布线后汇总

裕量单位 ns。资源取布线后层次合计，control set 取 ADS。各组附件包含原始时序、逐域汇总、资源层次、高扇出、分段路径与阶段日志。

| 工程 | WNS | TNS | WHS | Fmax MHz | LUT | FF | DRM | APM | 分布式 RAM | CLMA | CLMS | control set |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| fp32 | -0.169 | -0.960 | 0.104 | 212.1341 | 8353 | 7209 | 0 | 8 | 160 | 2173 | 647 | 88 |
| sfu | -0.118 | -0.563 | 0.142 | 214.4542 | 5008 | 5242 | 15 | 4 | 60 | 1355 | 391 | 53 |

A 布通 12,737/12,737 条网，P&R 2 分 32 秒。B 布通 8,441/8,441 条网，P&R 2 分 23 秒。两组 Slow Corner THS 均为 0。

[A 组附件](artifacts/fp32) · [B 组附件](artifacts/sfu)

## 对比卡 113

同器件、同约束和 P&R 默认策略。差值为卡 114 减卡 113。

| 工程 | WNS ns | WNS 改善 ns | Fmax MHz | ΔLUT | ΔFF | ΔDRM / APM / 分布式 RAM | ΔCLMA / CLMS | Δcontrol set |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| fp32 | -0.284 → -0.169 | +0.115 | 207.0822 → 212.1341 | +62 | +241 | +0 / +0 / +0 | +130 / -123 | +4 |
| sfu | -0.339 → -0.118 | +0.221 | 204.7502 → 214.4542 | +69 | +129 | +0 / +0 / +0 | -62 / -47 | +0 |

[卡 113 基线报告](https://github.com/zc100116/EdRV32-Competition-2026/blob/d225a632/tasks/win/20261128-113-gpu2-retime-probes/result.md)

## 各段最差路径

以下为分别筛选后的最差值。每段最差 3 条和逐级原文在 segments.txt，保留实际映射寄存器和筛选 Tcl。

| 工程 | 段 | 最差裕量 ns | 逻辑级 | 逻辑 / 布线 ns |
|---|---|---:|---:|---:|
| fp32 | E2 | +3.262 | 2 | 0.597 / 0.443 |
| fp32 | E3 C 移位 | +0.566 | 3 | 0.975 / 2.522 |
| fp32 | E3 乘积移位量 | +0.877 | 4 | 0.833 / 2.432 |
| fp32 | E3 基指数 | +0.435 | 4 | 0.967 / 2.805 |
| fp32 | E5 掩码 | +2.323 | 0 | 0.213 / 1.520 |
| fp32 | E6 粘滞位，APM 输出起点 | +0.735 | 2 | 0.593 / 2.856 |
| fp32 | E6 部分乘积 | +0.681 | 1 | 0.550 / 2.954 |
| fp32 | E7 正向，粘滞位起点 | +1.010 | 15 | 1.813 / 1.467 |
| fp32 | E7 反向，粘滞位起点 | +1.393 | 14 | 1.761 / 1.136 |
| fp32 | E7 正向，移位网络起点 | +0.217 | 15 | 1.955 / 2.117 |
| fp32 | E7 反向，移位网络起点 | +0.377 | 16 | 2.149 / 1.818 |
| fp32 | E8 | -0.158 | 6 | 1.487 / 2.769 |
| fp32 | E10 | +0.043 | 10 | 1.463 / 2.744 |
| sfu | E2 | +3.193 | 2 | 0.696 / 0.417 |
| sfu | E3 C 移位 | +0.384 | 4 | 1.080 / 2.812 |
| sfu | E3 乘积移位量 | +0.650 | 4 | 1.022 / 2.520 |
| sfu | E3 基指数 | 未取得 | — | — |
| sfu | E5 掩码 | +2.856 | 0 | 0.213 / 1.249 |
| sfu | E6 粘滞位，APM 输出起点 | +0.924 | 3 | 0.816 / 2.521 |
| sfu | E6 部分乘积 | +1.064 | 1 | 0.769 / 2.288 |
| sfu | E7 正向，粘滞位起点 | +0.384 | 15 | 1.974 / 1.966 |
| sfu | E7 反向，粘滞位起点 | +1.163 | 14 | 1.769 / 1.388 |
| sfu | E7 正向，移位网络起点 | +0.214 | 16 | 2.012 / 2.047 |
| sfu | E7 反向，移位网络起点 | +0.243 | 15 | 2.106 / 1.974 |
| sfu | E8 | -0.118 | 6 | 1.526 / 2.868 |
| sfu | E10 | +0.193 | 9 | 1.732 / 2.231 |

- fp32 最差 -0.169 ns，8 逻辑级，逻辑 / 布线延迟 1.949 / 2.505 ns。起点 `u_fp32/g_lane[2].u_scalar/product_o[4]/opit_0_L6QL5Q_perm/CLK`，终点 `u_fp32/u_pair23/s1_shift_r[10]/opit_0/D`。
- sfu 最差 -0.118 ns，6 逻辑级，逻辑 / 布线延迟 1.526 / 2.868 ns。起点 `u_sfu/g_engine[0].u_arithmetic/u_arithmetic/s7_reverse_r[55]/opit_0_AQ_perm/CLK`，终点 `u_sfu/g_engine[0].u_arithmetic/u_arithmetic/s8_shift_r[14]/opit_0/D`。

[FP32 分段路径](artifacts/fp32/segments.txt) · [SFU 分段路径](artifacts/sfu/segments.txt)

## 负裕量路径分类

以不同终点的最差路径计数，与原始报告 setup 失败端点数一致。

### fp32

| 起点寄存器 | 终点寄存器 | 条数 | 最差裕量 ns |
|---|---|---:|---:|
| u_fp32/g_lane[*].u_scalar/product_o[*] | u_fp32/u_pair01/s1_shift_r[*] | 2 | -0.006 |
| u_fp32/g_lane[*].u_scalar/product_o[*] | u_fp32/u_pair23/s1_shift_r[*] | 2 | -0.169 |
| u_fp32/g_lane[*].u_scalar/s7_forward_r[*] | u_fp32/g_lane[*].u_scalar/s8_shift_r[*] | 7 | -0.108 |
| u_fp32/g_lane[*].u_scalar/s7_reverse_r[*] | u_fp32/g_lane[*].u_scalar/s8_shift_r[*] | 2 | -0.158 |

### sfu

| 起点寄存器 | 终点寄存器 | 条数 | 最差裕量 ns |
|---|---|---:|---:|
| u_sfu/g_engine[*].u_arithmetic/u_arithmetic/s7_reverse_r[*] | u_sfu/g_engine[*].u_arithmetic/u_arithmetic/s8_shift_r[*] | 10 | -0.118 |

## 高扇出

与卡 113 相同口径，CE 表超过 16 的全部网及 Other 表能按名称识别的使能网。两组分别仍为 0 和 2，SFU 的两条均为电源常量网。

| 工程 | >16 使能网计数 | CE 表 >16 的网和扇出 |
|---|---:|---|
| fp32 | 0 | CE 表无报告网 |
| sfu | 2 | `_$$_GND_$$_` 30、`_$$_VCC_$$_` 28 |

[FP32 原表与前 50](artifacts/fp32/high_fanout.txt) · [SFU 原表与前 50](artifacts/sfu/high_fanout.txt)

## 问题与偏离

- SFU 的 base_exp_r[3] 在综合网表中存在，在布线网表中未找到。按该名称筛选时 PDS 返回全局路径，报告已排除。另附 base_exp_r[4] 的路径供核对，二者对应关系未确认。
- PDS 对 fold_o 和 rst_n_i 报未约束 I/O 警告，沿用任务卡的探针约束。同域寄存器路径按 4.545 ns 分析。
- 扩展时序导出在本轮布线数据库副本上执行。各组 200 个不同 setup 端点、20 条 setup 明细及快慢角各 20 条 hold 已导出，汇总与 GUI 原始报告一致。
- 原始日志和报告在各组 raw 目录。本地完整数据库和扩展报告位于 `G:/codex_project/edrv32-card113/build/card114-reports`。
