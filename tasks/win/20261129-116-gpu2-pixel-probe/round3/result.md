# Card 116 round 3 results
- Tested HEAD: `d8a5d0324f05bb5a856629b4a3f9860297ac8317`; contains `8146f8065`, pixel baseline `63d8937e8`.
- PDS 2022.2-SP6.1 build 138931, PG2L200H-6 FBB676, clk_i 4.545 ns; no bitstream/board run.
- Command: `pds_shell.exe -file run_pixel.tcl -work_dir G:/orca/EdRV32-FPGA/gpu2_pixel -project_name gpu2_pixel`; unchanged PowerShell timestamp driver.
## Timing
- Routed: iteration 48, unrouted 0; 220 MHz constraint not met.
- Slow WNS/TNS/WHS/THS: -1.782 / -355.163 / 0.142 / 0.000 ns.
- Fast WNS/TNS/WHS/THS: 0.784 / 0.000 / 0.100 / 0.000 ns.
- Native Estimated Frequency 158.0528 MHz, Estimated Period 6.3270 ns.

| Worst setup start -> end | Slack(ns) | Levels |
|---|---:|---:|
| `env1_mode_r[0]/opit_0_L6QL5Q1_perm/CLK` -> `u_path/u_color/g_lane[1].u_env/g_channel[0].u_product/u_apm/gopapm/X[6]` | -1.782 | 8 |
| `env1_mode_r[0]/opit_0_L6QL5Q1_perm/CLK` -> `u_path/u_color/g_lane[0].u_env/g_channel[0].u_product/u_apm/gopapm/X[4]` | -1.645 | 8 |
| `env0_enable_r/opit_0/CLK` -> `u_path/u_color/g_lane[1].u_env/g_channel[1].u_product/u_apm/gopapm/X[6]` | -1.622 | 7 |
| `env1_mode_r[0]/opit_0_L6QL5Q1_perm/CLK` -> `u_path/u_color/g_lane[0].u_env/g_channel[2].u_product/u_apm/gopapm/X[7]` | -1.619 | 8 |
| `env1_mode_r[0]/opit_0_L6QL5Q1_perm/CLK` -> `u_path/u_color/g_lane[1].u_env/g_channel[0].u_product/u_apm/gopapm/X[23]` | -1.597 | 8 |

## Resources
- LUT 4605 (3%), FF 4382 (2%), APM 28 (4%), DRM 5 (2%), distributed RAM 181 (1%), IO 3 (1%). CLMA 1450 (5%), CLMS 416 (5%); control sets 40.

| Native inclusive P&R module | LUT | FF | Distributed RAM | APM | DRM |
|---|---:|---:|---:|---:|---:|
| + u_buffer | 0 | 0 | 0 | 0 | 5 |
| + u_color | 3104 | 1990 | 85 | 16 | 0 |
| + g_lane[0].u_env | 725 | 688 | 0 | 4 | 0 |
| + g_lane[0].u_fog | 82 | 149 | 0 | 4 | 0 |
| + g_lane[1].u_env | 717 | 650 | 0 | 4 | 0 |
| + g_lane[1].u_fog | 81 | 72 | 0 | 4 | 0 |
| + u_rmw | 1261 | 1448 | 96 | 12 | 0 |
| + g_lane[0].u_blend | 388 | 310 | 0 | 6 | 0 |
| + g_lane[0].u_tests | 73 | 0 | 0 | 0 | 0 |
| + g_lane[1].u_blend | 386 | 310 | 0 | 6 | 0 |
| + g_lane[1].u_tests | 79 | 0 | 0 | 0 | 0 |
- Top-level direct synthesis primitive enumeration appended to resource_hier.txt: LFSR/epoch/configuration/init/readback/fold. Exclusive P&R top counts: not obtained; coverage folded into fog; independent coverage/u_logic counts: not obtained.
## Comparison with round 2

| Metric | Round 2 | Round 3 |
|---|---:|---:|
| WNS(ns) | -1.053 | -1.782 |
| Estimated frequency(MHz) | 178.6352 | 158.0528 |
| LUT/FF | 4247/4246 | 4605/4382 |
| APM/DRM/distributed RAM | 28/5/181 | 28/5/181 |
| u_color LUT/FF | 2779/1854 | 3104/1990 |
| lane0 u_env LUT/FF | 1333/674 | 725/688 |
| lane1 u_env LUT/FF | 924/616 | 717/650 |
- Worst path changed from u_color/fog_valid_r -> lane0 u_env channel2 APM X[5], 7 levels (first5: 6-9), to top env1_mode_r[0] -> lane1 u_env channel0 APM X[6], 8 levels (first5: 7-8).
## Stage durations
```tsv
stage	start_utc	elapsed_seconds
project	2026-11-29T17:41:15.489407+00:00	0.004
ip:ip_ram_gpu2_queue	2026-11-29T17:41:15.492909+00:00	5.270
ip:ip_ram_gpu2_tile18	2026-11-29T17:41:20.763153+00:00	5.444
ip:ip_lutram_gpu2_pixel32	2026-11-29T17:41:26.207610+00:00	5.580
ip_generate	2026-11-29T17:41:15.492909+00:00	16.295
compile	2026-11-29T17:41:31.787790+00:00	3.731
synthesize	2026-11-29T17:41:35.518738+00:00	23.892
dev_map	2026-11-29T17:41:59.411038+00:00	10.329
pnr	2026-11-29T17:42:09.740131+00:00	101.776
report_timing	2026-11-29T17:43:51.516045+00:00	16.696
```
## IP creation and verification
- Reused round2 project ipcore IDFs unchanged; flow regenerated all three with ip_generate.exe -i: 0 errors/0 warnings each. Module/port names and widths checked: queue 32x16/address4, pixel32 32x32/address5, OUT_REG=0 and no initialization; tile18 2048x18/address11, RD_CLK_EN=1, OUTPUT_REG=0, WR_BYTE_EN=0, no initialization, synchronous one-stage read and read-enable hold.
- Existing round2 accepted deviation retained: tile18 library WRITE_MODE_A/B NORMAL_WRITE. No RTL, constraints, generated IP, IP guide or repository scripts edited.
## Issues and deviations
- Coordinator accepted repeated startup preparse errors and continuing same process; no rerun. No E: after first EDRV32_STAGE.
```
2026-11-30T01:41:15.3931843+08:00 E: Flow-0048: The format of file {G:/orca/EdRV32-FPGA/gpu2_pixel/ipcore/ip_ram_gpu2_queue/ip_ram_gpu2_queue.idf} is not supported.
2026-11-30T01:41:15.3941842+08:00 E: 
2026-11-30T01:41:15.3941842+08:00 E: Flow-0163: Failed to parse file "G:/orca/EdRV32-FPGA/gpu2_pixel/run_pixel.tcl" at line 4. Check if the command options or arguments are valid.
```
- Native warnings include constant probe loops and unconstrained probe IO. All stages have BEGIN/END. Card115 extract.py reused with only project/top/output/log paths changed; 400 setup and 400 hold candidates across Slow/Fast sorted by native slack.
## Local paths and cleanup
- Project/native reports: `G:/orca/EdRV32-FPGA/gpu2_pixel/`; report_timing/*.rtr, device_map/*.dmr, place_route/*.prr, synthesize/*_controlsets.txt and *_syn.vm retained. Full native reports/logs not committed.
- Temporary extract.py removed; project, drivers and ipcore retained. Prior results preserved in round1/ and round2/. Original untracked video QQ20261129-192115.mp4 untouched. Result branch pushed, checkout returned to main; tracked worktree clean.
