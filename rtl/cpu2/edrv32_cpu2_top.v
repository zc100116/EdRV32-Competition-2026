// File: edrv32_cpu2_top.v
// Spec: cpu-v2-spec 1, 3; interface-freeze decisions and implementation supplements.
// Description: In-order ID, fixed EX/MEM completion ports, async completion and L1 integration.
// Clock domain: clk_sys.
module edrv32_cpu2_top #(
    parameter ISSUE_WIDTH = 2,
    parameter [31:0] FPU_FORMAT = "NONE"
) (
    input wire clk_i,
    input wire rst_n_i,
    output wire [3:0] ic_axi_arid_o,
    output wire [31:0] ic_axi_araddr_o,
    output wire [7:0] ic_axi_arlen_o,
    output wire [2:0] ic_axi_arsize_o,
    output wire [1:0] ic_axi_arburst_o,
    output wire ic_axi_arvalid_o,
    input wire ic_axi_arready_i,
    input wire [3:0] ic_axi_rid_i,
    input wire [63:0] ic_axi_rdata_i,
    input wire [1:0] ic_axi_rresp_i,
    input wire ic_axi_rlast_i,
    input wire ic_axi_rvalid_i,
    output wire ic_axi_rready_o,
    output wire [3:0] dc_axi_arid_o,
    output wire [31:0] dc_axi_araddr_o,
    output wire [7:0] dc_axi_arlen_o,
    output wire [2:0] dc_axi_arsize_o,
    output wire [1:0] dc_axi_arburst_o,
    output wire dc_axi_arvalid_o,
    input wire dc_axi_arready_i,
    input wire [3:0] dc_axi_rid_i,
    input wire [63:0] dc_axi_rdata_i,
    input wire [1:0] dc_axi_rresp_i,
    input wire dc_axi_rlast_i,
    input wire dc_axi_rvalid_i,
    output wire dc_axi_rready_o,
    output wire [3:0] dc_axi_awid_o,
    output wire [31:0] dc_axi_awaddr_o,
    output wire [7:0] dc_axi_awlen_o,
    output wire [2:0] dc_axi_awsize_o,
    output wire [1:0] dc_axi_awburst_o,
    output wire dc_axi_awvalid_o,
    input wire dc_axi_awready_i,
    output wire [63:0] dc_axi_wdata_o,
    output wire [7:0] dc_axi_wstrb_o,
    output wire dc_axi_wlast_o,
    output wire dc_axi_wvalid_o,
    input wire dc_axi_wready_i,
    input wire [3:0] dc_axi_bid_i,
    input wire [1:0] dc_axi_bresp_i,
    input wire dc_axi_bvalid_i,
    output wire dc_axi_bready_o,
    input wire [11:0] apb_paddr_i,
    input wire apb_psel_i,
    input wire apb_penable_i,
    input wire apb_pwrite_i,
    input wire [31:0] apb_pwdata_i,
    input wire [3:0] apb_pstrb_i,
    output wire apb_pready_o,
    output wire [31:0] apb_prdata_o,
    output wire apb_pslverr_o,
    output wire cache_irq_o,
    input wire irq_meip_i,
    input wire irq_msip_i,
    input wire irq_mtip_i,
    input wire [63:0] mtime_i,
    output wire [63:0] debug_o
);
    localparam T = ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3;
    localparam SID = ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 6 : 5;
    localparam GID = SID-1;
    wire id1_valid_w;
    wire id1_slot_w;
    wire [31:0] id1_pc_w;
    wire [31:0] id1_predict_target_w;
    wire id0_valid_w;
    wire id0_slot_w;
    wire [31:0] id0_pc_w;
    wire [31:0] id0_predict_target_w;
    wire hpm_load0_valid_w;
    wire [T-1:0] hpm_load0_tag_w;
    wire hpm_load1_valid_w;
    wire [T-1:0] hpm_load1_tag_w;
    wire hpm_load2_valid_w;
    wire [T-1:0] hpm_load2_tag_w;
    wire hpm_div_run_valid_w;
    wire [T-1:0] hpm_div_run_tag_w;
    wire [$clog2((ISSUE_WIDTH == 2 ? 8 : 4)+5)-1:0] ib_count_w;
    wire [1:0] frontend_active_w;
    wire [31:0] oldest_pc_w;
    wire [1:0] snapshot_retire_group_count_w;
    wire snapshot_cancel_valid_w;
    wire snapshot_cancel_all_w;
    wire [GID-1:0] snapshot_cancel_gid_w;
    wire snapshot_cancel_keep_group_w;
    wire [SID-1:0] branch_redirect_sid_w;
    wire [SID-1:0] snapshot_ex_sid_w;
    wire [SID-1:0] snapshot_mem_sid_w;
    wire ib_head0_group_last_w;
    wire ib_head1_group_last_w;
    wire ib_head0_predict_token_w;
    wire [9-1:0] ib_head0_predict_index0_w;
    wire [9-1:0] ib_head0_predict_index1_w;
    wire [9-1:0] ib_head0_predict_index2_w;
    wire [9-1:0] ib_head0_predict_index3_w;
    wire [12-1:0] ib_head0_predict_base_index_w;
    wire ib_head1_predict_token_w;
    wire [9-1:0] ib_head1_predict_index0_w;
    wire [9-1:0] ib_head1_predict_index1_w;
    wire [9-1:0] ib_head1_predict_index2_w;
    wire [9-1:0] ib_head1_predict_index3_w;
    wire [12-1:0] ib_head1_predict_base_index_w;
    wire rst_frontend_n_w;
    wire frontend_flush_w;
    wire redirect_valid_w;
    wire [32-1:0] redirect_pc_w;
    wire branch_redirect_valid_w;
    wire [T-1:0] branch_redirect_tag_w;
    wire [32-1:0] branch_redirect_pc_w;
    wire commit_redirect_valid_w;
    wire [32-1:0] commit_redirect_pc_w;
    wire fetch_stop_w;
    wire branch_redirect_ras_pop_w;
    wire branch_redirect_ras_push_w;
    wire [32-1:0] branch_redirect_link_w;
    wire [2-1:0] ib_remove_count_w;
    wire [4-1:0] ib_credit_w;
    wire [31:1] lvt_w;
    wire wb0_valid_w;
    wire [5-1:0] wb0_rd_w;
    wire wb1_valid_w;
    wire [5-1:0] wb1_rd_w;
    wire wb0_valid_copy_w;
    wire [4:0] wb0_rd_copy_w;
    wire wb1_valid_copy_w;
    wire [4:0] wb1_rd_copy_w;
    wire ib_head0_valid_w;
    wire ib_head1_valid_w;
    wire [32-1:0] ib_head0_pc_w;
    wire [32-1:0] ib_head0_instr_w;
    wire [21:0] ib_head0_control_w;
    wire ib_head0_error_w;
    wire [5-1:0] ib_head0_candidates_w;
    wire ib_head0_predict_taken_w;
    wire [32-1:0] ib_head0_predict_target_w;
    wire [SID-1:0] ib_head0_sid_w;
    wire [32-1:0] ib_head1_pc_w;
    wire [32-1:0] ib_head1_instr_w;
    wire [21:0] ib_head1_control_w;
    wire ib_head1_error_w;
    wire [5-1:0] ib_head1_candidates_w;
    wire ib_head1_predict_taken_w;
    wire [32-1:0] ib_head1_predict_target_w;
    wire [SID-1:0] ib_head1_sid_w;
    wire ic_req_valid_w;
    wire ic_req_ready_w;
    wire [32-1:0] ic_req_addr_w;
    wire ic_resp_valid_w;
    wire ic_resp_ready_w;
    wire ic_cancel_w;
    wire f2_redirect_valid_w;
    wire [31:0] f2_redirect_pc_w;
    wire [31:0] f2_redirect_target_w;
    wire [1:0] f2_redirect_cause_w;
    wire [32-1:0] ic_resp_bank0_way0_instr_w;
    wire [32-1:0] ic_resp_bank0_way1_instr_w;
    wire [32-1:0] ic_resp_bank1_way0_instr_w;
    wire [32-1:0] ic_resp_bank1_way1_instr_w;
    wire [2-1:0] ic_resp_bank0_way_hit_w;
    wire ic_resp_bank0_error_w;
    wire [2-1:0] ic_resp_bank1_way_hit_w;
    wire ic_resp_bank1_error_w;
    wire predict_read0_valid_w;
    wire [T-1:0] predict_read0_tag_w;
    wire [9-1:0] predict_read0_index0_w;
    wire [9-1:0] predict_read0_index1_w;
    wire [9-1:0] predict_read0_index2_w;
    wire [9-1:0] predict_read0_index3_w;
    wire [10-1:0] predict_read0_tag0_w;
    wire [10-1:0] predict_read0_tag1_w;
    wire [10-1:0] predict_read0_tag2_w;
    wire [10-1:0] predict_read0_tag3_w;
    wire [12-1:0] predict_read0_base_index_w;
    wire predict_read1_valid_w;
    wire [T-1:0] predict_read1_tag_w;
    wire [9-1:0] predict_read1_index0_w;
    wire [9-1:0] predict_read1_index1_w;
    wire [9-1:0] predict_read1_index2_w;
    wire [9-1:0] predict_read1_index3_w;
    wire [10-1:0] predict_read1_tag0_w;
    wire [10-1:0] predict_read1_tag1_w;
    wire [10-1:0] predict_read1_tag2_w;
    wire [10-1:0] predict_read1_tag3_w;
    wire [12-1:0] predict_read1_base_index_w;
    wire ex_predict_train_valid_w;
    wire [T-1:0] ex_predict_train_tag_w;
    wire [32-1:0] ex_predict_train_pc_w;
    wire ex_predict_train_taken_w;
    wire [32-1:0] ex_predict_train_target_w;
    wire [3-1:0] ex_predict_train_type_w;
    wire ex_predict_train_prediction_w;
    wire mem_predict_train_valid_w;
    wire [T-1:0] mem_predict_train_tag_w;
    wire [32-1:0] mem_predict_train_pc_w;
    wire mem_predict_train_taken_w;
    wire [32-1:0] mem_predict_train_target_w;
    wire [3-1:0] mem_predict_train_type_w;
    wire mem_predict_train_prediction_w;
    wire [T-1:0] age_head_w;
    wire cancel_valid_w;
    wire [T-1:0] cancel_tag_w;
    wire rst_execute_n_w;
    wire backend_redirect_valid_w;
    wire pipeline_stall_w;
    wire [2-1:0] csr_fs_w;
    wire [3-1:0] csr_frm_w;
    wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?5:4)-1:0] allocate_credit_w;
    wire div_req_ready_w;
    wire div_id_credit_w;
    wire lsu_id_credit_w;
    wire fp_req_ready_w;
    wire allocate_valid_w;
    wire [2-1:0] allocate_count_w;
    wire lsu_early_read_busy_w;
    wire [1:0] lsu_early_read_bank_w;
    wire dc_early_read_busy_w;
    wire [1:0] dc_early_read_bank_w;
    wire early_req_valid_w;
    wire [32-1:0] early_req_addr_w;
    wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] early_req_tag_w;
    wire lsu_id_valid_w;
    wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] lsu_id_tag_w;
    wire [32-1:0] lsu_id_instr_w;
    wire lsu_id_early_w;
    wire [7:0] issue_hpm_w;
    wire [2:0] issue_pair_cause_w;
    wire issue_wait_w;
    wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] allocate0_tag_w;
    wire [32-1:0] allocate0_pc_w;
    wire [32-1:0] allocate0_instr_w;
    wire [5-1:0] allocate0_rd_w;
    wire [2-1:0] allocate0_dest_w;
    wire allocate0_store_w;
    wire allocate0_divide_w;
    wire allocate0_double_beat_w;
    wire [SID-1:0] allocate0_sid_w;
    wire allocate0_group_last_w;
    wire execute0_valid_w;
    wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] execute0_tag_w;
    wire [32-1:0] execute0_pc_w;
    wire [32-1:0] execute0_instr_w;
    wire [16:0] execute0_control_w;
    wire [3-1:0] execute0_class_w;
    wire [32-1:0] execute0_imm_w;
    wire execute0_late_w;
    wire execute0_load_w;
    wire execute0_store_w;
    wire execute0_early_w;
    wire execute0_exception_w;
    wire [4-1:0] execute0_cause_w;
    wire [32-1:0] execute0_tval_w;
    wire execute0_predict_taken_w;
    wire [SID-1:0] execute0_sid_w;
    wire [3-1:0] execute0_rm_w;
    wire [2*(FPU_FORMAT == "FD" ? 64 : 32)-1:0] id0_source1_data_w;
    wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] execute0_source1_tag_w;
    wire [6-1:0] execute0_source1_select_w;
    wire [5-1:0] execute0_source1_mem_select_w;
    wire [2*(FPU_FORMAT == "FD" ? 64 : 32)-1:0] id0_source2_data_w;
    wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] execute0_source2_tag_w;
    wire [6-1:0] execute0_source2_select_w;
    wire [5-1:0] execute0_source2_mem_select_w;
    wire mem0_valid_w;
    wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] mem0_tag_w;
    wire [3-1:0] mem0_class_w;
    wire mem0_load_w;
    wire mem0_memory_w;
    wire mem0_late_w;
    wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] wb0_tag_w;
    wire [32-1:0] wb0_data_w;
    wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] allocate1_tag_w;
    wire [32-1:0] allocate1_pc_w;
    wire [32-1:0] allocate1_instr_w;
    wire [5-1:0] allocate1_rd_w;
    wire [2-1:0] allocate1_dest_w;
    wire allocate1_store_w;
    wire allocate1_divide_w;
    wire allocate1_double_beat_w;
    wire [SID-1:0] allocate1_sid_w;
    wire allocate1_group_last_w;
    wire execute1_valid_w;
    wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] execute1_tag_w;
    wire [32-1:0] execute1_pc_w;
    wire [32-1:0] execute1_instr_w;
    wire [16:0] execute1_control_w;
    wire [3-1:0] execute1_class_w;
    wire [32-1:0] execute1_imm_w;
    wire execute1_late_w;
    wire execute1_load_w;
    wire execute1_store_w;
    wire execute1_early_w;
    wire execute1_exception_w;
    wire [4-1:0] execute1_cause_w;
    wire [32-1:0] execute1_tval_w;
    wire execute1_predict_taken_w;
    wire [SID-1:0] execute1_sid_w;
    wire [3-1:0] execute1_rm_w;
    wire [2*(FPU_FORMAT == "FD" ? 64 : 32)-1:0] id1_source1_data_w;
    wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] execute1_source1_tag_w;
    wire [6-1:0] execute1_source1_select_w;
    wire [5-1:0] execute1_source1_mem_select_w;
    wire [2*(FPU_FORMAT == "FD" ? 64 : 32)-1:0] id1_source2_data_w;
    wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] execute1_source2_tag_w;
    wire [6-1:0] execute1_source2_select_w;
    wire [5-1:0] execute1_source2_mem_select_w;
    wire mem1_valid_w;
    wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] mem1_tag_w;
    wire [3-1:0] mem1_class_w;
    wire mem1_load_w;
    wire mem1_memory_w;
    wire mem1_late_w;
    wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] wb1_tag_w;
    wire [32-1:0] wb1_data_w;
    wire mul_due_valid_w;
    wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] mul_due_tag_w;
    wire fp_wb_valid_w;
    wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] fp_wb_tag_w;
    wire [5-1:0] fp_wb_rd_w;
    wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] id0_source3_data_w;
    wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] execute0_source3_tag_w;
    wire [6-1:0] execute0_source3_select_w;
    wire [5-1:0] id_rs0_w;
    wire id_owner0_w;
    wire [32-1:0] id_data0_w;
    wire [5-1:0] id_rs1_w;
    wire id_owner1_w;
    wire [32-1:0] id_data1_w;
    wire [5-1:0] id_rs2_w;
    wire id_owner2_w;
    wire [32-1:0] id_data2_w;
    wire [5-1:0] id_rs3_w;
    wire id_owner3_w;
    wire [32-1:0] id_data3_w;
    wire [5-1:0] fp_read0_addr_w;
    wire [((|(FPU_FORMAT ^ "FD")) ? 32 : 64)-1:0] fp_read0_data_w;
    wire [5-1:0] fp_read1_addr_w;
    wire [((|(FPU_FORMAT ^ "FD")) ? 32 : 64)-1:0] fp_read1_data_w;
    wire [5-1:0] fp_read2_addr_w;
    wire [((|(FPU_FORMAT ^ "FD")) ? 32 : 64)-1:0] fp_read2_data_w;
    wire source0_valid_w;
    wire source0_domain_w;
    wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] source0_tag_w;
    wire source0_ready_w;
    wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] source0_data_w;
    wire source1_valid_w;
    wire source1_domain_w;
    wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] source1_tag_w;
    wire source1_ready_w;
    wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] source1_data_w;
    wire source2_valid_w;
    wire source2_domain_w;
    wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] source2_tag_w;
    wire source2_ready_w;
    wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] source2_data_w;
    wire source3_valid_w;
    wire source3_domain_w;
    wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] source3_tag_w;
    wire source3_ready_w;
    wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] source3_data_w;
    wire source4_valid_w;
    wire source4_domain_w;
    wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] source4_tag_w;
    wire source4_ready_w;
    wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] source4_data_w;
    wire early_resp_valid_w;
    wire early_resp_hit_w;
    wire [31:0] early_resp_data_w;
    wire mul_forward_valid_w;
    wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] mul_forward_data_w;
    wire async_forward_valid_w;
    wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] async_forward_tag_w;
    wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] async_forward_data_w;
    wire [32-1:0] ex_branch_target_w;
    wire [32-1:0] ex_branch_link_w;
    wire ex_branch_exception_w;
    wire mem_branch_exception_w;
    wire lsu_mem_valid_w;
    wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] lsu_mem_data_w;
    wire lsu_mem_exception_w;
    wire [4-1:0] lsu_mem_cause_w;
    wire [32-1:0] lsu_mem_tval_w;
    wire csr_complete_valid_w;
    wire [((|(FPU_FORMAT ^ "FD")) ? 32 : 64)-1:0] csr_complete_data_w;
    wire csr_complete_exception_w;
    wire [3:0] csr_complete_cause_w;
    wire [31:0] csr_complete_tval_w;
    wire ex0_fire_w;
    wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] ex0_src1_w;
    wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] ex0_src2_w;
    wire [32-1:0] ex0_addr_w;
    wire [2:0] ex0_compare_w;
    wire mem0_branch_ready_w;
    wire [32-1:0] mem0_src1_w;
    wire [32-1:0] mem0_src2_w;
    wire [32-1:0] mem0_branch_target_w;
    wire [2:0] mem0_compare_w;
    wire exmem0_forward_valid_w;
    wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] exmem0_forward_data_w;
    wire memwb0_forward_valid_w;
    wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] memwb0_forward_tag_w;
    wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] memwb0_forward_data_w;
    wire pipeline0_complete_valid_w;
    wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] pipeline0_complete_tag_w;
    wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] pipeline0_complete_data_w;
    wire pipeline0_complete_exception_w;
    wire [4-1:0] pipeline0_complete_cause_w;
    wire [32-1:0] pipeline0_complete_tval_w;
    wire ex1_fire_w;
    wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] ex1_src1_w;
    wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] ex1_src2_w;
    wire [32-1:0] ex1_addr_w;
    wire [2:0] ex1_compare_w;
    wire mem1_branch_ready_w;
    wire [32-1:0] mem1_src1_w;
    wire [32-1:0] mem1_src2_w;
    wire [32-1:0] mem1_branch_target_w;
    wire [2:0] mem1_compare_w;
    wire exmem1_forward_valid_w;
    wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] exmem1_forward_data_w;
    wire memwb1_forward_valid_w;
    wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] memwb1_forward_tag_w;
    wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] memwb1_forward_data_w;
    wire pipeline1_complete_valid_w;
    wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] pipeline1_complete_tag_w;
    wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] pipeline1_complete_data_w;
    wire pipeline1_complete_exception_w;
    wire [4-1:0] pipeline1_complete_cause_w;
    wire [32-1:0] pipeline1_complete_tval_w;
    wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] ex0_src3_w;
    wire [31:0] trace_branch_pc_w;
    wire [1:0] trace_branch_stage_w;
    wire [1:0] trace_branch_cause_w;
    wire [1:0] branch_debug_mem_valid_w;
    wire mul_req_valid_w;
    wire mul_req_ready_w;
    wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] mul_req_tag_w;
    wire [32-1:0] mul_req_instr_w;
    wire [32-1:0] mul_req_src1_w;
    wire [32-1:0] mul_req_src2_w;
    wire mul_complete_valid_w;
    wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] mul_complete_tag_w;
    wire [((|(FPU_FORMAT ^ "FD")) ? 32 : 64)-1:0] mul_complete_data_w;
    wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] mul_forward_tag_w;
    wire div_req_valid_w;
    wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] div_req_tag_w;
    wire [32-1:0] div_req_instr_w;
    wire [32-1:0] div_req_src1_w;
    wire [32-1:0] div_req_src2_w;
    wire div_complete_valid_w;
    wire div_complete_ready_w;
    wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] div_complete_tag_w;
    wire [((|(FPU_FORMAT ^ "FD")) ? 32 : 64)-1:0] div_complete_data_w;
    wire [4:0] div_complete_flags_w;
    wire div_complete_exception_w;
    wire [3:0] div_complete_cause_w;
    wire [31:0] div_complete_tval_w;
    wire rst_commit_cache_n_w;
    wire lsu_async_complete_valid_w;
    wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] lsu_async_complete_tag_w;
    wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] lsu_async_complete_data_w;
    wire lsu_async_complete_ready_w;
    wire fp_resp_valid_w;
    wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] fp_resp_tag_w;
    wire [((|(FPU_FORMAT ^ "FD")) ? 32 : 64)-1:0] fp_resp_data_w;
    wire fp_resp_ready_w;
    wire lsu_async_complete_exception_w;
    wire [4-1:0] lsu_async_complete_cause_w;
    wire [32-1:0] lsu_async_complete_tval_w;
    wire lsu_async_complete_device_w;
    wire [4:0] fp_resp_flags_w;
    wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3):0] cancel_stale_count_w;
    wire [1:0] retire_count_w;
    wire commit_cancel_valid_w;
    wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] commit_cancel_tag_w;
    wire head0_valid_w;
    wire head0_done_w;
    wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] head0_tag_w;
    wire [31:0] head0_pc_w;
    wire [31:0] head0_trace_instr_w;
    wire [3:0] head0_kind_w;
    wire [4:0] head0_rd_w;
    wire [1:0] head0_dest_w;
    wire head0_store_w;
    wire head0_divide_w;
    wire head0_double_beat_w;
    wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] head0_data_w;
    wire [4:0] head0_flags_w;
    wire head0_exception_w;
    wire [3:0] head0_cause_w;
    wire [31:0] head0_tval_w;
    wire head0_device_w;
    wire [31:0] head0_mem_addr_w;
    wire [63:0] head0_mem_data_w;
    wire [7:0] head0_mem_mask_w;
    wire head1_valid_w;
    wire head1_done_w;
    wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] head1_tag_w;
    wire [31:0] head1_pc_w;
    wire [31:0] head1_trace_instr_w;
    wire [3:0] head1_kind_w;
    wire [4:0] head1_rd_w;
    wire [1:0] head1_dest_w;
    wire head1_store_w;
    wire head1_divide_w;
    wire head1_double_beat_w;
    wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] head1_data_w;
    wire [4:0] head1_flags_w;
    wire head1_exception_w;
    wire [3:0] head1_cause_w;
    wire [31:0] head1_tval_w;
    wire head1_device_w;
    wire [31:0] head1_mem_addr_w;
    wire [63:0] head1_mem_data_w;
    wire [7:0] head1_mem_mask_w;
    wire lsu_trace_valid_w;
    wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] lsu_trace_tag_w;
    wire [32-1:0] lsu_trace_addr_w;
    wire [31:0] commit_next_pc_w;
    wire [1:0] commit_store_count_w;
    wire [((|(FPU_FORMAT ^ "FD")) ? 32 : 64)-1:0] fp_wb_data_w;
    wire commit_lsu_valid_w;
    wire commit_lsu_ready_w;
    wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] commit_lsu_tag_w;
    wire commit_lsu_done_valid_w;
    wire commit_lsu_done_ready_w;
    wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] commit_lsu_done_tag_w;
    wire csr_commit_valid_w;
    wire fp_commit_flags_valid_w;
    wire [4:0] fp_commit_flags_w;
    wire fp_commit_write_w;
    wire irq_pending_w;
    wire [31:0] irq_cause_w;
    wire irq_wake_w;
    wire [31:0] trap_target_w;
    wire [31:0] csr_mepc_w;
    wire mret_valid_w;
    wire trap_valid_w;
    wire [31:0] trap_pc_w;
    wire [31:0] trap_cause_w;
    wire [31:0] trap_tval_w;
    wire dc_fence_valid_w;
    wire dc_fence_ready_w;
    wire dc_fence_clean_all_w;
    wire dc_fence_done_w;
    wire ic_inv_valid_w;
    wire ic_inv_ready_w;
    wire ic_inv_done_w;
    wire [1:0] counter_retire_count_w;
    wire [1:0] hpm_branch_count_w;
    wire [1:0] trace_valid_w;
    wire [63:0] trace_pc_w;
    wire [63:0] trace_instr_w;
    wire [9:0] trace_rd_w;
    wire [3:0] trace_rd_domain_w;
    wire [127:0] trace_rd_data_w;
    wire [9:0] trace_flags_w;
    wire [1:0] trace_mem_valid_w;
    wire [1:0] trace_mem_store_w;
    wire [63:0] trace_mem_addr_w;
    wire [127:0] trace_mem_data_w;
    wire [15:0] trace_mem_mask_w;
    wire trace_trap_w;
    wire [31:0] trace_cause_w;
    wire [31:0] trace_trap_pc_w;
    wire [31:0] trace_tval_w;
    wire commit_mem_wait_w;
    wire commit_div_wait_w;
    wire commit_device_wait_w;
    wire csr_req_valid_w;
    wire csr_req_ready_w;
    wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] csr_req_tag_w;
    wire [32-1:0] csr_req_instr_w;
    wire [32-1:0] csr_req_src_w;
    wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] csr_complete_tag_w;
    wire [4:0] csr_complete_flags_w;
    wire [15:0] hpm_event_w;
    wire [1:0] trace_csr_valid_w;
    wire [23:0] trace_csr_addr_w;
    wire [63:0] trace_csr_data_w;
    wire [4:0] trace_fflags_w;
    wire [2:0] trace_frm_w;
    wire [1:0] trace_fs_w;
    wire lsu_ex_valid_w;
    wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] early_resp_tag_w;
    wire lsu_store_drained_w;
    wire dc_req_valid_w;
    wire dc_req_ready_w;
    wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] dc_req_tag_w;
    wire dc_req_beat_w;
    wire [31:0] dc_req_addr_w;
    wire dc_req_store_w;
    wire [1:0] dc_req_size_w;
    wire [31:0] dc_req_data_w;
    wire [3:0] dc_req_mask_w;
    wire dc_req_early_w;
    wire dc_resp_valid_w;
    wire dc_resp_ready_w;
    wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] dc_resp_tag_w;
    wire dc_resp_beat_w;
    wire [1:0] dc_resp_way_hit_w;
    wire [31:0] dc_resp_way0_data_w;
    wire [31:0] dc_resp_way1_data_w;
    wire dc_resp_error_w;
    wire dc_resp_device_w;
    wire dc_commit_valid_w;
    wire dc_commit_ready_w;
    wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] dc_commit_tag_w;
    wire dc_commit_beat_w;
    wire [31:0] dc_commit_data_w;
    wire [3:0] dc_commit_mask_w;
    wire dc_done_valid_w;
    wire dc_done_ready_w;
    wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] dc_done_tag_w;
    wire dc_done_beat_w;
    wire dc_done_error_w;
    wire [31:0] dc_done_data_w;
    wire dc_early_valid_w;
    wire [31:0] dc_early_addr_w;
    wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] dc_early_tag_w;
    wire dc_early_resp_valid_w;
    wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] dc_early_resp_tag_w;
    wire [1:0] dc_early_hit_w;
    wire [31:0] dc_early_way0_data_w;
    wire [31:0] dc_early_way1_data_w;
    wire dc_cancel_valid_w;
    wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] dc_cancel_tag_w;
    wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] dc_age_head_w;
    wire ic_miss_event_w;
    wire icache_debug_miss_w;
    wire maint_req_valid_w;
    wire maint_req_ready_w;
    wire [2:0] maint_cmd_w;
    wire [31:0] maint_addr_w;
    wire [31:0] maint_size_w;
    wire maint_busy_w;
    wire wb_err_w;
    wire [31:0] wb_err_addr_w;
    wire dc_wb_event_w;
    wire dc_miss_event_w;
    wire trace_mem_effect_valid_w;
    wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] trace_mem_effect_tag_w;
    wire [31:0] trace_mem_effect_addr_w;
    wire [31:0] trace_mem_effect_data_w;
    wire [3:0] trace_mem_effect_mask_w;
    wire dcache_debug_miss_w;
    wire mul_pick1_w;
    wire fp_req_valid_w;
    wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] fp_req_tag_w;
    wire [32-1:0] fp_req_instr_w;
    wire [((|(FPU_FORMAT ^ "FD")) ? 32 : 64)-1:0] fp_req_src1_w;
    wire [((|(FPU_FORMAT ^ "FD")) ? 32 : 64)-1:0] fp_req_src2_w;
    wire [((|(FPU_FORMAT ^ "FD")) ? 32 : 64)-1:0] fp_req_src3_w;
    wire [32-1:0] fp_req_int_src_w;
    wire [3-1:0] fp_req_rm_w;
    wire [1:0] alu_debug_mem_valid_w;
    wire fp_resp_int_dest_w;
    wire [2:0] debug_ib_count_w;
    wire execute0_branch_w;
    wire execute1_branch_w;
    wire trace_redirect_valid_w;
    wire [T-1:0] trace_redirect_tag_w;
    wire [31:0] trace_redirect_pc_w;
    wire [31:0] trace_redirect_target_w;
    wire [1:0] trace_redirect_stage_w;
    wire [1:0] trace_redirect_cause_w;
    wire trace_source0_valid_w;
    wire [T-1:0] trace_source0_tag_w;
    wire trace_source0_domain_w;
    wire trace_source1_valid_w;
    wire [T-1:0] trace_source1_tag_w;
    wire trace_source1_domain_w;
    wire trace_source2_valid_w;
    wire [T-1:0] trace_source2_tag_w;
    wire trace_source2_domain_w;
    wire trace_source3_valid_w;
    wire [T-1:0] trace_source3_tag_w;
    wire trace_source3_domain_w;
    assign backend_redirect_valid_w = branch_redirect_valid_w || commit_redirect_valid_w;
    assign commit_next_pc_w = ib_head0_valid_w ? ib_head0_pc_w : oldest_pc_w;
    assign mul_pick1_w = ex1_fire_w && execute1_class_w == 4 && !execute1_exception_w;
    assign mul_req_valid_w = mul_pick1_w ||
        (ex0_fire_w && execute0_class_w == 4 && !execute0_exception_w);
    assign mul_req_tag_w = mul_pick1_w ? execute1_tag_w : execute0_tag_w;
    assign mul_req_instr_w = mul_pick1_w ? execute1_instr_w : execute0_instr_w;
    assign mul_req_src1_w = mul_pick1_w ? ex1_src1_w[31:0] : ex0_src1_w[31:0];
    assign mul_req_src2_w = mul_pick1_w ? ex1_src2_w[31:0] : ex0_src2_w[31:0];
    assign div_req_valid_w = ex0_fire_w && execute0_class_w == 5 && !execute0_exception_w;
    assign div_req_tag_w = execute0_tag_w;
    assign div_req_instr_w = execute0_instr_w;
    assign div_req_src1_w = ex0_src1_w[31:0];
    assign div_req_src2_w = ex0_src2_w[31:0];
    assign csr_req_valid_w = ex0_fire_w && execute0_class_w == 7 && !execute0_exception_w;
    assign csr_req_tag_w = execute0_tag_w;
    assign csr_req_instr_w = execute0_instr_w;
    assign csr_req_src_w = ex0_src1_w[31:0];
    assign lsu_ex_valid_w = ex0_fire_w && (execute0_load_w || execute0_store_w) &&
        !execute0_exception_w;
    assign fp_req_valid_w = ex0_fire_w && execute0_class_w == 6 && !execute0_load_w &&
        !execute0_store_w && !execute0_exception_w;
    assign fp_req_tag_w = execute0_tag_w;
    assign fp_req_instr_w = execute0_instr_w;
    assign fp_req_src1_w = ex0_src1_w;
    assign fp_req_src2_w = ex0_src2_w;
    assign fp_req_src3_w = ex0_src3_w;
    assign fp_req_int_src_w = ex0_src1_w[31:0];
    assign fp_req_rm_w = execute0_rm_w;
    assign alu_debug_mem_valid_w = {mem1_valid_w, mem0_valid_w};
    assign fp_resp_valid_w = 1'b0;
    assign fp_resp_tag_w = 'd0;
    assign fp_resp_data_w = 'd0;
    assign fp_read0_data_w = 'd0;
    assign fp_read1_data_w = 'd0;
    assign fp_read2_data_w = 'd0;
    assign fp_req_ready_w = 1'b0;
    assign fp_resp_flags_w = 'd0;
    assign fp_resp_int_dest_w = 1'b0;
    assign frontend_flush_w = 1'b0;
    assign redirect_valid_w = 1'b0;
    assign redirect_pc_w = 32'b0;
    assign hpm_event_w = {
        branch_redirect_valid_w,
        dc_wb_event_w, dc_miss_event_w, ic_miss_event_w,
        issue_hpm_w[7], issue_hpm_w[6] || commit_device_wait_w,
        issue_hpm_w[5] || commit_div_wait_w, issue_hpm_w[4],
        issue_hpm_w[3:0], 1'b0,
        retire_count_w == 2'd0, retire_count_w == 2'd1, retire_count_w == 2'd2};
    // C04 observation, retirement fields are in program order.
    assign debug_ib_count_w = ib_count_w > 7 ? 3'd7 : ib_count_w[2:0];
    assign debug_o = {
        trace_pc_w[31:0], 2'b0, fetch_stop_w,
        dcache_debug_miss_w, icache_debug_miss_w,
        commit_device_wait_w, commit_div_wait_w, issue_hpm_w[4],
        issue_pair_cause_w, retire_count_w, trap_valid_w,
        f2_redirect_valid_w, branch_redirect_valid_w, icache_debug_miss_w,
        commit_mem_wait_w, issue_wait_w, trace_valid_w[1], trace_valid_w[0],
        alu_debug_mem_valid_w[1] || branch_debug_mem_valid_w[1],
        alu_debug_mem_valid_w[0] || branch_debug_mem_valid_w[0],
        execute1_valid_w, execute0_valid_w, ib_head1_valid_w, ib_head0_valid_w,
        debug_ib_count_w, frontend_active_w[1:0]};

    assign execute0_branch_w = execute0_class_w == 1 || execute0_class_w == 2;
    assign execute1_branch_w = execute1_class_w == 1 || execute1_class_w == 2;
    generate
        if (ISSUE_WIDTH == 1) begin : g_trace_pad
            assign trace_valid_w[1:1] = 1'b0;
            assign trace_pc_w[63:32] = 32'b0;
            assign trace_instr_w[63:32] = 32'b0;
            assign trace_rd_w[9:5] = 5'b0;
            assign trace_rd_domain_w[3:2] = 2'b0;
            assign trace_rd_data_w[127:64] = 64'b0;
            assign trace_flags_w[9:5] = 5'b0;
            assign trace_mem_valid_w[1:1] = 1'b0;
            assign trace_mem_store_w[1:1] = 1'b0;
            assign trace_mem_addr_w[63:32] = 32'b0;
            assign trace_mem_data_w[127:64] = 64'b0;
            assign trace_mem_mask_w[15:8] = 8'b0;
            assign trace_csr_valid_w[1:1] = 1'b0;
            assign trace_csr_addr_w[23:12] = 12'b0;
            assign trace_csr_data_w[63:32] = 32'b0;
        end
    endgenerate
    assign trace_redirect_valid_w = branch_redirect_valid_w || f2_redirect_valid_w;
    assign trace_redirect_tag_w = branch_redirect_valid_w ? branch_redirect_tag_w : {T{1'b0}};
    assign trace_redirect_pc_w = branch_redirect_valid_w ? trace_branch_pc_w : f2_redirect_pc_w;
    assign trace_redirect_target_w = branch_redirect_valid_w ? branch_redirect_pc_w :
        f2_redirect_target_w;
    assign trace_redirect_stage_w = branch_redirect_valid_w ? trace_branch_stage_w : 2'd1;
    assign trace_redirect_cause_w = branch_redirect_valid_w ? trace_branch_cause_w :
        f2_redirect_cause_w;
    assign trace_source0_valid_w = source0_valid_w;
    assign trace_source0_tag_w = source0_tag_w;
    assign trace_source0_domain_w = source0_domain_w;
    assign trace_source1_valid_w = source1_valid_w;
    assign trace_source1_tag_w = source1_tag_w;
    assign trace_source1_domain_w = source1_domain_w;
    assign trace_source2_valid_w = source2_valid_w;
    assign trace_source2_tag_w = source2_tag_w;
    assign trace_source2_domain_w = source2_domain_w;
    assign trace_source3_valid_w = source3_valid_w;
    assign trace_source3_tag_w = source3_tag_w;
    assign trace_source3_domain_w = source3_domain_w;

    assign predict_read0_tag0_w = 10'd0;
    assign predict_read0_tag1_w = 10'd0;
    assign predict_read0_tag2_w = 10'd0;
    assign predict_read0_tag3_w = 10'd0;
    assign predict_read1_tag0_w = 10'd0;
    assign predict_read1_tag1_w = 10'd0;
    assign predict_read1_tag2_w = 10'd0;
    assign predict_read1_tag3_w = 10'd0;
    edrv32_reset_copy u_reset_frontend (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .rst_n_o(rst_frontend_n_w)
    );
    edrv32_reset_copy u_reset_execute (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .rst_n_o(rst_execute_n_w)
    );
    edrv32_reset_copy u_reset_commit_cache (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .rst_n_o(rst_commit_cache_n_w)
    );
    edrv32_cpu2_frontend #(
        .ISSUE_WIDTH(ISSUE_WIDTH),
        .FPU_FORMAT(FPU_FORMAT)
    ) u_frontend (
        .ib_count_o(ib_count_w),
        .frontend_active_o(frontend_active_w),
        .oldest_pc_o(oldest_pc_w),
        .snapshot_retire_group_count_i(snapshot_retire_group_count_w),
        .snapshot_cancel_valid_i(snapshot_cancel_valid_w),
        .snapshot_cancel_all_i(snapshot_cancel_all_w),
        .snapshot_cancel_gid_i(snapshot_cancel_gid_w),
        .snapshot_cancel_keep_group_i(snapshot_cancel_keep_group_w),
        .branch_redirect_sid_i(branch_redirect_sid_w),
        .snapshot_ex_sid_i(snapshot_ex_sid_w),
        .snapshot_mem_sid_i(snapshot_mem_sid_w),
        .ib_head0_group_last_o(ib_head0_group_last_w),
        .ib_head1_group_last_o(ib_head1_group_last_w),
        .ib_head0_predict_token_o(ib_head0_predict_token_w),
        .ib_head0_predict_index0_o(ib_head0_predict_index0_w),
        .ib_head0_predict_index1_o(ib_head0_predict_index1_w),
        .ib_head0_predict_index2_o(ib_head0_predict_index2_w),
        .ib_head0_predict_index3_o(ib_head0_predict_index3_w),
        .ib_head0_predict_base_index_o(ib_head0_predict_base_index_w),
        .ib_head1_predict_token_o(ib_head1_predict_token_w),
        .ib_head1_predict_index0_o(ib_head1_predict_index0_w),
        .ib_head1_predict_index1_o(ib_head1_predict_index1_w),
        .ib_head1_predict_index2_o(ib_head1_predict_index2_w),
        .ib_head1_predict_index3_o(ib_head1_predict_index3_w),
        .ib_head1_predict_base_index_o(ib_head1_predict_base_index_w),
        .clk_i(clk_i),
        .rst_n_i(rst_frontend_n_w),
        .frontend_flush_i(frontend_flush_w),
        .redirect_valid_i(redirect_valid_w),
        .redirect_pc_i(redirect_pc_w),
        .branch_redirect_valid_i(branch_redirect_valid_w),
        .branch_redirect_tag_i(branch_redirect_tag_w),
        .branch_redirect_pc_i(branch_redirect_pc_w),
        .commit_redirect_valid_i(commit_redirect_valid_w),
        .commit_redirect_pc_i(commit_redirect_pc_w),
        .fetch_stop_i(fetch_stop_w),
        .branch_redirect_ras_pop_i(branch_redirect_ras_pop_w),
        .branch_redirect_ras_push_i(branch_redirect_ras_push_w),
        .branch_redirect_link_i(branch_redirect_link_w),
        .ib_remove_count_i(ib_remove_count_w),
        .ib_credit_o(ib_credit_w),
        .lvt_i(lvt_w),
        .wb0_valid_i(wb0_valid_w),
        .wb0_rd_i(wb0_rd_w),
        .wb1_valid_i(wb1_valid_w),
        .wb1_rd_i(wb1_rd_w),
        .wb0_valid_copy_i(wb0_valid_copy_w),
        .wb0_rd_copy_i(wb0_rd_copy_w),
        .wb1_valid_copy_i(wb1_valid_copy_w),
        .wb1_rd_copy_i(wb1_rd_copy_w),
        .ib_head0_valid_o(ib_head0_valid_w),
        .ib_head1_valid_o(ib_head1_valid_w),
        .ib_head0_pc_o(ib_head0_pc_w),
        .ib_head0_instr_o(ib_head0_instr_w),
        .ib_head0_control_o(ib_head0_control_w),
        .ib_head0_error_o(ib_head0_error_w),
        .ib_head0_candidates_o(ib_head0_candidates_w),
        .ib_head0_predict_taken_o(ib_head0_predict_taken_w),
        .ib_head0_predict_target_o(ib_head0_predict_target_w),
        .ib_head0_sid_o(ib_head0_sid_w),
        .ib_head1_pc_o(ib_head1_pc_w),
        .ib_head1_instr_o(ib_head1_instr_w),
        .ib_head1_control_o(ib_head1_control_w),
        .ib_head1_error_o(ib_head1_error_w),
        .ib_head1_candidates_o(ib_head1_candidates_w),
        .ib_head1_predict_taken_o(ib_head1_predict_taken_w),
        .ib_head1_predict_target_o(ib_head1_predict_target_w),
        .ib_head1_sid_o(ib_head1_sid_w),
        .ic_req_valid_o(ic_req_valid_w),
        .ic_req_ready_i(ic_req_ready_w),
        .ic_req_addr_o(ic_req_addr_w),
        .ic_resp_valid_i(ic_resp_valid_w),
        .ic_resp_ready_o(ic_resp_ready_w),
        .ic_cancel_o(ic_cancel_w),
        .f2_redirect_valid_o(f2_redirect_valid_w),
        .f2_redirect_pc_o(f2_redirect_pc_w),
        .f2_redirect_target_o(f2_redirect_target_w),
        .f2_redirect_cause_o(f2_redirect_cause_w),
        .ic_resp_bank0_way0_instr_i(ic_resp_bank0_way0_instr_w),
        .ic_resp_bank0_way1_instr_i(ic_resp_bank0_way1_instr_w),
        .ic_resp_bank1_way0_instr_i(ic_resp_bank1_way0_instr_w),
        .ic_resp_bank1_way1_instr_i(ic_resp_bank1_way1_instr_w),
        .ic_resp_bank0_way_hit_i(ic_resp_bank0_way_hit_w),
        .ic_resp_bank0_error_i(ic_resp_bank0_error_w),
        .ic_resp_bank1_way_hit_i(ic_resp_bank1_way_hit_w),
        .ic_resp_bank1_error_i(ic_resp_bank1_error_w),
        .predict_read0_valid_i(predict_read0_valid_w),
        .predict_read0_tag_i(predict_read0_tag_w),
        .predict_read0_index0_i(predict_read0_index0_w),
        .predict_read0_index1_i(predict_read0_index1_w),
        .predict_read0_index2_i(predict_read0_index2_w),
        .predict_read0_index3_i(predict_read0_index3_w),
        .predict_read0_tag0_i(predict_read0_tag0_w),
        .predict_read0_tag1_i(predict_read0_tag1_w),
        .predict_read0_tag2_i(predict_read0_tag2_w),
        .predict_read0_tag3_i(predict_read0_tag3_w),
        .predict_read0_base_index_i(predict_read0_base_index_w),
        .predict_read1_valid_i(predict_read1_valid_w),
        .predict_read1_tag_i(predict_read1_tag_w),
        .predict_read1_index0_i(predict_read1_index0_w),
        .predict_read1_index1_i(predict_read1_index1_w),
        .predict_read1_index2_i(predict_read1_index2_w),
        .predict_read1_index3_i(predict_read1_index3_w),
        .predict_read1_tag0_i(predict_read1_tag0_w),
        .predict_read1_tag1_i(predict_read1_tag1_w),
        .predict_read1_tag2_i(predict_read1_tag2_w),
        .predict_read1_tag3_i(predict_read1_tag3_w),
        .predict_read1_base_index_i(predict_read1_base_index_w),
        .ex_predict_train_valid_i(ex_predict_train_valid_w),
        .ex_predict_train_tag_i(ex_predict_train_tag_w),
        .ex_predict_train_pc_i(ex_predict_train_pc_w),
        .ex_predict_train_taken_i(ex_predict_train_taken_w),
        .ex_predict_train_target_i(ex_predict_train_target_w),
        .ex_predict_train_type_i(ex_predict_train_type_w),
        .ex_predict_train_prediction_i(ex_predict_train_prediction_w),
        .mem_predict_train_valid_i(mem_predict_train_valid_w),
        .mem_predict_train_tag_i(mem_predict_train_tag_w),
        .mem_predict_train_pc_i(mem_predict_train_pc_w),
        .mem_predict_train_taken_i(mem_predict_train_taken_w),
        .mem_predict_train_target_i(mem_predict_train_target_w),
        .mem_predict_train_type_i(mem_predict_train_type_w),
        .mem_predict_train_prediction_i(mem_predict_train_prediction_w),
        .age_head_i(age_head_w),
        .cancel_valid_i(cancel_valid_w),
        .cancel_tag_i(cancel_tag_w)
    );
    edrv32_cpu2_issue #(
        .ISSUE_WIDTH(ISSUE_WIDTH),
        .FPU_FORMAT(FPU_FORMAT)
    ) u_issue (
        .hpm_load0_valid_i(hpm_load0_valid_w),
        .hpm_load0_tag_i(hpm_load0_tag_w),
        .hpm_load1_valid_i(hpm_load1_valid_w),
        .hpm_load1_tag_i(hpm_load1_tag_w),
        .hpm_load2_valid_i(hpm_load2_valid_w),
        .hpm_load2_tag_i(hpm_load2_tag_w),
        .hpm_div_run_valid_i(hpm_div_run_valid_w),
        .hpm_div_run_tag_i(hpm_div_run_tag_w),
        .hpm_div_result_valid_i(div_complete_valid_w),
        .hpm_div_result_tag_i(div_complete_tag_w),
        .clk_i(clk_i),
        .rst_n_i(rst_execute_n_w),
        .age_head_i(age_head_w),
        .cancel_valid_i(cancel_valid_w),
        .cancel_tag_i(cancel_tag_w),
        .cancel_stale_count_i(cancel_stale_count_w),
        .retire_count_i(retire_count_w),
        .redirect_valid_i(backend_redirect_valid_w),
        .pipeline_stall_i(pipeline_stall_w),
        .csr_fs_i(csr_fs_w),
        .csr_frm_i(csr_frm_w),
        .allocate_credit_i(allocate_credit_w),
        .div_credit_i(div_id_credit_w),
        .lsu_credit_i(lsu_id_credit_w),
        .fp_credit_i(fp_req_ready_w),
        .allocate_valid_o(allocate_valid_w),
        .allocate_count_o(allocate_count_w),
        .ib_remove_count_o(ib_remove_count_w),
        .early_read_busy_i(dc_early_read_busy_w),
        .early_read_bank_i(dc_early_read_bank_w),
        .early_req_valid_o(early_req_valid_w),
        .early_req_addr_o(early_req_addr_w),
        .early_req_tag_o(early_req_tag_w),
        .lsu_id_valid_o(lsu_id_valid_w),
        .lsu_id_tag_o(lsu_id_tag_w),
        .lsu_id_instr_o(lsu_id_instr_w),
        .lsu_id_early_o(lsu_id_early_w),
        .issue_hpm_o(issue_hpm_w),
        .issue_pair_cause_o(issue_pair_cause_w),
        .issue_wait_o(issue_wait_w),
        .ib_head0_valid_i(ib_head0_valid_w),
        .ib_head0_pc_i(ib_head0_pc_w),
        .ib_head0_instr_i(ib_head0_instr_w),
        .ib_head0_control_i(ib_head0_control_w),
        .ib_head0_error_i(ib_head0_error_w),
        .ib_head0_candidates_i(ib_head0_candidates_w),
        .ib_head0_predict_taken_i(ib_head0_predict_taken_w),
        .ib_head0_predict_target_i(ib_head0_predict_target_w),
        .ib_head0_sid_i(ib_head0_sid_w),
        .ib_head0_group_last_i(ib_head0_group_last_w),
        .ib_head0_predict_token_i(ib_head0_predict_token_w),
        .ib_head0_predict_index0_i(ib_head0_predict_index0_w),
        .ib_head0_predict_index1_i(ib_head0_predict_index1_w),
        .ib_head0_predict_index2_i(ib_head0_predict_index2_w),
        .ib_head0_predict_index3_i(ib_head0_predict_index3_w),
        .ib_head0_predict_base_index_i(ib_head0_predict_base_index_w),
        .predict_read0_valid_o(predict_read0_valid_w),
        .predict_read0_tag_o(predict_read0_tag_w),
        .predict_read0_index0_o(predict_read0_index0_w),
        .predict_read0_index1_o(predict_read0_index1_w),
        .predict_read0_index2_o(predict_read0_index2_w),
        .predict_read0_index3_o(predict_read0_index3_w),
        .predict_read0_base_index_o(predict_read0_base_index_w),
        .allocate0_tag_o(allocate0_tag_w),
        .allocate0_pc_o(allocate0_pc_w),
        .allocate0_instr_o(allocate0_instr_w),
        .allocate0_rd_o(allocate0_rd_w),
        .allocate0_dest_o(allocate0_dest_w),
        .allocate0_store_o(allocate0_store_w),
        .allocate0_divide_o(allocate0_divide_w),
        .allocate0_double_beat_o(allocate0_double_beat_w),
        .allocate0_sid_o(allocate0_sid_w),
        .allocate0_group_last_o(allocate0_group_last_w),
        .execute0_valid_o(execute0_valid_w),
        .execute0_tag_o(execute0_tag_w),
        .execute0_pc_i(execute0_pc_w),
        .execute0_instr_o(execute0_instr_w),
        .execute0_control_o(execute0_control_w),
        .execute0_class_o(execute0_class_w),
        .execute0_imm_o(execute0_imm_w),
        .execute0_late_o(execute0_late_w),
        .execute0_load_o(execute0_load_w),
        .execute0_store_o(execute0_store_w),
        .execute0_early_o(execute0_early_w),
        .execute0_exception_o(execute0_exception_w),
        .execute0_cause_o(execute0_cause_w),
        .execute0_tval_o(execute0_tval_w),
        .execute0_predict_taken_o(execute0_predict_taken_w),
        .id0_predict_target_o(id0_predict_target_w),
        .id0_valid_o(id0_valid_w),
        .id0_slot_o(id0_slot_w),
        .id0_pc_o(id0_pc_w),
        .execute0_sid_o(execute0_sid_w),
        .execute0_rm_o(execute0_rm_w),
        .id0_source1_data_o(id0_source1_data_w),
        .execute0_source1_tag_o(execute0_source1_tag_w),
        .execute0_source1_select_o(execute0_source1_select_w),
        .execute0_source1_mem_select_o(execute0_source1_mem_select_w),
        .id0_source2_data_o(id0_source2_data_w),
        .execute0_source2_tag_o(execute0_source2_tag_w),
        .execute0_source2_select_o(execute0_source2_select_w),
        .execute0_source2_mem_select_o(execute0_source2_mem_select_w),
        .mem0_valid_i(mem0_valid_w),
        .mem0_tag_i(mem0_tag_w),
        .mem0_class_i(mem0_class_w),
        .mem0_load_i(mem0_load_w),
        .mem0_memory_i(mem0_memory_w),
        .mem0_late_i(mem0_late_w),
        .wb0_valid_i(wb0_valid_w),
        .wb0_tag_i(wb0_tag_w),
        .wb0_rd_i(wb0_rd_w),
        .wb0_data_i(wb0_data_w),
        .ib_head1_valid_i(ib_head1_valid_w),
        .ib_head1_pc_i(ib_head1_pc_w),
        .ib_head1_instr_i(ib_head1_instr_w),
        .ib_head1_control_i(ib_head1_control_w),
        .ib_head1_error_i(ib_head1_error_w),
        .ib_head1_candidates_i(ib_head1_candidates_w),
        .ib_head1_predict_taken_i(ib_head1_predict_taken_w),
        .ib_head1_predict_target_i(ib_head1_predict_target_w),
        .ib_head1_sid_i(ib_head1_sid_w),
        .ib_head1_group_last_i(ib_head1_group_last_w),
        .ib_head1_predict_token_i(ib_head1_predict_token_w),
        .ib_head1_predict_index0_i(ib_head1_predict_index0_w),
        .ib_head1_predict_index1_i(ib_head1_predict_index1_w),
        .ib_head1_predict_index2_i(ib_head1_predict_index2_w),
        .ib_head1_predict_index3_i(ib_head1_predict_index3_w),
        .ib_head1_predict_base_index_i(ib_head1_predict_base_index_w),
        .predict_read1_valid_o(predict_read1_valid_w),
        .predict_read1_tag_o(predict_read1_tag_w),
        .predict_read1_index0_o(predict_read1_index0_w),
        .predict_read1_index1_o(predict_read1_index1_w),
        .predict_read1_index2_o(predict_read1_index2_w),
        .predict_read1_index3_o(predict_read1_index3_w),
        .predict_read1_base_index_o(predict_read1_base_index_w),
        .allocate1_tag_o(allocate1_tag_w),
        .allocate1_pc_o(allocate1_pc_w),
        .allocate1_instr_o(allocate1_instr_w),
        .allocate1_rd_o(allocate1_rd_w),
        .allocate1_dest_o(allocate1_dest_w),
        .allocate1_store_o(allocate1_store_w),
        .allocate1_divide_o(allocate1_divide_w),
        .allocate1_double_beat_o(allocate1_double_beat_w),
        .allocate1_sid_o(allocate1_sid_w),
        .allocate1_group_last_o(allocate1_group_last_w),
        .execute1_valid_o(execute1_valid_w),
        .execute1_tag_o(execute1_tag_w),
        .execute1_pc_i(execute1_pc_w),
        .execute1_instr_o(execute1_instr_w),
        .execute1_control_o(execute1_control_w),
        .execute1_class_o(execute1_class_w),
        .execute1_imm_o(execute1_imm_w),
        .execute1_late_o(execute1_late_w),
        .execute1_load_o(execute1_load_w),
        .execute1_store_o(execute1_store_w),
        .execute1_early_o(execute1_early_w),
        .execute1_exception_o(execute1_exception_w),
        .execute1_cause_o(execute1_cause_w),
        .execute1_tval_o(execute1_tval_w),
        .execute1_predict_taken_o(execute1_predict_taken_w),
        .id1_predict_target_o(id1_predict_target_w),
        .id1_valid_o(id1_valid_w),
        .id1_slot_o(id1_slot_w),
        .id1_pc_o(id1_pc_w),
        .execute1_sid_o(execute1_sid_w),
        .execute1_rm_o(execute1_rm_w),
        .id1_source1_data_o(id1_source1_data_w),
        .execute1_source1_tag_o(execute1_source1_tag_w),
        .execute1_source1_select_o(execute1_source1_select_w),
        .execute1_source1_mem_select_o(execute1_source1_mem_select_w),
        .id1_source2_data_o(id1_source2_data_w),
        .execute1_source2_tag_o(execute1_source2_tag_w),
        .execute1_source2_select_o(execute1_source2_select_w),
        .execute1_source2_mem_select_o(execute1_source2_mem_select_w),
        .mem1_valid_i(mem1_valid_w),
        .mem1_tag_i(mem1_tag_w),
        .mem1_class_i(mem1_class_w),
        .mem1_load_i(mem1_load_w),
        .mem1_memory_i(mem1_memory_w),
        .mem1_late_i(mem1_late_w),
        .wb1_valid_i(wb1_valid_w),
        .wb1_tag_i(wb1_tag_w),
        .wb1_rd_i(wb1_rd_w),
        .wb1_data_i(wb1_data_w),
        .mul_due_valid_i(mul_due_valid_w),
        .mul_due_tag_i(mul_due_tag_w),
        .fp_wb_valid_i(fp_wb_valid_w),
        .fp_wb_tag_i(fp_wb_tag_w),
        .fp_wb_rd_i(fp_wb_rd_w),
        .id0_source3_data_o(id0_source3_data_w),
        .execute0_source3_tag_o(execute0_source3_tag_w),
        .execute0_source3_select_o(execute0_source3_select_w),
        .id_rs0_o(id_rs0_w),
        .id_owner0_o(id_owner0_w),
        .id_data0_i(id_data0_w),
        .id_rs1_o(id_rs1_w),
        .id_owner1_o(id_owner1_w),
        .id_data1_i(id_data1_w),
        .id_rs2_o(id_rs2_w),
        .id_owner2_o(id_owner2_w),
        .id_data2_i(id_data2_w),
        .id_rs3_o(id_rs3_w),
        .id_owner3_o(id_owner3_w),
        .id_data3_i(id_data3_w),
        .fp_read0_addr_o(fp_read0_addr_w),
        .fp_read0_data_i(fp_read0_data_w),
        .fp_read1_addr_o(fp_read1_addr_w),
        .fp_read1_data_i(fp_read1_data_w),
        .fp_read2_addr_o(fp_read2_addr_w),
        .fp_read2_data_i(fp_read2_data_w),
        .source0_valid_o(source0_valid_w),
        .source0_domain_o(source0_domain_w),
        .source0_tag_o(source0_tag_w),
        .source0_ready_i(source0_ready_w),
        .source0_data_i(source0_data_w),
        .source1_valid_o(source1_valid_w),
        .source1_domain_o(source1_domain_w),
        .source1_tag_o(source1_tag_w),
        .source1_ready_i(source1_ready_w),
        .source1_data_i(source1_data_w),
        .source2_valid_o(source2_valid_w),
        .source2_domain_o(source2_domain_w),
        .source2_tag_o(source2_tag_w),
        .source2_ready_i(source2_ready_w),
        .source2_data_i(source2_data_w),
        .source3_valid_o(source3_valid_w),
        .source3_domain_o(source3_domain_w),
        .source3_tag_o(source3_tag_w),
        .source3_ready_i(source3_ready_w),
        .source3_data_i(source3_data_w),
        .source4_valid_o(source4_valid_w),
        .source4_domain_o(source4_domain_w),
        .source4_tag_o(source4_tag_w),
        .source4_ready_i(source4_ready_w),
        .source4_data_i(source4_data_w)
    );
    edrv32_cpu2_rf #(
        .ISSUE_WIDTH(ISSUE_WIDTH)
    ) u_rf (
        .clk_i(clk_i),
        .rst_n_i(rst_execute_n_w),
        .id_rs0_i(id_rs0_w),
        .id_owner0_i(id_owner0_w),
        .id_data0_o(id_data0_w),
        .id_rs1_i(id_rs1_w),
        .id_owner1_i(id_owner1_w),
        .id_data1_o(id_data1_w),
        .id_rs2_i(id_rs2_w),
        .id_owner2_i(id_owner2_w),
        .id_data2_o(id_data2_w),
        .id_rs3_i(id_rs3_w),
        .id_owner3_i(id_owner3_w),
        .id_data3_o(id_data3_w),
        .wb0_valid_i(wb0_valid_w),
        .wb0_rd_i(wb0_rd_w),
        .wb0_data_i(wb0_data_w),
        .wb1_valid_i(wb1_valid_w),
        .wb1_rd_i(wb1_rd_w),
        .wb1_data_i(wb1_data_w),
        .lvt_o(lvt_w)
    );
    edrv32_cpu2_alu #(
        .ISSUE_WIDTH(ISSUE_WIDTH),
        .FPU_FORMAT(FPU_FORMAT)
    ) u_alu (
        .clk_i(clk_i),
        .rst_n_i(rst_execute_n_w),
        .age_head_i(age_head_w),
        .cancel_valid_i(cancel_valid_w),
        .cancel_tag_i(cancel_tag_w),
        .pipeline_stall_o(pipeline_stall_w),
        .div_req_ready_i(div_req_ready_w),
        .early_resp_valid_i(early_resp_valid_w),
        .early_resp_hit_i(early_resp_hit_w),
        .early_resp_data_i(early_resp_data_w),
        .mul_forward_valid_i(mul_forward_valid_w),
        .mul_forward_data_i(mul_forward_data_w),
        .async_forward_valid_i(async_forward_valid_w),
        .async_forward_tag_i(async_forward_tag_w),
        .async_forward_data_i(async_forward_data_w),
        .ex_branch_target_i(ex_branch_target_w),
        .ex_branch_link_i(ex_branch_link_w),
        .ex_branch_exception_i(ex_branch_exception_w),
        .mem_branch_exception_i(mem_branch_exception_w),
        .lsu_mem_valid_i(lsu_mem_valid_w),
        .lsu_mem_data_i(lsu_mem_data_w),
        .lsu_mem_exception_i(lsu_mem_exception_w),
        .lsu_mem_cause_i(lsu_mem_cause_w),
        .lsu_mem_tval_i(lsu_mem_tval_w),
        .csr_complete_valid_i(csr_complete_valid_w),
        .csr_complete_data_i(csr_complete_data_w),
        .csr_complete_exception_i(csr_complete_exception_w),
        .csr_complete_cause_i(csr_complete_cause_w),
        .csr_complete_tval_i(csr_complete_tval_w),
        .execute0_valid_i(execute0_valid_w),
        .execute0_tag_i(execute0_tag_w),
        .id0_valid_i(id0_valid_w),
        .id0_slot_i(id0_slot_w),
        .id0_pc_i(id0_pc_w),
        .ex0_pc_o(execute0_pc_w),
        .execute0_control_i(execute0_control_w),
        .execute0_class_i(execute0_class_w),
        .execute0_imm_i(execute0_imm_w),
        .execute0_late_i(execute0_late_w),
        .execute0_load_i(execute0_load_w),
        .execute0_store_i(execute0_store_w),
        .execute0_early_i(execute0_early_w),
        .execute0_exception_i(execute0_exception_w),
        .execute0_cause_i(execute0_cause_w),
        .execute0_tval_i(execute0_tval_w),
        .id0_source1_data_i(id0_source1_data_w),
        .execute0_source1_tag_i(execute0_source1_tag_w),
        .execute0_source1_select_i(execute0_source1_select_w),
        .execute0_source1_mem_select_i(execute0_source1_mem_select_w),
        .id0_source2_data_i(id0_source2_data_w),
        .execute0_source2_tag_i(execute0_source2_tag_w),
        .execute0_source2_select_i(execute0_source2_select_w),
        .execute0_source2_mem_select_i(execute0_source2_mem_select_w),
        .ex0_fire_o(ex0_fire_w),
        .ex0_src1_o(ex0_src1_w),
        .ex0_src2_o(ex0_src2_w),
        .ex0_addr_o(ex0_addr_w),
        .ex0_compare_o(ex0_compare_w),
        .mem0_valid_o(mem0_valid_w),
        .mem0_tag_o(mem0_tag_w),
        .mem0_class_o(mem0_class_w),
        .mem0_load_o(mem0_load_w),
        .mem0_memory_o(mem0_memory_w),
        .mem0_late_o(mem0_late_w),
        .mem0_branch_ready_o(mem0_branch_ready_w),
        .mem0_src1_o(mem0_src1_w),
        .mem0_src2_o(mem0_src2_w),
        .mem0_branch_target_o(mem0_branch_target_w),
        .mem0_compare_o(mem0_compare_w),
        .exmem0_forward_valid_o(exmem0_forward_valid_w),
        .exmem0_forward_data_o(exmem0_forward_data_w),
        .memwb0_forward_valid_o(memwb0_forward_valid_w),
        .memwb0_forward_tag_o(memwb0_forward_tag_w),
        .memwb0_forward_data_o(memwb0_forward_data_w),
        .pipeline0_complete_valid_o(pipeline0_complete_valid_w),
        .pipeline0_complete_tag_o(pipeline0_complete_tag_w),
        .pipeline0_complete_data_o(pipeline0_complete_data_w),
        .pipeline0_complete_exception_o(pipeline0_complete_exception_w),
        .pipeline0_complete_cause_o(pipeline0_complete_cause_w),
        .pipeline0_complete_tval_o(pipeline0_complete_tval_w),
        .execute1_valid_i(execute1_valid_w),
        .execute1_tag_i(execute1_tag_w),
        .id1_valid_i(id1_valid_w),
        .id1_slot_i(id1_slot_w),
        .id1_pc_i(id1_pc_w),
        .ex1_pc_o(execute1_pc_w),
        .execute1_control_i(execute1_control_w),
        .execute1_class_i(execute1_class_w),
        .execute1_imm_i(execute1_imm_w),
        .execute1_late_i(execute1_late_w),
        .execute1_exception_i(execute1_exception_w),
        .execute1_cause_i(execute1_cause_w),
        .execute1_tval_i(execute1_tval_w),
        .id1_source1_data_i(id1_source1_data_w),
        .execute1_source1_tag_i(execute1_source1_tag_w),
        .execute1_source1_select_i(execute1_source1_select_w),
        .execute1_source1_mem_select_i(execute1_source1_mem_select_w),
        .id1_source2_data_i(id1_source2_data_w),
        .execute1_source2_tag_i(execute1_source2_tag_w),
        .execute1_source2_select_i(execute1_source2_select_w),
        .execute1_source2_mem_select_i(execute1_source2_mem_select_w),
        .ex1_fire_o(ex1_fire_w),
        .ex1_src1_o(ex1_src1_w),
        .ex1_src2_o(ex1_src2_w),
        .ex1_addr_o(ex1_addr_w),
        .ex1_compare_o(ex1_compare_w),
        .mem1_valid_o(mem1_valid_w),
        .mem1_tag_o(mem1_tag_w),
        .mem1_class_o(mem1_class_w),
        .mem1_load_o(mem1_load_w),
        .mem1_memory_o(mem1_memory_w),
        .mem1_late_o(mem1_late_w),
        .mem1_branch_ready_o(mem1_branch_ready_w),
        .mem1_src1_o(mem1_src1_w),
        .mem1_src2_o(mem1_src2_w),
        .mem1_branch_target_o(mem1_branch_target_w),
        .mem1_compare_o(mem1_compare_w),
        .exmem1_forward_valid_o(exmem1_forward_valid_w),
        .exmem1_forward_data_o(exmem1_forward_data_w),
        .memwb1_forward_valid_o(memwb1_forward_valid_w),
        .memwb1_forward_tag_o(memwb1_forward_tag_w),
        .memwb1_forward_data_o(memwb1_forward_data_w),
        .pipeline1_complete_valid_o(pipeline1_complete_valid_w),
        .pipeline1_complete_tag_o(pipeline1_complete_tag_w),
        .pipeline1_complete_data_o(pipeline1_complete_data_w),
        .pipeline1_complete_exception_o(pipeline1_complete_exception_w),
        .pipeline1_complete_cause_o(pipeline1_complete_cause_w),
        .pipeline1_complete_tval_o(pipeline1_complete_tval_w),
        .id0_source3_data_i(id0_source3_data_w),
        .execute0_source3_tag_i(execute0_source3_tag_w),
        .execute0_source3_select_i(execute0_source3_select_w),
        .ex0_src3_o(ex0_src3_w)
    );
    edrv32_cpu2_branch #(
        .ISSUE_WIDTH(ISSUE_WIDTH),
        .FPU_FORMAT(FPU_FORMAT)
    ) u_branch (
        .clk_i(clk_i),
        .rst_n_i(rst_execute_n_w),
        .age_head_i(age_head_w),
        .cancel_valid_i(cancel_valid_w),
        .cancel_tag_i(cancel_tag_w),
        .ex_branch_target_o(ex_branch_target_w),
        .ex_branch_link_o(ex_branch_link_w),
        .ex_branch_exception_o(ex_branch_exception_w),
        .mem_branch_exception_o(mem_branch_exception_w),
        .ex0_fire_i(ex0_fire_w),
        .ex0_valid_i(execute0_valid_w),
        .ex0_tag_i(execute0_tag_w),
        .ex0_pc_i(execute0_pc_w),
        .ex0_instr_i(execute0_instr_w),
        .ex0_imm_i(execute0_imm_w),
        .ex0_late_i(execute0_late_w),
        .ex0_exception_i(execute0_exception_w),
        .ex0_src1_i(ex0_src1_w[31:0]),
        .ex0_compare_i(ex0_compare_w),
        .ex0_predict_taken_i(execute0_predict_taken_w),
        .id0_valid_i(id0_valid_w),
        .id0_predict_target_i(id0_predict_target_w),
        .ex0_sid_i(execute0_sid_w),
        .mem0_valid_i(mem0_valid_w),
        .mem0_tag_i(mem0_tag_w),
        .mem0_branch_ready_i(mem0_branch_ready_w),
        .mem0_branch_target_i(mem0_branch_target_w),
        .mem0_compare_i(mem0_compare_w),
        .ex1_fire_i(ex1_fire_w),
        .ex1_valid_i(execute1_valid_w),
        .ex1_tag_i(execute1_tag_w),
        .ex1_pc_i(execute1_pc_w),
        .ex1_instr_i(execute1_instr_w),
        .ex1_imm_i(execute1_imm_w),
        .ex1_late_i(execute1_late_w),
        .ex1_exception_i(execute1_exception_w),
        .ex1_src1_i(ex1_src1_w[31:0]),
        .ex1_compare_i(ex1_compare_w),
        .ex1_predict_taken_i(execute1_predict_taken_w),
        .id1_valid_i(id1_valid_w),
        .id1_predict_target_i(id1_predict_target_w),
        .ex1_sid_i(execute1_sid_w),
        .mem1_valid_i(mem1_valid_w),
        .mem1_tag_i(mem1_tag_w),
        .mem1_branch_ready_i(mem1_branch_ready_w),
        .mem1_branch_target_i(mem1_branch_target_w),
        .mem1_compare_i(mem1_compare_w),
        .ex_predict_train_valid_o(ex_predict_train_valid_w),
        .ex_predict_train_tag_o(ex_predict_train_tag_w),
        .ex_predict_train_pc_o(ex_predict_train_pc_w),
        .ex_predict_train_taken_o(ex_predict_train_taken_w),
        .ex_predict_train_target_o(ex_predict_train_target_w),
        .ex_predict_train_type_o(ex_predict_train_type_w),
        .ex_predict_train_prediction_o(ex_predict_train_prediction_w),
        .snapshot_ex_sid_o(snapshot_ex_sid_w),
        .mem_predict_train_valid_o(mem_predict_train_valid_w),
        .mem_predict_train_tag_o(mem_predict_train_tag_w),
        .mem_predict_train_pc_o(mem_predict_train_pc_w),
        .mem_predict_train_taken_o(mem_predict_train_taken_w),
        .mem_predict_train_target_o(mem_predict_train_target_w),
        .mem_predict_train_type_o(mem_predict_train_type_w),
        .mem_predict_train_prediction_o(mem_predict_train_prediction_w),
        .snapshot_mem_sid_o(snapshot_mem_sid_w),
        .branch_redirect_valid_o(branch_redirect_valid_w),
        .branch_redirect_tag_o(branch_redirect_tag_w),
        .branch_redirect_pc_o(branch_redirect_pc_w),
        .branch_redirect_sid_o(branch_redirect_sid_w),
        .branch_redirect_ras_pop_o(branch_redirect_ras_pop_w),
        .branch_redirect_ras_push_o(branch_redirect_ras_push_w),
        .branch_redirect_link_o(branch_redirect_link_w),
        .trace_branch_pc_o(trace_branch_pc_w),
        .trace_branch_stage_o(trace_branch_stage_w),
        .trace_branch_cause_o(trace_branch_cause_w),
        .debug_mem_valid_o(branch_debug_mem_valid_w)
    );
    edrv32_cpu2_mul #(
        .ISSUE_WIDTH(ISSUE_WIDTH),
        .FPU_FORMAT(FPU_FORMAT)
    ) u_mul (
        .clk_i(clk_i),
        .rst_n_i(rst_execute_n_w),
        .mul_req_valid_i(mul_req_valid_w),
        .mul_req_ready_o(mul_req_ready_w),
        .mul_req_tag_i(mul_req_tag_w),
        .mul_req_instr_i(mul_req_instr_w),
        .mul_req_src1_i(mul_req_src1_w),
        .mul_req_src2_i(mul_req_src2_w),
        .mul_complete_valid_o(mul_complete_valid_w),
        .mul_complete_tag_o(mul_complete_tag_w),
        .mul_complete_data_o(mul_complete_data_w),
        .mul_due_valid_o(mul_due_valid_w),
        .mul_due_tag_o(mul_due_tag_w),
        .mul_forward_valid_o(mul_forward_valid_w),
        .mul_forward_tag_o(mul_forward_tag_w),
        .mul_forward_data_o(mul_forward_data_w),
        .age_head_i(age_head_w),
        .cancel_valid_i(cancel_valid_w),
        .cancel_tag_i(cancel_tag_w)
    );
    edrv32_cpu2_div #(
        .ISSUE_WIDTH(ISSUE_WIDTH),
        .FPU_FORMAT(FPU_FORMAT)
    ) u_div (
        .hpm_run_valid_o(hpm_div_run_valid_w),
        .hpm_run_tag_o(hpm_div_run_tag_w),
        .clk_i(clk_i),
        .rst_n_i(rst_execute_n_w),
        .div_req_valid_i(div_req_valid_w),
        .div_req_ready_o(div_req_ready_w),
        .div_id_credit_o(div_id_credit_w),
        .div_req_tag_i(div_req_tag_w),
        .div_req_instr_i(div_req_instr_w),
        .div_req_src1_i(div_req_src1_w),
        .div_req_src2_i(div_req_src2_w),
        .div_complete_valid_o(div_complete_valid_w),
        .div_complete_ready_i(div_complete_ready_w),
        .div_complete_tag_o(div_complete_tag_w),
        .div_complete_data_o(div_complete_data_w),
        .div_complete_flags_o(div_complete_flags_w),
        .div_complete_exception_o(div_complete_exception_w),
        .div_complete_cause_o(div_complete_cause_w),
        .div_complete_tval_o(div_complete_tval_w),
        .age_head_i(age_head_w),
        .cancel_valid_i(cancel_valid_w),
        .cancel_tag_i(cancel_tag_w)
    );
    edrv32_cpu2_completion #(
        .ISSUE_WIDTH(ISSUE_WIDTH),
        .FPU_FORMAT(FPU_FORMAT)
    ) u_completion (
        .clk_i(clk_i),
        .rst_n_i(rst_commit_cache_n_w),
        .lsu_async_complete_valid_i(lsu_async_complete_valid_w),
        .lsu_async_complete_tag_i(lsu_async_complete_tag_w),
        .lsu_async_complete_data_i(lsu_async_complete_data_w),
        .lsu_async_complete_ready_o(lsu_async_complete_ready_w),
        .async_forward_valid_o(async_forward_valid_w),
        .async_forward_tag_o(async_forward_tag_w),
        .async_forward_data_o(async_forward_data_w),
        .div_complete_valid_i(div_complete_valid_w),
        .div_complete_tag_i(div_complete_tag_w),
        .div_complete_data_i(div_complete_data_w),
        .div_complete_ready_o(div_complete_ready_w),
        .fp_resp_valid_i(fp_resp_valid_w),
        .fp_resp_tag_i(fp_resp_tag_w),
        .fp_resp_data_i(fp_resp_data_w),
        .fp_resp_ready_o(fp_resp_ready_w),
        .lsu_async_complete_exception_i(lsu_async_complete_exception_w),
        .lsu_async_complete_cause_i(lsu_async_complete_cause_w),
        .lsu_async_complete_tval_i(lsu_async_complete_tval_w),
        .lsu_async_complete_device_i(lsu_async_complete_device_w),
        .fp_resp_flags_i(fp_resp_flags_w),
        .allocate_valid_i(allocate_valid_w),
        .allocate_count_i(allocate_count_w),
        .allocate_credit_o(allocate_credit_w),
        .retire_count_i(retire_count_w),
        .commit_cancel_valid_i(commit_cancel_valid_w),
        .commit_cancel_tag_i(commit_cancel_tag_w),
        .branch_redirect_valid_i(branch_redirect_valid_w),
        .branch_redirect_tag_i(branch_redirect_tag_w),
        .branch_redirect_sid_i(branch_redirect_sid_w),
        .age_head_o(age_head_w),
        .cancel_valid_o(cancel_valid_w),
        .cancel_tag_o(cancel_tag_w),
        .cancel_stale_count_o(cancel_stale_count_w),
        .snapshot_retire_group_count_o(snapshot_retire_group_count_w),
        .snapshot_cancel_valid_o(snapshot_cancel_valid_w),
        .snapshot_cancel_all_o(snapshot_cancel_all_w),
        .snapshot_cancel_gid_o(snapshot_cancel_gid_w),
        .snapshot_cancel_keep_group_o(snapshot_cancel_keep_group_w),
        .allocate0_tag_i(allocate0_tag_w),
        .allocate0_pc_i(allocate0_pc_w),
        .allocate0_instr_i(allocate0_instr_w),
        .allocate0_rd_i(allocate0_rd_w),
        .allocate0_dest_i(allocate0_dest_w),
        .allocate0_store_i(allocate0_store_w),
        .allocate0_divide_i(allocate0_divide_w),
        .allocate0_double_beat_i(allocate0_double_beat_w),
        .allocate0_sid_i(allocate0_sid_w),
        .allocate0_group_last_i(allocate0_group_last_w),
        .head0_valid_o(head0_valid_w),
        .head0_done_o(head0_done_w),
        .head0_tag_o(head0_tag_w),
        .head0_pc_o(head0_pc_w),
        .head0_trace_instr_o(head0_trace_instr_w),
        .head0_kind_o(head0_kind_w),
        .head0_rd_o(head0_rd_w),
        .head0_dest_o(head0_dest_w),
        .head0_store_o(head0_store_w),
        .head0_divide_o(head0_divide_w),
        .head0_double_beat_o(head0_double_beat_w),
        .head0_data_o(head0_data_w),
        .head0_flags_o(head0_flags_w),
        .head0_exception_o(head0_exception_w),
        .head0_cause_o(head0_cause_w),
        .head0_tval_o(head0_tval_w),
        .head0_device_o(head0_device_w),
        .head0_mem_addr_o(head0_mem_addr_w),
        .head0_mem_data_o(head0_mem_data_w),
        .head0_mem_mask_o(head0_mem_mask_w),
        .allocate1_tag_i(allocate1_tag_w),
        .allocate1_pc_i(allocate1_pc_w),
        .allocate1_instr_i(allocate1_instr_w),
        .allocate1_rd_i(allocate1_rd_w),
        .allocate1_dest_i(allocate1_dest_w),
        .allocate1_store_i(allocate1_store_w),
        .allocate1_divide_i(allocate1_divide_w),
        .allocate1_double_beat_i(allocate1_double_beat_w),
        .allocate1_sid_i(allocate1_sid_w),
        .allocate1_group_last_i(allocate1_group_last_w),
        .head1_valid_o(head1_valid_w),
        .head1_done_o(head1_done_w),
        .head1_tag_o(head1_tag_w),
        .head1_pc_o(head1_pc_w),
        .head1_trace_instr_o(head1_trace_instr_w),
        .head1_kind_o(head1_kind_w),
        .head1_rd_o(head1_rd_w),
        .head1_dest_o(head1_dest_w),
        .head1_store_o(head1_store_w),
        .head1_divide_o(head1_divide_w),
        .head1_double_beat_o(head1_double_beat_w),
        .head1_data_o(head1_data_w),
        .head1_flags_o(head1_flags_w),
        .head1_exception_o(head1_exception_w),
        .head1_cause_o(head1_cause_w),
        .head1_tval_o(head1_tval_w),
        .head1_device_o(head1_device_w),
        .head1_mem_addr_o(head1_mem_addr_w),
        .head1_mem_data_o(head1_mem_data_w),
        .head1_mem_mask_o(head1_mem_mask_w),
        .source0_tag_i(source0_tag_w),
        .source0_valid_i(source0_valid_w),
        .source0_ready_o(source0_ready_w),
        .source0_data_o(source0_data_w),
        .source1_tag_i(source1_tag_w),
        .source1_valid_i(source1_valid_w),
        .source1_ready_o(source1_ready_w),
        .source1_data_o(source1_data_w),
        .source2_tag_i(source2_tag_w),
        .source2_valid_i(source2_valid_w),
        .source2_ready_o(source2_ready_w),
        .source2_data_o(source2_data_w),
        .source3_tag_i(source3_tag_w),
        .source3_valid_i(source3_valid_w),
        .source3_ready_o(source3_ready_w),
        .source3_data_o(source3_data_w),
        .source4_tag_i(source4_tag_w),
        .source4_valid_i(source4_valid_w),
        .source4_ready_o(source4_ready_w),
        .source4_data_o(source4_data_w),
        .pipeline0_complete_valid_i(pipeline0_complete_valid_w),
        .pipeline0_complete_tag_i(pipeline0_complete_tag_w),
        .pipeline0_complete_data_i(pipeline0_complete_data_w),
        .pipeline0_complete_exception_i(pipeline0_complete_exception_w),
        .pipeline0_complete_cause_i(pipeline0_complete_cause_w),
        .pipeline0_complete_tval_i(pipeline0_complete_tval_w),
        .pipeline1_complete_valid_i(pipeline1_complete_valid_w),
        .pipeline1_complete_tag_i(pipeline1_complete_tag_w),
        .pipeline1_complete_data_i(pipeline1_complete_data_w),
        .pipeline1_complete_exception_i(pipeline1_complete_exception_w),
        .pipeline1_complete_cause_i(pipeline1_complete_cause_w),
        .pipeline1_complete_tval_i(pipeline1_complete_tval_w),
        .mul_complete_valid_i(mul_complete_valid_w),
        .mul_complete_tag_i(mul_complete_tag_w),
        .mul_complete_data_i(mul_complete_data_w),
        .lsu_trace_valid_i(lsu_trace_valid_w),
        .lsu_trace_tag_i(lsu_trace_tag_w),
        .lsu_trace_addr_i(lsu_trace_addr_w)
    );
    edrv32_cpu2_commit #(
        .ISSUE_WIDTH(ISSUE_WIDTH),
        .FPU_FORMAT(FPU_FORMAT)
    ) u_commit (
        .next_pc_i(commit_next_pc_w),
        .clk_i(clk_i),
        .rst_n_i(rst_commit_cache_n_w),
        .head0_tag_i(head0_tag_w),
        .head0_pc_i(head0_pc_w),
        .head0_kind_i(head0_kind_w),
        .head0_trace_instr_i(head0_trace_instr_w),
        .head0_rd_i(head0_rd_w),
        .head0_dest_i(head0_dest_w),
        .head0_store_i(head0_store_w),
        .head0_divide_i(head0_divide_w),
        .head0_double_beat_i(head0_double_beat_w),
        .head0_valid_i(head0_valid_w),
        .head0_done_i(head0_done_w),
        .head0_data_i(head0_data_w),
        .head0_flags_i(head0_flags_w),
        .head0_exception_i(head0_exception_w),
        .head0_cause_i(head0_cause_w),
        .head0_tval_i(head0_tval_w),
        .head0_device_i(head0_device_w),
        .head0_mem_addr_i(head0_mem_addr_w),
        .head0_mem_data_i(head0_mem_data_w),
        .head0_mem_mask_i(head0_mem_mask_w),
        .wb0_tag_o(wb0_tag_w),
        .wb0_valid_copy_o(wb0_valid_copy_w),
        .wb0_rd_copy_o(wb0_rd_copy_w),
        .wb0_valid_o(wb0_valid_w),
        .wb0_rd_o(wb0_rd_w),
        .wb0_data_o(wb0_data_w),
        .head1_tag_i(head1_tag_w),
        .head1_pc_i(head1_pc_w),
        .head1_kind_i(head1_kind_w),
        .head1_trace_instr_i(head1_trace_instr_w),
        .head1_rd_i(head1_rd_w),
        .head1_dest_i(head1_dest_w),
        .head1_store_i(head1_store_w),
        .head1_divide_i(head1_divide_w),
        .head1_double_beat_i(head1_double_beat_w),
        .head1_valid_i(head1_valid_w),
        .head1_done_i(head1_done_w),
        .head1_data_i(head1_data_w),
        .head1_flags_i(head1_flags_w),
        .head1_exception_i(head1_exception_w),
        .head1_cause_i(head1_cause_w),
        .head1_tval_i(head1_tval_w),
        .head1_device_i(head1_device_w),
        .head1_mem_addr_i(head1_mem_addr_w),
        .head1_mem_data_i(head1_mem_data_w),
        .head1_mem_mask_i(head1_mem_mask_w),
        .wb1_tag_o(wb1_tag_w),
        .wb1_valid_copy_o(wb1_valid_copy_w),
        .wb1_rd_copy_o(wb1_rd_copy_w),
        .wb1_valid_o(wb1_valid_w),
        .wb1_rd_o(wb1_rd_w),
        .wb1_data_o(wb1_data_w),
        .age_head_i(age_head_w),
        .cancel_valid_i(cancel_valid_w),
        .cancel_tag_i(cancel_tag_w),
        .branch_redirect_valid_i(branch_redirect_valid_w),
        .branch_redirect_tag_i(branch_redirect_tag_w),
        .commit_store_count_o(commit_store_count_w),
        .retire_count_o(retire_count_w),
        .fp_wb_tag_o(fp_wb_tag_w),
        .fp_wb_valid_o(fp_wb_valid_w),
        .fp_wb_rd_o(fp_wb_rd_w),
        .fp_wb_data_o(fp_wb_data_w),
        .commit_lsu_valid_o(commit_lsu_valid_w),
        .commit_lsu_ready_i(commit_lsu_ready_w),
        .commit_lsu_tag_o(commit_lsu_tag_w),
        .commit_lsu_done_valid_i(commit_lsu_done_valid_w),
        .commit_lsu_done_ready_o(commit_lsu_done_ready_w),
        .commit_lsu_done_tag_i(commit_lsu_done_tag_w),
        .csr_commit_valid_o(csr_commit_valid_w),
        .fp_commit_flags_valid_o(fp_commit_flags_valid_w),
        .fp_commit_flags_o(fp_commit_flags_w),
        .fp_commit_write_o(fp_commit_write_w),
        .irq_pending_i(irq_pending_w),
        .irq_cause_i(irq_cause_w),
        .irq_wake_i(irq_wake_w),
        .trap_target_i(trap_target_w),
        .csr_mepc_i(csr_mepc_w),
        .mret_valid_o(mret_valid_w),
        .trap_valid_o(trap_valid_w),
        .trap_pc_o(trap_pc_w),
        .trap_cause_o(trap_cause_w),
        .trap_tval_o(trap_tval_w),
        .commit_cancel_valid_o(commit_cancel_valid_w),
        .commit_cancel_tag_o(commit_cancel_tag_w),
        .commit_redirect_valid_o(commit_redirect_valid_w),
        .commit_redirect_pc_o(commit_redirect_pc_w),
        .fetch_stop_o(fetch_stop_w),
        .dc_fence_valid_o(dc_fence_valid_w),
        .dc_fence_ready_i(dc_fence_ready_w),
        .dc_fence_clean_all_o(dc_fence_clean_all_w),
        .dc_fence_done_i(dc_fence_done_w),
        .ic_inv_valid_o(ic_inv_valid_w),
        .ic_inv_ready_i(ic_inv_ready_w),
        .ic_inv_done_i(ic_inv_done_w),
        .counter_retire_count_o(counter_retire_count_w),
        .hpm_branch_count_o(hpm_branch_count_w),
        .trace_valid_o(trace_valid_w[1*ISSUE_WIDTH-1:0]),
        .trace_pc_o(trace_pc_w[32*ISSUE_WIDTH-1:0]),
        .trace_instr_o(trace_instr_w[32*ISSUE_WIDTH-1:0]),
        .trace_rd_o(trace_rd_w[5*ISSUE_WIDTH-1:0]),
        .trace_rd_domain_o(trace_rd_domain_w[2*ISSUE_WIDTH-1:0]),
        .trace_rd_data_o(trace_rd_data_w[64*ISSUE_WIDTH-1:0]),
        .trace_flags_o(trace_flags_w[5*ISSUE_WIDTH-1:0]),
        .trace_mem_valid_o(trace_mem_valid_w[1*ISSUE_WIDTH-1:0]),
        .trace_mem_store_o(trace_mem_store_w[1*ISSUE_WIDTH-1:0]),
        .trace_mem_addr_o(trace_mem_addr_w[32*ISSUE_WIDTH-1:0]),
        .trace_mem_data_o(trace_mem_data_w[64*ISSUE_WIDTH-1:0]),
        .trace_mem_mask_o(trace_mem_mask_w[8*ISSUE_WIDTH-1:0]),
        .trace_trap_o(trace_trap_w),
        .trace_cause_o(trace_cause_w),
        .trace_trap_pc_o(trace_trap_pc_w),
        .trace_tval_o(trace_tval_w),
        .commit_mem_wait_o(commit_mem_wait_w),
        .commit_div_wait_o(commit_div_wait_w),
        .commit_device_wait_o(commit_device_wait_w)
    );
    edrv32_cpu2_csr #(
        .ISSUE_WIDTH(ISSUE_WIDTH),
        .FPU_FORMAT(FPU_FORMAT)
    ) u_csr (
        .clk_i(clk_i),
        .rst_n_i(rst_commit_cache_n_w),
        .csr_req_valid_i(csr_req_valid_w),
        .csr_req_ready_o(csr_req_ready_w),
        .csr_req_tag_i(csr_req_tag_w),
        .csr_req_instr_i(csr_req_instr_w),
        .csr_req_src_i(csr_req_src_w),
        .csr_commit_valid_i(csr_commit_valid_w),
        .csr_complete_valid_o(csr_complete_valid_w),
        .csr_complete_tag_o(csr_complete_tag_w),
        .csr_complete_data_o(csr_complete_data_w),
        .csr_complete_flags_o(csr_complete_flags_w),
        .csr_complete_exception_o(csr_complete_exception_w),
        .csr_complete_cause_o(csr_complete_cause_w),
        .csr_complete_tval_o(csr_complete_tval_w),
        .age_head_i(age_head_w),
        .cancel_valid_i(cancel_valid_w),
        .cancel_tag_i(cancel_tag_w),
        .fp_commit_flags_valid_i(fp_commit_flags_valid_w),
        .fp_commit_flags_i(fp_commit_flags_w),
        .fp_commit_write_i(fp_commit_write_w),
        .csr_frm_o(csr_frm_w),
        .csr_fs_o(csr_fs_w),
        .irq_meip_i(irq_meip_i),
        .irq_msip_i(irq_msip_i),
        .irq_mtip_i(irq_mtip_i),
        .mtime_i(mtime_i),
        .irq_pending_o(irq_pending_w),
        .irq_cause_o(irq_cause_w),
        .trap_target_o(trap_target_w),
        .mret_valid_i(mret_valid_w),
        .csr_mepc_o(csr_mepc_w),
        .irq_wake_o(irq_wake_w),
        .trap_valid_i(trap_valid_w),
        .trap_pc_i(trap_pc_w),
        .trap_cause_i(trap_cause_w),
        .trap_tval_i(trap_tval_w),
        .counter_retire_count_i(counter_retire_count_w),
        .hpm_event_i(hpm_event_w),
        .hpm_branch_count_i(hpm_branch_count_w),
        .trace_csr_valid_o(trace_csr_valid_w[1*ISSUE_WIDTH-1:0]),
        .trace_csr_addr_o(trace_csr_addr_w[12*ISSUE_WIDTH-1:0]),
        .trace_csr_data_o(trace_csr_data_w[32*ISSUE_WIDTH-1:0]),
        .trace_fflags_o(trace_fflags_w),
        .trace_frm_o(trace_frm_w),
        .trace_fs_o(trace_fs_w)
    );
    edrv32_cpu2_lsu #(
        .ISSUE_WIDTH(ISSUE_WIDTH),
        .FPU_FORMAT(FPU_FORMAT)
    ) u_lsu (
        .hpm_load0_valid_o(hpm_load0_valid_w),
        .hpm_load0_tag_o(hpm_load0_tag_w),
        .hpm_load1_valid_o(hpm_load1_valid_w),
        .hpm_load1_tag_o(hpm_load1_tag_w),
        .hpm_load2_valid_o(hpm_load2_valid_w),
        .hpm_load2_tag_o(hpm_load2_tag_w),
        .clk_i(clk_i),
        .rst_n_i(rst_execute_n_w),
        .lsu_id_valid_i(lsu_id_valid_w),
        .lsu_id_tag_i(lsu_id_tag_w),
        .lsu_id_instr_i(lsu_id_instr_w),
        .lsu_id_early_i(lsu_id_early_w),
        .lsu_id_credit_o(lsu_id_credit_w),
        .lsu_ex_valid_i(lsu_ex_valid_w),
        .lsu_ex_tag_i(execute0_tag_w),
        .lsu_ex_addr_i(ex0_addr_w),
        .lsu_ex_store_data_i(ex0_src2_w),
        .mem0_valid_i(mem0_valid_w),
        .mem0_tag_i(mem0_tag_w),
        .lsu_mem_valid_o(lsu_mem_valid_w),
        .lsu_mem_data_o(lsu_mem_data_w),
        .lsu_mem_exception_o(lsu_mem_exception_w),
        .lsu_mem_cause_o(lsu_mem_cause_w),
        .lsu_mem_tval_o(lsu_mem_tval_w),
        .early_req_valid_i(early_req_valid_w),
        .early_req_addr_i(early_req_addr_w),
        .early_req_tag_i(early_req_tag_w),
        .early_resp_valid_o(early_resp_valid_w),
        .early_resp_tag_o(early_resp_tag_w),
        .early_resp_hit_o(early_resp_hit_w),
        .early_resp_data_o(early_resp_data_w),
        .lsu_async_complete_valid_o(lsu_async_complete_valid_w),
        .lsu_async_complete_ready_i(lsu_async_complete_ready_w),
        .lsu_async_complete_tag_o(lsu_async_complete_tag_w),
        .lsu_async_complete_data_o(lsu_async_complete_data_w),
        .lsu_async_complete_exception_o(lsu_async_complete_exception_w),
        .lsu_async_complete_cause_o(lsu_async_complete_cause_w),
        .lsu_async_complete_tval_o(lsu_async_complete_tval_w),
        .lsu_async_complete_device_o(lsu_async_complete_device_w),
        .lsu_trace_valid_o(lsu_trace_valid_w),
        .lsu_trace_tag_o(lsu_trace_tag_w),
        .lsu_trace_addr_o(lsu_trace_addr_w),
        .commit_store_count_i(commit_store_count_w),
        .lsu_store_drained_o(lsu_store_drained_w),
        .commit_lsu_valid_i(commit_lsu_valid_w),
        .commit_lsu_ready_o(commit_lsu_ready_w),
        .commit_lsu_tag_i(commit_lsu_tag_w),
        .commit_lsu_done_valid_o(commit_lsu_done_valid_w),
        .commit_lsu_done_ready_i(commit_lsu_done_ready_w),
        .commit_lsu_done_tag_o(commit_lsu_done_tag_w),
        .early_read_busy_o(lsu_early_read_busy_w),
        .early_read_bank_o(lsu_early_read_bank_w),
        .dc_req_valid_o(dc_req_valid_w),
        .dc_req_ready_i(dc_req_ready_w),
        .dc_req_tag_o(dc_req_tag_w),
        .dc_req_beat_o(dc_req_beat_w),
        .dc_req_addr_o(dc_req_addr_w),
        .dc_req_store_o(dc_req_store_w),
        .dc_req_size_o(dc_req_size_w),
        .dc_req_data_o(dc_req_data_w),
        .dc_req_mask_o(dc_req_mask_w),
        .dc_req_early_o(dc_req_early_w),
        .dc_resp_valid_i(dc_resp_valid_w),
        .dc_resp_ready_o(dc_resp_ready_w),
        .dc_resp_tag_i(dc_resp_tag_w),
        .dc_resp_beat_i(dc_resp_beat_w),
        .dc_resp_way_hit_i(dc_resp_way_hit_w),
        .dc_resp_way0_data_i(dc_resp_way0_data_w),
        .dc_resp_way1_data_i(dc_resp_way1_data_w),
        .dc_resp_error_i(dc_resp_error_w),
        .dc_resp_device_i(dc_resp_device_w),
        .dc_commit_valid_o(dc_commit_valid_w),
        .dc_commit_ready_i(dc_commit_ready_w),
        .dc_commit_tag_o(dc_commit_tag_w),
        .dc_commit_beat_o(dc_commit_beat_w),
        .dc_commit_data_o(dc_commit_data_w),
        .dc_commit_mask_o(dc_commit_mask_w),
        .dc_done_valid_i(dc_done_valid_w),
        .dc_done_ready_o(dc_done_ready_w),
        .dc_done_tag_i(dc_done_tag_w),
        .dc_done_beat_i(dc_done_beat_w),
        .dc_done_error_i(dc_done_error_w),
        .dc_done_data_i(dc_done_data_w),
        .dc_early_valid_o(dc_early_valid_w),
        .dc_early_addr_o(dc_early_addr_w),
        .dc_early_tag_o(dc_early_tag_w),
        .dc_early_resp_valid_i(dc_early_resp_valid_w),
        .dc_early_resp_tag_i(dc_early_resp_tag_w),
        .dc_early_hit_i(dc_early_hit_w),
        .dc_early_way0_data_i(dc_early_way0_data_w),
        .dc_early_way1_data_i(dc_early_way1_data_w),
        .age_head_i(age_head_w),
        .cancel_valid_i(cancel_valid_w),
        .cancel_tag_i(cancel_tag_w),
        .dc_cancel_valid_o(dc_cancel_valid_w),
        .dc_cancel_tag_o(dc_cancel_tag_w),
        .dc_age_head_o(dc_age_head_w)
    );
    edrv32_cpu2_icache #(
        .ISSUE_WIDTH(ISSUE_WIDTH)
    ) u_icache (
        .clk_i(clk_i),
        .rst_n_i(rst_frontend_n_w),
        .ic_req_valid_i(ic_req_valid_w),
        .ic_req_ready_o(ic_req_ready_w),
        .ic_req_addr_i(ic_req_addr_w),
        .ic_resp_valid_o(ic_resp_valid_w),
        .ic_resp_ready_i(ic_resp_ready_w),
        .ic_resp_bank0_way0_instr_o(ic_resp_bank0_way0_instr_w),
        .ic_resp_bank0_way1_instr_o(ic_resp_bank0_way1_instr_w),
        .ic_resp_bank1_way0_instr_o(ic_resp_bank1_way0_instr_w),
        .ic_resp_bank1_way1_instr_o(ic_resp_bank1_way1_instr_w),
        .ic_resp_bank0_way_hit_o(ic_resp_bank0_way_hit_w),
        .ic_resp_bank0_error_o(ic_resp_bank0_error_w),
        .ic_resp_bank1_way_hit_o(ic_resp_bank1_way_hit_w),
        .ic_resp_bank1_error_o(ic_resp_bank1_error_w),
        .axi_arid_o(ic_axi_arid_o),
        .axi_araddr_o(ic_axi_araddr_o),
        .axi_arlen_o(ic_axi_arlen_o),
        .axi_arsize_o(ic_axi_arsize_o),
        .axi_arburst_o(ic_axi_arburst_o),
        .axi_arvalid_o(ic_axi_arvalid_o),
        .axi_arready_i(ic_axi_arready_i),
        .axi_rid_i(ic_axi_rid_i),
        .axi_rdata_i(ic_axi_rdata_i),
        .axi_rresp_i(ic_axi_rresp_i),
        .axi_rlast_i(ic_axi_rlast_i),
        .axi_rvalid_i(ic_axi_rvalid_i),
        .axi_rready_o(ic_axi_rready_o),
        .ic_cancel_i(ic_cancel_w),
        .ic_inv_valid_i(ic_inv_valid_w),
        .ic_inv_ready_o(ic_inv_ready_w),
        .ic_inv_done_o(ic_inv_done_w),
        .ic_miss_event_o(ic_miss_event_w),
        .debug_miss_o(icache_debug_miss_w)
    );
    edrv32_cpu2_dcache #(
        .ISSUE_WIDTH(ISSUE_WIDTH),
        .FPU_FORMAT(FPU_FORMAT)
    ) u_dcache (
        .clk_i(clk_i),
        .rst_n_i(rst_commit_cache_n_w),
        .early_read_busy_i(lsu_early_read_busy_w),
        .early_read_bank_i(lsu_early_read_bank_w),
        .early_read_busy_o(dc_early_read_busy_w),
        .early_read_bank_o(dc_early_read_bank_w),
        .dc_req_valid_i(dc_req_valid_w),
        .dc_req_ready_o(dc_req_ready_w),
        .dc_req_tag_i(dc_req_tag_w),
        .dc_req_beat_i(dc_req_beat_w),
        .dc_req_addr_i(dc_req_addr_w),
        .dc_req_store_i(dc_req_store_w),
        .dc_req_size_i(dc_req_size_w),
        .dc_req_data_i(dc_req_data_w),
        .dc_req_mask_i(dc_req_mask_w),
        .dc_req_early_i(dc_req_early_w),
        .dc_resp_valid_o(dc_resp_valid_w),
        .dc_resp_ready_i(dc_resp_ready_w),
        .dc_resp_tag_o(dc_resp_tag_w),
        .dc_resp_beat_o(dc_resp_beat_w),
        .dc_resp_way_hit_o(dc_resp_way_hit_w),
        .dc_resp_way0_data_o(dc_resp_way0_data_w),
        .dc_resp_way1_data_o(dc_resp_way1_data_w),
        .dc_resp_error_o(dc_resp_error_w),
        .dc_resp_device_o(dc_resp_device_w),
        .dc_commit_valid_i(dc_commit_valid_w),
        .dc_commit_ready_o(dc_commit_ready_w),
        .dc_commit_tag_i(dc_commit_tag_w),
        .dc_commit_beat_i(dc_commit_beat_w),
        .dc_commit_data_i(dc_commit_data_w),
        .dc_commit_mask_i(dc_commit_mask_w),
        .dc_done_valid_o(dc_done_valid_w),
        .dc_done_ready_i(dc_done_ready_w),
        .dc_done_tag_o(dc_done_tag_w),
        .dc_done_beat_o(dc_done_beat_w),
        .dc_done_error_o(dc_done_error_w),
        .dc_done_data_o(dc_done_data_w),
        .dc_early_valid_i(dc_early_valid_w),
        .dc_early_addr_i(dc_early_addr_w),
        .dc_early_tag_i(dc_early_tag_w),
        .dc_early_resp_valid_o(dc_early_resp_valid_w),
        .dc_early_resp_tag_o(dc_early_resp_tag_w),
        .dc_early_hit_o(dc_early_hit_w),
        .dc_early_way0_data_o(dc_early_way0_data_w),
        .dc_early_way1_data_o(dc_early_way1_data_w),
        .axi_arid_o(dc_axi_arid_o),
        .axi_araddr_o(dc_axi_araddr_o),
        .axi_arlen_o(dc_axi_arlen_o),
        .axi_arsize_o(dc_axi_arsize_o),
        .axi_arburst_o(dc_axi_arburst_o),
        .axi_arvalid_o(dc_axi_arvalid_o),
        .axi_arready_i(dc_axi_arready_i),
        .axi_rid_i(dc_axi_rid_i),
        .axi_rdata_i(dc_axi_rdata_i),
        .axi_rresp_i(dc_axi_rresp_i),
        .axi_rlast_i(dc_axi_rlast_i),
        .axi_rvalid_i(dc_axi_rvalid_i),
        .axi_rready_o(dc_axi_rready_o),
        .axi_awid_o(dc_axi_awid_o),
        .axi_awaddr_o(dc_axi_awaddr_o),
        .axi_awlen_o(dc_axi_awlen_o),
        .axi_awsize_o(dc_axi_awsize_o),
        .axi_awburst_o(dc_axi_awburst_o),
        .axi_awvalid_o(dc_axi_awvalid_o),
        .axi_awready_i(dc_axi_awready_i),
        .axi_wdata_o(dc_axi_wdata_o),
        .axi_wstrb_o(dc_axi_wstrb_o),
        .axi_wlast_o(dc_axi_wlast_o),
        .axi_wvalid_o(dc_axi_wvalid_o),
        .axi_wready_i(dc_axi_wready_i),
        .axi_bid_i(dc_axi_bid_i),
        .axi_bresp_i(dc_axi_bresp_i),
        .axi_bvalid_i(dc_axi_bvalid_i),
        .axi_bready_o(dc_axi_bready_o),
        .dc_cancel_valid_i(dc_cancel_valid_w),
        .dc_cancel_tag_i(dc_cancel_tag_w),
        .dc_age_head_i(dc_age_head_w),
        .lsu_store_drained_i(lsu_store_drained_w),
        .dc_fence_valid_i(dc_fence_valid_w),
        .dc_fence_ready_o(dc_fence_ready_w),
        .dc_fence_clean_all_i(dc_fence_clean_all_w),
        .dc_fence_done_o(dc_fence_done_w),
        .maint_req_valid_i(maint_req_valid_w),
        .maint_req_ready_o(maint_req_ready_w),
        .maint_cmd_i(maint_cmd_w),
        .maint_addr_i(maint_addr_w),
        .maint_size_i(maint_size_w),
        .maint_busy_o(maint_busy_w),
        .wb_err_o(wb_err_w),
        .wb_err_addr_o(wb_err_addr_w),
        .dc_wb_event_o(dc_wb_event_w),
        .dc_miss_event_o(dc_miss_event_w),
        .trace_mem_effect_valid_o(trace_mem_effect_valid_w),
        .trace_mem_effect_tag_o(trace_mem_effect_tag_w),
        .trace_mem_effect_addr_o(trace_mem_effect_addr_w),
        .trace_mem_effect_data_o(trace_mem_effect_data_w),
        .trace_mem_effect_mask_o(trace_mem_effect_mask_w),
        .debug_miss_o(dcache_debug_miss_w)
    );
    edrv32_cpu2_cache_ctrl u_cache_ctrl (
        .clk_i(clk_i),
        .rst_n_i(rst_commit_cache_n_w),
        .apb_paddr_i(apb_paddr_i),
        .apb_psel_i(apb_psel_i),
        .apb_penable_i(apb_penable_i),
        .apb_pwrite_i(apb_pwrite_i),
        .apb_pwdata_i(apb_pwdata_i),
        .apb_pstrb_i(apb_pstrb_i),
        .apb_pready_o(apb_pready_o),
        .apb_prdata_o(apb_prdata_o),
        .apb_pslverr_o(apb_pslverr_o),
        .maint_req_valid_o(maint_req_valid_w),
        .maint_req_ready_i(maint_req_ready_w),
        .maint_cmd_o(maint_cmd_w),
        .maint_addr_o(maint_addr_w),
        .maint_size_o(maint_size_w),
        .maint_busy_i(maint_busy_w),
        .wb_err_i(wb_err_w),
        .wb_err_addr_i(wb_err_addr_w),
        .cache_irq_o(cache_irq_o)
    );
    wire unused_configuration_w = ^{ib_count_w,
        frontend_active_w,
        oldest_pc_w,
        snapshot_retire_group_count_w,
        snapshot_cancel_valid_w,
        snapshot_cancel_all_w,
        snapshot_cancel_gid_w,
        snapshot_cancel_keep_group_w,
        branch_redirect_sid_w,
        snapshot_ex_sid_w,
        snapshot_mem_sid_w,
        ib_head0_group_last_w,
        ib_head1_group_last_w,
        ib_head0_predict_token_w,
        ib_head0_predict_index0_w,
        ib_head0_predict_index1_w,
        ib_head0_predict_index2_w,
        ib_head0_predict_index3_w,
        ib_head0_predict_base_index_w,
        ib_head1_predict_token_w,
        ib_head1_predict_index0_w,
        ib_head1_predict_index1_w,
        ib_head1_predict_index2_w,
        ib_head1_predict_index3_w,
        ib_head1_predict_base_index_w,
        rst_frontend_n_w,
        frontend_flush_w,
        redirect_valid_w,
        redirect_pc_w,
        branch_redirect_valid_w,
        branch_redirect_tag_w,
        branch_redirect_pc_w,
        commit_redirect_valid_w,
        commit_redirect_pc_w,
        fetch_stop_w,
        branch_redirect_ras_pop_w,
        branch_redirect_ras_push_w,
        branch_redirect_link_w,
        ib_remove_count_w,
        ib_credit_w,
        lvt_w,
        wb0_valid_w,
        wb0_rd_w,
        wb1_valid_w,
        wb1_rd_w,
        wb0_valid_copy_w,
        wb0_rd_copy_w,
        wb1_valid_copy_w,
        wb1_rd_copy_w,
        ib_head0_valid_w,
        ib_head1_valid_w,
        ib_head0_pc_w,
        ib_head0_instr_w,
        ib_head0_error_w,
        ib_head0_candidates_w,
        ib_head0_predict_taken_w,
        ib_head0_predict_target_w,
        ib_head0_sid_w,
        ib_head1_pc_w,
        ib_head1_instr_w,
        ib_head1_error_w,
        ib_head1_candidates_w,
        ib_head1_predict_taken_w,
        ib_head1_predict_target_w,
        ib_head1_sid_w,
        ic_req_valid_w,
        ic_req_ready_w,
        ic_req_addr_w,
        ic_resp_valid_w,
        ic_resp_ready_w,
        ic_cancel_w,
        f2_redirect_valid_w,
        f2_redirect_pc_w,
        f2_redirect_target_w,
        f2_redirect_cause_w,
        ic_resp_bank0_way0_instr_w,
        ic_resp_bank0_way1_instr_w,
        ic_resp_bank1_way0_instr_w,
        ic_resp_bank1_way1_instr_w,
        ic_resp_bank0_way_hit_w,
        ic_resp_bank0_error_w,
        ic_resp_bank1_way_hit_w,
        ic_resp_bank1_error_w,
        predict_read0_valid_w,
        predict_read0_tag_w,
        predict_read0_index0_w,
        predict_read0_index1_w,
        predict_read0_index2_w,
        predict_read0_index3_w,
        predict_read0_tag0_w,
        predict_read0_tag1_w,
        predict_read0_tag2_w,
        predict_read0_tag3_w,
        predict_read0_base_index_w,
        predict_read1_valid_w,
        predict_read1_tag_w,
        predict_read1_index0_w,
        predict_read1_index1_w,
        predict_read1_index2_w,
        predict_read1_index3_w,
        predict_read1_tag0_w,
        predict_read1_tag1_w,
        predict_read1_tag2_w,
        predict_read1_tag3_w,
        predict_read1_base_index_w,
        ex_predict_train_valid_w,
        ex_predict_train_tag_w,
        ex_predict_train_pc_w,
        ex_predict_train_taken_w,
        ex_predict_train_target_w,
        ex_predict_train_type_w,
        ex_predict_train_prediction_w,
        mem_predict_train_valid_w,
        mem_predict_train_tag_w,
        mem_predict_train_pc_w,
        mem_predict_train_taken_w,
        mem_predict_train_target_w,
        mem_predict_train_type_w,
        mem_predict_train_prediction_w,
        age_head_w,
        cancel_valid_w,
        cancel_tag_w,
        rst_execute_n_w,
        backend_redirect_valid_w,
        pipeline_stall_w,
        csr_fs_w,
        csr_frm_w,
        allocate_credit_w,
        div_req_ready_w,
        lsu_id_credit_w,
        fp_req_ready_w,
        allocate_valid_w,
        allocate_count_w,
        early_req_valid_w,
        early_req_addr_w,
        early_req_tag_w,
        lsu_id_valid_w,
        lsu_id_tag_w,
        lsu_id_instr_w,
        lsu_id_early_w,
        issue_hpm_w,
        issue_pair_cause_w,
        issue_wait_w,
        allocate0_tag_w,
        allocate0_pc_w,
        allocate0_instr_w,
        allocate0_rd_w,
        allocate0_dest_w,
        allocate0_store_w,
        allocate0_divide_w,
        allocate0_double_beat_w,
        allocate0_sid_w,
        allocate0_group_last_w,
        execute0_valid_w,
        execute0_tag_w,
        execute0_pc_w,
        execute0_instr_w,
        execute0_class_w,
        execute0_imm_w,
        execute0_late_w,
        execute0_load_w,
        execute0_store_w,
        execute0_early_w,
        execute0_exception_w,
        execute0_cause_w,
        execute0_tval_w,
        execute0_predict_taken_w,
        execute0_sid_w,
        execute0_rm_w,
        id0_source1_data_w,
        execute0_source1_tag_w,
        execute0_source1_select_w,
        execute0_source1_mem_select_w,
        id0_source2_data_w,
        execute0_source2_tag_w,
        execute0_source2_select_w,
        execute0_source2_mem_select_w,
        mem0_valid_w,
        mem0_tag_w,
        mem0_class_w,
        mem0_load_w,
        mem0_memory_w,
        mem0_late_w,
        wb0_tag_w,
        wb0_data_w,
        allocate1_tag_w,
        allocate1_pc_w,
        allocate1_instr_w,
        allocate1_rd_w,
        allocate1_dest_w,
        allocate1_store_w,
        allocate1_divide_w,
        allocate1_double_beat_w,
        allocate1_sid_w,
        allocate1_group_last_w,
        execute1_valid_w,
        execute1_tag_w,
        execute1_pc_w,
        execute1_instr_w,
        execute1_class_w,
        execute1_imm_w,
        execute1_late_w,
        execute1_load_w,
        execute1_store_w,
        execute1_early_w,
        execute1_exception_w,
        execute1_cause_w,
        execute1_tval_w,
        execute1_predict_taken_w,
        execute1_sid_w,
        execute1_rm_w,
        id1_source1_data_w,
        execute1_source1_tag_w,
        execute1_source1_select_w,
        execute1_source1_mem_select_w,
        id1_source2_data_w,
        execute1_source2_tag_w,
        execute1_source2_select_w,
        execute1_source2_mem_select_w,
        mem1_valid_w,
        mem1_tag_w,
        mem1_class_w,
        mem1_load_w,
        mem1_memory_w,
        mem1_late_w,
        wb1_tag_w,
        wb1_data_w,
        mul_due_valid_w,
        mul_due_tag_w,
        fp_wb_valid_w,
        fp_wb_tag_w,
        fp_wb_rd_w,
        id0_source3_data_w,
        execute0_source3_tag_w,
        execute0_source3_select_w,
        id_rs0_w,
        id_owner0_w,
        id_data0_w,
        id_rs1_w,
        id_owner1_w,
        id_data1_w,
        id_rs2_w,
        id_owner2_w,
        id_data2_w,
        id_rs3_w,
        id_owner3_w,
        id_data3_w,
        fp_read0_addr_w,
        fp_read0_data_w,
        fp_read1_addr_w,
        fp_read1_data_w,
        fp_read2_addr_w,
        fp_read2_data_w,
        source0_valid_w,
        source0_domain_w,
        source0_tag_w,
        source0_ready_w,
        source0_data_w,
        source1_valid_w,
        source1_domain_w,
        source1_tag_w,
        source1_ready_w,
        source1_data_w,
        source2_valid_w,
        source2_domain_w,
        source2_tag_w,
        source2_ready_w,
        source2_data_w,
        source3_valid_w,
        source3_domain_w,
        source3_tag_w,
        source3_ready_w,
        source3_data_w,
        source4_valid_w,
        source4_domain_w,
        source4_tag_w,
        source4_ready_w,
        source4_data_w,
        early_resp_valid_w,
        early_resp_hit_w,
        early_resp_data_w,
        mul_forward_valid_w,
        mul_forward_data_w,
        async_forward_valid_w,
        async_forward_tag_w,
        async_forward_data_w,
        ex_branch_target_w,
        ex_branch_link_w,
        ex_branch_exception_w,
        mem_branch_exception_w,
        lsu_mem_valid_w,
        lsu_mem_data_w,
        lsu_mem_exception_w,
        lsu_mem_cause_w,
        lsu_mem_tval_w,
        csr_complete_valid_w,
        csr_complete_data_w,
        csr_complete_exception_w,
        csr_complete_cause_w,
        csr_complete_tval_w,
        ex0_fire_w,
        ex0_src1_w,
        ex0_src2_w,
        ex0_addr_w,
        ex0_compare_w,
        mem0_branch_ready_w,
        mem0_src1_w,
        mem0_src2_w,
        mem0_branch_target_w,
        mem0_compare_w,
        exmem0_forward_valid_w,
        exmem0_forward_data_w,
        memwb0_forward_valid_w,
        memwb0_forward_tag_w,
        memwb0_forward_data_w,
        pipeline0_complete_valid_w,
        pipeline0_complete_tag_w,
        pipeline0_complete_data_w,
        pipeline0_complete_exception_w,
        pipeline0_complete_cause_w,
        pipeline0_complete_tval_w,
        ex1_fire_w,
        ex1_src1_w,
        ex1_src2_w,
        ex1_addr_w,
        ex1_compare_w,
        mem1_branch_ready_w,
        mem1_src1_w,
        mem1_src2_w,
        mem1_branch_target_w,
        mem1_compare_w,
        exmem1_forward_valid_w,
        exmem1_forward_data_w,
        memwb1_forward_valid_w,
        memwb1_forward_tag_w,
        memwb1_forward_data_w,
        pipeline1_complete_valid_w,
        pipeline1_complete_tag_w,
        pipeline1_complete_data_w,
        pipeline1_complete_exception_w,
        pipeline1_complete_cause_w,
        pipeline1_complete_tval_w,
        ex0_src3_w,
        trace_branch_pc_w,
        trace_branch_stage_w,
        trace_branch_cause_w,
        branch_debug_mem_valid_w,
        mul_req_valid_w,
        mul_req_ready_w,
        mul_req_tag_w,
        mul_req_instr_w,
        mul_req_src1_w,
        mul_req_src2_w,
        mul_complete_valid_w,
        mul_complete_tag_w,
        mul_complete_data_w,
        mul_forward_tag_w,
        div_req_valid_w,
        div_req_tag_w,
        div_req_instr_w,
        div_req_src1_w,
        div_req_src2_w,
        div_complete_valid_w,
        div_complete_ready_w,
        div_complete_tag_w,
        div_complete_data_w,
        div_complete_flags_w,
        div_complete_exception_w,
        div_complete_cause_w,
        div_complete_tval_w,
        rst_commit_cache_n_w,
        lsu_async_complete_valid_w,
        lsu_async_complete_tag_w,
        lsu_async_complete_data_w,
        lsu_async_complete_ready_w,
        fp_resp_valid_w,
        fp_resp_tag_w,
        fp_resp_data_w,
        fp_resp_ready_w,
        lsu_async_complete_exception_w,
        lsu_async_complete_cause_w,
        lsu_async_complete_tval_w,
        lsu_async_complete_device_w,
        fp_resp_flags_w,
        retire_count_w,
        commit_cancel_valid_w,
        commit_cancel_tag_w,
        head0_valid_w,
        head0_done_w,
        head0_tag_w,
        head0_pc_w,
        head0_trace_instr_w,
        head0_kind_w,
        head0_rd_w,
        head0_dest_w,
        head0_store_w,
        head0_divide_w,
        head0_double_beat_w,
        head0_data_w,
        head0_flags_w,
        head0_exception_w,
        head0_cause_w,
        head0_tval_w,
        head0_device_w,
        head0_mem_addr_w,
        head0_mem_data_w,
        head0_mem_mask_w,
        head1_valid_w,
        head1_done_w,
        head1_tag_w,
        head1_pc_w,
        head1_trace_instr_w,
        head1_kind_w,
        head1_rd_w,
        head1_dest_w,
        head1_store_w,
        head1_divide_w,
        head1_double_beat_w,
        head1_data_w,
        head1_flags_w,
        head1_exception_w,
        head1_cause_w,
        head1_tval_w,
        head1_device_w,
        head1_mem_addr_w,
        head1_mem_data_w,
        head1_mem_mask_w,
        lsu_trace_valid_w,
        lsu_trace_tag_w,
        lsu_trace_addr_w,
        commit_next_pc_w,
        commit_store_count_w,
        fp_wb_data_w,
        commit_lsu_valid_w,
        commit_lsu_ready_w,
        commit_lsu_tag_w,
        commit_lsu_done_valid_w,
        commit_lsu_done_ready_w,
        commit_lsu_done_tag_w,
        csr_commit_valid_w,
        fp_commit_flags_valid_w,
        fp_commit_flags_w,
        fp_commit_write_w,
        irq_pending_w,
        irq_cause_w,
        irq_wake_w,
        trap_target_w,
        csr_mepc_w,
        mret_valid_w,
        trap_valid_w,
        trap_pc_w,
        trap_cause_w,
        trap_tval_w,
        dc_fence_valid_w,
        dc_fence_ready_w,
        dc_fence_clean_all_w,
        dc_fence_done_w,
        ic_inv_valid_w,
        ic_inv_ready_w,
        ic_inv_done_w,
        counter_retire_count_w,
        hpm_branch_count_w,
        trace_valid_w,
        trace_pc_w,
        trace_instr_w,
        trace_rd_w,
        trace_rd_domain_w,
        trace_rd_data_w,
        trace_flags_w,
        trace_mem_valid_w,
        trace_mem_store_w,
        trace_mem_addr_w,
        trace_mem_data_w,
        trace_mem_mask_w,
        trace_trap_w,
        trace_cause_w,
        trace_trap_pc_w,
        trace_tval_w,
        commit_mem_wait_w,
        commit_div_wait_w,
        commit_device_wait_w,
        csr_req_valid_w,
        csr_req_ready_w,
        csr_req_tag_w,
        csr_req_instr_w,
        csr_req_src_w,
        csr_complete_tag_w,
        csr_complete_flags_w,
        hpm_event_w,
        trace_csr_valid_w,
        trace_csr_addr_w,
        trace_csr_data_w,
        trace_fflags_w,
        trace_frm_w,
        trace_fs_w,
        lsu_ex_valid_w,
        early_resp_tag_w,
        lsu_store_drained_w,
        dc_req_valid_w,
        dc_req_ready_w,
        dc_req_tag_w,
        dc_req_beat_w,
        dc_req_addr_w,
        dc_req_store_w,
        dc_req_size_w,
        dc_req_data_w,
        dc_req_mask_w,
        dc_req_early_w,
        dc_resp_valid_w,
        dc_resp_ready_w,
        dc_resp_tag_w,
        dc_resp_beat_w,
        dc_resp_way_hit_w,
        dc_resp_way0_data_w,
        dc_resp_way1_data_w,
        dc_resp_error_w,
        dc_resp_device_w,
        dc_commit_valid_w,
        dc_commit_ready_w,
        dc_commit_tag_w,
        dc_commit_beat_w,
        dc_commit_data_w,
        dc_commit_mask_w,
        dc_done_valid_w,
        dc_done_ready_w,
        dc_done_tag_w,
        dc_done_beat_w,
        dc_done_error_w,
        dc_done_data_w,
        dc_early_valid_w,
        dc_early_addr_w,
        dc_early_tag_w,
        dc_early_resp_valid_w,
        dc_early_resp_tag_w,
        dc_early_hit_w,
        dc_early_way0_data_w,
        dc_early_way1_data_w,
        dc_cancel_valid_w,
        dc_cancel_tag_w,
        dc_age_head_w,
        ic_miss_event_w,
        icache_debug_miss_w,
        maint_req_valid_w,
        maint_req_ready_w,
        maint_cmd_w,
        maint_addr_w,
        maint_size_w,
        maint_busy_w,
        wb_err_w,
        wb_err_addr_w,
        dc_wb_event_w,
        dc_miss_event_w,
        trace_mem_effect_valid_w,
        trace_mem_effect_tag_w,
        trace_mem_effect_addr_w,
        trace_mem_effect_data_w,
        trace_mem_effect_mask_w,
        dcache_debug_miss_w,
        mul_pick1_w,
        fp_req_valid_w,
        fp_req_tag_w,
        fp_req_instr_w,
        fp_req_src1_w,
        fp_req_src2_w,
        fp_req_src3_w,
        fp_req_int_src_w,
        fp_req_rm_w,
        alu_debug_mem_valid_w,
        fp_resp_int_dest_w,
        debug_ib_count_w,
        execute0_branch_w,
        execute1_branch_w,
        trace_redirect_valid_w,
        trace_redirect_tag_w,
        trace_redirect_pc_w,
        trace_redirect_target_w,
        trace_redirect_stage_w,
        trace_redirect_cause_w,
        trace_source0_valid_w,
        trace_source0_tag_w,
        trace_source0_domain_w,
        trace_source1_valid_w,
        trace_source1_tag_w,
        trace_source1_domain_w,
        trace_source2_valid_w,
        trace_source2_tag_w,
        trace_source2_domain_w,
        trace_source3_valid_w,
        trace_source3_tag_w,
        trace_source3_domain_w};
endmodule
