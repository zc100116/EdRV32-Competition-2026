# Card 118 round 3 results

- Tested HEAD: 6eafbc00bd9b11addffce75dcfe2343e77c1dd61; RTL 9695652a3.
- PDS 2022.2-SP6.1 build 138931, PG2L200H-6 FBB676; clk_i 6.061 ns (164.9893 MHz requested). No bitstream or board run.
- Reproduce: powershell -NoProfile -ExecutionPolicy Bypass -File G:/orca/p118/EdRV32-FPGA/gpu2_geom_r3/run_geom.ps1
- Driver: pds_shell.exe -file run_geom.tcl -work_dir G:/orca/p118/EdRV32-FPGA/gpu2_geom_r3 -project_name gpu2_geom_r3

## IP
fpga/ip descriptions unchanged from round-2 tested HEAD dab0c8c3 (git diff empty). Six IDFs and ROM hex copied from round-2 project; regenerated successfully, each 0 errors/0 warnings. Generated module names, ports and parameters inspected: SDP36 36x1024/address10 and SDP72 72x512/address9, rd_clk_en, synchronous array read, no output/fabric registers; ROM two independent 32x1024/address10 ports with clock enables and no extra output/fabric registers, INIT_FORMAT=HEX, rom.hex; queue 32x16/address4, SFU word16 16x32/address5, geom word16_64 16x64/address6, all asynchronous reads and OUT_REG=0. No byte enables; only ROM initialized. IP expected instances 17/9/1/74/43/32; APM primitives 14. No collision/latency simulation performed.

## Timing
Routed at iteration 183, 0 unrouted; report_timing completed.
- Slow WNS -0.100 ns, TNS -0.416 ns (9 failing endpoints), WHS 0.075 ns, THS 0.000 ns.
- Fast WNS 2.354 ns, TNS 0.000 ns, WHS 0.051 ns, THS 0.000 ns.
- Native estimated frequency 162.3113 MHz, period 6.1610 ns; fails 165 MHz constraint, above 150 MHz design target.
- Slow recovery WNS 1.035 ns, TNS 0.000 ns.
- Placement log: Worst slack is 469, TNS after placement is 0. Sent immediately with ask; coordinator instructed to continue routing.
- Setup and hold: 200 candidates from each corner; sorted by slack for worst 200 setup and worst 20 setup/hold details.

| Start -> End | Slack ns | Levels |
|---|---:|---:|
| `u_geom/u_draw/u_clip/u_intersection/g_operands[3].a_select_r[0]/opit_0/CLK` -> `u_geom/u_draw/u_math/u_vector/g_lane[3].u_scalar/s1_b_lz_r[0]/opit_0_L6Q_perm/I1` | -0.100 | 6 |
| `u_geom/u_draw/u_clip/intersection_active_r/opit_0_L6Q_perm/CLK` -> `u_geom/u_draw/u_math/u_vector/g_lane[2].u_scalar/s1_c_lz_r[1]/opit_0_AQ_perm/RS` | -0.091 | 5 |
| `u_geom/u_draw/u_clip/u_intersection/g_operands[1].b_not_select_r[2]/opit_0/CLK` -> `u_geom/u_draw/u_math/u_vector/g_lane[1].u_scalar/s1_c_lz_r[0]/opit_0_L6Q_perm/RS` | -0.043 | 6 |
| `u_geom/u_draw/u_clip/u_intersection/g_operands[1].b_not_select_r[2]/opit_0/CLK` -> `u_geom/u_draw/u_math/u_vector/g_lane[1].u_scalar/s1_c_lz_r[1]/opit_0_L6Q_perm/RS` | -0.043 | 6 |
| `u_geom/u_draw/u_clip/u_intersection/g_operands[1].b_not_select_r[2]/opit_0/CLK` -> `u_geom/u_draw/u_math/u_vector/g_lane[1].u_scalar/s1_c_lz_r[2]/opit_0_L6Q_perm/RS` | -0.043 | 6 |

Top 200 grouped by startpoint parent:
- `u_geom/u_draw/u_vertex`: 68
- `u_geom/u_draw/u_clip/u_intersection`: 61
- `u_geom/u_draw/u_clip`: 31
- `u_geom/u_draw/u_post`: 23
- `u_geom/u_draw/u_math`: 10
- `u_geom/u_draw/u_front`: 4
- `u_geom/u_draw direct`: 2
- `probe/u_geom direct`: 1

## Resources
Map totals including probe: LUT 28111, FF 24767, APM 14, DRM 27, distributed RAM 2081, IO 3, GPLL/PPLL 0. P&R CLMA 8309 (28%), CLMS 2823 (29%); synthesis unique control sets 555. Hierarchy inclusive of children; do not sum rows. Probe stimulus/observation exclusive native field not obtained; probe and u_geom totals shown separately.

| Instance | LUT | FF | Distributed RAM | APM | DRM |
|---|---:|---:|---:|---:|---:|
| `edrv32_fpga_probe_gpu2_geom_top` | 28111 | 24767 | 2081 | 14 | 27 |
| `u_geom` | 27662 | 23530 | 2081 | 14 | 27 |
| `u_geom/u_bin` | 763 | 808 | 0 | 0 | 5 |
| `u_geom/u_bin/g_pair[0].u_bank` | 0 | 0 | 0 | 0 | 1 |
| `u_geom/u_bin/g_pair[1].u_bank` | 0 | 0 | 0 | 0 | 1 |
| `u_geom/u_bin/g_pair[2].u_bank` | 0 | 0 | 0 | 0 | 1 |
| `u_geom/u_bin/g_pair[3].u_bank` | 0 | 0 | 0 | 0 | 1 |
| `u_geom/u_bin/u_metadata` | 0 | 0 | 0 | 0 | 1 |
| `u_geom/u_clear_bbox` | 183 | 205 | 0 | 0 | 0 |
| `u_geom/u_draw` | 26513 | 22075 | 2081 | 14 | 22 |
| `u_geom/u_draw/g_stage[0].u_memory` | 0 | 0 | 0 | 0 | 1 |
| `u_geom/u_draw/g_stage[1].u_memory` | 0 | 0 | 0 | 0 | 1 |
| `u_geom/u_draw/u_area` | 112 | 45 | 0 | 2 | 0 |
| `u_geom/u_draw/u_bbox` | 644 | 630 | 0 | 0 | 0 |
| `u_geom/u_draw/u_cache` | 0 | 0 | 0 | 0 | 2 |
| `u_geom/u_draw/u_clip` | 1521 | 1451 | 512 | 0 | 0 |
| `u_geom/u_draw/u_clip/u_intersection` | 484 | 470 | 0 | 0 | 0 |
| `u_geom/u_draw/u_front` | 4232 | 2238 | 1024 | 0 | 0 |
| `u_geom/u_draw/u_front/u_assemble` | 374 | 170 | 0 | 0 | 0 |
| `u_geom/u_draw/u_front/u_index` | 2401 | 765 | 1024 | 0 | 0 |
| `u_geom/u_draw/u_front/u_references` | 449 | 472 | 0 | 0 | 0 |
| `u_geom/u_draw/u_math` | 14406 | 12249 | 464 | 12 | 1 |
| `u_geom/u_draw/u_math/u_sfu` | 4877 | 4448 | 304 | 4 | 1 |
| `u_geom/u_draw/u_math/u_sfu/g_engine[0].u_arithmetic` | 1394 | 1119 | 0 | 2 | 0 |
| `u_geom/u_draw/u_math/u_sfu/g_engine[1].u_arithmetic` | 1391 | 1119 | 0 | 2 | 0 |
| `u_geom/u_draw/u_math/u_vector` | 8911 | 7123 | 160 | 8 | 0 |
| `u_geom/u_draw/u_math/u_vector/g_lane[0].u_scalar` | 1718 | 1427 | 0 | 2 | 0 |
| `u_geom/u_draw/u_math/u_vector/g_lane[1].u_scalar` | 1705 | 1435 | 0 | 2 | 0 |
| `u_geom/u_draw/u_math/u_vector/g_lane[2].u_scalar` | 1716 | 1443 | 0 | 2 | 0 |
| `u_geom/u_draw/u_math/u_vector/g_lane[3].u_scalar` | 1729 | 1435 | 0 | 2 | 0 |
| `u_geom/u_draw/u_math/u_vector/u_dp` | 564 | 292 | 0 | 0 | 0 |
| `u_geom/u_draw/u_math/u_vector/u_pair01` | 563 | 324 | 0 | 0 | 0 |
| `u_geom/u_draw/u_math/u_vector/u_pair23` | 562 | 324 | 0 | 0 | 0 |
| `u_geom/u_draw/u_offset_x` | 35 | 0 | 0 | 0 | 0 |
| `u_geom/u_draw/u_offset_y` | 35 | 0 | 0 | 0 | 0 |
| `u_geom/u_draw/u_post` | 2124 | 2045 | 32 | 0 | 0 |
| `u_geom/u_draw/u_post/u_screen_x` | 236 | 103 | 0 | 0 | 0 |
| `u_geom/u_draw/u_post/u_screen_y` | 230 | 99 | 0 | 0 | 0 |
| `u_geom/u_draw/u_scale_x` | 30 | 0 | 0 | 0 | 0 |
| `u_geom/u_draw/u_scale_y` | 29 | 0 | 0 | 0 | 0 |
| `u_geom/u_draw/u_slot_map` | 3 | 0 | 3 | 0 | 0 |
| `u_geom/u_draw/u_vertex` | 753 | 701 | 0 | 0 | 17 |
| `u_geom/u_draw/u_write` | 274 | 811 | 0 | 0 | 0 |

## Preserved regional registers
See artifacts/replicas.txt, extracted from synthesized native netlist. Under u_geom/u_draw/u_clip/u_intersection: state_r 4 FF and operation_r 5 FF survive; g_operands[0..3] each retains a_select_r 5 FF and b_not_select_r 6 FF (44 regional select FF total). Under u_geom/u_draw/u_post: selected_actions_r 7 FF and raw_actions_r 6 FF survive. All enumerated as GTP_DFF instances; no inferred claim from RTL alone.

## Comparison with round 2
Round 2 source: result commit 9817955b, tested dab0c8c3 / RTL 7c5aba6fb. Constraints differ; this comparison is not at a common constraint.

| Metric | Round 2, 4.545 ns | Round 3, 6.061 ns |
|---|---:|---:|
| WNS ns | -2.448 | -0.100 |
| Estimated MHz | 143.0001 | 162.3113 |
| LUT | 28135 | 28111 |
| FF | 25163 | 24767 |
| DRM | 27 | 27 |
| APM | 14 | 14 |
| Distributed RAM | 2081 | 2081 |
| CLMA | 8009 (27%) | 8309 (28%) |
| CLMS | 2727 (28%) | 2823 (29%) |

## Fanout
artifacts/fanout.txt lists the top 50 deduplicated Clock/Reset/CE/Other High Fanout native rows. Maximum ntclkbufg_0 26970, N0_0 988, u_geom/u_clear_bbox/N2 949. Total nets above 16 not obtained: native high-fanout table truncated. Checked synthesis .snr and mapping .dmr; control-set histogram is not a net count.

## Stage durations
2026-11-30 13:23:32 to 13:47:20 UTC+8: project 0 s, ip_generate 44 s, compile 22 s, synthesize 144 s, dev_map 29 s, pnr 1154 s, report_timing 35 s. Per-IP timing in artifacts/stages.tsv.

## Problems and deviations
Known Flow-0048/0163 before first EDRV32_STAGE retained. No later E: lines. Constant probe and unconstrained fold_o/rst_n_i warnings retained. No RTL, constraints, IP descriptions or repository scripts changed.
Automatic approval rejected deletion of old flow outputs (blocked by policy). Coordinator authorized a new project gpu2_geom_r3, copying six IDFs and ROM initialization and retaining the unchanged repository IP-generation stage. Old gpu2_geom project untouched.
Temporary extraction scripts removed after use. Worktree removed after committing/pushing results; original untracked videos untouched. Complete native reports/logs and drivers/IP retained locally.

## Local paths
G:/orca/p118/EdRV32-FPGA/gpu2_geom_r3/
Native reports: device_map/edrv32_fpga_probe_gpu2_geom_top.dmr; place_route/edrv32_fpga_probe_gpu2_geom_top.prr; report_timing/edrv32_fpga_probe_gpu2_geom_top.rtr; synthesize/edrv32_fpga_probe_gpu2_geom_top.snr, edrv32_fpga_probe_gpu2_geom_top_controlsets.txt, edrv32_fpga_probe_gpu2_geom_top_syn.vm. Full timestamped log run_geom.log; drivers run_geom.tcl/run_geom.ps1; IP under ipcore/.
