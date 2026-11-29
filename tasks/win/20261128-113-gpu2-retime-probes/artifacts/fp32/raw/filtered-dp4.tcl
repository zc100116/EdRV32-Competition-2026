set_arch -family Logos2 -device PG2L200H -speedgrade -6 -package FBB676
report_timing -input_db_file input-pnr.adf -nworst 1 -force_to_run -from {u_fp32/u_pair*/s3_*/*/CLK u_fp32/u_dp/s3_*/*/CLK} -to {u_fp32/u_pair*/result_o*/*/* u_fp32/g_dp_queue*.u_dp_queue/*} -max_path 20
