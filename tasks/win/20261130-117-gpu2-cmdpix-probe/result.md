# 卡 117 第二轮结果
- HEAD：`68fde9c30c0bf33de807ce7c50531eb4e44129b8`；被测 RTL 基线 `12582c2f6`。
- 工具：PDS 2022.2-SP6.1 build 138931；PG2L200H-6 FBB676；clk_i 4.545 ns；默认 C/D=16/16；未生成位流、未上板。
- 命令：`pds_shell.exe -file run_cmdpix.tcl -work_dir G:/orca/EdRV32-FPGA/gpu2_cmdpix -project_name gpu2_cmdpix`；由隐藏 PowerShell 后台运行，每行添加本地时间戳。
- IP：沿用第一轮工程 ipcore 内的三种 IDF（最初从 `G:/orca/EdRV32-FPGA/gpu2_pixel/ipcore` 复制），本轮三个 ip_generate 子阶段均成功；核对生成 Verilog 的模块/端口及参数：queue 32×16、pixel32 32×32 均 OUT_REG=0 异步读；tile18 2048×18、OUTPUT_REG=0 同步读一拍、RD_CLK_EN=1、WR_BYTE_EN=0、无初始化。tile18 WRITE_MODE=NORMAL_WRITE 为库固定行为，与卡116相同。
- 设计实例：tile18 5、queue 3、pixel32 13；APM 为 GTP_APM_E2 原语 28 个；实现资源中的 RAM 可能按有效位优化。
## 时序
- 布通：是，iteration 40 未布通 0、overused 0；report_timing 成功。220 MHz 约束未满足。
- Slow：WNS -0.402 ns；TNS -1.792 ns；WHS 0.137 ns；THS 0.000 ns。
- Fast：WNS 1.680 ns；TNS 0.000 ns；WHS 0.100 ns；THS 0.000 ns。
- 原生 Estimated Frequency：202.1427 MHz（Estimated Period 4.9470 ns）。
- 最差5条 setup：

| 起点 → 终点 | Slack(ns) | 逻辑级数 |
|---|---:|---:|
| `u_cmdpix/u_backend/u_path/u_color/g_env_metadata[3].u_ram/u_ip/u_ipm_distributed_sdpram_ip_lutram_gpu2_pixel32/mem_doreg[27]/opit_0_32X2DL6QL5Q/CLK` → `u_cmdpix/u_backend/u_path/u_color/g_lane[1].u_env/g_channel[2].base_input_r[8]/opit_0_L6Q_perm/I5` | -0.402 | 7 |
| `u_cmdpix/u_backend/u_path/u_color/g_env_metadata[3].u_ram/u_ip/u_ipm_distributed_sdpram_ip_lutram_gpu2_pixel32/mem_doreg[27]/opit_0_32X2DL6QL5Q/CLK` → `u_cmdpix/u_backend/u_path/u_color/g_lane[1].u_env/g_channel[2].base_input_r[7]/opit_0_L6Q_perm/I5` | -0.353 | 8 |
| `u_cmdpix/u_backend/u_stream/tex0_head_r[56]/opit_0_L6Q_perm/CLK` → `u_cmdpix/u_backend/u_path/u_color/g_lane[1].u_env/g_channel[3].base_input_r[8]/opit_0_L5Q_perm/I1` | -0.194 | 7 |
| `u_cmdpix/u_backend/u_path/u_color/g_env_metadata[3].u_ram/u_ip/u_ipm_distributed_sdpram_ip_lutram_gpu2_pixel32/mem_doreg[27]/opit_0_32X2DL6QL5Q/CLK` → `u_cmdpix/u_backend/u_path/u_color/g_lane[1].u_env/g_channel[2].base_input_r[5]/opit_0_L6Q_perm/I5` | -0.146 | 7 |
| `u_cmdpix/u_backend/u_path/u_color/g_env_metadata[3].u_ram/u_ip/u_ipm_distributed_sdpram_ip_lutram_gpu2_pixel32/mem_doreg[27]/opit_0_32X2DL6QL5Q/CLK` → `u_cmdpix/u_backend/u_path/u_color/g_lane[1].u_env/g_channel[2].base_w_8.fsub_8/gateop_perm/I1` | -0.120 | 6 |

- 前200条按起点模块归类：`u_cmdpix/u_backend/u_path` 62；`u_cmdpix/u_backend/u_stream` 5；`u_cmdpix/u_backend/clear_pair_r[7]` 2；`u_cmdpix/u_regs/apb_address_r[11]` 50；`u_cmdpix/u_bus/response_head_r` 69；`u_cmdpix/u_backend/unused_target_r[169]` 4；`u_cmdpix/u_backend/tile_y_r[4]` 2；`u_cmdpix/u_backend/stencil_reference_r[6]` 2；`u_cmdpix/u_backend/stencil_read_mask_r[1]` 1；`tlist_rdata_observed_r[76]/opit_0/CLK` 1；`u_cmdpix/u_control/queue_head_r[1]` 1；`u_cmdpix/u_backend/unused_pixel0_r[231]` 1。
- setup 从原生 Slow/Fast 各200条候选按裕量取最差200；setup detail 和 hold 同样取最差20。
## 资源
- 原生 map 总计：LUT 8446；FF 11436；APM 28；DRM 5；分布式 RAM 223；IO 5；PLL 0。
- P&R：CLMA 3033/30075（11%）；CLMS 935/9875（10%）；综合控制集119。
- 下表为原生 P&R 层次汇总，父模块包含子模块，不重复求和。

| 模块 | LUT | FF | 分布式 RAM | APM | DRM |
|---|---:|---:|---:|---:|---:|
| edrv32_fpga_probe_gpu2_cmdpix_top | 8446 | 11436 | 223 | 28 | 5 |
| + u_cmdpix | 7658 | 8693 | 223 | 28 | 5 |
| + u_backend | 6121 | 5959 | 221 | 28 | 5 |
| + u_dma | 1269 | 802 | 40 | 0 | 0 |
| + g_origin[0].u_address | 73 | 62 | 0 | 0 | 0 |
| + g_origin[1].u_address | 68 | 53 | 0 | 0 | 0 |
| + g_origin[2].u_address | 70 | 62 | 0 | 0 | 0 |
| + u_row | 40 | 0 | 40 | 0 | 0 |
| + u_path | 4280 | 3942 | 181 | 28 | 5 |
| + u_buffer | 0 | 0 | 0 | 0 | 5 |
| + u_color | 2901 | 2494 | 85 | 16 | 0 |
| + u_rmw | 1283 | 1448 | 96 | 12 | 0 |
| + u_stream | 290 | 566 | 0 | 0 | 0 |
| + u_bus | 471 | 1391 | 0 | 0 | 0 |
| + u_bus_reset | 0 | 1 | 0 | 0 | 0 |
| + u_cmd_reset | 0 | 1 | 0 | 0 | 0 |
| + u_control | 223 | 570 | 2 | 0 | 0 |
| + u_pixel_reset | 0 | 1 | 0 | 0 | 0 |
| + u_regs | 843 | 770 | 0 | 0 | 0 |
- 顶层激励/观察逻辑：LUT 788、FF 2743（顶层总计减 u_cmdpix 层次总计）；顶层折叠和激励逻辑位于探针顶层，无独立模块行。
- 命令 DMA/译码、双槽/调度位于 u_control；目标 DMA 为 u_backend/u_dma；读写 DMA/AXI 仲裁位于 u_bus。未独立保留的内部功能细分 LUT/FF：未取得；原生完整层次见 resource_hier.txt。
## 各阶段用时
- 下列为日志时间戳差；本地时间为 UTC+08:00。

| 阶段 | 秒 |
|---|---:|
| project | 0.000 |
| ip:ip_ram_gpu2_queue | 5.000 |
| ip:ip_ram_gpu2_tile18 | 6.000 |
| ip:ip_lutram_gpu2_pixel32 | 5.000 |
| ip_generate | 16.000 |
| compile | 6.000 |
| synthesize | 31.000 |
| dev_map | 13.000 |
| pnr | 143.000 |
| report_timing | 21.000 |
## 问题与偏离
- 首个 EDRV32_STAGE 前已知预解析问题照录：
  - `[2026-11-30 04:16:27] E: Flow-0048: The format of file {G:/orca/EdRV32-FPGA/gpu2_cmdpix/ipcore/ip_ram_gpu2_queue/ip_ram_gpu2_queue.idf} is not supported.`
  - `[2026-11-30 04:16:27] E: `
  - `[2026-11-30 04:16:27] E: Flow-0163: Failed to parse file "G:/orca/EdRV32-FPGA/gpu2_cmdpix/run_cmdpix.tcl" at line 4. Check if the command options or arguments are valid.`
- 此后无 E: 错误。原生有 fold_o/rst_n_i 无时序约束、I/O 未指定引脚等警告，未改 RTL、约束、IP 说明或仓库脚本。
- 提取脚本从卡115结果分支复制，仅替换工程/top/产物/日志路径；为匹配原提取器的时间戳格式，临时日志副本转为 ISO8601+08:00。
- 清理：删除 extract.py、report.py、run_extract.log、summarize.py、compare.py；保留工程目录、ipcore、驱动 run_cmdpix.tcl/launch.ps1 及原生工程报告和日志。仓库原有未跟踪视频 QQ20261129-192115.mp4 未动；提交推送后切回 main。
## 本地路径
- 工程：`G:/orca/EdRV32-FPGA/gpu2_cmdpix/`；工程文件 `gpu2_cmdpix.pds`；驱动 `run_cmdpix.tcl`/`launch.ps1`；完整日志 `run_cmdpix.log`。
- 原生报告：`G:/orca/EdRV32-FPGA/gpu2_cmdpix/report_timing/edrv32_fpga_probe_gpu2_cmdpix_top.rtr`。
- 原生报告：`G:/orca/EdRV32-FPGA/gpu2_cmdpix/device_map/edrv32_fpga_probe_gpu2_cmdpix_top.dmr`。
- 原生报告：`G:/orca/EdRV32-FPGA/gpu2_cmdpix/place_route/edrv32_fpga_probe_gpu2_cmdpix_top.prr`。
- 控制集：`G:/orca/EdRV32-FPGA/gpu2_cmdpix/synthesize/edrv32_fpga_probe_gpu2_cmdpix_top_controlsets.txt`。

## Round 1 / Round 2 comparison

| Metric | Round 1 | Round 2 |
|---|---:|---:|
| WNS ns | -0.836 | -0.402 |
| Estimated MHz | 185.8391 | 202.1427 |
| Worst path levels | 7 | 7 |

Top 200 setup start -> endpoint groups:

| Group | Round 1 | Round 2 |
|---|---:|---:|
| `top -> top` | 0 | 1 |
| `u_cmdpix/u_backend -> u_cmdpix/u_backend` | 14 | 2 |
| `u_cmdpix/u_backend -> u_cmdpix/u_backend/u_dma` | 14 | 6 |
| `u_cmdpix/u_backend -> u_cmdpix/u_backend/u_path/u_color` | 47 | 0 |
| `u_cmdpix/u_backend -> u_cmdpix/u_backend/u_path/u_rmw` | 27 | 4 |
| `u_cmdpix/u_backend/u_dma -> u_cmdpix/u_backend/u_dma` | 20 | 0 |
| `u_cmdpix/u_backend/u_path/u_buffer -> u_cmdpix/u_backend/u_dma` | 0 | 1 |
| `u_cmdpix/u_backend/u_path/u_color -> u_cmdpix/u_backend/u_path/u_color` | 0 | 33 |
| `u_cmdpix/u_backend/u_path/u_rmw -> u_cmdpix/u_backend/u_path/u_buffer` | 5 | 1 |
| `u_cmdpix/u_backend/u_path/u_rmw -> u_cmdpix/u_backend/u_path/u_rmw` | 5 | 7 |
| `u_cmdpix/u_backend/u_path/u_rmw -> u_cmdpix/u_control` | 0 | 20 |
| `u_cmdpix/u_backend/u_stream -> u_cmdpix/u_backend/u_path/u_color` | 45 | 5 |
| `u_cmdpix/u_bus -> u_cmdpix/u_backend` | 16 | 2 |
| `u_cmdpix/u_bus -> u_cmdpix/u_backend/u_stream` | 0 | 1 |
| `u_cmdpix/u_bus -> u_cmdpix/u_control` | 0 | 66 |
| `u_cmdpix/u_control -> u_cmdpix/u_backend` | 1 | 1 |
| `u_cmdpix/u_regs -> u_cmdpix/u_backend` | 0 | 1 |
| `u_cmdpix/u_regs -> u_cmdpix/u_backend/u_dma` | 0 | 2 |
| `u_cmdpix/u_regs -> u_cmdpix/u_backend/u_stream` | 6 | 45 |
| `u_cmdpix/u_regs -> u_cmdpix/u_control` | 0 | 2 |

Module LUT / FF (inclusive):

| Module | Round 1 LUT/FF | Round 2 LUT/FF |
|---|---:|---:|
| `u_cmdpix` | 8028 / 8697 | 7658 / 8693 |
| `u_cmdpix/u_backend` | 6505 / 5963 | 6121 / 5959 |
| `u_cmdpix/u_backend/u_dma` | 1332 / 801 | 1269 / 802 |
| `u_cmdpix/u_backend/u_path` | 4745 / 3942 | 4280 / 3942 |
| `u_cmdpix/u_backend/u_path/u_buffer` | 0 / 0 | 0 / 0 |
| `u_cmdpix/u_backend/u_path/u_color` | 3328 / 2494 | 2901 / 2494 |
| `u_cmdpix/u_backend/u_path/u_rmw` | 1322 / 1448 | 1283 / 1448 |
| `u_cmdpix/u_backend/u_stream` | 66 / 568 | 290 / 566 |
| `u_cmdpix/u_bus` | 473 / 1391 | 471 / 1391 |
| `u_cmdpix/u_bus_reset` | 0 / 1 | 0 / 1 |
| `u_cmdpix/u_cmd_reset` | 0 / 1 | 0 / 1 |
| `u_cmdpix/u_control` | 210 / 570 | 223 / 570 |
| `u_cmdpix/u_pixel_reset` | 0 / 1 | 0 / 1 |
| `u_cmdpix/u_regs` | 840 / 770 | 843 / 770 |
