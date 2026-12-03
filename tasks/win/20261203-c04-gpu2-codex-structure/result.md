# C04 result

- Task commit: `6cd73f057fb9293a0a649906d3109f787932035a`; measured RTL HEAD: `67ef98174dbb1e45b22b17ff33a6bb72ff544479`.
- Tool/device: PDS 2022.2-SP6.1 build 138931; PG2L200H-6 FBB676; clock constraint 6.061 ns / 165 MHz.
- Project: `G:/orca/gpu2-codex-c04/EdRV32-FPGA/gpu2_tile`; native `run_tile.log` and PDS reports remain there. IP: five requested IDFs copied from the p173 project and regenerated; ROM initialized from repository `fpga/ip/gpu_recip_p18.dat`.
- Fixed flow: `pds_shell.exe -file run_tile.tcl -work_dir G:/orca/gpu2-codex-c04/EdRV32-FPGA/gpu2_tile -project_name gpu2_tile`, sourcing `tasks/win/20261203-c03-gpu2-codex-rect/src/flow_dup.tcl`; PNR used `-dc_duplication TRUE`. No bitstream generated.
- This C04 measurement jointly includes norm48 RTL changes, inline `syn_maxfan=128` hints and P&R logic duplication enabled. It is not a single-factor comparison; timing/resource/copy results cannot be attributed to any one of these changes. The C03-D native report was not present locally when checked; no wait or rerun was made.

## Timing

- PNR and `report_timing` completed. Estimated frequency 150.4891 MHz; the 165 MHz target was not met (period 6.645 ns, slack −0.584 ns).
- Slow: setup WNS/TNS −0.584/−2.519 ns, 14 failing of 89,966 endpoints; hold WHS/THS +0.140/0 ns, no failing endpoints. Fast: setup WNS/TNS +2.080/0 ns, no failing endpoints; hold WHS/THS +0.100/0 ns, no failing endpoints.
- Top 200 setup, top 20 setup detail, top 20 hold, timing summary and all Slow top-2000 path-family groups with positive-slack paths are in `artifacts/`. Path-family tables include per-family count, worst slack, level range, aggregate reported net delay and skew range; their scope is the native Slow setup top-2000. Non-clock nets are ranked separately by reported fanout/delay; clock/reset excluded.

## Resources

| Stage | LUT | FF | Distributed RAM | APM | DRM | IO |
|---|---:|---:|---:|---:|---:|---:|
| Device map | 27,637 | 23,879 | 2,882 | 47 | 18 | 3 |
| Post-PNR (CLMA+CLMS totals) | 31,706 | 23,906 | 2,882 | 47 | 18 | 3 |

- Post-PNR CLMA: 23,788 LUT / 15,763 FF, 8,108 used; CLMS: 7,918 LUT / 8,143 FF, 2,737 used. Native summaries: `artifacts/resource_map_summary.txt`, `resource_pnr_clm.txt`; hierarchy: `resource_hier.txt`.
- ADS logged 424 `syn_maxfan` warning lines saying a lutcarry net fanout was over 10,000 and “wasn't replicated.” The device-map high-fanout table does not retain exact RTL annotation names for individually matching the 13 annotated objects; no per-object acceptance/replication mapping is established. Exact warning excerpt and per-bit fanout/copy evidence are in `artifacts/syn_maxfan_warnings.txt` and `fanout_duplication.txt`.
- P&R emitted 61 `Place-6001` origin replication records, adding 80 physical instances (53 LUT, 27 FF). The artifact lists origin cells and new physical instances. This demonstrates placement replication occurred but does not identify which replications were caused by `syn_maxfan` versus the general duplication optimizer.

## Runtime and result

- compile 17 s; synthesize 1m52s; device map 27 s; PNR 7m18s; report timing 40 s; compile through final report 10m34s. Stage/replication excerpt: `artifacts/stages_replication.log`.
- Measurement completed; the 165 MHz target was not met. Adoption is a separate decision requiring the C03-D comparison and functional/performance context.
