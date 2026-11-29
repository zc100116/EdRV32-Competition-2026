# GPU v2 两 lane 像素算术 PDS 探针（卡 116）

- 被测：命令/像素包像素算术，RTL 687149b0a（算术 8e10e46ad），探针顶层 `edrv32_fpga_probe_gpu2_pixel_top`，卡提交 c3a9b56f7。
- 工具：PDS 2022.2-SP6.1 build 138931，PG2L200H-6 FBB676，clk_i 4.545 ns（220 MHz），`fpga/scripts/flow_probe_gpu2.tcl` 后台运行。
- 结果分支 `win/20261129-116-gpu2-pixel-probe` 7d5472d34（`tasks/win/20261129-116-gpu2-pixel-probe/result.md` 及 artifacts）；原生报告在 Windows `G:/orca/EdRV32-FPGA/gpu2_pixel/`。

## 时序

| 项 | 值 |
|---|---|
| 布通 | 是（22 轮，未布通 0） |
| Slow WNS/TNS | −0.707 / −23.822 ns |
| WHS/THS | 0.195 / 0 ns |
| 估算频率 | 190.4 MHz |
| 最差路径 | lane0 激励寄存器 → u_blend 源/目的乘积 APM 输入，3 级 LUT |

## 资源

| 范围 | LUT | FF | APM | DRM |
|---|---:|---:|---:|---:|
| 总计（含激励/观察） | 4329 | 3559 | 32 | 0 |
| 每 lane u_env | 1124 / 1158 | 675 | 4 | 0 |
| 每 lane u_fog（含 coverage） | 83 | 149 | 4 | 0 |
| 每 lane u_blend | 709 | 500 | 8 | 0 |
| 每 lane u_tests | 108 | 0 | 0 | 0 |

CLMA 1242、CLMS 381，控制集 38。u_logic 与顶层激励/观察未单列（未取得）。

## 与 Yosys 代理对比

Yosys 裸 LUT4 代理两 lane 合计 7162 LUT4；PDS 实测总计 4329 LUT（含激励/观察），代理约高 1.65 倍。按实测，两 lane 像素算术在 pixel 分配额 4400 LUT 以内，但尚未包含 tile 缓冲和 RMW 排程。

## 备注

- 启动时 Flow-0057/Flow-0163 两行错误出现在第一个阶段之前，与卡 115 同类；随后全部阶段正常完成，日志确认 9 个源文件、顶层正确、APM 32/DRM 0。
- 原生警告 "Loop was found during constant probe."，需在 RTL 中核实不存在组合环。
