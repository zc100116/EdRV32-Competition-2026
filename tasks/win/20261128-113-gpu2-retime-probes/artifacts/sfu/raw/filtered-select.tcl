set_arch -family Logos2 -device PG2L200H -speedgrade -6 -package FBB676
report_timing -input_db_file input-pnr.adf -nworst 1 -force_to_run -from {u_sfu/*capture_r*/*/CLK} -to {u_sfu/g_engine*.u_arithmetic/u_arithmetic/s1_*/*/* u_sfu/g_engine*.u_arithmetic/u_arithmetic/product_exp_r*/*/*} -max_path 20
