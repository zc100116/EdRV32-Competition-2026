// R1 ID oracle: projection, pairing, scoreboard rollback and registered credit use.
module tb #(parameter ISSUE_WIDTH=2, parameter [31:0] FPU_FORMAT="NONE");
    localparam T=ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3;
    localparam B=FPU_FORMAT=="FD"?64:32;
    localparam SID=ISSUE_WIDTH==2||FPU_FORMAT=="FD"?6:5;
    logic hpm_load0_valid_i;
    logic [T-1:0] hpm_load0_tag_i;
    logic hpm_load1_valid_i;
    logic [T-1:0] hpm_load1_tag_i;
    logic hpm_load2_valid_i;
    logic [T-1:0] hpm_load2_tag_i;
    logic hpm_div_run_valid_i;
    logic [T-1:0] hpm_div_run_tag_i;
    logic hpm_div_result_valid_i;
    logic [T-1:0] hpm_div_result_tag_i;
    logic clk_i;
    logic rst_n_i;
    logic [T-1:0] age_head_i;
    logic [1:0] retire_count_i;
    wire [T:0] cancel_stale_count_i = {1'b0, T'(cancel_tag_i-age_head_i)};
    logic cancel_valid_i;
    logic [T-1:0] cancel_tag_i;
    logic redirect_valid_i;
    logic pipeline_stall_i;
    logic [2-1:0] csr_fs_i;
    logic [3-1:0] csr_frm_i;
    logic [T+1-1:0] allocate_credit_i;
    logic div_credit_i;
    logic lsu_credit_i;
    logic fp_credit_i;
    logic early_read_busy_i;
    logic [1:0] early_read_bank_i;
    wire allocate_valid_o;
    wire [2-1:0] allocate_count_o;
    wire [2-1:0] ib_remove_count_o;
    wire early_req_valid_o;
    wire [32-1:0] early_req_addr_o;
    wire [T-1:0] early_req_tag_o;
    wire lsu_id_valid_o;
    wire [T-1:0] lsu_id_tag_o;
    wire [32-1:0] lsu_id_instr_o;
    wire lsu_id_early_o;
    wire [8-1:0] issue_hpm_o;
    wire [3-1:0] issue_pair_cause_o;
    wire issue_wait_o;
    logic ib_head0_valid_i;
    logic [32-1:0] ib_head0_pc_i;
    logic [32-1:0] ib_head0_instr_i;
    logic ib_head0_error_i;
    logic [5-1:0] ib_head0_candidates_i;
    logic ib_head0_predict_taken_i;
    logic [32-1:0] ib_head0_predict_target_i;
    logic [SID-1:0] ib_head0_sid_i;
    logic ib_head0_group_last_i;
    logic ib_head0_predict_token_i;
    logic [9-1:0] ib_head0_predict_index0_i;
    logic [9-1:0] ib_head0_predict_index1_i;
    logic [9-1:0] ib_head0_predict_index2_i;
    logic [9-1:0] ib_head0_predict_index3_i;
    logic [12-1:0] ib_head0_predict_base_index_i;
    wire predict_read0_valid_o;
    wire [T-1:0] predict_read0_tag_o;
    wire [9-1:0] predict_read0_index0_o;
    wire [9-1:0] predict_read0_index1_o;
    wire [9-1:0] predict_read0_index2_o;
    wire [9-1:0] predict_read0_index3_o;
    wire [12-1:0] predict_read0_base_index_o;
    wire [T-1:0] allocate0_tag_o;
    wire [32-1:0] allocate0_pc_o;
    wire [32-1:0] allocate0_instr_o;
    wire [5-1:0] allocate0_rd_o;
    wire [2-1:0] allocate0_dest_o;
    wire allocate0_store_o;
    wire allocate0_divide_o;
    wire allocate0_double_beat_o;
    wire [SID-1:0] allocate0_sid_o;
    wire allocate0_group_last_o;
    wire execute0_valid_o;
    wire [T-1:0] execute0_tag_o;
    logic [31:0] execute0_pc_i;
    wire [32-1:0] execute0_instr_o;
    wire [3-1:0] execute0_class_o;
    wire [32-1:0] execute0_imm_o;
    wire execute0_late_o;
    wire execute0_load_o;
    wire execute0_store_o;
    wire execute0_early_o;
    wire execute0_exception_o;
    wire [4-1:0] execute0_cause_o;
    wire [32-1:0] execute0_tval_o;
    wire execute0_predict_taken_o;
    wire id0_valid_o;
    wire [31:0] id0_pc_o;
    wire [31:0] id0_predict_target_o;
    wire [SID-1:0] execute0_sid_o;
    wire [3-1:0] execute0_rm_o;
    wire [B-1:0] id0_source1_data_o;
    wire [T-1:0] execute0_source1_tag_o;
    wire [6-1:0] execute0_source1_select_o;
    wire [5-1:0] execute0_source1_mem_select_o;
    wire [B-1:0] id0_source2_data_o;
    wire [T-1:0] execute0_source2_tag_o;
    wire [6-1:0] execute0_source2_select_o;
    wire [5-1:0] execute0_source2_mem_select_o;
    logic mem0_valid_i;
    logic [T-1:0] mem0_tag_i;
    logic [3-1:0] mem0_class_i;
    logic mem0_load_i;
    logic mem0_memory_i;
    logic mem0_late_i;
    logic wb0_valid_i;
    logic [T-1:0] wb0_tag_i;
    logic [5-1:0] wb0_rd_i;
    logic [32-1:0] wb0_data_i;
    logic ib_head1_valid_i;
    logic [32-1:0] ib_head1_pc_i;
    logic [32-1:0] ib_head1_instr_i;
    logic ib_head1_error_i;
    logic [5-1:0] ib_head1_candidates_i;
    logic ib_head1_predict_taken_i;
    logic [32-1:0] ib_head1_predict_target_i;
    logic [SID-1:0] ib_head1_sid_i;
    logic ib_head1_group_last_i;
    logic ib_head1_predict_token_i;
    logic [9-1:0] ib_head1_predict_index0_i;
    logic [9-1:0] ib_head1_predict_index1_i;
    logic [9-1:0] ib_head1_predict_index2_i;
    logic [9-1:0] ib_head1_predict_index3_i;
    logic [12-1:0] ib_head1_predict_base_index_i;
    wire predict_read1_valid_o;
    wire [T-1:0] predict_read1_tag_o;
    wire [9-1:0] predict_read1_index0_o;
    wire [9-1:0] predict_read1_index1_o;
    wire [9-1:0] predict_read1_index2_o;
    wire [9-1:0] predict_read1_index3_o;
    wire [12-1:0] predict_read1_base_index_o;
    wire [T-1:0] allocate1_tag_o;
    wire [32-1:0] allocate1_pc_o;
    wire [32-1:0] allocate1_instr_o;
    wire [5-1:0] allocate1_rd_o;
    wire [2-1:0] allocate1_dest_o;
    wire allocate1_store_o;
    wire allocate1_divide_o;
    wire allocate1_double_beat_o;
    wire [SID-1:0] allocate1_sid_o;
    wire allocate1_group_last_o;
    wire execute1_valid_o;
    wire [T-1:0] execute1_tag_o;
    logic [31:0] execute1_pc_i;
    wire [32-1:0] execute1_instr_o;
    wire [3-1:0] execute1_class_o;
    wire [32-1:0] execute1_imm_o;
    wire execute1_late_o;
    wire execute1_load_o;
    wire execute1_store_o;
    wire execute1_early_o;
    wire execute1_exception_o;
    wire [4-1:0] execute1_cause_o;
    wire [32-1:0] execute1_tval_o;
    wire execute1_predict_taken_o;
    wire id1_valid_o;
    wire [31:0] id1_pc_o;
    wire [31:0] id1_predict_target_o;
    wire [SID-1:0] execute1_sid_o;
    wire [3-1:0] execute1_rm_o;
    wire [B-1:0] id1_source1_data_o;
    wire [T-1:0] execute1_source1_tag_o;
    wire [6-1:0] execute1_source1_select_o;
    wire [5-1:0] execute1_source1_mem_select_o;
    wire [B-1:0] id1_source2_data_o;
    wire [T-1:0] execute1_source2_tag_o;
    wire [6-1:0] execute1_source2_select_o;
    wire [5-1:0] execute1_source2_mem_select_o;
    logic mem1_valid_i;
    logic [T-1:0] mem1_tag_i;
    logic [3-1:0] mem1_class_i;
    logic mem1_load_i;
    logic mem1_memory_i;
    logic mem1_late_i;
    logic wb1_valid_i;
    logic [T-1:0] wb1_tag_i;
    logic [5-1:0] wb1_rd_i;
    logic [32-1:0] wb1_data_i;
    logic mul_due_valid_i;
    logic [T-1:0] mul_due_tag_i;
    logic fp_wb_valid_i;
    logic [T-1:0] fp_wb_tag_i;
    logic [5-1:0] fp_wb_rd_i;
    wire [B-1:0] id0_source3_data_o;
    wire [T-1:0] execute0_source3_tag_o;
    wire [6-1:0] execute0_source3_select_o;
    wire [5-1:0] id_rs0_o;
    wire id_owner0_o;
    logic [32-1:0] id_data0_i;
    wire [5-1:0] id_rs1_o;
    wire id_owner1_o;
    logic [32-1:0] id_data1_i;
    wire [5-1:0] id_rs2_o;
    wire id_owner2_o;
    logic [32-1:0] id_data2_i;
    wire [5-1:0] id_rs3_o;
    wire id_owner3_o;
    logic [32-1:0] id_data3_i;
    wire [5-1:0] fp_read0_addr_o;
    logic [B-1:0] fp_read0_data_i;
    wire [5-1:0] fp_read1_addr_o;
    logic [B-1:0] fp_read1_data_i;
    wire [5-1:0] fp_read2_addr_o;
    logic [B-1:0] fp_read2_data_i;
    wire source0_valid_o;
    wire source0_domain_o;
    wire [T-1:0] source0_tag_o;
    logic source0_ready_i;
    logic [B-1:0] source0_data_i;
    wire source1_valid_o;
    wire source1_domain_o;
    wire [T-1:0] source1_tag_o;
    logic source1_ready_i;
    logic [B-1:0] source1_data_i;
    wire source2_valid_o;
    wire source2_domain_o;
    wire [T-1:0] source2_tag_o;
    logic source2_ready_i;
    logic [B-1:0] source2_data_i;
    wire source3_valid_o;
    wire source3_domain_o;
    wire [T-1:0] source3_tag_o;
    logic source3_ready_i;
    logic [B-1:0] source3_data_i;
    wire source4_valid_o;
    wire source4_domain_o;
    wire [T-1:0] source4_tag_o;
    logic source4_ready_i;
    logic [B-1:0] source4_data_i;
    initial clk_i=0;
    always #5 clk_i <= ~clk_i;
    wire [21:0] head0_control;
    wire [2:0] head0_class, head0_used, head0_imm_type;
    wire [1:0] head0_domain, head0_dest, head0_fp;
    wire head0_load, head0_store, head0_double, head0_late, head0_exception;
    wire [3:0] head0_cause;
    wire [2:0] head0_exception_kind = !head0_exception ? 3'd0 :
        head0_cause == 2 ? 3'd1 : head0_cause == 3 ? 3'd2 :
        head0_cause == 11 ? 3'd3 : head0_cause == 0 ? 3'd4 : 3'd5;
    assign head0_control = {head0_fp,head0_imm_type,head0_exception_kind,
        head0_late,head0_double,head0_store,head0_load,head0_dest,
        head0_domain,head0_used,head0_class};
    edrv32_cpu2_decode #(.FPU_FORMAT(FPU_FORMAT)) u_head0_decode (
        .clk_i(clk_i), .rst_n_i(rst_n_i), .instr_i(ib_head0_instr_i),
        .pc_i(ib_head0_pc_i[1:0]), .error_i(ib_head0_error_i), .csr_fs_i(2'd3), .csr_frm_i(3'd0),
        .class_o(head0_class), .fp_control_o(head0_fp), .imm_type_o(head0_imm_type),
        .rs1_o(), .rs2_o(), .rs3_o(), .rd_o(), .imm_o(), .rm_o(),
        .rs1_used_o(head0_used[0]), .rs2_used_o(head0_used[1]),
        .rs3_used_o(head0_used[2]), .rs1_domain_o(head0_domain[0]),
        .rs2_domain_o(head0_domain[1]), .rs3_domain_o(), .dest_o(head0_dest),
        .load_o(head0_load), .store_o(head0_store), .double_beat_o(head0_double),
        .late_supported_o(head0_late), .exception_o(head0_exception),
        .cause_o(head0_cause)
    );
    wire [21:0] head1_control;
    wire [2:0] head1_class, head1_used, head1_imm_type;
    wire [1:0] head1_domain, head1_dest, head1_fp;
    wire head1_load, head1_store, head1_double, head1_late, head1_exception;
    wire [3:0] head1_cause;
    wire [2:0] head1_exception_kind = !head1_exception ? 3'd0 :
        head1_cause == 2 ? 3'd1 : head1_cause == 3 ? 3'd2 :
        head1_cause == 11 ? 3'd3 : head1_cause == 0 ? 3'd4 : 3'd5;
    assign head1_control = {head1_fp,head1_imm_type,head1_exception_kind,
        head1_late,head1_double,head1_store,head1_load,head1_dest,
        head1_domain,head1_used,head1_class};
    edrv32_cpu2_decode #(.FPU_FORMAT(FPU_FORMAT)) u_head1_decode (
        .clk_i(clk_i), .rst_n_i(rst_n_i), .instr_i(ib_head1_instr_i),
        .pc_i(ib_head1_pc_i[1:0]), .error_i(ib_head1_error_i), .csr_fs_i(2'd3), .csr_frm_i(3'd0),
        .class_o(head1_class), .fp_control_o(head1_fp), .imm_type_o(head1_imm_type),
        .rs1_o(), .rs2_o(), .rs3_o(), .rd_o(), .imm_o(), .rm_o(),
        .rs1_used_o(head1_used[0]), .rs2_used_o(head1_used[1]),
        .rs3_used_o(head1_used[2]), .rs1_domain_o(head1_domain[0]),
        .rs2_domain_o(head1_domain[1]), .rs3_domain_o(), .dest_o(head1_dest),
        .load_o(head1_load), .store_o(head1_store), .double_beat_o(head1_double),
        .late_supported_o(head1_late), .exception_o(head1_exception),
        .cause_o(head1_cause)
    );
    wire [2*B-1:0] id0_source1_rf;
    assign id0_source1_data_o = id0_slot_o ?
        id0_source1_rf[2*B-1:B] : id0_source1_rf[B-1:0];
    wire [2*B-1:0] id0_source2_rf;
    assign id0_source2_data_o = id0_slot_o ?
        id0_source2_rf[2*B-1:B] : id0_source2_rf[B-1:0];
    wire [2*B-1:0] id1_source1_rf;
    assign id1_source1_data_o = id1_slot_o ?
        id1_source1_rf[2*B-1:B] : id1_source1_rf[B-1:0];
    wire [2*B-1:0] id1_source2_rf;
    assign id1_source2_data_o = id1_slot_o ?
        id1_source2_rf[2*B-1:B] : id1_source2_rf[B-1:0];
    wire id0_slot_o;
    wire id1_slot_o;
    edrv32_cpu2_issue #(.ISSUE_WIDTH(ISSUE_WIDTH), .FPU_FORMAT(FPU_FORMAT)) dut (
        .hpm_load0_valid_i(hpm_load0_valid_i),
        .hpm_load0_tag_i(hpm_load0_tag_i),
        .hpm_load1_valid_i(hpm_load1_valid_i),
        .hpm_load1_tag_i(hpm_load1_tag_i),
        .hpm_load2_valid_i(hpm_load2_valid_i),
        .hpm_load2_tag_i(hpm_load2_tag_i),
        .hpm_div_run_valid_i(hpm_div_run_valid_i),
        .hpm_div_run_tag_i(hpm_div_run_tag_i),
        .hpm_div_result_valid_i(hpm_div_result_valid_i),
        .hpm_div_result_tag_i(hpm_div_result_tag_i),
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .age_head_i(age_head_i),
        .cancel_valid_i(cancel_valid_i),
        .cancel_tag_i(cancel_tag_i),
        .cancel_stale_count_i(cancel_stale_count_i),
        .retire_count_i(retire_count_i),
        .redirect_valid_i(redirect_valid_i),
        .pipeline_stall_i(pipeline_stall_i),
        .csr_fs_i(csr_fs_i),
        .csr_frm_i(csr_frm_i),
        .allocate_credit_i(allocate_credit_i),
        .div_credit_i(div_credit_i),
        .lsu_credit_i(lsu_credit_i),
        .fp_credit_i(fp_credit_i),
        .allocate_valid_o(allocate_valid_o),
        .allocate_count_o(allocate_count_o),
        .ib_remove_count_o(ib_remove_count_o),
        .early_read_busy_i(early_read_busy_i),
        .early_read_bank_i(early_read_bank_i),
        .early_req_valid_o(early_req_valid_o),
        .early_req_addr_o(early_req_addr_o),
        .early_req_tag_o(early_req_tag_o),
        .lsu_id_valid_o(lsu_id_valid_o),
        .lsu_id_tag_o(lsu_id_tag_o),
        .lsu_id_instr_o(lsu_id_instr_o),
        .lsu_id_early_o(lsu_id_early_o),
        .issue_hpm_o(issue_hpm_o),
        .issue_pair_cause_o(issue_pair_cause_o),
        .issue_wait_o(issue_wait_o),
        .ib_head0_valid_i(ib_head0_valid_i),
        .ib_head0_pc_i(ib_head0_pc_i),
        .ib_head0_instr_i(ib_head0_instr_i),
        .ib_head0_control_i(head0_control),
        .ib_head0_error_i(ib_head0_error_i),
        .ib_head0_candidates_i(ib_head0_candidates_i),
        .ib_head0_predict_taken_i(ib_head0_predict_taken_i),
        .ib_head0_predict_target_i(ib_head0_predict_target_i),
        .ib_head0_sid_i(ib_head0_sid_i),
        .ib_head0_group_last_i(ib_head0_group_last_i),
        .ib_head0_predict_token_i(ib_head0_predict_token_i),
        .ib_head0_predict_index0_i(ib_head0_predict_index0_i),
        .ib_head0_predict_index1_i(ib_head0_predict_index1_i),
        .ib_head0_predict_index2_i(ib_head0_predict_index2_i),
        .ib_head0_predict_index3_i(ib_head0_predict_index3_i),
        .ib_head0_predict_base_index_i(ib_head0_predict_base_index_i),
        .predict_read0_valid_o(predict_read0_valid_o),
        .predict_read0_tag_o(predict_read0_tag_o),
        .predict_read0_index0_o(predict_read0_index0_o),
        .predict_read0_index1_o(predict_read0_index1_o),
        .predict_read0_index2_o(predict_read0_index2_o),
        .predict_read0_index3_o(predict_read0_index3_o),
        .predict_read0_base_index_o(predict_read0_base_index_o),
        .allocate0_tag_o(allocate0_tag_o),
        .allocate0_pc_o(allocate0_pc_o),
        .allocate0_instr_o(allocate0_instr_o),
        .allocate0_rd_o(allocate0_rd_o),
        .allocate0_dest_o(allocate0_dest_o),
        .allocate0_store_o(allocate0_store_o),
        .allocate0_divide_o(allocate0_divide_o),
        .allocate0_double_beat_o(allocate0_double_beat_o),
        .allocate0_sid_o(allocate0_sid_o),
        .allocate0_group_last_o(allocate0_group_last_o),
        .execute0_valid_o(execute0_valid_o),
        .execute0_tag_o(execute0_tag_o),
        .execute0_pc_i(execute0_pc_i),
        .execute0_instr_o(execute0_instr_o),
        .execute0_control_o(),
        .execute0_class_o(execute0_class_o),
        .execute0_imm_o(execute0_imm_o),
        .execute0_late_o(execute0_late_o),
        .execute0_load_o(execute0_load_o),
        .execute0_store_o(execute0_store_o),
        .execute0_early_o(execute0_early_o),
        .execute0_exception_o(execute0_exception_o),
        .execute0_cause_o(execute0_cause_o),
        .execute0_tval_o(execute0_tval_o),
        .execute0_predict_taken_o(execute0_predict_taken_o),
        .id0_valid_o(id0_valid_o),
        .id0_slot_o(id0_slot_o),
        .id0_pc_o(id0_pc_o),
        .id0_predict_target_o(id0_predict_target_o),
        .execute0_sid_o(execute0_sid_o),
        .execute0_rm_o(execute0_rm_o),
        .id0_source1_data_o(id0_source1_rf),
        .execute0_source1_tag_o(execute0_source1_tag_o),
        .execute0_source1_select_o(execute0_source1_select_o),
        .execute0_source1_mem_select_o(execute0_source1_mem_select_o),
        .id0_source2_data_o(id0_source2_rf),
        .execute0_source2_tag_o(execute0_source2_tag_o),
        .execute0_source2_select_o(execute0_source2_select_o),
        .execute0_source2_mem_select_o(execute0_source2_mem_select_o),
        .mem0_valid_i(mem0_valid_i),
        .mem0_tag_i(mem0_tag_i),
        .mem0_class_i(mem0_class_i),
        .mem0_load_i(mem0_load_i),
        .mem0_memory_i(mem0_memory_i),
        .mem0_late_i(mem0_late_i),
        .wb0_valid_i(wb0_valid_i),
        .wb0_tag_i(wb0_tag_i),
        .wb0_rd_i(wb0_rd_i),
        .wb0_data_i(wb0_data_i),
        .ib_head1_valid_i(ib_head1_valid_i),
        .ib_head1_pc_i(ib_head1_pc_i),
        .ib_head1_instr_i(ib_head1_instr_i),
        .ib_head1_control_i(head1_control),
        .ib_head1_error_i(ib_head1_error_i),
        .ib_head1_candidates_i(ib_head1_candidates_i),
        .ib_head1_predict_taken_i(ib_head1_predict_taken_i),
        .ib_head1_predict_target_i(ib_head1_predict_target_i),
        .ib_head1_sid_i(ib_head1_sid_i),
        .ib_head1_group_last_i(ib_head1_group_last_i),
        .ib_head1_predict_token_i(ib_head1_predict_token_i),
        .ib_head1_predict_index0_i(ib_head1_predict_index0_i),
        .ib_head1_predict_index1_i(ib_head1_predict_index1_i),
        .ib_head1_predict_index2_i(ib_head1_predict_index2_i),
        .ib_head1_predict_index3_i(ib_head1_predict_index3_i),
        .ib_head1_predict_base_index_i(ib_head1_predict_base_index_i),
        .predict_read1_valid_o(predict_read1_valid_o),
        .predict_read1_tag_o(predict_read1_tag_o),
        .predict_read1_index0_o(predict_read1_index0_o),
        .predict_read1_index1_o(predict_read1_index1_o),
        .predict_read1_index2_o(predict_read1_index2_o),
        .predict_read1_index3_o(predict_read1_index3_o),
        .predict_read1_base_index_o(predict_read1_base_index_o),
        .allocate1_tag_o(allocate1_tag_o),
        .allocate1_pc_o(allocate1_pc_o),
        .allocate1_instr_o(allocate1_instr_o),
        .allocate1_rd_o(allocate1_rd_o),
        .allocate1_dest_o(allocate1_dest_o),
        .allocate1_store_o(allocate1_store_o),
        .allocate1_divide_o(allocate1_divide_o),
        .allocate1_double_beat_o(allocate1_double_beat_o),
        .allocate1_sid_o(allocate1_sid_o),
        .allocate1_group_last_o(allocate1_group_last_o),
        .execute1_valid_o(execute1_valid_o),
        .execute1_tag_o(execute1_tag_o),
        .execute1_pc_i(execute1_pc_i),
        .execute1_instr_o(execute1_instr_o),
        .execute1_control_o(),
        .execute1_class_o(execute1_class_o),
        .execute1_imm_o(execute1_imm_o),
        .execute1_late_o(execute1_late_o),
        .execute1_load_o(execute1_load_o),
        .execute1_store_o(execute1_store_o),
        .execute1_early_o(execute1_early_o),
        .execute1_exception_o(execute1_exception_o),
        .execute1_cause_o(execute1_cause_o),
        .execute1_tval_o(execute1_tval_o),
        .execute1_predict_taken_o(execute1_predict_taken_o),
        .id1_valid_o(id1_valid_o),
        .id1_slot_o(id1_slot_o),
        .id1_pc_o(id1_pc_o),
        .id1_predict_target_o(id1_predict_target_o),
        .execute1_sid_o(execute1_sid_o),
        .execute1_rm_o(execute1_rm_o),
        .id1_source1_data_o(id1_source1_rf),
        .execute1_source1_tag_o(execute1_source1_tag_o),
        .execute1_source1_select_o(execute1_source1_select_o),
        .execute1_source1_mem_select_o(execute1_source1_mem_select_o),
        .id1_source2_data_o(id1_source2_rf),
        .execute1_source2_tag_o(execute1_source2_tag_o),
        .execute1_source2_select_o(execute1_source2_select_o),
        .execute1_source2_mem_select_o(execute1_source2_mem_select_o),
        .mem1_valid_i(mem1_valid_i),
        .mem1_tag_i(mem1_tag_i),
        .mem1_class_i(mem1_class_i),
        .mem1_load_i(mem1_load_i),
        .mem1_memory_i(mem1_memory_i),
        .mem1_late_i(mem1_late_i),
        .wb1_valid_i(wb1_valid_i),
        .wb1_tag_i(wb1_tag_i),
        .wb1_rd_i(wb1_rd_i),
        .wb1_data_i(wb1_data_i),
        .mul_due_valid_i(mul_due_valid_i),
        .mul_due_tag_i(mul_due_tag_i),
        .fp_wb_valid_i(fp_wb_valid_i),
        .fp_wb_tag_i(fp_wb_tag_i),
        .fp_wb_rd_i(fp_wb_rd_i),
        .id0_source3_data_o(id0_source3_data_o),
        .execute0_source3_tag_o(execute0_source3_tag_o),
        .execute0_source3_select_o(execute0_source3_select_o),
        .id_rs0_o(id_rs0_o),
        .id_owner0_o(id_owner0_o),
        .id_data0_i(id_data0_i),
        .id_rs1_o(id_rs1_o),
        .id_owner1_o(id_owner1_o),
        .id_data1_i(id_data1_i),
        .id_rs2_o(id_rs2_o),
        .id_owner2_o(id_owner2_o),
        .id_data2_i(id_data2_i),
        .id_rs3_o(id_rs3_o),
        .id_owner3_o(id_owner3_o),
        .id_data3_i(id_data3_i),
        .fp_read0_addr_o(fp_read0_addr_o),
        .fp_read0_data_i(fp_read0_data_i),
        .fp_read1_addr_o(fp_read1_addr_o),
        .fp_read1_data_i(fp_read1_data_i),
        .fp_read2_addr_o(fp_read2_addr_o),
        .fp_read2_data_i(fp_read2_data_i),
        .source0_valid_o(source0_valid_o),
        .source0_domain_o(source0_domain_o),
        .source0_tag_o(source0_tag_o),
        .source0_ready_i(source0_ready_i),
        .source0_data_i(source0_data_i),
        .source1_valid_o(source1_valid_o),
        .source1_domain_o(source1_domain_o),
        .source1_tag_o(source1_tag_o),
        .source1_ready_i(source1_ready_i),
        .source1_data_i(source1_data_i),
        .source2_valid_o(source2_valid_o),
        .source2_domain_o(source2_domain_o),
        .source2_tag_o(source2_tag_o),
        .source2_ready_i(source2_ready_i),
        .source2_data_i(source2_data_i),
        .source3_valid_o(source3_valid_o),
        .source3_domain_o(source3_domain_o),
        .source3_tag_o(source3_tag_o),
        .source3_ready_i(source3_ready_i),
        .source3_data_i(source3_data_i),
        .source4_valid_o(source4_valid_o),
        .source4_domain_o(source4_domain_o),
        .source4_tag_o(source4_tag_o),
        .source4_ready_i(source4_ready_i),
        .source4_data_i(source4_data_i)
    );
    wire unused_outputs = ^{id1_valid_o, id1_pc_o, id0_valid_o, id0_pc_o, source4_domain_o, source3_domain_o, source2_domain_o, source1_domain_o, source0_domain_o, allocate_valid_o, allocate_count_o, ib_remove_count_o, early_req_valid_o, early_req_addr_o, early_req_tag_o, lsu_id_valid_o, lsu_id_tag_o, lsu_id_instr_o, lsu_id_early_o, issue_hpm_o, issue_pair_cause_o, issue_wait_o, predict_read0_valid_o, predict_read0_tag_o, predict_read0_index0_o, predict_read0_index1_o, predict_read0_index2_o, predict_read0_index3_o, predict_read0_base_index_o, allocate0_tag_o, allocate0_pc_o, allocate0_instr_o, allocate0_rd_o, allocate0_dest_o, allocate0_store_o, allocate0_divide_o, allocate0_double_beat_o, allocate0_sid_o, allocate0_group_last_o, execute0_valid_o, execute0_tag_o, execute0_pc_i, execute0_instr_o, execute0_class_o, execute0_imm_o, execute0_late_o, execute0_load_o, execute0_store_o, execute0_early_o, execute0_exception_o, execute0_cause_o, execute0_tval_o, execute0_predict_taken_o, id0_predict_target_o, execute0_sid_o, execute0_rm_o, id0_source1_data_o, execute0_source1_tag_o, execute0_source1_select_o, execute0_source1_mem_select_o, id0_source2_data_o, execute0_source2_tag_o, execute0_source2_select_o, execute0_source2_mem_select_o, predict_read1_valid_o, predict_read1_tag_o, predict_read1_index0_o, predict_read1_index1_o, predict_read1_index2_o, predict_read1_index3_o, predict_read1_base_index_o, allocate1_tag_o, allocate1_pc_o, allocate1_instr_o, allocate1_rd_o, allocate1_dest_o, allocate1_store_o, allocate1_divide_o, allocate1_double_beat_o, allocate1_sid_o, allocate1_group_last_o, execute1_valid_o, execute1_tag_o, execute1_pc_i, execute1_instr_o, execute1_class_o, execute1_imm_o, execute1_late_o, execute1_load_o, execute1_store_o, execute1_early_o, execute1_exception_o, execute1_cause_o, execute1_tval_o, execute1_predict_taken_o, id1_predict_target_o, execute1_sid_o, execute1_rm_o, id1_source1_data_o, execute1_source1_tag_o, execute1_source1_select_o, execute1_source1_mem_select_o, id1_source2_data_o, execute1_source2_tag_o, execute1_source2_select_o, execute1_source2_mem_select_o, id0_source3_data_o, execute0_source3_tag_o, execute0_source3_select_o, id_rs0_o, id_owner0_o, id_rs1_o, id_owner1_o, id_rs2_o, id_owner2_o, id_rs3_o, id_owner3_o, fp_read0_addr_o, fp_read1_addr_o, fp_read2_addr_o, source0_valid_o, source0_tag_o, source1_valid_o, source1_tag_o, source2_valid_o, source2_tag_o, source3_valid_o, source3_tag_o, source4_valid_o, source4_tag_o};
    task tick; @(posedge clk_i); #1; endtask
    task reset;
        @(negedge clk_i); rst_n_i=0;
        age_head_i='0;
        retire_count_i=0;
        cancel_valid_i='0;
        cancel_tag_i='0;
        redirect_valid_i='0;
        pipeline_stall_i='0;
        csr_fs_i='0;
        csr_frm_i='0;
        allocate_credit_i='0;
        div_credit_i='0;
        lsu_credit_i='0;
        fp_credit_i='0;
        early_read_busy_i=0;
        early_read_bank_i=0;
        ib_head0_valid_i='0;
        ib_head0_pc_i='0;
        ib_head0_instr_i='0;
        ib_head0_error_i='0;
        ib_head0_candidates_i='0;
        ib_head0_predict_taken_i='0;
        ib_head0_predict_target_i='0;
        ib_head0_sid_i='0;
        ib_head0_group_last_i='0;
        ib_head0_predict_token_i='0;
        ib_head0_predict_index0_i='0;
        ib_head0_predict_index1_i='0;
        ib_head0_predict_index2_i='0;
        ib_head0_predict_index3_i='0;
        ib_head0_predict_base_index_i='0;
        mem0_valid_i='0;
        mem0_tag_i='0;
        mem0_class_i='0;
        mem0_load_i='0;
        mem0_memory_i='0;
        mem0_late_i='0;
        wb0_valid_i='0;
        wb0_tag_i='0;
        wb0_rd_i='0;
        wb0_data_i='0;
        ib_head1_valid_i='0;
        ib_head1_pc_i='0;
        ib_head1_instr_i='0;
        ib_head1_error_i='0;
        ib_head1_candidates_i='0;
        ib_head1_predict_taken_i='0;
        ib_head1_predict_target_i='0;
        ib_head1_sid_i='0;
        ib_head1_group_last_i='0;
        ib_head1_predict_token_i='0;
        ib_head1_predict_index0_i='0;
        ib_head1_predict_index1_i='0;
        ib_head1_predict_index2_i='0;
        ib_head1_predict_index3_i='0;
        ib_head1_predict_base_index_i='0;
        mem1_valid_i='0;
        mem1_tag_i='0;
        mem1_class_i='0;
        mem1_load_i='0;
        mem1_memory_i='0;
        mem1_late_i='0;
        wb1_valid_i='0;
        wb1_tag_i='0;
        wb1_rd_i='0;
        wb1_data_i='0;
        mul_due_valid_i='0;
        mul_due_tag_i='0;
        fp_wb_valid_i='0;
        fp_wb_tag_i='0;
        fp_wb_rd_i='0;
        id_data0_i='0;
        id_data1_i='0;
        id_data2_i='0;
        id_data3_i='0;
        fp_read0_data_i='0;
        fp_read1_data_i='0;
        fp_read2_data_i='0;
        source0_ready_i='0;
        source0_data_i='0;
        source1_ready_i='0;
        source1_data_i='0;
        source2_ready_i='0;
        source2_data_i='0;
        source3_ready_i='0;
        source3_data_i='0;
        source4_ready_i='0;
        source4_data_i='0;
        allocate_credit_i=T'(0)+((T+1)'(1)<<T);
        hpm_load0_valid_i=0;
        hpm_load0_tag_i=0;
        hpm_load1_valid_i=0;
        hpm_load1_tag_i=0;
        hpm_load2_valid_i=0;
        hpm_load2_tag_i=0;
        hpm_div_run_valid_i=0;
        hpm_div_run_tag_i=0;
        hpm_div_result_valid_i=0;
        hpm_div_result_tag_i=0;
        execute0_pc_i=0;
        execute1_pc_i=0;
        div_credit_i=1; lsu_credit_i=1; fp_credit_i=1; csr_fs_i=3;
        repeat (2) tick();
        @(negedge clk_i); rst_n_i=1;
    endtask
    task head0(input [31:0] instruction);
        @(negedge clk_i); ib_head0_valid_i=1; ib_head0_instr_i=instruction;
        ib_head1_valid_i=0; #1;
    endtask
    initial begin
        rst_n_i=0; reset();
        head0(32'h00700293); // ADDI x5,x0,7.
        if (!allocate_valid_o || allocate0_tag_o!=0 || allocate0_rd_o!=5)
            $fatal(1,"initial allocation");
        tick();
        head0(32'h00028333); // ADD x6,x5,x0, forwarded from current ID/EX.
        if (!source0_valid_o || source0_tag_o!=0 || !allocate_valid_o)
            $fatal(1,"projected early producer unavailable");
        tick();
        if (execute0_source1_select_o!=2 || execute0_source1_tag_o!=0)
            $fatal(1,"projected EX/MEM selection");
        @(negedge clk_i); mem0_valid_i=1; mem0_tag_i=0; mem0_class_i=0;
        ib_head0_instr_i=32'h000283b3; #1; tick();
        if (execute0_source1_select_o!=8) $fatal(1,"projected MEM/WB selection");
        @(negedge clk_i); source0_ready_i=1; source0_data_i=77;
        tick();
        if (execute0_source1_select_o!=1 || id0_source1_data_o!=77)
            $fatal(1,"completed producer read");
        @(negedge clk_i); allocate_credit_i=0; #1;
        if (allocate_valid_o) $fatal(1,"completion credit ignored");
        reset(); head0(32'h00002283); // LW x5,0(x0), qualified early query.
        lsu_credit_i=0; #1;
        if (allocate_valid_o || early_req_valid_o) $fatal(1,"LSU credit ignored");
        lsu_credit_i=1; #1;
        if (!early_req_valid_o || !lsu_id_valid_o) $fatal(1,"actual early allocation");
        if (ISSUE_WIDTH == 2) begin
            ib_head1_valid_i=1; ib_head1_instr_i=32'h00028333; #1;
            if (allocate_count_o!=2) $fatal(1,"available bank load/ALU pair");
            early_read_busy_i=1; early_read_bank_i=0; #1;
            if (early_req_valid_o || allocate_count_o!=1)
                $fatal(1,"reserved same bank must suppress early load/ALU pair");
            early_read_bank_i=1; #1;
            if (!early_req_valid_o || allocate_count_o!=2)
                $fatal(1,"independent bank must preserve early load/ALU pair");
            early_read_busy_i=0; ib_head1_valid_i=0; #1;
        end
        tick();
        head0(32'h00028333); tick();
        if (execute0_source1_select_o!=2) $fatal(1,"early-load projection");
        reset(); head0(32'h00100293); tick();
        // Current committed WB is usable by ID AGU while pending clears on this edge.
        head0(32'h0002a303); wb0_valid_i=1; wb0_rd_i=5;
        wb0_tag_i='1; wb0_data_i=32'h10000000; #1;
        if (early_req_valid_o) $fatal(1,"older WAW WB incorrectly cleared AGU pending");
        wb0_tag_i=0; #1;
        if (!early_req_valid_o || early_req_addr_o!=32'h10000000)
            $fatal(1,"current retiring producer must qualify WB-fed AGU");
        reset();
        // Latest WAW writer is canceled; RF waits until surviving older writes retire.
        head0(32'h00100293); tick();
        head0(32'h00200293); tick();
        @(negedge clk_i); ib_head0_valid_i=0; cancel_valid_i=1; cancel_tag_i=1;
        tick();
        @(negedge clk_i); cancel_valid_i=0; ib_head0_valid_i=1;
        ib_head0_instr_i=32'h00028333; #1;
        if (allocate_valid_o || source0_valid_o) $fatal(1,"stale register read");
        tick();
        @(negedge clk_i); wb0_valid_i=1; wb0_rd_i=5; wb0_tag_i=0;
        age_head_i=1; retire_count_i=1; id_data0_i=123; tick(); retire_count_i=0;
        if (!allocate_valid_o) $fatal(1,"stale barrier did not release");
        tick();
        if (execute0_source1_select_o!=1 || id0_source1_data_o!=123)
            $fatal(1,"stale recovery must read RF");
        reset(); head0(32'h00100293); tick();
        @(negedge clk_i); ib_head0_valid_i=0; cancel_valid_i=1; cancel_tag_i=0;
        tick(); @(negedge clk_i); cancel_valid_i=0; id_data0_i=45;
        head0(32'h00028333);
        if (!allocate_valid_o || id0_source1_data_o!=45)
            $fatal(1,"zero older writers must not mark stale");
        if (ISSUE_WIDTH==2) begin
            reset();
            // Tail wraps to tag15; the latest x5 writer at tag0 is then canceled.
            for (int tag=0;tag<15;tag++) begin head0(32'h00000013); tick(); end
            @(negedge clk_i); ib_head0_valid_i=0; age_head_i=T'(15); tick();
            head0(32'h00100293); tick(); // Surviving x5 writer, tag15.
            head0(32'h00200293); tick(); // Canceled x5 writer, tag0.
            @(negedge clk_i); ib_head0_valid_i=0; cancel_valid_i=1; cancel_tag_i=0;
            tick(); @(negedge clk_i); cancel_valid_i=0;
            head0(32'h00000013); tick(); // Recovery tag0 can retire with surviving tag15.
            head0(32'h00028333);
            if (allocate_valid_o) $fatal(1,"stale source before crossing");
            tick(); age_head_i=1; retire_count_i=2; wb0_valid_i=1; wb0_tag_i=T'(15); wb0_rd_i=5;
            #1; if (allocate_valid_o) $fatal(1,"stale cleared before older WB edge");
            tick(); retire_count_i=0; id_data0_i=123; #1;
            if (!allocate_valid_o || id0_source1_data_o!=123)
                $fatal(1,"dual retirement skipped canceled barrier");
            reset();
            // head==barrier+1 can also mean N-1 older entries still survive.
            head0(32'h00100293); tick();
            for (int tag=1;tag<15;tag++) begin head0(32'h00000013); tick(); end
            head0(32'h00200293); tick();
            @(negedge clk_i); ib_head0_valid_i=0; cancel_valid_i=1; cancel_tag_i=T'(15);
            tick(); @(negedge clk_i); cancel_valid_i=0;
            head0(32'h00028333);
            repeat(3) begin tick(); if (allocate_valid_o) $fatal(1,"full-ring barrier cleared early"); end
            for (int head=2;head<=14;head+=2) begin
                age_head_i=T'(head); retire_count_i=2; tick(); retire_count_i=0;
                if (allocate_valid_o) $fatal(1,"barrier still has older records");
            end
            age_head_i=T'(15); retire_count_i=1; tick(); retire_count_i=0; id_data0_i=321; #1;
            if (!allocate_valid_o || id0_source1_data_o!=321)
                $fatal(1,"full-ring barrier did not clear at retirement");
        end
        reset();
        if (ISSUE_WIDTH==2) begin
            // The inactive lane1 tag may alias a later lane0 DIV after tag wrap.
            for (int n=0;n<(1<<T)-1;n++) begin head0(32'h00000013);tick();end
            head0(32'h00000013); ib_head1_valid_i=1; ib_head1_instr_i=32'h00000013;
            tick(); @(negedge clk_i); ib_head1_valid_i=0;
            for (int n=0;n<(1<<T)-1;n++) begin head0(32'h00000013);tick();end
        end
        head0(32'h020043b3); tick(); // A genuine outstanding long unit, not credit alone.
        @(negedge clk_i); ib_head0_valid_i=0; tick();
        head0(32'h34002573); // CSR read requires a drained prior boundary.
        allocate_credit_i=((T+1)'(1)<<T)-1; #1;
        if (allocate_valid_o) $fatal(1,"CSR issued behind unrelated outstanding work");
        allocate_credit_i=(T+1)'(1)<<T; tick();
        head0(32'h340025f3); allocate_credit_i=((T+1)'(1)<<T)-1; #1;
        if (allocate_valid_o) $fatal(1,"CSR overlap before old EX accepted");
        mem0_valid_i=1; mem0_class_i=7; tick();
        if (allocate_valid_o) $fatal(1,"CSR overlap before old MEM completed");
        tick(); mem0_valid_i=0; #1;
        if (!allocate_valid_o) $fatal(1,"registered CSR retirement credit missing");
        reset(); head0(32'h0220c1b3); // DIV must reserve its pending EX entry.
        tick(); head0(32'h0220c233);
        if (allocate_valid_o) $fatal(1,"DIV ID/EX reservation ignored");
        reset();
        if (ISSUE_WIDTH==2) begin
            head0(32'h00100293);
            ib_head1_valid_i=1; ib_head1_instr_i=32'h00002303; #1;
            if (allocate_count_o!=2 || !lsu_id_valid_o || lsu_id_tag_o!=1)
                $fatal(1,"young load pair or LSU association");
            tick();
            if (execute0_class_o!=3 || execute1_class_o!=0 || execute0_tag_o!=1)
                $fatal(1,"physical pipeline swap");
            reset(); head0(32'h00100293);
            ib_head1_valid_i=1; ib_head1_instr_i=32'h00028333; #1;
            if (allocate_count_o!=2) $fatal(1,"early ALU RAW pair");
            tick();
            if (!execute1_late_o || execute1_source1_mem_select_o!=2)
                $fatal(1,"same-group late selection");
            reset(); head0(32'h0000a283);
            // An unresolved base prevents early eligibility, but not ordinary issue.
            ib_head1_valid_i=1; ib_head1_instr_i=32'h00028333;
            // rs1=x1 is RF here, so create an existing producer first instead.
            ib_head1_valid_i=0; tick();
            head0(32'h0002a303); tick();
            head0(32'h000303b3); #1;
            if (!allocate_valid_o) $fatal(1,"ordinary-load late consumer unavailable");
            tick();
            if (!execute0_late_o || execute0_source1_mem_select_o!=8)
                $fatal(1,"ordinary-load MEM/WB late projection");
        end
        reset(); head0(32'h00002283); tick();
        @(negedge clk_i); ib_head0_valid_i=0; tick();
        head0(32'h00028333);
        hpm_load0_valid_i=1; hpm_load0_tag_i=0; #1;
        if (allocate_valid_o || !issue_hpm_o[4] || issue_hpm_o[5])
            $fatal(1,"HPM load wait classification");
        reset(); head0(32'h020042b3); tick();
        @(negedge clk_i); ib_head0_valid_i=0; tick();
        head0(32'h00028333);
        hpm_div_run_valid_i=1; hpm_div_run_tag_i=0; #1;
        if (issue_hpm_o[4] || !issue_hpm_o[5]) $fatal(1,"HPM running DIV wait classification");
        hpm_div_run_valid_i=0; hpm_div_result_valid_i=1; hpm_div_result_tag_i=0; #1;
        if (!issue_hpm_o[5]) $fatal(1,"HPM held DIV result classification");
        source0_ready_i=1; source0_data_i=12; #1;
        if (!allocate_valid_o || issue_hpm_o[5:4]!=0) $fatal(1,"HPM completed source wait");
        $display("PASS CPU2 ID width=%0d format=%h",ISSUE_WIDTH,FPU_FORMAT);
        $finish;
    end
endmodule
