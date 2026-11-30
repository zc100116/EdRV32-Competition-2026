# T 包（tile/raster/texture）整包 PDS 探针（卡 120，布线未完成）

| 项 | 内容 |
|---|---|
| 被测 | RTL/探针 896bd33a8 + f2aacb061 + b8b895cd9（Windows HEAD e2aaadf21） |
| 工具 | PDS 2022.2-SP6.1 build 138931，PG2L200H-6 FBB676，clk_i 4.545 ns（220 MHz），pds_shell 后台 |
| 结果分支 | win/20261130-120-gpu2-tile-probe 327274f90（result.md、artifacts/） |

## 时序
- 布局后：`Worst slack is -14423, TNS after placement is -370081397`（-14.4 ns，即 4.545 ns 周期下差约 19 ns）。
- 布线运行约 4.6 h 无新日志（2 min 内 CPU 增 15 s，私有内存 7.4 GB），协调者停止。PDS 只在 PNR 库上出 report_timing（Flow-0013），所以最差路径和明细都未取得。

## 资源（device_map）
| 层次 | LUT | FF | 分布式 RAM | APM | DRM |
|---|---:|---:|---:|---:|---:|
| 整探针 | 127391 | 47306 | 6904 | 88 | 19 |
| u_setup | 94856 | 21371 | 4392 | 24 | 0 |
| u_setup/u_setup_math（含子层） | 87619 | 16128 | 3776 | 24 | 0 |
| ├ 其自身（扣除 19 个直接子层） | 65414 | — | — | — | — |
| ├ u_issue | 12013 | 3374 | 0 | 0 | 0 |
| └ u_banks | 3680 | 7360 | 3680 | 0 | 0 |
| u_draw | 29171 | 21573 | 2268 | 64 | 17 |
| ├ u_sampler（其中 u_cache 6575 LUT） | 10070 | 6429 | 1454 | 56 | 16 |
| ├ u_perspective | 5355 | 5399 | 199 | 8 | 1 |
| ├ u_quantize | 5222 | 2152 | 0 | 0 | 0 |
| ├ u_interpolate | 2645 | 3345 | 0 | 0 | 0 |
| └ u_raster | 801 | 502 | 0 | 0 | 0 |
| u_vertices / u_frontend / u_fragments | 2474 / 288 / 160 | 1519 / 1067 / 296 | — | 0 | 2 / 0 / 0 |

- 控制集 996；CLM 未取得。综合仍有 26 条 `Packing ... into one dual port dpram`，全部在 `u_setup_math/u_issue`；DRC-0006 已不出现。
- 各阶段用时：IP 50 s、compile 171 s、synthesize 817 s、map 78 s、pnr 约 16528 s（停止）。

## 与预期对比
setup 一项就用了 94.9k LUT；整 GPU 架构估算约 54k LUT（docs/design/2026-11-27-gpu-v2-architecture.md）。超出主要来自 u_setup_math 自身那 65.4k LUT，原因待 G-RT 定位。

## 第 2 轮（165 MHz，RTL 868b010ef）
| 项 | 内容 |
|---|---|
| 被测 | setup B① 固定流水、量化窄窗口、cache 全局两 line 查重；任务卡 96dfe5cb4；约束 6.061 ns |
| 结果 | 分支 win/20261130-120-gpu2-tile-probe-r2 48150e200；工程 G:/orca/p120/EdRV32-FPGA/gpu2_tile |

- 时序：已布通，WNS -2.547 ns，估算 116.17 MHz（布局后 -1.810 ns）。前 200 条起点全部是 `u_draw/u_sampler/u_cache/tag_mask_r[2]`，终点为 slot*/tap* 的 state 寄存器，16 级。
- 资源（map）：LUT 40013，FF 33596，APM 94，DRM 24.5，分布式 RAM 3031，CLMA/CLMS 11154/3741，控制集 714；u_tile 39868/32124。
- IP 实例：setup92 0、sdp72 7、p18 1、16x32 113、32x32 3、64x32 32、256x2 1、256x20 8、tile_data 18。

| 层次 | LUT | FF | APM | DRM | 第 1 轮 LUT | Yosys 估算 LUT |
|---|---:|---:|---:|---:|---:|---:|
| setup | 7905 | 7666 | 30 | 5.5 | 94856 | 12529 |
| └ plane | 6178 | 5631 | 24 | 0 | — | 9596 |
| draw | 28777 | 21570 | 64 | 17 | 29171 | 42472 |
| ├ sampler（cache 7060） | 10553 | 6445 | 56 | 16 | 10070 | 13462 |
| ├ perspective | 5367 | 5399 | 8 | 1 | 5355 | 7570 |
| ├ quantize | 4308 | 2137 | 0 | 0 | 5222 | 6748 |
| ├ interpolate | 2708 | 3345 | 0 | 0 | 2645 | 5584 |
| ├ offset / retirement / relocate / raster | 1855 / 1577 / 869 / 760 | 937 / 1097 / 806 / 502 | 0 | 0 | — | — |
| vertices / frontend / fragments | 2450 / 286 / 160 | 1517 / 1067 / 296 | 0 | 2 / 0 / 0 | 2474 / 288 / 160 | 3506 / 568 / 186 |

- 用时：IP 51 s、compile 29 s、synth 167 s、map 34 s、pnr 658 s、timing 50 s。
