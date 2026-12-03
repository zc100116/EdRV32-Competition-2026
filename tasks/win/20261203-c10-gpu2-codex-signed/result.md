# C10 signed arithmetic and tag backpressure: fixed full-T PDS measurement

## Inputs, environment and fixed flow

- Frozen dispatch HEAD: `2eca44d44d2b12d41cfc7d413b093d3f5fb2d779`; measured RTL: `cc0faae54b895e520562bc3b1c70458c60c02069`.
- Result branch starts from the frozen HEAD: `win/20261203-c10-gpu2-codex-signed`.
- PDS 2022.2-SP6.1 build 138931; PG2L200H-6 FBB676; requested clock period 6.061 ns. Invocation from the new project directory was `pds_shell.exe -file run_tile.tcl -work_dir G:/orca/gpu2-codex-c10/EdRV32-FPGA/gpu2_tile -project_name gpu2_tile`. The fixed `fpga/scripts/flow_probe_gpu2.tcl` flow used `dc_duplication FALSE`, `max_path 2000`, `nworst 1`, `min_max`, and `input_pins TRUE`; RTL, constraints, IP parameters, and scripts were not changed.
- Project: `G:/orca/gpu2-codex-c10/EdRV32-FPGA/gpu2_tile`; source junction `G:/orca/gpu2-codex-c10/EdRV32-Competition-2026` points to this checkout. The five IP IDFs were copied from each p173 `ipcore/<IP>/<IP>.idf` subdirectory and generated in the new project. ROM initialization data was copied from `fpga/ip/gpu_recip_p18.dat`.
- The captured PDS startup console printed `Flow-0048` (16x32 IDF format unsupported) and `Flow-0163` (failed to parse `run_tile.tcl` line 4). The same invocation then generated all five IPs with zero generator errors/warnings and completed compile, synthesize, dev_map, PNR, and report_timing; no option change or retry was made. Full console and stage evidence are retained locally at `G:/orca/gpu2-codex-c10/EdRV32-FPGA/gpu2_tile/run_tile.log` and summarized in `artifacts/stages.log`.
- Task-card Linux lint, boundary, package, and review evidence was reused; Windows tests were not rerun.

## Four-corner timing

| Corner | Setup WNS / TNS (ns) | Failing / total setup endpoints | Hold WHS / THS (ns) | Failing / total hold endpoints |
|---|---:|---:|---:|---:|
| Slow | +0.114 / 0 | 0 / 85,226 | +0.126 / 0 | 0 / 85,226 |
| Fast | +2.500 / 0 | 0 / 85,226 | +0.100 / 0 | 0 / 85,226 |

The native report says `All Constraints Met`. Requested frequency is 164.9893 MHz at 6.0610 ns; estimated frequency is 168.1520 MHz at 5.9470 ns. The estimated frequency and +0.114 ns Slow setup slack support the nominal 165 MHz target under this report. Exact 165 MHz corresponds to 6.060606... ns, about 0.394 ps shorter than the requested period; the report shows positive slack and no endpoint failure, so this rounding difference is not a physical timing violation. Complete native timing summary is in `artifacts/timing_summary.txt`.

The worst Slow setup path in the returned top-2000 is `u_tile/u_setup/v_r[26]/CLK -> u_tile/u_setup/u_plus/s1_q_r[20]/I0`, +0.114 ns, 7 logic levels, 1.827 ns logic, 3.744 ns route, and -0.040 ns clock skew. All 2,000 returned Slow setup paths have positive slack; that statement is limited to this report window.

## Device and hierarchy resources

| Candidate | Map probe LUT / FF | Map `u_tile` LUT / FF | Post-PNR CLMA+CLMS LUT / FF | Distributed RAM / APM / DRM / IO |
|---|---:|---:|---:|---:|
| C07 | 27,660 / 24,399 | 27,516 / 22,991 | 31,414 / 24,399 | 2,882 / 47 / 18 / 3 |
| C09 | 26,673 / 23,904 | 26,529 / 22,496 | 30,588 / 23,904 | 2,386 / 47 / 22 / 3 |
| C10 | 26,668 / 23,860 | 26,524 / 22,452 | 30,555 / 23,860 | 2,386 / 47 / 22 / 3 |

C10 post-PNR CLMA is 7,769 cells with 23,114 LUT and 16,095 FF; CLMS is 2,575 cells with 7,441 LUT and 7,765 FF. The map hierarchy reports `u_setup` 8,316 LUT / 5,046 FF, `u_shade` 7,498 / 7,678, `u_tex` 5,453 / 4,811, and `u_front` 1,739 / 816. The complete hierarchy preserves DRAM/APM/DRM and individual g_fix/g_tex, LOD, perspective, raster, rect-walk, tag, and miss-RAM rows; parent and child resources are not added together. See `resource_map_summary.txt`, `resource_pnr_clm.txt`, `resource_hier_map.txt`, `resource_hier_pnr.txt`, `resource_hier.txt`, and `module_resource_compare.txt`.

Relative to C09, C10 map probe is -5 LUT / -44 FF and post-PNR CLMA+CLMS is -33 LUT / -44 FF; DRAM/APM/DRM remain 2,386/47/22. Relative to C07, post-PNR is -859 LUT / -539 FF, with DRAM/APM/DRM changing from 2,882/47/18 to 2,386/47/22. These are combined candidate measurements and do not isolate an individual RTL change.

## Slow top-2000 path families and C07/C09 comparison

`artifacts/path_families.txt` groups all 2,000 returned Slow setup paths by destination module and endpoint family, retaining positive slack, count, worst slack, levels, logic/route/skew ranges, and exact worst start/end. C10 has 173 groups; the same native parser applied to the stored C07 and C09 `.rtr` reports returns 245 and 209 groups. `path_family_compare.txt` and `focus_compare_c07_c09_c10.txt` mark missing families as outside that candidate's top-2000 window.

C10 explicitly reports the renamed arithmetic families: `n_coeff_r` (formerly `n_mag_r`) and `s2_coeff_r` (formerly `s2_mag_r`) do not appear as endpoints in this top-2000 window. This is not a claim that they have no paths or positive slack outside the window. The global limiting endpoint is now the plus `s1_q_r` family; individual family details are retained rather than replacing old APM/numerator or plus paths with that one endpoint.

| Signed arithmetic endpoint family | C10 top-2000 count and worst slack |
|---|---:|
| `u_na/s1_coeff_r`, `s1_exp_r`, `s1_span_r`, `s1_sign_r` | 0 each; not returned |
| `u_na/s1_length_r` | 2; worst +0.412 ns, 6 levels |
| `u_na/mag_r`, `sign_r` | 0 each; not returned |
| `u_na/exp_r` | 2; worst +0.455 ns, 7-8 levels |
| `u_plus/s2_coeff_r`, `s2_exp_r` | 0 each; not returned |
| `u_plus/u_norm/s1_coeff_r`, `s1_exp_r`, `s1_length_r`, `s1_sign_r` | 0 each; not returned |
| `u_plus/u_norm/s1_span_r` | 1; worst +0.750 ns, 7 levels |
| `u_plus/u_norm/mag_r` | 1; worst +0.655 ns, 5 levels |
| `u_plus/u_norm/sign_r` | 0; not returned |
| `u_plus/u_norm/exp_r` | 2; worst +0.523 ns, 6-7 levels |

`focus_paths.txt` records each register's logic/route/skew ranges and exact endpoints. The returned `u_na/s1_length_r` and plus `u_norm/s1_span_r` paths launch from the corresponding `s1_coeff_r`; they are not substituted for absent `n_coeff_r` or `s2_coeff_r` endpoint families. Other returned groups include plus q/r/bypass (64, worst +0.114 ns), front p1 (49, +0.193 ns), interpolation g_fix/g_tex non-CE data/port endpoints (345, +0.152 ns) and CE endpoints (151, +0.345 ns), LOD/perspective (15, +0.491 ns), texture coordinate/address (45, +0.236 ns), and shade job/output payload endpoints (293, +0.143 ns). Front p2 endpoints were not returned.

## Tag/backpressure data arcs, fanout, and route evidence

Native `CLKB` startpoints are classified from their following timing arcs. C10 returns five tag-data paths to logical `write_bin_r` and six to `reserved_r` data endpoints. In the worst write-pointer path, `DRM_622_522/CLKB[0]` is followed by `QB0[2]` with a 1.644 ns clock-to-output arc, then `tag_q_w[34]`, the N570 compare carry chain, `pass_data_w[1]`, `miss_count_w_sum0`, and the `write_bin_r[2]` data input; slack is +0.197 ns, logic 2.692 ns, route 2.806 ns, skew -0.036 ns. The worst reserved path uses the same QB output and compare chain through `pass_data_w[1]`, `miss_count_w[0]`, N679, and the `reserved_r[4]` data endpoint; slack is +0.299 ns, logic 3.022 ns, route 2.487 ns, skew -0.079 ns. These are data arcs launched from DRM QB after clock arrival, not clock-network paths.

No forwarding D/CE, tag miss-RAM WE, or tag-bank DRM WEA paths were returned in C10 Slow top-2000. Same-parser endpoint-pin comparison: C07 returned 16 forwarding CE, 30 miss-RAM WE and 24 miss-RAM CE paths; C09 returned 102 forwarding CE, 56 miss-RAM WE plus 6 miss-RAM CE (62 combined read_r-family endpoints), and 2 tag-bank WEA paths. C10 returned none of those D/CE/WE/WEA endpoint paths in its top-2000 window. These absences are window limits and do not prove full-design paths are positive. `tag_data_arc_classification.txt`, `tag_source_path_inventory.txt`, `tag_path_compare.txt`, and `whole_structure_compare.txt` retain endpoint-pin classifications and C07/C09/C10 comparisons. `step_w` appears in C10 traces, while `t1_go_w` and `advance_w` tokens do not; endpoint identity alone is not used to claim a direct go-to-step path.

The DMR high-fanout table reports `advance_w` 1,347 (C07 1,346; C09 1,347); `plane_addr_w[0..3]` 770 each; `start_r` 735; `rsel_r` 549; `bsel_r` 507; `double_r` 465; and rect `step_w` 282. `fanout.txt` ranks routed non-clock/non-reset net segments present in Slow top-2000 traces; `focus_fanout.txt` retains DMR high-fanout entries for task nets. Bus bit fanouts are not summed.

PNR routed 41,530/41,530 nets. General routing began at iteration 2 with 36,404 unrouted nets and 249,034 overused entries; final general iteration 42 reported 0/0. Detail route iteration 45 reported 0 unrouted nets. `critical_path_diff_worst_slack` was -269 ps (place +383 ps, route +114 ps). C10 produced 41 CongestionNetInfo and 41 CongestionPlot snapshots; the last NetInfo file is empty. The final 6x6 plot reports 25,050 zero entries and 6,315 entries of -1, matching raw C07/C09 grid counts. Snapshot count and grid values alone do not establish congestion severity. `congestion_focus.txt` records task-related nets' maximum native NetInfo values without assigning units or causes; C07/C09/C10 route evidence is in `route_congestion.txt`.

## Stage time and native reports

Compile 16 s; synthesize 1m33s; dev_map 25 s; PNR 5m47s; report_timing 35 s; compile-through-report_timing 8m36s. Five IP generation logs report zero errors and zero warnings; the tool did not emit an aggregate IP-generation wall time. Full raw `.rtr`, `.dmr`, `.prr`, IP outputs, and `run_tile.log` remain under `G:/orca/gpu2-codex-c10/EdRV32-FPGA/gpu2_tile` and are not committed. Exact report paths and top-2000 scope are in `extraction_scope.txt`.

The one authorized fixed full-T measurement and extraction are complete. The run meets its 6.061 ns constraint and native estimated frequency is 168.1520 MHz; adoption remains for the coordinator's joint decision.
