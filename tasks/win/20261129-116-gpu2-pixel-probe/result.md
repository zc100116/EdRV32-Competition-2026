# 卡116第四轮结果
- HEAD: `2f7d1742a923834ec1e77095235269dc3b343d31`，包含任务卡 `47ccc70a0`、被测RTL `5b875edc6`。
- PDS 2022.2-SP6.1 build 138931，PG2L200H-6 FBB676，clk_i 4.545 ns；无位流、未上板。
- 命令: `pds_shell.exe -file run_pixel.tcl -work_dir G:/orca/EdRV32-FPGA/gpu2_pixel -project_name gpu2_pixel`；run_pixel.ps1逐行加时间戳。
## 时序
- 第41轮布通，未布通0；220 MHz约束未满足；原生估算频率217.0139 MHz，周期4.6080 ns。
- Slow WNS/TNS/WHS/THS(ns): -0.063 / -0.124 / 0.102 / 0.000
- Fast WNS/TNS/WHS/THS(ns): 1.866 / 0.000 / 0.100 / 0.000

| 最差5条起点 → 终点 | slack(ns) | 级数 |
|---|---:|---:|
| `g_stimulus[7].word_r[27]/opit_0_inv_srl/CLK` → `u_path/u_color/g_lane[1].u_env/g_channel[2].base_input_r[8]/opit_0_L6Q_perm/I0` | -0.063 | 6 |
| `g_stimulus[7].word_r[27]/opit_0_inv_srl/CLK` → `u_path/u_color/g_lane[1].u_env/g_channel[2].base_input_r[6]/opit_0_L6Q_perm/I4` | -0.061 | 5 |
| `u_path/u_color/g_lane[1].g_select[0].profile_r[6]/opit_0/CLK` → `u_path/u_color/g_lane[1].u_env/g_channel[0].base_input_r[8]/opit_0_L6Q_perm/I5` | 0.025 | 7 |
| `g_stimulus[7].word_r[27]/opit_0_inv_srl/CLK` → `u_path/u_color/g_lane[1].u_env/g_channel[2].base_input_r[7]/opit_0_L6Q_perm/I5` | 0.031 | 6 |
| `g_stimulus[0].word_r[8]/opit_0_inv_srl/CLK` → `u_path/u_color/g_lane[0].u_env/g_channel[1].base_input_r[8]/opit_0_L6Q_perm/I5` | 0.037 | 7 |
## 资源
- LUT 4416 (3%) / FF 4887 (2%) / APM 28 (4%) / DRM 5 (2%) / 分布式RAM 181 (1%) / IO 3 (1%)；CLMA 1281 (5%)、CLMS 486 (5%)，控制集48。

| 原生P&R inclusive层次 | LUT | FF | 分布式RAM | APM | DRM |
|---|---:|---:|---:|---:|---:|
| + u_buffer | 0 | 0 | 0 | 0 | 5 |
| + u_color | 2898 | 2495 | 85 | 16 | 0 |
| + g_lane[0].u_env | 789 | 815 | 0 | 4 | 0 |
| + g_lane[0].u_fog | 83 | 150 | 0 | 4 | 0 |
| + g_lane[1].u_env | 784 | 797 | 0 | 4 | 0 |
| + g_lane[1].u_fog | 81 | 72 | 0 | 4 | 0 |
| + u_rmw | 1279 | 1448 | 96 | 12 | 0 |
| + g_lane[0].u_blend | 390 | 310 | 0 | 6 | 0 |
| + g_lane[0].u_tests | 81 | 0 | 0 | 0 | 0 |
| + g_lane[1].u_blend | 384 | 310 | 0 | 6 | 0 |
| + g_lane[1].u_tests | 85 | 0 | 0 | 0 | 0 |
- coverage并入fog；独立coverage/u_logic计数未取得。顶层激励/观察按综合网表直接实例枚举，见resource_hier.txt；P&R独占计数未取得。
## 与第二、三轮对比

| 指标 | 第二轮 | 第三轮 | 第四轮 |
|---|---:|---:|---:|
| WNS(ns) | -1.053 | -1.782 | -0.063 |
| 估算频率MHz | 178.6352 | 158.0528 | 217.0139 |
| 最差路径级数 | 7 | 8 | 6 |
| LUT/FF | 4247/4246 | 4605/4382 | 4416/4887 |
| APM/DRM/分布式RAM | 28/5/181 | 28/5/181 | 28/5/181 |
| u_color LUT/FF | 2779/1854 | 3104/1990 | 2898/2495 |
| lane0 u_env LUT/FF | 1333/674 | 725/688 | 789/815 |
| lane1 u_env LUT/FF | 924/616 | 717/650 | 784/797 |
- round2 u_rmw LUT/FF: 1229/1448；第四轮1279/1448。
- round3 u_rmw LUT/FF: 1261/1448；第四轮1279/1448。
- 第三轮最差是顶层env1_mode_r经跨lane选择/减法至lane1 env APM X[6]、8级；本轮为顶层g_stimulus[7].word_r[27]至lane1 env channel2 base_input_r[8]、6级。
- 前200条按起点模块归类（起点最后一个 / 前的完整层次；无 / 归顶层）：

| 起点模块 | 第二轮 | 第三轮 | 第四轮 |
|---|---:|---:|---:|
| `env0_enable_r` | 4 | 49 | 5 |
| `env1_base_format_r[1]` | 0 | 0 | 6 |
| `env1_base_format_r[2]` | 0 | 0 | 2 |
| `env1_constant_r[8]` | 0 | 0 | 1 |
| `env1_enable_r` | 0 | 0 | 19 |
| `env1_mode_r[0]` | 0 | 151 | 0 |
| `fog_color_r[11]` | 4 | 0 | 0 |
| `g_payload[0].tex0_r[25]` | 0 | 0 | 3 |
| `g_payload[0].tex0_r[27]` | 0 | 0 | 1 |
| `g_payload[1].tex0_r[29]` | 2 | 0 | 0 |
| `g_payload[1].tex1_r[14]` | 0 | 0 | 1 |
| `g_stimulus[0].word_r[24]` | 0 | 0 | 4 |
| `g_stimulus[0].word_r[25]` | 0 | 0 | 5 |
| `g_stimulus[0].word_r[31]` | 0 | 0 | 4 |
| `g_stimulus[0].word_r[8]` | 0 | 0 | 11 |
| `g_stimulus[7].word_r[27]` | 0 | 0 | 8 |
| `g_stimulus[7].word_r[31]` | 0 | 0 | 3 |
| `u_path/u_color/captured_color_r[10]` | 0 | 0 | 6 |
| `u_path/u_color/captured_color_r[24]` | 0 | 0 | 1 |
| `u_path/u_color/captured_color_r[52]` | 0 | 0 | 2 |
| `u_path/u_color/captured_color_r[59]` | 0 | 0 | 1 |
| `u_path/u_color/captured_color_r[63]` | 0 | 0 | 2 |
| `u_path/u_color/captured_color_r[7]` | 0 | 0 | 5 |
| `u_path/u_color/fog_valid_r` | 185 | 0 | 0 |
| `u_path/u_color/g_env_metadata[0].u_ram/u_ip/u_ipm_distributed_sdpram_ip_lutram_gpu2_pixel32/mem_doreg[27]` | 0 | 0 | 6 |
| `u_path/u_color/g_env_metadata[1].u_ram/u_ip/u_ipm_distributed_sdpram_ip_lutram_gpu2_pixel32/mem_doreg[5]` | 0 | 0 | 4 |
| `u_path/u_color/g_env_metadata[2].u_ram/u_ip/u_ipm_distributed_sdpram_ip_lutram_gpu2_pixel32/mem_doreg[31]` | 1 | 0 | 1 |
| `u_path/u_color/g_env_metadata[3].u_ram/u_ip/u_ipm_distributed_sdpram_ip_lutram_gpu2_pixel32/mem_doreg[25]` | 0 | 0 | 7 |
| `u_path/u_color/g_lane[0].g_select[0].first_tex0_r` | 0 | 0 | 3 |
| `u_path/u_color/g_lane[0].g_select[1].profile_r[1]` | 0 | 0 | 1 |
| `u_path/u_color/g_lane[0].g_select[1].profile_r[2]` | 0 | 0 | 1 |
| `u_path/u_color/g_lane[0].g_select[3].feedback_r[0]` | 0 | 0 | 6 |
| `u_path/u_color/g_lane[1].g_select[0].profile_r[2]` | 0 | 0 | 1 |
| `u_path/u_color/g_lane[1].g_select[0].profile_r[6]` | 0 | 0 | 5 |
| `u_path/u_color/g_lane[1].g_select[1].profile_r[18]` | 0 | 0 | 11 |
| `u_path/u_color/g_lane[1].g_select[2].profile_r[6]` | 0 | 0 | 4 |
| `u_path/u_color/g_lane[1].g_select[3].first_tex0_r` | 0 | 0 | 8 |
| `u_path/u_rmw/g_lane[0].depth1_r[10]` | 0 | 0 | 13 |
| `u_path/u_rmw/g_lane[0].depth1_r[7]` | 4 | 0 | 0 |
| `u_path/u_rmw/g_lane[0].source1_r[25]` | 0 | 0 | 5 |
| `u_path/u_rmw/g_lane[0].u_blend/g_channel[1].u_destination_product/u_apm` | 0 | 0 | 2 |
| `u_path/u_rmw/g_lane[1].depth1_r[12]` | 0 | 0 | 3 |
| `u_path/u_rmw/g_lane[1].source1_r[26]` | 0 | 0 | 15 |
| `u_path/u_rmw/g_lane[1].u_blend/g_channel[0].u_source_product/u_apm` | 0 | 0 | 2 |
| `u_path/u_rmw/g_lane[1].u_blend/g_channel[1].u_destination_product/u_apm` | 0 | 0 | 2 |
| `u_path/u_rmw/g_lane[1].u_blend/g_channel[2].u_destination_product/u_apm` | 0 | 0 | 4 |
| `u_path/u_rmw/valid_r[0]` | 0 | 0 | 6 |
## 各阶段用时
```tsv
stage	start_utc	elapsed_seconds
project	2026-11-29T18:13:21.058263+00:00	0.003
ip:ip_ram_gpu2_queue	2026-11-29T18:13:21.061262+00:00	5.325
ip:ip_ram_gpu2_tile18	2026-11-29T18:13:26.386365+00:00	5.434
ip:ip_lutram_gpu2_pixel32	2026-11-29T18:13:31.820697+00:00	5.702
ip_generate	2026-11-29T18:13:21.061262+00:00	16.461
compile	2026-11-29T18:13:37.522205+00:00	4.192
synthesize	2026-11-29T18:13:41.714160+00:00	18.629
dev_map	2026-11-29T18:14:00.343437+00:00	10.890
pnr	2026-11-29T18:14:11.233156+00:00	89.910
report_timing	2026-11-29T18:15:41.142974+00:00	16.771
```
## IP与问题
- 沿用第二轮IDF，流程重新生成3个IP，各0错误0告警。模块名和端口已核对：queue 32x16/address4、pixel32 32x32/address5，OUT_REG=0；tile18 2048x18/address11，RD_CLK_EN=1、OUTPUT_REG=0、WR_BYTE_EN=0，一拍读、禁用读保持，无初始化；沿用第二轮已接受的NORMAL_WRITE设置。
- 未改RTL、约束、IP说明或仓库脚本；启动首个EDRV32_STAGE前已知预解析错误照录如下。
```
2026-11-30T02:13:20.9404943+08:00 E: Flow-0048: The format of file {G:/orca/EdRV32-FPGA/gpu2_pixel/ipcore/ip_ram_gpu2_queue/ip_ram_gpu2_queue.idf} is not supported.
2026-11-30T02:13:20.9415224+08:00 E: 
2026-11-30T02:13:20.9415224+08:00 E: Flow-0163: Failed to parse file "G:/orca/EdRV32-FPGA/gpu2_pixel/run_pixel.tcl" at line 4. Check if the command options or arguments are valid.
```
- 首个阶段后无E:错误；所有阶段BEGIN/END齐全。原生告警包含常量探针环和IO约束缺失。
- 复用卡115 extract.py，只改工程/顶层/输出/日志路径；setup/hold各400个Slow/Fast候选按slack排序选取，未取得字段不推算。
## 本地路径与清理
- 工程及原生完整报告保留于 `G:/orca/EdRV32-FPGA/gpu2_pixel/`：report_timing/*.rtr、device_map/*.dmr、place_route/*.prr、synthesize/*_controlsets.txt及*_syn.vm；完整日志run_pixel.log。
- 临时提取/报告脚本删除；工程、ipcore及驱动保留；前三轮归档round1～round3。提交推送后切回main；原有未跟踪QQ20261129-192115.mp4保留。
