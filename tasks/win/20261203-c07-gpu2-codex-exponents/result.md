# C07 result

- Task/full input HEAD: `d7ef99aed133ff5366afd63bb60c28eb4e9d3026`; measured RTL commit: `4f593b86161dbeeac3803fa5281bdb60923daa9b`.
- Tool/device: PDS 2022.2-SP6.1 build 138931; PG2L200H-6 FBB676; 6.061 ns / 165 MHz. Fixed command: `pds_shell.exe -file run_tile.tcl -work_dir G:/orca/gpu2-codex-c07/EdRV32-FPGA/gpu2_tile -project_name gpu2_tile`; unchanged `fpga/scripts/flow_probe_gpu2.tcl`, `dc_duplication FALSE`; no bitstream.
- Project/full native reports: `G:/orca/gpu2-codex-c07/EdRV32-FPGA/gpu2_tile/`. Five original IDFs copied from `G:/orca/p173/EdRV32-FPGA/gpu2_tile/ipcore/<IP>/<IP>.idf`, regenerated in C07; ROM from `fpga/ip/gpu_recip_p18.dat`.
- The first project-load output included Flow-0048/Flow-0163 for the first IDF; the same run continued, generated all five IPs, and completed compile→ADS→map→PNR→report_timing. No retry or option change.

## Timing and comparison

| Metric | C03-B historical | C05 primary | C06 secondary | C07 |
|---|---:|---:|---:|---:|
| Estimated frequency | 161.3424 MHz | 164.2576 MHz | 162.2060 MHz | 168.5488 MHz |
| Slow setup WNS / TNS | −0.137 / −0.473 ns | −0.027 / −0.027 ns | −0.104 / −0.115 ns | +0.128 / 0 ns |
| Slow failing endpoints | 10 / 89,944 | 1 / 91,580 | 2 / 93,111 | 0 / 92,859 |
| Slow hold WHS / THS | +0.113 / 0 ns | +0.137 / 0 ns | +0.139 / 0 ns | +0.121 / 0 ns |
| Fast setup WNS / TNS | +2.360 / 0 ns | +2.350 / 0 ns | +2.259 / 0 ns | +2.484 / 0 ns |
| Fast hold WHS / THS | +0.100 / 0 ns | +0.100 / 0 ns | +0.099 / 0 ns | +0.099 / 0 ns |

C07 reached 168.5488 MHz with +0.128 ns Slow WNS and no failing setup endpoints; the 165 MHz target was met in this report. C05 is the adopted primary comparator; C06 and C03-B are secondary/historical, not single-factor controls. The identity of the worst endpoint is not treated as causal proof of benefit.

## Resources

| Stage | C03-B LUT / FF | C05 LUT / FF | C06 LUT / FF | C07 LUT / FF | Δ C07 vs C05 |
|---|---:|---:|---:|---:|---:|
| Device map | 27,662 / 23,851 | 27,153 / 24,393 | 27,417 / 24,409 | 27,660 / 24,399 | +507 / +6 |
| Post-PNR CLMA+CLMS | 31,429 / 23,851 | 30,916 / 24,393 | 31,206 / 24,409 | 31,414 / 24,399 | +498 / +6 |

C07 map/PNR report 2,882 distributed RAM, 47 APM, 18 DRM and 3 IO. Post-PNR CLMA: 23,761 LUT / 16,290 FF (8,047 used); CLMS: 7,653 LUT / 8,109 FF (2,608 used). `artifacts/comparison_c05_c06_c03b.txt` contains same-report hierarchy rows without adding parent and child totals; `resource_hier.txt` contains the full C07 hierarchy. Pre-run evidence in the task card: setup 3,000 primitives / 13,354 attributes passed; triangle variants totaled 24,242/14,295/14,295 cycles with first fragment at 268; rectangle 8,880 pixels / 9,327 cycles, same C05 package cycles. Yosys proxy was +30 LUT/+6 FF, with no RAM/APM change; it is not physical resource attribution.

## Path families, exponent/plane paths and fanout

`artifacts/path_families_fanout.txt` groups all 2,000 returned Slow setup paths by destination module/register family, includes positive-slack families and gives count, worst slack, level range, reported route-delay sum and skew range. Its scope is only the native Slow setup top-2000. `artifacts/focus_paths.txt` selects exact C07 source/endpoint families; `plane_raddr_paths.txt` gives each exact shade RAM RADDR endpoint family; CE sinks are grouped in `shade_interp_ce_paths.txt` and `tex_advance_ce_paths.txt`.

- Front/VRAM→p1_ep: worst +0.128 ns / 7 levels; VRAM→p1_er: +0.268 ns / 4 levels. p1_mag endpoints and p1-source→p2_shift endpoints did not appear in the Slow top-2000 window.
- Setup normalized exponent `u_plus/u_norm/exp_r`: +0.653 ns / 8 levels; common exponent→q1_shift: +0.356 ns / 11 levels. Other setup exponent and shift families remain in the complete path-family summary.
- Shade plane address→plane RAM RADDR: worst +0.138 ns / 2 levels across 361 matches; shade proceed/upd/q_row→interpolation CE: worst +0.327 ns / 3 levels across 186 matches.
- Texture ready→shade coordinate RAM RADDR: +0.484 ns / 4 levels; shade job RAM RADDR: +0.408 ns / 5 levels.
- Retained C05-related worst paths: front rect span +0.332 ns / 9 levels; texture `a1_level_mask_r` +0.459 ns / 6 levels; tag-reserved +0.150 ns / 8 levels; setup `s1_q_r` +0.217 ns / 9 levels.
- `artifacts/key_fanout.txt` reports exact DMR high-fanout net bits separately, without family sums; route fanout/net delay ranking is in `path_families_fanout.txt`. Example DMR values: texture `advance_w` 1,346; shade `q_row_r` 780; `plane_addr_w[0..3]` 770 each; `upd_w` 549. Clock/reset excluded. Rows absent from the DMR high-fanout listing do not have an exact fanout value here.

Successor-pointer data feedback endpoints and several specific p1_mag/p2_shift endpoints were not returned in Slow top-2000; they are not claimed as positive timing proof. No specific congestion cause is inferred from route delay alone.

## Congestion, runtime and completion

- Native congestion products: 45 plot snapshots and 45 CongestionNetInfo snapshots. `artifacts/route_congestion.txt` contains the actual first-snapshot values and route-iteration counts, with native Windows paths; no undocumented unit or cause is assigned.
- Stage times (native `run_tile.log`): compile 18 s; ADS synthesize 1m58s; dev_map 31 s; PNR 7m33s; report_timing 45 s; compile through report_timing 11m05s. Stage excerpt: `artifacts/stages.log`; full run log: `G:/orca/gpu2-codex-c07/EdRV32-FPGA/gpu2_tile/run_tile.log`.
- Required artifacts: four-corner summary `timing_summary.txt`; setup top 200 `setup_top200.txt`; setup top 20 details `setup_top20_detail.txt`; hold top 20 `hold_top20.txt`; resource summaries `resource_map_summary.txt` and `resource_pnr_clm.txt`.
- The single fixed measurement completed successfully and met the 165 MHz target; adoption remains the coordinator’s joint decision.
