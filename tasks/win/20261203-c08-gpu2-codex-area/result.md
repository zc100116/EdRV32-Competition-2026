# C08 全 T 固定测量结果

## 输入与流程

- 冻结下发 HEAD：`b8a994c2a2aed69acb654b48d145d8b865089d9a`；被测 RTL：`0a61e7fe47d84bbd2c3abe1dfff8633097a30d4e`。
- 测量结果分支从冻结 HEAD 创建；PDS 2022.2-SP6.1 build 138931，PG2L200H-6 FBB676，时钟约束 6.061 ns（165 MHz 目标）。
- 工程：`G:/orca/gpu2-codex-c08/EdRV32-FPGA/gpu2_tile`；五个原 IDF 在此工程独立生成。固定入口 `run_tile.tcl` 使用 `fpga/scripts/flow_probe_gpu2.tcl`，`dc_duplication FALSE`；未改 RTL、脚本、约束、IP 参数，未生成 bitstream，未重跑功能测试。
- 本卡 A 共享插值 + C 四个 tag bank 迁移组合：预先已通过的回归结果见任务卡；本次只执行一次完整 IP→compile→synthesize→dev_map→PNR→report_timing 流程。
- 原生日志开头记录 `Flow-0048`（16x32 IDF format unsupported）和 `Flow-0163`（解析 `run_tile.tcl` line 4 失败）；同一 PDS 进程随后继续执行并成功生成五 IP、完成全部测量阶段，没有改参数或重试。详见 `artifacts/stages.log` 的原文摘要及 Windows 原生日志。

## 四角时序

| Corner | Setup WNS / TNS (ns) | 失败端点 / 总端点 | Hold WHS / THS (ns) | 失败端点 / 总端点 |
|---|---:|---:|---:|---:|
| Slow | −0.106 / −0.106 | 1 / 86,730 | +0.141 / 0 | 0 / 86,730 |
| Fast | +2.362 / 0 | 0 / 86,730 | +0.100 / 0 | 0 / 86,730 |

Estimated Frequency 为 **162.1534 MHz**，约束周期 6.061 ns；`.rtr` 标记 `Some Constraints Violated`。本次全流程与报告提取已完成，但 **165 MHz 目标未达到**。

## 资源与 C07 主对照

| 指标 | C07 | C08 | C08 − C07 |
|---|---:|---:|---:|
| Device map LUT / FF | 27,660 / 24,399 | 27,271 / 23,903 | −389 / −496 |
| Post-PNR LUT / FF（CLMA+CLMS 使用量） | 31,414 / 24,399 | 31,144 / 23,903 | −270 / −496 |
| Distributed RAM / APM / DRM | 2,882 / 47 / 18 | 2,386 / 47 / 22 | −496 / 0 / +4 |
| CLMA / CLMS 单元数 | 8,047 / 2,608 | 8,084 / 2,423 | +37 / −185 |

C08 map hierarchy 顶层报告 27,271 LUT / 23,903 FF；PNR 报告 CLMA 使用 23,969 LUT、16,326 FF，CLMS 使用 7,175 LUT、7,577 FF。层次报告给出 top、tile 全部一级模块、setup/shade/texture 指定二级模块及四个 tag bank 行；不把父子模块数字相加。详细原生摘要见 `artifacts/resource_map_summary.txt`、`resource_pnr_clm.txt`、`resource_hier_focus.txt`。

时序相对 C07：Slow setup WNS 从 +0.128 ns 到 −0.106 ns（−0.234 ns）；Fast setup 从 +2.484 ns 到 +2.362 ns；Estimated Frequency 从 168.5488 MHz 到 162.1534 MHz。测量是 A+C 组合结果，不能把变化单独归因于插值或 tag bank 中某一个改动。

## Slow top-2000 路径族、插值与 tag DRM

`artifacts/path_families_fanout.txt` 对原生 Slow setup 前 2,000 条按目的层次与寄存器族分组，保留正裕量组；共 2,000 条、178 组，包含计数、最差 slack、logic/route 延迟范围、level/skew 范围和样例端点。所有未出现结论仅限此 top-2000 窗口。

- **共享插值/plane 数据：**q_row/s_r 到 `g_fix[].r_r[]` 最差 +0.033 ns（7 levels，logic 1.128 ns、route 4.424 ns），精确路径为 `u_tile/u_shade/s_r[2]` → `u_tile/u_shade/g_fix[3].r_r[16]`。`q_row_r` 到 `g_fix[1].r_r[17]` 为 +0.054 ns；其余 r/b/out 结果路径见路径族文件。C07 前 2,000 的 shade `mem_doreg` 最差 +0.138 ns；端点和路径结构已变化，不能仅凭最差端点身份宣称物理收益。
- **tag DRM：**C08 映射到 22 个 DRM，其中 `u_tex/u_tags` 层次显示 4 个 tag bank。返回路径中 DRM `ADB[6]` 输入族最差 +0.184 ns（25 条）；DRM `CLKB` → `fwd_tag_r[36]/[37]` CE 为 +0.073 ns；`reserved_r[]` 最差 +0.365 ns，miss RAM read 族最差 +0.349 至 +0.388 ns。以上均为 Slow top-2000 中的路径证据，不代表窗口外路径。
- **Setup/front：**全局最差路径为 front `lane_sel_r[5]` → setup `p1_ep_r[1][0]`，−0.106 ns、7 levels，logic 1.700 ns、route 3.987 ns、skew −0.311 ns；lane select 到 `p1_er/p1_ep` 共 46 条返回路径。C07 对应 lane select → `p1_ep_r` 最差 +0.128 ns。q1 shift、exponent、held-significand、normalization 和其它 setup 端点均保留在完整分组表中。
- **Texture/read-address：**pass FIFO `read_bin_r[2]` → `u_tex/u_addr` 返回 13 条路径；最差到 `a4_tap_x_r[12]` 为 +0.322 ns、11 levels，logic 2.046 ns、route 3.114 ns。其他 texture-ready、tag compare、raster、rect-walk 和 plane 族均按同一 top-2000 窗口收录。

精简重点路径和完整 top 路径清单分别在 `artifacts/focus_paths.txt`、`setup_top200.txt`、`setup_top20_detail.txt`、`hold_top20.txt`。窗口外的端点不据此判断为正裕量或不存在。

## Fanout 与拥塞

- DMR 精确非时钟/复位 fanout：`u_tex/advance_w` 1,347；`u_shade/s_r[0]` 和 `[1]` 各 1,027；`q_row_r` 1,009；`plane_addr_w[0..3]` 各 770；`pass_start_w` 550。C07 同源 DMR 对应为 advance 1,346、s_r[0]/[1] 各 673、q_row 780、plane_addr 四位各 770；C08 advance 基本相同，s_r/q_row 更高。按位报告，不累加总线。
- CongestionNetInfo/Plot 各 42 个快照（C07 各 45 个）。C08 首个 NetInfo 的工具读数中 s_r[0]/[1] 为 1,020/987，q_row 为 964，plane_addr 四位为 709/767/752/581；C07 对应首快照为 634/629、741 和 638/603/586/634。读数仅按工具原值报告，不作单位换算或单因果推断。
- C08 router 初始迭代 2 记 36,621 个未布线 net、overused 262,819；迭代 43 为 0/0，之后迭代 44/45 短暂各剩 1 条，迭代 46 为 0。最终 PNR 报告 41,580/41,580 nets routed successfully；place slack +362 ps，route critical path slack −106 ps。原生拥塞快照、NetInfo 首屏和迭代数见 `artifacts/route_congestion.txt`，fanout 细表见 `artifacts/fanout.txt` 与 `focus_fanout.txt`。

## 阶段用时与原生报告

PDS 原生 wall time：compile 18 s；synthesize 1m53s；dev_map 30 s；PNR 8m39s；report_timing 47 s；compile 到 report_timing 合计 12m07s。详细原生值见 `artifacts/stages.log`。

原生报告目录：`G:/orca/gpu2-codex-c08/EdRV32-FPGA/gpu2_tile/`；主要文件：`report_timing/edrv32_fpga_probe_gpu2_tile_top.rtr`、`device_map/edrv32_fpga_probe_gpu2_tile_top.dmr`、`place_route/edrv32_fpga_probe_gpu2_tile_top.prr`、`place_route/run.log`、`run_tile.log`。

| 产物 | 内容 |
|---|---|
| `timing_summary.txt` | 原生四角时序汇总 |
| `setup_top200.txt` / `setup_top20_detail.txt` / `hold_top20.txt` | Slow setup 列表与详情、Slow hold 详情 |
| `resource_map_summary.txt` / `resource_pnr_clm.txt` / `resource_hier_focus.txt` | map、PNR CLMA/CLMS 和模块层次 |
| `path_families_fanout.txt` / `focus_paths.txt` / `fanout.txt` / `focus_fanout.txt` | top-2000 路径族和精确 fanout 摘要 |
| `route_congestion.txt` / `comparison_c07.txt` / `stages.log` | 原生拥塞证据、C07 对照、阶段时间 |

## C07/C08 原生物理对照复核

C08 尚未采用；以下只补充现存物理报告证据，不改变 RTL，也不重跑流程。`artifacts/path_families_fanout.txt` 的数据行实数为 **178 组 / 2,000 条**；`artifacts/extraction_scope.txt` 已统一为 178。

Shade map 父级为 C07 `8022/7672/982/4/1`、C08 `8098/7672/982/4/1`（LUT/FF/DRAM/APM/DRM）。73 个直接子实例合计 LUT 4710→4842；父级减子项后的剩余量为 LUT 3312→3256、FF 2389→2389，DRAM/APM/DRM 均为 0。这个剩余项包含插值、RAM 与控制等父级逻辑，不能称作纯加法器。`physical_comparison.txt` 列出全部直接子实例、逐项两版资源与差值；原生层次没有单独的 g_fix/g_tex 聚合行，文件另列其可见 g_brick/g_grad/g_start 子行汇总并保留原实例读数。

插值 D/data 与 CE 的 top-2000 最差和数量已逐族分开，完整原生 worst path blocks 在 `physical_comparison.txt`：C08 `g_fix.r_r` D/data 77 条、最差 +0.033 ns，CE 126 条、+0.097 ns；`g_fix.b_r` 为 20/+0.304 与 60/+0.273，`g_fix.out_r` 为 39/+0.278 与 6/+0.484。`g_tex.b_r` 为 11/+0.457、CE 在窗口内未取得；`g_tex.r_r` 为 57/+0.213 与 2/+0.678；`g_tex.out_r` 为 26/+0.311、CE 在窗口内未取得。C07 对应族以及各自的 logic/route/skew、具体端点 pin 和原始路径详情均在该 artifact 的逐族表与详情块中。

Tag DRM 输入在 C08 Slow top-2000 有 25 条，最差 endpoint 为 ADB[6]、+0.184 ns；DOA/DOB 到 forwarding D/CE 在窗口内未取得。C08 另有 DRM CLKB→fwd_tag_r CE 118 条、最差 +0.073 ns，作为独立 clock-pin 路径报告；C07 没有 banked tag DRM 端口族。窗口缺失不代表窗口外为正裕量。

lane_sel_r[5]→p1_ep 的 C07/C08 家族 worst 分别为 +0.128/−0.106 ns，logic 1.557/1.700 ns、route 3.968/3.987 ns、skew −0.206/−0.311 ns；family worst 差值为 slack −0.234 ns、logic +0.143 ns、route +0.019 ns、skew −0.105 ns。具体端点不同：C07 为 `p1_ep_r[2][0]/I3`，C08 为 `p1_ep_r[1][0]/I5`，不能当作同一位路径的严格 A/B 对比。

路由证据：C07 在 iteration 49、C08 在 iteration 46 结束时均为 0 unrouted，最终报告分别 routed 42645/42645 和 41580/41580 nets；最后一个 congestion plot 的原始值分布两版均为 25,050 个 0 与 6,315 个 −1，末尾 NetInfo 文件均为空。快照总数 C07 45、C08 42 不作为拥塞程度结论；详细 route iteration、初始 overuse、最后样本与 PNR critical-path delta 已列于 `physical_comparison.txt`，不据此推断拥塞变化的单因果。

新增对照 artifact：`artifacts/physical_comparison.txt`。
