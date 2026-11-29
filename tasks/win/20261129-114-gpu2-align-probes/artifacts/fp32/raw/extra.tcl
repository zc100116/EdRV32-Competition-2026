set_arch -family Logos2 -device PG2L200H -speedgrade -6 -package FBB676
report_timing -input_db_file input-pnr.adf -max_path 12 -nworst 1 -force_to_run -from {u_fp32/g_lane*.u_scalar/s6_sticky_groups_r*/*/CLK*} -to {u_fp32/g_lane*.u_scalar/s7_reverse_r*/*/*}
file rename -force report_timing/edrv32_fpga_probe_gpu2_fp32_top.rtr e7_reverse_sticky.rtr
report_timing -input_db_file input-pnr.adf -max_path 12 -nworst 1 -force_to_run -from {u_fp32/g_lane*.u_scalar/s6_product_high_r*/*/CLK* u_fp32/g_lane*.u_scalar/s6_product_partial_r*/*/CLK*} -to {u_fp32/g_lane*.u_scalar/s7_reverse_r*/*/*}
file rename -force report_timing/edrv32_fpga_probe_gpu2_fp32_top.rtr e7_reverse_shift.rtr
