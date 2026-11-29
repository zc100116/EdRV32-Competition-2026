set_arch -family Logos2 -device PG2L200H -speedgrade -6 -package FBB676
report_timing -input_db_file input-pnr.adf -nworst 1 -force_to_run -to {u_probe/u_normalize/truncated_r*/*/* u_probe/u_normalize/shifted_*/*/*} -max_path 20
