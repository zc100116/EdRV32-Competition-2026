# GPU v2 命令/像素包（P）整包 PDS 探针（卡 117）

| 项 | 内容 |
|---|---|
| 被测 | `edrv32_gpu2_cmdpix` 214bb27f5（探针顶层 `edrv32_fpga_probe_gpu2_cmdpix_top`，默认 C/D=16/16） |
| 任务卡 / 结果 | `tasks/win/20261130-117-gpu2-cmdpix-probe`（4f506a714）；结果分支 `win/20261130-117-gpu2-cmdpix-probe` 69e7ef80c |
| 工具 / 器件 | PDS 2022.2-SP6.1 build 138931，`pds_shell` 后台；PG2L200H-6 FBB676；clk_i 4.545 ns（220 MHz），不生成比特流 |
| IP | `ip_ram_gpu2_tile18`×5、`ip_ram_gpu2_queue`×3、`ip_lutram_gpu2_pixel32`×13，无界面生成，核对一致；APM 为 GTP_APM_E2 原语 |

## 时序

- 第 36 轮布通。Slow WNS −0.836 ns、TNS −73.988 ns、WHS 0.142 ns；Fast WNS 1.475 ns。估算 185.8 MHz。
- 最差：`u_backend/u_stream/read_r` → `u_path/u_color` lane1 通道 2 `base_input_r[8]`，7 级。
- 前 200 条按起点→终点归类：`u_backend/clear_pair_r` → `u_color`/`u_rmw`/`state_r`（6–7 级）65 条；`u_stream` → `u_color`（6–8 级）45 条；`u_dma` → `u_dma/g_origin.u_address`（6 级）20 条；`u_bus/response_owner_r` → `u_backend/unused_*_r`（4 级）13 条；`u_regs/apb_address_r` → `u_stream/fog_r`（4 级）6 条；`state_r` → `u_color`（8 级）4 条。卡 116 第四轮单独测像素通路时为 217.0 MHz，集成后新的最差路径来自 clear 和片元流接收进入像素通路的控制。

## 资源

- 总计 LUT 8816、FF 11440、APM 28、DRM 5、分布式 RAM 223；CLMA 3033、CLMS 892；控制集 119。

| 模块 | LUT | FF |
|---|---:|---:|
| u_backend | 6505 | 5963 |
| ├ u_dma | 1332 | 801 |
| ├ u_path（u_color 3328/2494、u_rmw 1322/1448、u_buffer 5 DRM） | 4745 | 3942 |
| ├ u_stream | 66 | 568 |
| u_bus | 473 | 1391 |
| u_control | 210 | 570 |
| u_regs | 840 | 770 |
| 顶层激励/观察 | 788 | 2743 |

- 扣除激励后 P 本体约 8028 LUT / 8697 FF / 28 APM / 5 DRM。对接口记录第 3 节 P 分配（command 650/700 + regs 1000/1000 + pixel 4400/4600/27/0 + target 500/650/0/5 + DMA 2800/2100 + unpack 500/900 = 9850/9950，APM 按已批准 32）：总量在额度内。u_path 比卡 116 第四轮单测（u_color 2898）多约 430 LUT（集成后的 clear/流接口合并进 u_color）。
- 各阶段用时（秒）：ip_generate 18、compile 6、synthesize 34、dev_map 13、pnr 156、report_timing 24。
