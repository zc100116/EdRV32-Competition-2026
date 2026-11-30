# G 包整包 PDS 探针第 2 轮（卡 118 r2）

| 项 | 内容 |
|---|---|
| 被测 | RTL 7c5aba6fb（G 时序代理收敛冻结版），任务卡 dab0c8c36 |
| 工具 | PDS 2022.2-SP6.1，PG2L200H-6 FBB676，clk_i 4.545 ns（220 MHz），pds_shell 后台，Windows 独立 worktree G:/orca/p118 |
| 结果 | 分支 win/20261130-118-gpu2-geom-probe-r2 9817955b9（result.md、artifacts/） |

## 时序
| 项 | 第 1 轮（250d7952a） | 第 2 轮 |
|---|---:|---:|
| WNS / TNS (ns) | -9.825 / — | -2.448 / -2671.528 |
| WHS / THS (ns) | — | 0.090 / 0 |
| 估算频率 | 69.59 MHz | 143.00 MHz |
| 布线 | — | 159 轮，0 未布通，2219 s |

最差 200 条 setup 路径，按起点归类：post 161、clip/intersection 37、math/vector 2。主要有三组：
- `u_clip/u_intersection/state_r_reg[10/12]`（PDS 做成 SRL，扇出 260）→ `u_math/u_vector/g_lane[*].u_scalar` 指数寄存器的 CIN，最差 -2.448 ns，10 级；
- `u_post/operand_a_r[55]` → vector 指数，6–7 级；
- `u_post/selected_phase_r[3]` → `g_context[*].native_eligible_r`、`phase_r` 和 `operand_b_r` 的 CE，6–8 级。

## 资源（device_map）
| 项 | 第 1 轮 | 第 2 轮 | 上限 |
|---|---:|---:|---:|
| LUT | 29251 | 28135 | 28600 |
| FF | 24988 | 25163 | 25000（超 163） |
| APM | 14 | 14 | 14 |
| DRM | 28 | 27 | 27 |
| 分布式 RAM | 3357 | 2081 | — |
| CLMA / CLMS | 8501 / 2964 | 8009 / 2727 | — |

一级 LUT/FF：front 4252/2238、vertex 750/701、math 14441/12694（vector 8977/7135，每 lane 约 1730/1440；SFU 4851/4881）、clip 1390/1413、post 2188/2034、bbox 644/630、write 274/811、bin 765/808。综合控制集 508。

## 扇出（map 原生高扇出表前 50 条，`artifacts/fanout.txt`）
N0_0 988；u_clear_bbox/N2 938；u_vertex/source_advance_w 406；vertex_native_selected_w 295；u_write/N240 288；u_front/receive_w 286；u_draw/state_r_reg[1,3] 282/270；u_clip/intersection_active_r 269；u_intersection/state_r_reg[1,6,8,10,12] 各 260；u_write/read_r[0,1] 约 260。这些都远超根 ≤8、叶 ≤16。全设计扇出 >16 的 net 总数：原生表被截断，未取得。

## 第 3 轮（165 MHz 约束）
| 项 | 内容 |
|---|---|
| 被测 | RTL 9695652a3，任务卡 6eafbc00b，约束 6.061 ns（spec v0.36：150 MHz 设计点） |
| 结果 | 分支 win/20261130-118-gpu2-geom-probe-r3 646bb59d2；新工程 G:/orca/p118/EdRV32-FPGA/gpu2_geom_r3 |

- 时序：布局后 +0.469 ns；布线 183 轮，0 未布通，Slow WNS -0.100 ns，TNS -0.416 ns，估算 **162.31 MHz**。负余量只有 9 条：8 条从 `u_clip/u_intersection` 的操作数选择/`intersection_active_r` 到 `u_math/u_vector` 各 lane 的 `s1_*_lz_r`（其中多条终点是 RS 引脚），5–7 级；1 条从 `vec_data_o[89]` 到 `post outcode_r`，2 级，-0.036 ns。
- 资源：u_geom 27662 LUT / 23530 FF / 14 APM / 27 DRM（上限 28600/25000/14/27）；含探针为 28111/24767，分布式 RAM 2081，CLMA 28%、CLMS 29%，控制集 555。
- 区域副本：intersect 状态 4、operation 5、region 选择 44，post 预译码 7+6，全部保留。
- 用时：IP 44 s，synth 144 s，map 29 s，pnr 1154 s。
