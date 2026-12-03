# C06 result

- Dispatch/task commit and full input HEAD: `3cfb72f93a00bccd570c401fdbcf71c0ac442f09`; measured RTL commit: `f54a1f8f81d013539874e4fede65829d4137a9f1`.
- Tool/device: PDS 2022.2-SP6.1 build 138931; PG2L200H-6 FBB676; 6.061 ns / 165 MHz. Fixed command: `pds_shell.exe -file run_tile.tcl -work_dir G:/orca/gpu2-codex-c06/EdRV32-FPGA/gpu2_tile -project_name gpu2_tile`; unchanged `fpga/scripts/flow_probe_gpu2.tcl`, `dc_duplication FALSE`; no bitstream.
- Project and full native reports: `G:/orca/gpu2-codex-c06/EdRV32-FPGA/gpu2_tile/`. Five original IDFs were copied from `G:/orca/p173/EdRV32-FPGA/gpu2_tile/ipcore/<IP>/<IP>.idf`, regenerated, and ROM initialized from `fpga/ip/gpu_recip_p18.dat`.
- The initial PDS project-load output reported Flow-0048/Flow-0163 for the first IDF, then the same run continued; all five IPs generated and compile→ADS→map→PNR→report_timing completed. No retry or option change.

## Timing and comparison

| Metric | C03-B historical | C05 primary | C06 |
|---|---:|---:|---:|
| Estimated frequency | 161.3424 MHz | 164.2576 MHz | 162.2060 MHz |
| Slow setup WNS / TNS | −0.137 / −0.473 ns | −0.027 / −0.027 ns | −0.104 / −0.115 ns |
| Slow failing endpoints | 10 / 89,944 | 1 / 91,580 | 2 / 93,111 |
| Slow hold WHS / THS | +0.113 / 0 ns | +0.137 / 0 ns | +0.139 / 0 ns |
| Fast setup WNS / TNS | +2.360 / 0 ns | +2.350 / 0 ns | +2.259 / 0 ns |
| Fast hold WHS / THS | +0.100 / 0 ns | +0.100 / 0 ns | +0.099 / 0 ns |

C06 is 2.0516 MHz below C05 estimated frequency; it improves over C03-B by 0.8636 MHz but does not meet 165 MHz (−0.104 ns Slow WNS). C05 is the primary comparison; C03-B is historical context only.

## Resources

| Stage | C03-B LUT / FF | C05 LUT / FF | C06 LUT / FF | Δ C06 vs C05 |
|---|---:|---:|---:|---:|
| Device map | 27,662 / 23,851 | 27,153 / 24,393 | 27,417 / 24,409 | +264 / +16 |
| Post-PNR CLMA+CLMS | 31,429 / 23,851 | 30,916 / 24,393 | 31,206 / 24,409 | +290 / +16 |

C06 map and PNR report 2,882 distributed RAM, 47 APM, 18 DRM and 3 IO. Post-PNR CLMA is 22,996 LUT / 15,873 FF (7,911 used); CLMS is 8,210 LUT / 8,536 FF (2,810 used). `artifacts/comparison_c05_c03b.txt` has C03-B/C05/C06 hierarchy rows without adding parents and children; `resource_hier.txt` is the complete C06 map hierarchy.

## Read-address paths, families and fanout

`artifacts/path_families_fanout.txt` classifies all 2,000 returned Slow setup paths by destination module/register family, including positive-slack families, with count, worst slack, level range, reported route-delay sum and skew range. It also ranks exact non-clock/reset route-path nets; limits are the returned Slow top-2000 and top 180 of 722 distinct path nets. `artifacts/focus_paths.txt` separately captures the required read-address and C05 near-critical families.

- Texture-ready→shade coordinate RAM RADDR: worst matched path +0.422 ns, 5 levels; shade job RAM RADDR: +0.363 ns, 5 levels; output payload RAM RADDR: +0.308 ns, 5 levels.
- The three successor-pointer D-feedback paths (`head_ahead_r`, `issue_ahead_r`, `rp_ahead_r`) were not present in Slow setup top-2000. Their names occur in the full native report only on default-group reset-to-RS paths; these are not treated as pointer feedback timing evidence.
- Texture `f_last_r` path: +0.299 ns, 5 levels. Texture `advance_w` to CE endpoints is grouped in `artifacts/tex_advance_ce_paths.txt` by exact endpoint family (65 returned endpoint paths).
- C05 near-critical paths retained: setup `s1_q_r` +0.483 ns / 6 levels; front lane select→setup `p1_ep` −0.104 ns / 8 levels; texture tag-reserved source +0.095 ns / 6 levels; rect front span +0.378 ns / 5 levels; texture level-mask +0.276 ns / 4 levels; fill-data path +0.282 ns / 5 levels.
- Exact fanout rows available from DMR are in `key_fanout.txt`, with bit indices separate. Examples: tex `advance_w` 1,347; shade `q_row_r` 780; each `plane_addr_w[0..3]` 770; `s_r[0]` 556 and `s_r[1]` 555; `upd_w` 550; fill read enable 263 and read-address bits 259–261. No fanout family sums are used; absent map rows remain unavailable. Clock/reset are excluded.

Native congestion products exist (43 plot and 43 CongestionNetInfo snapshots). `artifacts/route_congestion.txt` includes actual CongestionNetInfo values/paths and route iteration records; it reports tool data without assigning unsupported causes. Full native files remain under `G:/orca/gpu2-codex-c06/EdRV32-FPGA/gpu2_tile/place_route/`.

## Runtime and completion

- compile 17 s; ADS synthesize 1m52s; device map 27 s; PNR 7m18s; report_timing 45 s; compile through final timing report 11m28s. Stage log: `artifacts/stages.log`; full command output: `G:/orca/gpu2-codex-c06/EdRV32-FPGA/gpu2_tile/run_tile.log`.
- Functional/throughput evidence was completed before this measurement as recorded in the task card: texture 4,000 requests/3,963 results/10,164 cycles; triangle package variants and 8,880-pixel rectangle passed with C05 cycle totals unchanged.
- Measurement completed; estimated frequency is below 165 MHz. Adoption remains a separate decision.
