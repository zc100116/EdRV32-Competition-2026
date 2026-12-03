# Card 170 results
- HEAD: e1bce1899142ed66b4084f3c5421cfcb329e20f0; PDS 2022.2-SP6.1 build 138931; PG2L200H-6 FBB676.
- Reproduce in project: pds_shell.exe -file run_tile.tcl -work_dir G:/orca/p170/EdRV32-FPGA/gpu2_tile -project_name gpu2_tile
- All five IPs generated; IDFs rebuilt from vendor index.xml defaults and card settings; module/ports/width/depth/read-register configuration checked; ROM uses specified HEX.
- Synthesized IP instance counts: unavailable; retained map hierarchy shows 16x32=88 and 32x32=12 (optimized hierarchy, not source counts).
## Timing
- Routed successfully; zero unrouted; no bitstream, no board; placement WNS -3.242 ns.
- Slow WNS/TNS/WHS/THS: -3.697/-3038.957/0.102/0.000 ns.
- Fast WNS/TNS/WHS/THS: 0.461/0.000/0.100/0.000 ns; estimated 102.4800 MHz; 165 MHz fails.
- Top200 start modules: u_geom 135; u_tex 65; all others 0 (third place tied at zero). Worst 200 selected from Slow/Fast 200 candidates each.
- Worst five setup: start -> end; slack ns; logic levels.
- u_tile/u_geom/area_r[3]/opit_0_AQ_perm/CLK; u_tile/u_geom/seed_w_1/gopdrm_18k/ADB[9]; -3.697; 26; max (slow corner)
- u_tile/u_geom/area_r[3]/opit_0_AQ_perm/CLK; u_tile/u_geom/seed_w_1/gopdrm_18k/ADB[7]; -3.638; 26; max (slow corner)
- u_tile/u_geom/area_r[3]/opit_0_AQ_perm/CLK; u_tile/u_geom/seed_w_1/gopdrm_18k/ADA[7]; -3.602; 26; max (slow corner)
- u_tile/u_tex/u_addr/a1_t0_r[0]/opit_0/CLK; u_tile/u_tex/u_addr/u_row_a/u_apm/gopapm/X[8]; -3.551; 14; max (slow corner)
- u_tile/u_tex/u_addr/a1_t0_r[0]/opit_0/CLK; u_tile/u_tex/u_addr/u_row_a/u_apm/gopapm/X[7]; -3.511; 14; max (slow corner)
## Resources
- Map LUT/FF/APM/DRM/distributed RAM: 24837/21393/46/17/2834. CLMA 7303/30075 (25%); CLMS 2418/9875 (25%); control sets 181.
|Instance|PDS map LUT/FF/APM/DRM|Yosys same order|
|---|---|---|
|u_tile/u_fetch|680/1120/1/0|921/654/0/0|
|u_tile/u_front|536/240/0/0|1178/242/0/0|
|u_tile/u_geom|1921/1179/6/0.5|4203/1250/6/0|
|u_tile/u_output|570/861/0/0|650/567/0/0|
|u_tile/u_setup|8170/5037/18/0|11843/4995/18/0|
|u_tile/u_setup/u_c1|681/181/0/0|not estimated|
|u_tile/u_setup/u_c2|684/181/0/0|not estimated|
|u_tile/u_setup/u_na|372/154/0/0|not estimated|
|u_tile/u_setup/u_nb|466/199/0/0|not estimated|
|u_tile/u_setup/u_nc|402/185/0/0|not estimated|
|u_tile/u_setup/u_offset|1232/734/3/0|not estimated|
|u_tile/u_setup/u_plus|918/552/0/0|not estimated|
|u_tile/u_shade|7151/6549/4/0.5|11143/4615/4/1|
|u_tile/u_shade/u_lod|1261/813/0/0|not estimated|
|u_tile/u_shade/u_persp|1133/1078/4/0.5|not estimated|
|u_tile/u_shade/u_raster|687/414/0/0|not estimated|
|u_tile/u_tex|5272/4223/17/16|7491/3962/18/16|
|u_tile/u_tex/u_addr|1422/782/1/0|not estimated|
|u_tile/u_tex/u_data|1826/1258/0/16|not estimated|
|u_tile/u_tex/u_filter|405/650/16/0|not estimated|
|u_tile/u_tex/u_level|19/0/0/0|not estimated|
|u_tile/u_tex/u_tags|1422/1174/0/0|not estimated|
|u_tile/u_vram|387/768/0/0|not estimated|
- Probe stimulus/observation (top minus u_tile): 144 LUT/1408 FF/0 APM/0 DRM. Children included in parents; fractional DRM is native shared-resource attribution.
- Card120 round2 old T map LUT 39868; current probe 24837, u_tile 24693.
## Stage durations
- project: 2026-12-03T16:21:44+08:00: 0; ip_generate: 2026-12-03T16:21:44+08:00: 27; compile: 2026-12-03T16:22:11+08:00: 16; synthesize: 2026-12-03T16:22:27+08:00: 85; dev_map: 2026-12-03T16:23:52+08:00: 23; pnr: 2026-12-03T16:24:15+08:00: 344; report_timing: 2026-12-03T16:29:59+08:00: 33
## Issues and deviations
- First launch from worktree failed Flow-0002 (driver not found); coordinator authorized restart from project directory.
- Pre-stage Flow-0048/0163 are known card exceptions; no later E: lines. No RTL, constraints, flow scripts or wrappers changed.
- Placement WNS reported through ask; coordinator instructed continued routing. Unconstrained rst_n_i/fold_o warnings retained.
- Extraction reused card115 scripts with path changes; stage timestamps and start-module grouping separately processed. No additional simulation.
## Local paths
- Project G:/orca/p170/EdRV32-FPGA/gpu2_tile; retained run_tile.tcl, run_tile.log and ipcore/.
- Native reports: reports/synthesize/*.snr and *_controlsets.txt; reports/device_map/*.dmr; reports/place_route/*.prr; reports/report_timing/*.rtr.
- Cleanup of project intermediate files failed: automatic approval review rejected the PowerShell recursive cleanup command (blocked by policy); intermediate directories remain locally.
