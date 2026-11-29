set_arch -family Logos2 -device PG2L200H -speedgrade -6 -package FBB676
report_timing -input_db_file input-pnr.adf -nworst 1 -force_to_run -to {u_fp32/g_lane*.u_scalar/s7_forward_r*/*/* u_fp32/g_lane*.u_scalar/s7_reverse_r*/*/*} -max_path 20
