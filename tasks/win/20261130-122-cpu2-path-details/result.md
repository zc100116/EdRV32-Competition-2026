# Card 122 results
- HEAD: ce4f7f16dc856bf15c3f6235b00385387dcce3c6. RTL: 0856e2902; card 115 round 2 result: 31984e6a5.
- Tool: PDS 2022.2-SP6.1 build 138931; PG2L200H-6 FBB676; clock period 6.061 ns.
- W1 source: `G:/orca/p115/EdRV32-FPGA/cpu2_core1/report_timing/edrv32_fpga_probe_cpu2_core1_top.rtr`
- W2 source: `G:/orca/p115/EdRV32-FPGA/cpu2_core2/report_timing/edrv32_fpga_probe_cpu2_core2_top.rtr`
- Original native Tcl command: `report_timing -force_to_run -max_path 200 -input_pins true`.
- Extraction: Python standard library pathlib/re, read-only; split at Startpoint, match requested start/end prefixes, select minimum reported Slack. For D, include paths whose capture clock identifies oldest_pc_r, even if the header names a combinational pin. Each file contains 1612 Startpoint blocks across timing sections/corners; minimum selections below are max (slow corner).
- All requested groups were found; no targeted timing report or engineering flow was run. `G:/Program/pango/PDS_2022.2-SP6.1/bin/pds_shell.exe -help` was also executed (shell startup options only, no project loaded). Project files were not modified.

## A-E
- A: `u_core/u_alu/g_pipe0.wb_data_r[10]/opit_0_L6Q_perm/CLK` -> `u_core/u_lsu/state_r_reg[2]/opit_0_inv_L6Q_perm/I5`; slack -2.518 ns; 13 levels; Logic: 3.277ns(39.321%), Route: 5.057ns(60.679%); arrival 12.767 ns, required 10.249 ns, skew -0.078 ns; source lines 4029-4129.
- B1: `u_core/u_alu/g_pipe1.g_late.g_operand1.select_r[1]/opit_0_L6Q_perm/CLK` -> `u_core/u_branch/redirect_pc_r[9]/opit_0_L7Q_perm/CE`; slack -3.502 ns; 14 levels; Logic: 2.367ns(25.877%), Route: 6.780ns(74.123%); arrival 13.541 ns, required 10.039 ns, skew -0.128 ns; source lines 9613-9718.
- B2: `u_core/u_alu/g_pipe1.g_late.g_operand1.select_r[1]/opit_0_L6Q_perm/CLK` -> `u_core/u_frontend/ex_predict_train_tag3_r[7]/opit_0_L6QL5Q1_perm/CE`; slack -3.543 ns; 14 levels; Logic: 2.315ns(25.256%), Route: 6.851ns(74.744%); arrival 13.560 ns, required 10.017 ns, skew -0.150 ns; source lines 6903-7008.
- C: `u_core/u_issue/tail_r[1]/opit_0_inv_L6Q_perm/CLK` -> `u_core/u_frontend/u_ib/g_dual_head.g_cache[0].payload_r[34]/opit_0_L6Q_perm/CE`; slack -3.462 ns; 10 levels; Logic: 1.613ns(18.065%), Route: 7.316ns(81.935%); arrival 13.296 ns, required 9.834 ns, skew -0.306 ns; source lines 11918-12011.
- D: `u_core/u_icache/g_way[1].g_dual.u_tag1/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_tag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB` -> `u_core/u_frontend/u_oldest_response0/g_pair[1].sum_w_maj3_8/gateop_perm/I4`; slack -3.378 ns; 19 levels; Logic: 4.757ns(52.622%), Route: 4.283ns(47.378%); arrival 13.355 ns, required 9.977 ns, skew -0.083 ns; source lines 17890-18010. Actual capture register: `u_core/u_frontend/oldest_pc_r[3]/opit_0_inv_AQ_perm/CLK` (capture clock row).
- E: `u_core/u_alu/g_pipe0.mem_result_select_r[2]/opit_0_L6Q_perm/CLK` -> `u_core/u_alu/g_pipe0.mem_result_r[30]/opit_0_L6Q_perm/I3`; slack -3.370 ns; 8 levels; Logic: 2.224ns(24.333%), Route: 6.916ns(75.667%); arrival 13.531 ns, required 10.161 ns, skew -0.089 ns; source lines 18480-18567.

## Issues
- Native report has no separate library cell type column. Complete native Location, Delay Type, Incr, Path, Logical Resource and net fanout columns are preserved in artifacts/path_details.txt. Exact library cell types: not obtained; no types inferred from names.
- D header endpoint is a combinational pin; capture clock row names oldest_pc_r[3]. The complete block through capture register clock, setup, required time and slack is included.
- Worst means the minimum slack among matching paths present in the native reports.
