set_arch -family Logos2 -device PG2L200H -speedgrade -6 -package FBB676
report_timing -input_db_file input-pnr.adf -nworst 1 -force_to_run -to {u_fp32/u_pair*/s3_*/*/* u_fp32/u_dp/s3_*/*/*} -max_path 20
