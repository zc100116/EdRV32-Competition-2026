# C09：单份插值预译码与front/setup重排联合PDS测量

## 输入、工程与固定流程

- 冻结下发 HEAD：`535ec8c2871c4f137edf5e5ac2423ad80f8f8206`；被测 RTL：`1c1cb9f1890096b55a5fc55c00cdce70cb6a9bd4`。
- PDS 2022.2-SP6.1 build 138931，PG2L200H-6 FBB676，时钟约束 6.061 ns；入口 `pds_shell.exe -file run_tile.tcl -work_dir G:/orca/gpu2-codex-c09/EdRV32-FPGA/gpu2_tile -project_name gpu2_tile`。
- 工程：`G:/orca/gpu2-codex-c09/EdRV32-FPGA/gpu2_tile`；源 junction 指向本工作区。5 个 p173 IDF 子目录配置已复制，并在 C09 工程重新生成；ROM 使用 `fpga/ip/gpu_recip_p18.dat`。固定 `flow_probe_gpu2.tcl` 和 `dc_duplication FALSE`，未改 RTL/脚本/约束/IP 参数，未生成 bitstream。
- C09 A+B 组合的严格整 T lint/风格、triangle/rect 回归和独立交叉评审已由任务卡提供；本次 Windows 不重复这些验证。
- 启动 console 曾报告 `Flow-0048`（16x32 IDF format unsupported）及 `Flow-0163`（解析 `run_tile.tcl` line 4 失败）。同一调用随后成功生成全部 5 个 IP、完成 compile→synthesize→dev_map→PNR→report_timing；未改参数、未重试。两条启动信息和阶段位置见 `artifacts/stages.log`。

## 四角时序

| Corner | Setup WNS / TNS (ns) | 负端点 / 总端点 | Hold WHS / THS (ns) | 负端点 / 总端点 |
|---|---:|---:|---:|---:|
| Slow | +0.000 / 0 | 0 / 85,707 | +0.101 / 0 | 0 / 85,707 |
| Fast | +2.263 / 0 | 0 / 85,707 | +0.100 / 0 | 0 / 85,707 |

The native `.rtr` reports `All Constraints Met`; all four corners have no negative endpoints under the actual 6.061 ns constraint, and Slow setup WNS/TNS is 0.000/0 ns. The reported Estimated/Requested Frequency is 164.9893 MHz for that period. Exact 165 MHz requires 6.060606... ns, about 0.394 ps shorter than the constraint; report precision does not establish margin at exact 165 MHz. Therefore the measured run meets the actual constraint with displayed zero margin, and does not establish either an exact-165-MHz pass or a physical violation.

## 资源及 C07/C08 对照

| 指标 | C07 | C08 | C09 | C09 − C08 |
|---|---:|---:|---:|---:|
| Device map probe LUT / FF | 27,660 / 24,399 | 27,271 / 23,903 | 26,673 / 23,904 | −598 / +1 |
| Device map `u_tile` LUT / FF | 27,516 / 22,991 | 27,127 / 22,495 | 26,529 / 22,496 | −598 / +1 |
| Post-PNR LUT / FF（CLMA+CLMS 使用 LUT / FF） | 31,414 / 24,399 | 31,144 / 23,903 | 30,588 / 23,904 | −556 / +1 |
| Distributed RAM / APM / DRM / IO | 2,882 / 47 / 18 / 3 | 2,386 / 47 / 22 / 3 | 2,386 / 47 / 22 / 3 | 0 / 0 / 0 / 0 |
| CLMA 单元 / LUT / FF | 8,047 / 23,761 / 16,290 | 8,084 / 23,969 / 16,326 | 7,951 / 23,221 / 16,288 | −133 / −748 / −38 |
| CLMS 单元 / LUT / FF | 2,608 / 7,653 / 8,109 | 2,423 / 7,175 / 7,577 | 2,530 / 7,367 / 7,616 | +107 / +192 / +39 |

C09 顶层 map 为 26,673 LUT / 23,904 FF，`u_tile` 本体为 26,529 / 22,496；分布 RAM/APM/DRM 为 2,386/47/22。CLMA 使用 7,951 个单元（23,221 LUT、16,288 FF），CLMS 使用 2,530 个单元（7,367 LUT、7,616 FF）。各级器件类型及全部 DMR 层次见 `artifacts/resource_map_summary.txt`、`resource_pnr_clm.txt`、`resource_hier.txt`。

Pango `u_front` map 为 1,750 LUT / 816 FF，`u_setup` 为 8,271 / 5,090；C08 对应为 1,845/824 与 8,180/5,087，配对合计变化 −4 LUT / −5 FF。该总和来自层次行，不将父子项重复相加。Shade map 父级 C07/C08/C09 分别为 8,022/7,672、8,098/7,672、7,509/7,678（LUT/FF）；73 个直接子实例、逐行两版资源及父级减子项剩余量在 `artifacts/shade_direct_resources.txt`。C09 子项 LUT 合计 4,879、剩余 2,630；剩余项包括插值、RAM、控制等父级逻辑，不把它归为纯加法器。层次报告没有单独 g_fix/g_tex 聚合模块行，不猜测其剩余归因。

与 C08 比，Slow setup WNS 从 −0.106 ns 到 0.000 ns，Estimated Frequency 增加 2.836 MHz；与已通过 165 MHz 的 C07 比，C09 WNS 低 0.128 ns、频率低约 3.560 MHz。C07 仍是采用候选的频率基线；C09 的联合资源/路径证据不作单项 RTL 因果归因。

## 全路径族与 C09 重点族

`artifacts/path_families.txt` 汇总全部 2,000 条 Slow setup 路径，共 209 个目的层次/寄存器族，保留正裕量族并列出 count、worst slack、逻辑级数、logic/route/skew 范围和样例端点。`artifacts/path_family_compare.txt` 用相同提取口径对照 C07/C08（C08 为 178 族）；没有返回的族仅表示不在对应 Slow top-2000 窗口。

- 全局最差路径为 APM launch `u_tile/u_setup/u_m2_lo/u_apm/gopapm/CLK` → `n_mag_r[39]`，slack +0.000 ns、12 levels、logic 2.268 ns、route 3.117 ns、skew −0.340 ns；该 `n_mag_r` 族返回 66 条。`u_na` 返回 5 条（最差 +0.482 ns），`u_nb` 2 条（+0.364 ns），`u_nc` 未在窗口出现；`u_plus/s1_q_r` 92 条、最差 +0.225 ns。
- 七个预译码寄存器到插值 b/r/out 的 top-2000 数据与 CE 分开统计：仅 `bsel_r` 的 D/data 类有返回（到 `g_fix[2].out_r[23]/D`，17 条，最差 +0.528 ns，logic 1.229 ns、route 4.034 ns、skew −0.077 ns、6 levels）；`rsel_r/ysel_r/double_r/start_r/row_write_r/held_r` 到这些终点族在窗口内未取得。旧 `s_r/q_row_r` 到插值寄存器族也未出现。
- Front raw 到 p1 字段：`p1_zero_r` 5 条（最差 +0.473 ns），`p1_er_r` 5 条（+0.464 ns），`p1_ep_r` 40 条（+0.348 ns）；`p1_sign_r/p1_mag_r` 及 `p1_vertex0/1/2_r/p1_flat_r` 未在窗口出现。
- `p2_sign/mag/zero/shift/e` endpoint 均未在窗口出现；`p3_a_r` 返回 1 条（+0.646 ns）。`q1_shift_r/q1_common_r/q_e_r` 作为终点未出现；`s_held_r` 有 6 条、最差 +0.501 ns，`q_gx_r` 21 条（+0.389 ns）、`q_gy_r` 26 条（+0.338 ns）。没有用其他端点代替这些缺失族。
- Native timing-arc review classifies tag DRM -> `fwd_tag_r/CE` as 102 data paths, worst +0.071 ns: although Startpoint is DRM `CLKB`, the path proceeds through `QB1[2]` clock-to-output, `tag_q_w[66]`, `N586.eq_*` carry chain and `N577/LUT6` to CE; it is not an independent clock-pin path. `fwd_tag_r/D` has 0 paths in top-2000. Tag compare -> miss RAM `WE` has 62 paths (g_part[0..3]: 21/16/15/10), worst +0.131 ns; the reviewed path is `QB0[7]` clock-to-output -> `tag_q_w[103]` -> `N601.eq_*` carry -> `N605_1/L6` -> `pass_data_w[3]` -> `write_bin_r[0]` -> `miss_push_w` -> WE. Tag compare -> tag-bank DRM `WEA` has 2 paths, worst +0.548 ns; its worst path is the same `QB0[7]` data output through `tag_q_w[103]`, `N601.eq_*`, `N605_1/L6`, `pass_data_w[3]`, `N593_1/L6`, `g_bank[3].wr_w` to `WEA`. Counts and logic/route/skew ranges are in `artifacts/focus_paths.txt`; detailed native arcs are in `setup_top20_detail.txt`. Plane address -> RAM and texture advance/ready -> coordinate RAM paths were not returned in this window.
- 每个上述族的 count、最差精确 startpoint/endpoint、route/logic/skew 以及缺失窗口范围见 `artifacts/focus_paths.txt`；全局 setup 前 200、前 20 逐级详情和 hold 前 20 分别见 `setup_top200.txt`、`setup_top20_detail.txt`、`hold_top20.txt`。

## Fanout、DRM 与拥塞证据

DMR 精确高扇出：`rsel_r` 549、`bsel_r` 507、`ysel_r` 245、`double_r` 465、`start_r` 735、`held_r` 186；`row_write_r` 未列入 DMR 高扇出表，另列 `upd_w` 549。`plane_addr_w[0..3]` 各 770，texture `advance_w` 1,347、tag `t1_load_w` 235；C09 DMR 高扇出表未列 `s_r`、`q_row_r`、front `lane_sel_r` 和 vertex/flat mapping 网，故没有这些网的精确 DMR fanout。以上均按原生网/位逐项记录，不累加总线。`artifacts/focus_fanout.txt` 列出 DMR 读数与 C07/C08 对照、Slow top-2000 route fanout/net delay；`fanout.txt` 另含 DMR 全表高扇出及 routed net 排名。

C09 router iteration 2 为 36,766 个未布线 general nets / overused 257,007；最后 general iteration 59 为 0/0，detail iteration 62 为 0 unrouted，最终 41,740/41,740 nets routed。P&R critical-path delta 原文为 −235 ps（place +235 ps、route 0 ps）。C09 NetInfo/Plot 各 58 个；末尾 NetInfo 为空文件，末尾 plot 的原始 grid 计数为 25,050 个 0、6,315 个 −1。C07/C08 的末尾 plot 同分布，快照数分别 45/42；不由快照数量推断拥塞强弱。跨全部 C09 NetInfo 快照找到 tag/DRM 相关记录 7,990 条（跨 snapshot 重复计数），最大单条读数为 `u_tile/u_tex/u_tags/N4` 147；完整首末读数与top项见 `artifacts/route_congestion.txt`。

## 用时与原生文件

PDS action 原生 wall time：compile 16 s；synthesize 1m34s；dev_map 26 s；PNR 7m02s；report_timing 41 s；compile 到 report_timing 合计 9m59s。五种 IP 均有各自 `generate.log` 并完成生成；PDS 未输出一个汇总 IP-batch elapsed 计数，故不推算总 IP 时间。原生工程在 `G:/orca/gpu2-codex-c09/EdRV32-FPGA/gpu2_tile`；完整 `.rtr/.dmr/.prr` 和 `flow.log`/`run_tile.log` 留在本地工程目录。

| 产物 | 内容 |
|---|---|
| `timing_summary.txt`、`setup_top200.txt`、`setup_top20_detail.txt`、`hold_top20.txt` | 四角 timing 与必要 setup/hold 窗口 |
| `resource_map_summary.txt`、`resource_pnr_clm.txt`、`resource_hier.txt`、`resource_hier_focus.txt`、`shade_direct_resources.txt`、`module_resource_compare.txt` | map、CLMA/CLMS、完整/聚焦层次和 shade 残差 |
| `path_families.txt`、`path_family_compare.txt`、`focus_paths.txt` | Slow top-2000 全族、C07/C08同口径和任务重点族 |
| `fanout.txt`、`focus_fanout.txt`、`focus_fanout_compare.txt`、`route_congestion.txt` | 精确 fanout/net delay、拥塞和路由读数 |
| `comparison_c07_c08.txt`、`stages.log`、`extraction_scope.txt` | 关键数字对照、耗时与范围说明 |

固定流程及报告提取已完成，未运行 Linux 验证、额外变体或PDS重试。名义 165 MHz 是否通过按原生 Estimated Frequency 164.9893 MHz 单独报告，测量完成不等于频率目标通过。
