# C03 结果（B only；D 未运行）

## 范围与环境

- 任务基线 commit：`ce44dbb27c4f178cb8110eac25e75a42059b5379`（抓取的 `origin/zc100116/gpu2-codex`）；实测 RTL commit：`4faf85302`。PDS Fabric Compiler 2022.2-SP6.1 build 138931，PG2L200H-6 FBB676，约束时钟 6.061 ns / requested 164.9893 MHz。
- 本报告仅为 C03-B，pnr `-dc_duplication FALSE`。B 固定流程从 IP generate 到 report_timing 成功完成，through timing 实耗 10m05s。C03-D 在协调者暂停指示下没有运行，故没有同 RTL duplication on/off 对照结论。
- B 工程：`G:/orca/gpu2-codex-c03/EdRV32-FPGA/gpu2_tile`。原生完整报告保持在工程内；对应精简证据见 `artifacts/B/`。流程命令为卡片规定的 `pds_shell.exe -file run_tile.tcl -work_dir G:/orca/gpu2-codex-c03/EdRV32-FPGA/gpu2_tile -project_name gpu2_tile`。
- 功能/吞吐证据来自任务卡测前记录（RC01–05、RC09、RC06–08 PASS；矩形 NEAREST/LINEAR 1792 对 1792/3584 拍、首片元140拍；三角 package 三变体和3584/7168拍不变），未在本次 PDS 重跑。

## 时序

| Corner | WNS ns | TNS ns | WHS ns | THS ns | 负 setup endpoint |
|---|---:|---:|---:|---:|---:|
| Slow | -0.137 | -0.473 | +0.113 | 0.000 | 10 / 89944 |
| Fast | +2.360 | 0.000 | +0.100 | 0.000 | 0 / 89944 |

原生 Performance Summary Estimated Frequency 为 161.3424 MHz（requested 164.9893 MHz）。慢角 setup 未满足 165 MHz。PNR 日志 route slack −0.137 ns，与原生 slow setup WNS −0.137 ns 一致；place slack 为 −0.077 ns。测量流程成功和时序通过状态分开报告。

最差五条 slow setup（slack；起点 → 终点；逻辑级数）：

1. −0.137 ns，9级：`u_tex/u_addr/a1_t1_r[11]` → `u_tex/u_addr/u_row_b/u_apm/.../X[7]`
2. −0.094 ns，9级：同起点 → row_b APM `X[8]`
3. −0.071 ns，8级：`u_tex/state1_r[39]` → row_a APM `X[2]`
4. −0.066 ns，8级：`u_tex/state1_r[39]` → row_a APM `X[4]`
5. −0.039 ns，9级：`u_front/sel1_r[1]` → `u_setup/p1_ep_r[1][8]`

Slow 前2000条路径的路径族统计仅代表该报告窗口并包含正裕量，且聚合族可重叠：front aggregate 83条（其最差 −0.039 ns 是 front select 到三角 `p1_ep`，不可归为矩形）；确切 `u_front/u_rect` 矩形前端 46条，最差 +0.128 ns。`u_rect_walk` 157条，最差 −0.011 ns。triangle setup 252条，最差 −0.039 ns；triangle interpolation 仅按 raster/persp/LOD 层次筛选并排除 rect_walk，共106条，最差 +0.021 ns。shade aggregate（排除 rect_walk）475条，tex 838条最差 −0.137 ns，output 210条。Top ten endpoint 单独分类为 6 条 texture-address、2 条 triangle setup `p1_ep`、2 条 rect_walk。q_row 命中32条；plane_addr、phase/upd 的确切命名未进入此 top-2000；VRAM address 命中124条，texture FIFO control 命中170条。分类依据和各族起终点明细见 `artifacts/B/whole_structure_paths.txt`。

## 资源与复制证据

| 报告阶段 | LUT | FF | 分布式RAM | APM | DRM |
|---|---:|---:|---:|---:|---:|
| dev_map hierarchy/device summary | 27662 | 23851 | 2882 | 47 | 18 |
| post-PNR site mapped totals（CLMA+CLMS） | 31429（23303+8126） | 23851（15667+8184） | 2882 | 47 | 18 |

Post-PNR 原生资源表为 CLMA 使用7940、CLMS使用2789；各类细项见 `artifacts/B/clm.txt` 与 `resource_summary.txt`。synthesis 控制集报告最大 fanout 为9585；日志有“Unable to honor max fanout constraint”警告。B 配置为 duplication off，B 日志没有可报告的逻辑复制数量/实例名称。由于 D 未运行，复制 on 对资源、扇出和路径族的变化均未取得，不能声称复制零成本或完成变体比较。

## 阶段时间与原生数据

- compile 16s；synthesize 101s；dev_map 27s；PNR 417s；report_timing 44s；总计至 report_timing 605s。
- 原生路径：timing `G:/orca/gpu2-codex-c03/EdRV32-FPGA/gpu2_tile/report_timing/edrv32_fpga_probe_gpu2_tile_top.rtr`；map `device_map/edrv32_fpga_probe_gpu2_tile_top.dmr`；post-PNR `place_route/edrv32_fpga_probe_gpu2_tile_top.prr`；日志 `run_tile.log` / `flow.log`。精简产物仅包含 B 报告；D 状态为按暂停要求未运行。

