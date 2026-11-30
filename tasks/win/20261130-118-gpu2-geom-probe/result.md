# 卡 118 第 2 轮结果

- HEAD: dab0c8c36245e7ad2eb8052d458d78a8f7fe741b；被测 RTL 7c5aba6fb。

- PDS 2022.2-SP6.1 build 138931；PG2L200H-6 FBB676；clk_i 4.545 ns；无位流、未上板。

- 复现：powershell -NoProfile -ExecutionPolicy Bypass -File G:\orca\p118\EdRV32-FPGA\gpu2_geom\run_geom.ps1
## IP
六种均从头生成，0 errors/0 warnings；已核对生成模块/端口/几何/读延迟。SDP36 36×1024、10位地址，SDP72 72×512、9位地址；同步读1拍、rd_clk_en、无输出寄存器。ROM A/B各32×1024、10位地址、独立使能、同步读1拍；唯一初始化IP，rom.hex由 python -B tools/gpu2/gen_sfu_rom.py 生成1024行。queue 32×16、4位地址；SFU word16 16×32、5位地址；geom word16_64 16×64、6位地址；后三者异步读、无输出寄存器。无byte enable，APM使用原语14。实例清单按任务为17/9/1/74/43/32；未进行ModelSim碰撞/延迟仿真。
## 时序
- 布通：159轮，0 unrouted / 0 overused；布局后原文 Worst slack is -1649, TNS after placement is -2203015. 已ask上报。
- Slow WNS -2.448 ns；TNS -2671.528 ns；WHS 0.090 ns；THS 0.000 ns。Fast WNS 0.485 ns；TNS 0.000 ns；WHS 0.064 ns；THS 0.000 ns。
- 原生估算频率143.0001 MHz，估算周期6.9930 ns；不满足220 MHz。Slow recovery WNS -0.025 ns。
- Slow/Fast各200 setup候选排序取最差200；hold同样各200候选取20。
| 起点 → 终点 | Slack ns | 级数 |
|---|---:|---:|
| `u_geom/u_draw/u_clip/u_intersection/state_r_reg[12]/opit_0_srl/CLK` → `u_geom/u_draw/u_math/u_vector/g_lane[2].u_scalar/s2_c_exp_r[8]/opit_0_AQQ_perm/CIN` | -2.448 | 10 |
| `u_geom/u_draw/u_clip/u_intersection/state_r_reg[12]/opit_0_srl/CLK` → `u_geom/u_draw/u_math/u_vector/g_lane[3].u_scalar/s2_c_exp_r[8]/opit_0_AQQ_perm/CIN` | -2.410 | 10 |
| `u_geom/u_draw/u_clip/u_intersection/state_r_reg[12]/opit_0_srl/CLK` → `u_geom/u_draw/u_math/u_vector/g_lane[2].u_scalar/s2_c_exp_r[4]/opit_0_AQQ_perm/CIN` | -2.348 | 9 |
| `u_geom/u_draw/u_clip/u_intersection/state_r_reg[12]/opit_0_srl/CLK` → `u_geom/u_draw/u_math/u_vector/g_lane[3].u_scalar/s2_c_exp_r[4]/opit_0_AQQ_perm/CIN` | -2.317 | 9 |
| `u_geom/u_draw/u_clip/u_intersection/state_r_reg[10]/opit_0_srl/CLK` → `u_geom/u_draw/u_math/u_vector/g_lane[2].u_scalar/s1_b_exp_r[8]/opit_0_AQ_perm/CIN` | -2.310 | 10 |

前200条按起点模块归类：
- `u_geom/u_draw/u_post`: 161
- `u_geom/u_draw/u_clip/u_intersection`: 37
- `u_geom/u_draw/u_math/u_vector`: 2
## 资源
原生map总计：LUT 28135；FF 25163；APM14；DRM27；分布式RAM2081；IO3；GPLL/PPLL0。P&R CLMA8009(27%)、CLMS2727(28%)；综合控制集508。层次值含子级，不相加；顶层激励/观察的独占字段未取得，探针和u_geom原生总量并列。
| 层次 | LUT | FF | 分布式RAM | APM | DRM |
|---|---:|---:|---:|---:|---:|
| `u_geom` | 27687 | 23926 | 2081 | 14 | 27 |
| `u_geom/u_bin` | 765 | 808 | 0 | 0 | 5 |
| `u_geom/u_clear_bbox` | 183 | 205 | 0 | 0 | 0 |
| `u_geom/u_draw` | 26540 | 22471 | 2081 | 14 | 22 |
| `u_geom/u_draw/u_area` | 112 | 45 | 0 | 2 | 0 |
| `u_geom/u_draw/u_bbox` | 644 | 630 | 0 | 0 | 0 |
| `u_geom/u_draw/u_cache` | 0 | 0 | 0 | 0 | 2 |
| `u_geom/u_draw/u_clip` | 1390 | 1413 | 512 | 0 | 0 |
| `u_geom/u_draw/u_clip/u_intersection` | 104 | 432 | 0 | 0 | 0 |
| `u_geom/u_draw/u_front` | 4252 | 2238 | 1024 | 0 | 0 |
| `u_geom/u_draw/u_front/u_assemble` | 374 | 170 | 0 | 0 | 0 |
| `u_geom/u_draw/u_front/u_index` | 2399 | 765 | 1024 | 0 | 0 |
| `u_geom/u_draw/u_front/u_references` | 449 | 472 | 0 | 0 | 0 |
| `u_geom/u_draw/u_math` | 14441 | 12694 | 464 | 12 | 1 |
| `u_geom/u_draw/u_math/u_sfu` | 4851 | 4881 | 304 | 4 | 1 |
| `u_geom/u_draw/u_math/u_sfu/g_engine[0].u_arithmetic` | 1384 | 1122 | 0 | 2 | 0 |
| `u_geom/u_draw/u_math/u_sfu/g_engine[0].u_caller_tag` | 8 | 15 | 8 | 0 | 0 |
| `u_geom/u_draw/u_math/u_sfu/g_engine[0].u_meta` | 8 | 0 | 8 | 0 | 0 |
| `u_geom/u_draw/u_math/u_sfu/g_engine[0].u_queue` | 24 | 0 | 24 | 0 | 0 |
| `u_geom/u_draw/u_math/u_sfu/g_engine[0].u_scale` | 137 | 84 | 0 | 0 | 0 |
| `u_geom/u_draw/u_math/u_sfu/g_engine[1].u_arithmetic` | 1386 | 1122 | 0 | 2 | 0 |
| `u_geom/u_draw/u_math/u_sfu/g_engine[1].u_caller_tag` | 8 | 15 | 8 | 0 | 0 |
| `u_geom/u_draw/u_math/u_sfu/g_engine[1].u_meta` | 8 | 0 | 8 | 0 | 0 |
| `u_geom/u_draw/u_math/u_sfu/g_engine[1].u_queue` | 24 | 0 | 24 | 0 | 0 |
| `u_geom/u_draw/u_math/u_sfu/g_engine[1].u_scale` | 137 | 84 | 0 | 0 | 0 |
| `u_geom/u_draw/u_math/u_sfu/g_field[0].g_active.u_field` | 16 | 5 | 16 | 0 | 0 |
| `u_geom/u_draw/u_math/u_sfu/g_field[1].g_active.u_field` | 16 | 5 | 16 | 0 | 0 |
| `u_geom/u_draw/u_math/u_sfu/g_field[3].g_active.u_field` | 16 | 5 | 16 | 0 | 0 |
| `u_geom/u_draw/u_math/u_sfu/g_field[4].g_active.u_field` | 16 | 5 | 16 | 0 | 0 |
| `u_geom/u_draw/u_math/u_sfu/g_field[5].g_active.u_field` | 16 | 5 | 16 | 0 | 0 |
| `u_geom/u_draw/u_math/u_sfu/g_field[6].g_active.u_field` | 16 | 5 | 16 | 0 | 0 |
| `u_geom/u_draw/u_math/u_sfu/g_field[7].g_active.u_field` | 16 | 5 | 16 | 0 | 0 |
| `u_geom/u_draw/u_math/u_sfu/g_result[0].u_result` | 16 | 5 | 16 | 0 | 0 |
| `u_geom/u_draw/u_math/u_sfu/g_result[1].u_result` | 16 | 5 | 16 | 0 | 0 |
| `u_geom/u_draw/u_math/u_sfu/g_result[2].u_result` | 16 | 5 | 16 | 0 | 0 |
| `u_geom/u_draw/u_math/u_sfu/g_result[3].u_result` | 16 | 5 | 16 | 0 | 0 |
| `u_geom/u_draw/u_math/u_sfu/g_result[4].u_result` | 16 | 5 | 16 | 0 | 0 |
| `u_geom/u_draw/u_math/u_sfu/g_result[5].u_result` | 16 | 5 | 16 | 0 | 0 |
| `u_geom/u_draw/u_math/u_sfu/g_result[6].u_result` | 16 | 5 | 16 | 0 | 0 |
| `u_geom/u_draw/u_math/u_sfu/u_prepare` | 530 | 419 | 0 | 0 | 0 |
| `u_geom/u_draw/u_math/u_sfu/u_seed_rom` | 0 | 0 | 0 | 0 | 1 |
| `u_geom/u_draw/u_math/u_vector` | 8977 | 7135 | 160 | 8 | 0 |
| `u_geom/u_draw/u_math/u_vector/g_lane[0].u_scalar` | 1728 | 1433 | 0 | 2 | 0 |
| `u_geom/u_draw/u_math/u_vector/g_lane[1].u_scalar` | 1731 | 1439 | 0 | 2 | 0 |
| `u_geom/u_draw/u_math/u_vector/g_lane[2].u_scalar` | 1731 | 1442 | 0 | 2 | 0 |
| `u_geom/u_draw/u_math/u_vector/g_lane[3].u_scalar` | 1737 | 1438 | 0 | 2 | 0 |
| `u_geom/u_draw/u_math/u_vector/u_dp` | 565 | 292 | 0 | 0 | 0 |
| `u_geom/u_draw/u_math/u_vector/u_pair01` | 565 | 324 | 0 | 0 | 0 |
| `u_geom/u_draw/u_math/u_vector/u_pair23` | 564 | 324 | 0 | 0 | 0 |
| `u_geom/u_draw/u_post` | 2188 | 2034 | 32 | 0 | 0 |
| `u_geom/u_draw/u_vertex` | 750 | 701 | 0 | 0 | 17 |
| `u_geom/u_draw/u_write` | 274 | 811 | 0 | 0 | 0 |
## 与第 1 轮对比
第1轮来源 origin/win/20261130-118-gpu2-geom-probe（ea775196之前历史结果）。
| 项目 | 第1轮 | 第2轮 |
|---|---:|---:|
| WNS ns | -9.825 | -2.448 |
| LUT | 29251 | 28135 |
| FF | 24988 | 25163 |
| DRM | 28 | 27 |
| APM | 14 | 14 |
| 分布式RAM | 3357 | 2081 |
| CLMA | 8501 (29%) | 8009 (27%) |
| CLMS | 2964 (31%) | 2727 (28%) |
## 扇出
见 artifacts/fanout.txt：原生高扇出表合并去重后前50条。最大ntclkbufg_0 27366，N0_0 988，u_clear_bbox/N2 938。全设计>16 net总数未取得，原生表截断；综合[16,Inf)150是控制集口径，不能作为net总数。
## 各阶段用时
project0s；ip_generate37s；compile19s；synthesize140s；dev_map30s；pnr2219s；report_timing49s。11:57:19–12:38:53本地UTC+8，完整启动11:57:11。
## 问题与偏离
已知阶段标记之前Flow-0048/0163照录；之后无E:行。保留constant probe/未约束fold_o及rst_n_i警告。未修改RTL、约束、IP说明或仓库脚本。fanout>16总数未取得。
## 本地路径
G:\orca\p118\EdRV32-FPGA\gpu2_geom
原生报告：device_map/edrv32_fpga_probe_gpu2_geom_top.dmr；place_route/edrv32_fpga_probe_gpu2_geom_top.prr；report_timing/edrv32_fpga_probe_gpu2_geom_top.rtr；synthesize/edrv32_fpga_probe_gpu2_geom_top.snr；synthesize/edrv32_fpga_probe_gpu2_geom_top_controlsets.txt。完整日志run_geom.log；驱动run_geom.tcl/run_geom.ps1；IP在ipcore各子目录。
清理：移除一次性提取脚本和worktree内build/gpu2_sfu生成物，结果提交推送后移除本卡worktree；保留本卡工程、ipcore及驱动；共享检出和原视频未动。
