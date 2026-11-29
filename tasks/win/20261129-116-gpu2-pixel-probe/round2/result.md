# Card 116 round 2 results
- HEAD: `6ad235190b62b9e06ce201804f87acf925e0907c`; includes task commit `79c5be7e4`. Tested RTL baseline `3679ca1bb`.
- PDS 2022.2-SP6.1 build 138931; PG2L200H-6 FBB676; clk_i 4.545 ns; no bitstream or board run.
- Command: `pds_shell.exe -file run_pixel.tcl -work_dir G:/orca/EdRV32-FPGA/gpu2_pixel -project_name gpu2_pixel`; PowerShell timestamps each output line into run_pixel.log.
- IP creation: copied card 115 IDF structure, set names/parameters per the three IP guides, generated headlessly with `ip_generate.exe -i <project>/ipcore/<name>/<name>.idf`. Each generated with 0 errors / 0 warnings.
- IP verification: queue 32x16/address4 and pixel32 32x32/address5, wr_clk/rd_clk/rst/wr_en plus wr_addr/rd_addr/wr_data/rd_data; OUT_REG=0, async read, no init. tile18 2048x18/address11, wr_clk/wr_rst/wr_en/wr_addr/wr_data and rd_clk/rd_rst/rd_clk_en/rd_addr/rd_data; RD_CLK_EN=1, OUTPUT_REG=0, no byte enable or initialization, one synchronous read stage and read enable hold. Module names and ports/widths match; collision behavior deviation accepted by coordinator below.
## Timing
- Routed successfully; iteration 39 unrouted 0. 220 MHz constraint not met.
- Slow: WNS -1.053 ns; TNS -212.858 ns; WHS 0.138 ns; THS 0.000 ns.
- Fast: WNS 1.240 ns; TNS 0.000 ns; WHS 0.100 ns; THS 0.000 ns.
- Native Estimated Frequency: 178.6352 MHz; Estimated Period 5.5980 ns.
- Worst five setup paths:

| Start -> End | Slack (ns) | Logic levels |
|---|---:|---:|
| `u_path/u_color/fog_valid_r/opit_0_inv_L6QL5Q_perm/CLK` -> `u_path/u_color/g_lane[0].u_env/g_channel[2].u_product/u_apm/gopapm/X[5]` | -1.053 | 7 |
| `u_path/u_color/fog_valid_r/opit_0_inv_L6QL5Q_perm/CLK` -> `u_path/u_color/g_lane[1].u_env/g_channel[0].u_product/u_apm/gopapm/X[7]` | -1.009 | 6 |
| `u_path/u_color/fog_valid_r/opit_0_inv_L6QL5Q_perm/CLK` -> `u_path/u_color/g_lane[0].u_env/g_channel[2].u_product/u_apm/gopapm/X[7]` | -1.005 | 7 |
| `u_path/u_color/fog_valid_r/opit_0_inv_L6QL5Q_perm/CLK` -> `u_path/u_color/g_lane[1].u_env/g_channel[2].base0_r[8]/opit_0_L6Q_perm/I0` | -0.999 | 9 |
| `u_path/u_color/fog_valid_r/opit_0_inv_L6QL5Q_perm/CLK` -> `u_path/u_color/g_lane[0].u_env/g_channel[2].u_product/u_apm/gopapm/X[4]` | -0.992 | 7 |
## Resources
- Native map: LUT 4247 (3%); FF 4246 (2%); APM 28 (4%); DRM 5 (2%); Distributed RAM 181 (1%); IO 3 (1%).
- Round 1 totals: LUT 4329, FF 3559, APM 32, DRM 0, distributed RAM 0; WNS -0.707 ns. Round 2: LUT 4247, FF 4246, APM 28, DRM 5, distributed RAM 181; WNS -1.053 ns. The complete path and narrower surviving blend change the measured structure.
- | Use of CLMA                       | 1258     | 30075         | 5
- | Use of CLMS                       | 440      | 9875          | 5
- Number of unique control sets : 33

P&R inclusive hierarchy (full native rows including per-IP/APM instances in resource_hier.txt):

| Module | LUT | FF | Distributed RAM | APM | DRM |
|---|---:|---:|---:|---:|---:|
| u_path.u_buffer | 0 | 0 | 0 | 0 | 5 |
| u_path.u_color | 2779 | 1854 | 85 | 16 | 0 |
| u_path.u_color.g_lane[0].u_env | 1333 | 674 | 0 | 4 | 0 |
| u_path.u_color.g_lane[0].u_fog | 82 | 149 | 0 | 4 | 0 |
| u_path.u_color.g_lane[1].u_env | 924 | 616 | 0 | 4 | 0 |
| u_path.u_color.g_lane[1].u_fog | 81 | 72 | 0 | 4 | 0 |
| u_path.u_rmw | 1229 | 1448 | 96 | 12 | 0 |
| u_path.u_rmw.g_lane[0].u_blend | 390 | 310 | 0 | 6 | 0 |
| u_path.u_rmw.g_lane[0].u_tests | 69 | 0 | 0 | 0 | 0 |
| u_path.u_rmw.g_lane[1].u_blend | 384 | 310 | 0 | 6 | 0 |
| u_path.u_rmw.g_lane[1].u_tests | 72 | 0 | 0 | 0 | 0 |
- Top-level stimulus/observation direct synthesis netlist enumeration: LUT primitives 166, FF primitives 945; includes LFSR/epoch, configuration, initialization/readback and fold. Post-P&R exclusive top counts: not obtained; the native table only gives inclusive top and u_path rows. Full cell-type counts are appended to resource_hier.txt; no subtraction used.
- Coverage is folded into fog. Independent coverage/u_logic counts: not obtained; no separate surviving native hierarchy rows.
## Stage durations
```tsv
stage	start_utc	elapsed_seconds
project	2026-11-29T16:57:47.552293+00:00	0.005
ip:ip_ram_gpu2_queue	2026-11-29T16:57:47.557287+00:00	6.477
ip:ip_ram_gpu2_tile18	2026-11-29T16:57:54.034183+00:00	6.276
ip:ip_lutram_gpu2_pixel32	2026-11-29T16:58:00.309879+00:00	6.205
ip_generate	2026-11-29T16:57:47.557287+00:00	18.958
compile	2026-11-29T16:58:06.514899+00:00	4.239
synthesize	2026-11-29T16:58:10.753495+00:00	22.101
dev_map	2026-11-29T16:58:32.854846+00:00	11.682
pnr	2026-11-29T16:58:44.536697+00:00	113.190
report_timing	2026-11-29T17:00:37.727141+00:00	20.211
```
## Issues and deviations
- The generator fixes NORMAL_WRITE. Generated ipcore/ip_ram_gpu2_tile18/rtl/ipm2l_sdpram_v1_10_ip_ram_gpu2_tile18.v lines 853-854:
```verilog
                .WRITE_MODE_A             ( "NORMAL_WRITE"           ),
                .WRITE_MODE_B             ( "NORMAL_WRITE"           ),
```
- Coordinator explicitly accepted this configuration, as in card 115; same-address read/write behavior does not affect this card resource/timing measurements and will be handled separately by the RTL worker. No generated source, RTL, constraints, IP guide or repository scripts modified.
- Startup preparse errors below were explicitly accepted by coordinator as the same pds_shell driver pre-read issue seen in round 1/card 115; execution continued in the same process. No E: lines occurred after project stage began.
```
2026-11-30T00:57:47.4548320+08:00 E: Flow-0048: The format of file {G:/orca/EdRV32-FPGA/gpu2_pixel/ipcore/ip_ram_gpu2_queue/ip_ram_gpu2_queue.idf} is not supported.
2026-11-30T00:57:47.4558322+08:00 E: 
2026-11-30T00:57:47.4558322+08:00 E: Flow-0163: Failed to parse file "G:/orca/EdRV32-FPGA/gpu2_pixel/run_pixel.tcl" at line 4. Check if the command options or arguments are valid.
```
- compile imported 16 sources with FPGA_MODE and the requested top; all stages have BEGIN/END. Native warnings include unconstrained fold_o/rst_n_i and constant-probe loops; constraints unchanged.
- Card 115 extraction script reused with only project/output/top/log paths changed. Setup/hold candidates: 400 each across Slow/Fast; sorted by native slack for setup200/detail20/hold20. Missing native fields are not estimated.
## Local paths and cleanup
- Project/IPs/drivers/native reports and logs retained at `G:/orca/EdRV32-FPGA/gpu2_pixel/`; original reports: `report_timing/edrv32_fpga_probe_gpu2_pixel_top.rtr`, `device_map/edrv32_fpga_probe_gpu2_pixel_top.dmr`, `place_route/edrv32_fpga_probe_gpu2_pixel_top.prr`, `synthesize/edrv32_fpga_probe_gpu2_pixel_top_controlsets.txt` and `synthesize/edrv32_fpga_probe_gpu2_pixel_top_syn.vm`.
- Temporary extraction/report scripts removed after extraction. Engineering directories and ipcore retained for rerun. Round 1 result and artifacts preserved in round1/. Original untracked video QQ20261129-192115.mp4 untouched. Repository returned to main after result commit/push; tracked worktree clean.
