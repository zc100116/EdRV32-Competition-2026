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
