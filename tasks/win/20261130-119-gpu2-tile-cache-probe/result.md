# Card 119 results
- HEAD: 3cb3dc197c6197ad66012abd695ca6db4bc23068; RTL baseline 86c4e13f5.
- PDS 2022.2-SP6.1 build 138931; PG2L200H-6 FBB676; clk_i 4.545 ns; no bitstream or board run.
- Reproduce in project directory: pds_shell.exe -file run_tile_cache.tcl -work_dir G:/orca/EdRV32-FPGA/gpu2_tile_cache -project_name gpu2_tile_cache; PowerShell adds per-line timestamps.
- IP: generated four IDFs without GUI using card 118 project templates. Module names, ports, widths/depths and register settings checked against descriptions. DRM: dual port 1024x32, independent clock enables, whole word writes, no initialization or extra address/output registers. LUTRAM: 16x32, 256x20, 256x2; asynchronous read, no output register or initialization; external wrapper enable register gives one-cycle read and hold. Verification is generated source/parameter inspection; no additional vendor simulation performed. 16 data instances use 16 DRM; APM 0.
## Timing
- Routed successfully: iteration 44, unrouted 0; report_timing completed. 220 MHz target failed.
- Slow: WNS -2.026 ns; TNS -2777.090 ns; WHS 0.105 ns; THS 0.000 ns.
- Fast: WNS 0.714 ns; TNS 0.000 ns; WHS 0.100 ns; THS 0.000 ns.
- Native estimated frequency 152.1838 MHz; period 6.5710 ns.
- Top 200 startpoint classes: cache slot/tap state (g_slot) 143; u_cache/u_lookup 57.
- Top five setup paths:

| Start -> End | Slack ns | Levels |
|---|---:|---:|
| `u_cache/g_slot[12].g_tap[6].tap_state_r[0]/opit_0_L6Q_perm/CLK` -> `u_cache/u_queue/g_tap[5].u_data_address/u_ip/u_ipm_distributed_sdpram_ip_lutram_gpu2_tile_16x32/mem_doreg[5]/opit_0_32X2DL6QL5Q/RADDR[1]` | -2.026 | 7 |
| `u_cache/g_slot[12].g_tap[6].tap_state_r[0]/opit_0_L6Q_perm/CLK` -> `u_cache/u_queue/g_tap[6].u_data_address/u_ip/u_ipm_distributed_sdpram_ip_lutram_gpu2_tile_16x32/mem_doreg[31]/opit_0_32X2DL6QL5Q/RADDR[0]` | -2.023 | 8 |
| `u_cache/g_slot[12].g_tap[6].tap_state_r[0]/opit_0_L6Q_perm/CLK` -> `u_cache/u_queue/g_tap[2].u_data_address/u_ip/u_ipm_distributed_sdpram_ip_lutram_gpu2_tile_16x32/mem_doreg[11]/opit_0_32X2DL6QL5Q/RADDR[1]` | -2.002 | 7 |
| `u_cache/g_slot[12].g_tap[6].tap_state_r[0]/opit_0_L6Q_perm/CLK` -> `u_cache/u_queue/g_tap[7].u_data_address/u_ip/u_ipm_distributed_sdpram_ip_lutram_gpu2_tile_16x32/mem_doreg[3]/opit_0_32X2DL6QL5Q/RADDR[1]` | -2.002 | 7 |
| `u_cache/g_slot[12].g_tap[6].tap_state_r[0]/opit_0_L6Q_perm/CLK` -> `u_cache/u_queue/g_tap[1].u_data_address/u_ip/u_ipm_distributed_sdpram_ip_lutram_gpu2_tile_16x32/mem_doreg[11]/opit_0_32X2DL6QL5Q/RADDR[1]` | -1.997 | 7 |

- Setup top200 and detail top20 sorted across 200 Slow + 200 Fast candidates; hold top20 likewise.
## Resources
- Native map: LUT 6778; FF 3347; APM 0; DRM 16; distributed RAM 1014; IO 3; GPLL/PPLL 0.
- CLMA 1907; CLMS 918; unique control sets 274.
- Native inclusive hierarchy:

| Module | LUT | FF | Distributed RAM | DRM |
|---|---:|---:|---:|---:|
| + u_cache | 6670 | 2533 | 1014 | 16 |
| + u_data | 144 | 40 | 0 | 16 |
| + u_data_select | 58 | 0 | 0 | 0 |
| + u_lookup | 1135 | 292 | 648 | 0 |
| + u_tags | 823 | 162 | 648 | 0 |
| + u_miss_select | 41 | 0 | 0 | 0 |
| + u_queue | 431 | 760 | 365 | 0 |
| + u_reads | 564 | 0 | 0 | 0 |
| + u_tag_select | 38 | 0 | 0 | 0 |

- Entry state/miss merge, miss FSM, bank arbitration, tap masks and portions of return routing are inline in u_cache; separate native LUT/FF counts unavailable. Selectors u_data_select/u_miss_select/u_tag_select, read routing u_reads, lookup u_lookup/tags u_tags, queue u_queue and data RAM u_data are reported.
- Native top total includes stimulus/observation and cache; exclusive top stimulus/observation counts unavailable. Full native hierarchy retained in resource_hier.txt.
## Stage durations
- project: 0.003 s
- ip:ip_ram_gpu2_tile_data: 5.244 s
- ip:ip_lutram_gpu2_tile_16x32: 5.219 s
- ip:ip_lutram_gpu2_tile_256x20: 5.249 s
- ip:ip_lutram_gpu2_tile_256x2: 5.237 s
- ip_generate: 20.948 s
- compile: 6.424 s
- synthesize: 25.260 s
- dev_map: 10.683 s
- pnr: 145.367 s
- report_timing: 17.720 s
## Issues and deviations
- Known preparse diagnostics before first stage, verbatim:
```
2026-11-30T04:09:34.6198479+08:00 E: Flow-0048: The format of file {G:/orca/EdRV32-FPGA/gpu2_tile_cache/ipcore/ip_ram_gpu2_tile_data/ip_ram_gpu2_tile_data.idf} is not supported.
2026-11-30T04:09:34.6208175+08:00 E: 
2026-11-30T04:09:34.6208175+08:00 E: Flow-0163: Failed to parse file "G:/orca/EdRV32-FPGA/gpu2_tile_cache/run_tile_cache.tcl" at line 4. Check if the command options or arguments are valid.
```
- No E: after first stage; no RTL, constraints, IP descriptions or repository scripts changed. Native warnings include unconstrained rst_n_i/fold_o and constant probe loop.
- Cleanup: retain project, ipcore, native reports/logs and run_tile_cache.tcl; remove temporary extract.py/report.py/launch.ps1. Original untracked video untouched.
## Local paths
- Project, ipcore, driver and full timestamp log: G:/orca/EdRV32-FPGA/gpu2_tile_cache/
- G:/orca/EdRV32-FPGA/gpu2_tile_cache/report_timing/edrv32_fpga_probe_gpu2_tile_cache_top.rtr
- G:/orca/EdRV32-FPGA/gpu2_tile_cache/device_map/edrv32_fpga_probe_gpu2_tile_cache_top.dmr
- G:/orca/EdRV32-FPGA/gpu2_tile_cache/place_route/edrv32_fpga_probe_gpu2_tile_cache_top.prr
- G:/orca/EdRV32-FPGA/gpu2_tile_cache/synthesize/edrv32_fpga_probe_gpu2_tile_cache_top_controlsets.txt
