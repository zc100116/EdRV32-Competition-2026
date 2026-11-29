set_arch -family Logos2 -device PG2L200H -speedgrade -6 -package FBB676
puts "CARD114 fp32 top200"
if {[catch {report_timing -input_db_file input-pnr.adf -nworst 1 -force_to_run -max_path 200} reason]} { puts "CARD114 query failed: \$reason" }
if {[file exists {report_timing/edrv32_fpga_probe_gpu2_fp32_top.rtr}]} { file rename -force {report_timing/edrv32_fpga_probe_gpu2_fp32_top.rtr} top200.rtr }
puts "CARD114 fp32 e2"
if {[catch {report_timing -input_db_file input-pnr.adf -nworst 1 -force_to_run -max_path 12 -to {u_fp32/g_lane*.u_scalar/s2_c_exp_m1_r*/*/*}} reason]} { puts "CARD114 query failed: \$reason" }
if {[file exists {report_timing/edrv32_fpga_probe_gpu2_fp32_top.rtr}]} { file rename -force {report_timing/edrv32_fpga_probe_gpu2_fp32_top.rtr} e2.rtr }
puts "CARD114 fp32 e3_c"
if {[catch {report_timing -input_db_file input-pnr.adf -nworst 1 -force_to_run -max_path 12 -to {u_fp32/g_lane*.u_scalar/s3_c_shift_r*/*/*}} reason]} { puts "CARD114 query failed: \$reason" }
if {[file exists {report_timing/edrv32_fpga_probe_gpu2_fp32_top.rtr}]} { file rename -force {report_timing/edrv32_fpga_probe_gpu2_fp32_top.rtr} e3_c.rtr }
puts "CARD114 fp32 e3_product"
if {[catch {report_timing -input_db_file input-pnr.adf -nworst 1 -force_to_run -max_path 12 -to {u_fp32/g_lane*.u_scalar/product_shift_r[3]*/*/*}} reason]} { puts "CARD114 query failed: \$reason" }
if {[file exists {report_timing/edrv32_fpga_probe_gpu2_fp32_top.rtr}]} { file rename -force {report_timing/edrv32_fpga_probe_gpu2_fp32_top.rtr} e3_product.rtr }
puts "CARD114 fp32 e3_base"
if {[catch {report_timing -input_db_file input-pnr.adf -nworst 1 -force_to_run -max_path 12 -to {u_fp32/g_lane*.u_scalar/base_exp_r[3]*/*/*}} reason]} { puts "CARD114 query failed: \$reason" }
if {[file exists {report_timing/edrv32_fpga_probe_gpu2_fp32_top.rtr}]} { file rename -force {report_timing/edrv32_fpga_probe_gpu2_fp32_top.rtr} e3_base.rtr }
puts "CARD114 fp32 e5"
if {[catch {report_timing -input_db_file input-pnr.adf -nworst 1 -force_to_run -max_path 12 -to {u_fp32/g_lane*.u_scalar/s5_sticky_mask_r*/*/*}} reason]} { puts "CARD114 query failed: \$reason" }
if {[file exists {report_timing/edrv32_fpga_probe_gpu2_fp32_top.rtr}]} { file rename -force {report_timing/edrv32_fpga_probe_gpu2_fp32_top.rtr} e5.rtr }
puts "CARD114 fp32 e6_sticky"
if {[catch {report_timing -input_db_file input-pnr.adf -nworst 1 -force_to_run -max_path 12 -from {u_fp32/g_lane[0].u_scalar/u_product/u_head/u_apm/gopapm/CLK u_fp32/g_lane[0].u_scalar/u_product/u_tail/u_apm/gopapm/CLK u_fp32/g_lane[1].u_scalar/u_product/u_head/u_apm/gopapm/CLK u_fp32/g_lane[1].u_scalar/u_product/u_tail/u_apm/gopapm/CLK u_fp32/g_lane[2].u_scalar/u_product/u_head/u_apm/gopapm/CLK u_fp32/g_lane[2].u_scalar/u_product/u_tail/u_apm/gopapm/CLK u_fp32/g_lane[3].u_scalar/u_product/u_head/u_apm/gopapm/CLK u_fp32/g_lane[3].u_scalar/u_product/u_tail/u_apm/gopapm/CLK} -to {u_fp32/g_lane*.u_scalar/s6_sticky_groups_r*/*/*}} reason]} { puts "CARD114 query failed: \$reason" }
if {[file exists {report_timing/edrv32_fpga_probe_gpu2_fp32_top.rtr}]} { file rename -force {report_timing/edrv32_fpga_probe_gpu2_fp32_top.rtr} e6_sticky.rtr }
puts "CARD114 fp32 e6_partial"
if {[catch {report_timing -input_db_file input-pnr.adf -nworst 1 -force_to_run -max_path 12 -to {u_fp32/g_lane*.u_scalar/s6_product_partial_r*/*/*}} reason]} { puts "CARD114 query failed: \$reason" }
if {[file exists {report_timing/edrv32_fpga_probe_gpu2_fp32_top.rtr}]} { file rename -force {report_timing/edrv32_fpga_probe_gpu2_fp32_top.rtr} e6_partial.rtr }
puts "CARD114 fp32 e7_sticky"
if {[catch {report_timing -input_db_file input-pnr.adf -nworst 1 -force_to_run -max_path 12 -from {u_fp32/g_lane*.u_scalar/s6_sticky_groups_r*/*/CLK*} -to {u_fp32/g_lane*.u_scalar/s7_forward_r*/*/* u_fp32/g_lane*.u_scalar/s7_reverse_r*/*/*}} reason]} { puts "CARD114 query failed: \$reason" }
if {[file exists {report_timing/edrv32_fpga_probe_gpu2_fp32_top.rtr}]} { file rename -force {report_timing/edrv32_fpga_probe_gpu2_fp32_top.rtr} e7_sticky.rtr }
puts "CARD114 fp32 e7_shift"
if {[catch {report_timing -input_db_file input-pnr.adf -nworst 1 -force_to_run -max_path 12 -from {u_fp32/g_lane*.u_scalar/s6_product_high_r*/*/CLK* u_fp32/g_lane*.u_scalar/s6_product_partial_r*/*/CLK*} -to {u_fp32/g_lane*.u_scalar/s7_forward_r*/*/* u_fp32/g_lane*.u_scalar/s7_reverse_r*/*/*}} reason]} { puts "CARD114 query failed: \$reason" }
if {[file exists {report_timing/edrv32_fpga_probe_gpu2_fp32_top.rtr}]} { file rename -force {report_timing/edrv32_fpga_probe_gpu2_fp32_top.rtr} e7_shift.rtr }
puts "CARD114 fp32 e8"
if {[catch {report_timing -input_db_file input-pnr.adf -nworst 1 -force_to_run -max_path 12 -to {u_fp32/g_lane*.u_scalar/s8_shift_r*/*/*}} reason]} { puts "CARD114 query failed: \$reason" }
if {[file exists {report_timing/edrv32_fpga_probe_gpu2_fp32_top.rtr}]} { file rename -force {report_timing/edrv32_fpga_probe_gpu2_fp32_top.rtr} e8.rtr }
puts "CARD114 fp32 e10"
if {[catch {report_timing -input_db_file input-pnr.adf -nworst 1 -force_to_run -max_path 12 -to {u_fp32/g_lane*.u_scalar/result_o*/*/*}} reason]} { puts "CARD114 query failed: \$reason" }
if {[file exists {report_timing/edrv32_fpga_probe_gpu2_fp32_top.rtr}]} { file rename -force {report_timing/edrv32_fpga_probe_gpu2_fp32_top.rtr} e10.rtr }
