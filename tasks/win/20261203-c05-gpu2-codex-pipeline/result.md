# C05 result

- Task commit/full source HEAD: `9da4fd3a84f6903f437297837174e119e56dab14`; measured RTL commit: `14081c66c453a5a2de8c71460f1789adfb947dcc`.
- PDS: 2022.2-SP6.1 build 138931; PG2L200H-6 FBB676; 6.061 ns / 165 MHz; fixed command: `pds_shell.exe -file run_tile.tcl -work_dir G:/orca/gpu2-codex-c05/EdRV32-FPGA/gpu2_tile -project_name gpu2_tile`. Driver sources only `fpga/scripts/flow_probe_gpu2.tcl` (duplication FALSE); no bitstream.
- IP: five original IDFs copied from `G:/orca/p173/EdRV32-FPGA/gpu2_tile/ipcore/<IP>/<IP>.idf` and regenerated in C05; ROM data is `fpga/ip/gpu_recip_p18.dat`. The initial PDS project-load output included Flow-0048/Flow-0163 for the first IDF, then the same run continued; all five IPs generated and compile→ADS→map→PNR→report_timing completed successfully. No retry or setting change.
- Native project and full reports remain at `G:/orca/gpu2-codex-c05/EdRV32-FPGA/gpu2_tile/`.

## Timing and comparison

| Metric | C03-B | C05 |
|---|---:|---:|
| Estimated frequency | 161.3424 MHz | 164.2576 MHz |
| Slow setup WNS / TNS | −0.137 / −0.473 ns | −0.027 / −0.027 ns |
| Slow failing endpoints | 10 / 89,944 | 1 / 91,580 |
| Slow hold WHS / THS | +0.113 / 0 ns | +0.137 / 0 ns |
| Fast setup WNS / TNS | +2.360 / 0 ns | +2.350 / 0 ns |
| Fast hold WHS / THS | +0.100 / 0 ns | +0.100 / 0 ns |

C05 improved estimated frequency by 2.9152 MHz and Slow WNS by 0.110 ns versus C03-B, but did not meet 165 MHz: estimated slack remains −0.027 ns. C03-B is the paired primary comparator. C04 is historical only and is not used as a causal comparison.

## Resources

| Stage | C03-B LUT / FF | C05 LUT / FF | Delta |
|---|---:|---:|---:|
| Device map | 27,662 / 23,851 | 27,153 / 24,393 | −509 / +542 |
| Post-PNR (CLMA + CLMS LUT / FF) | 31,429 / 23,851 | 30,916 / 24,393 | −513 / +542 |

C05 map and PNR both report 2,882 distributed RAM, 47 APM, 18 DRM and 3 IO. Post-PNR CLMA uses 23,059 LUT / 16,062 FF (7,881 cells); CLMS uses 7,857 LUT / 8,331 FF (2,694 cells). `artifacts/comparison_c03b.txt` contains same-report resource rows without double-counting parent/child modules; `resource_hier.txt` retains the complete C05 map hierarchy. Focused hierarchy shows front/u_rect, setup/u_plus/u_norm, shade/rect_walk/raster/persp/LOD and tex/addr/tags/data/filter.

## Path families, focus and fanout

`artifacts/path_families_fanout.txt` groups all 2,000 returned Slow setup paths by destination submodule/register family, includes positive slack, level ranges, reported route-delay sums/skew ranges, and ranks exact non-clock/reset net names by fanout and net delay. The scope is strictly the returned Slow top-2000; absent families are not characterized outside that window. `artifacts/focus_paths.txt` gives exact endpoint candidates for the C05 stage families.

Within that top-2000, observed worst family candidates include texture A0→A1 +0.531 ns (7 levels), A1p endpoints +0.512 ns (4 levels), front lane selector→setup p1_ep +0.111 ns (8 levels), raster sum_xy endpoint +0.272 ns (5 levels), raster cur_e endpoint +0.215 ns (6 levels), setup/u_plus/u_norm normalization→exp +0.177 ns (8 levels), and shade shared-control endpoints +0.259 ns (11 levels). No direct A1p-start→A2/APM-end path, rectangle→texture path, pair/ready-start→step/CE path, VRAM/fetch→p1_ep path, vertex_sel→p1_ep path, or exact cur_e→mask endpoint pair appeared in Slow top-2000. A2-valid endpoint candidate is separately listed with its actual startpoint; it is not presented as a direct A1p data path.

`artifacts/key_fanout.txt` gives exact map net/bit names and independent fanout values for C05 focus signals, without summing same-named bits. Native timing-path fanout ranking is in `path_families_fanout.txt`. Example exact high fanouts: `u_tile/u_tex/advance_w` 1,346; `u_tile/u_shade/q_row_r` 780; each `plane_addr_w[0..3]` 770; `vram_rd_en_w` 768; `s_r[0]` 556, `s_r[1]` 555, `s_r[2]` 194; `upd_w` 550; `u_rect_walk/step_w` 281; `fill_rd_en_w` 263; `fill_rd_addr_w[0..5]` 259–261. Lane/vertex selector bits are absent from the DMR high-fanout table, so their individual mapped fanout was not obtained; downstream path aliases are not treated as selector fanout. Clock/reset are excluded from candidate summaries.

Native congestion data was produced: 43 plot snapshots and 43 CongestionNetInfo snapshots. `artifacts/route_congestion.txt` reports the first net-info entries and route-log observations (iteration 2: 37,226 unrouted / 257,432 overused; iteration 44: 0/0), with raw Windows paths. Values are reported as tool output only; no congestion cause is inferred.

## Artifacts, runtime and completion

- Required four-corner summary: `artifacts/timing_summary.txt`; setup top 200: `setup_top200.txt`; setup details: `setup_top20_detail.txt`; hold details: `hold_top20.txt`.
- Map hierarchy/resources: `resource_map_summary.txt`, `resource_hier.txt`; PNR/CLMA/CLMS: `resource_pnr_clm.txt`; comparison: `comparison_c03b.txt`; selected structural paths: `focus_paths.txt`; exact fanout: `key_fanout.txt`; congestion: `route_congestion.txt`.
- Stage times: compile 16 s, ADS synthesize 1m35s, dev_map 26 s, PNR 6m25s, report_timing 38 s; compile through final timing report 9m20s. Actual command/stage log: `artifacts/stages.log`; full log: `G:/orca/gpu2-codex-c05/EdRV32-FPGA/gpu2_tile/run_tile.log`.
- Functional/performance evidence was completed before this measurement as recorded in the task card: complete triangle/rectangle packages passed; rectangle total 9,327 cycles versus 9,281 (+0.50%), warm-cache first pixel 143/142 versus 140; triangle total changed by +2–4 cycles.
- Measurement completed successfully; the 165 MHz target was not met. Adoption remains a separate overall decision.
