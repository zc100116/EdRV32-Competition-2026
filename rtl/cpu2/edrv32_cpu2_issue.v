// File: edrv32_cpu2_issue.v
// Spec: cpu-v2-spec 2.3/5.1-5.3; backend microarchitecture 6.1 (R1).
// Description: In-order ID pairing, register scoreboards and projected forwarding selections.
// Clock domain: clk_sys.
module edrv32_cpu2_issue #(
    parameter ISSUE_WIDTH = 2,
    parameter [31:0] FPU_FORMAT = "NONE"
) (
    input wire hpm_load0_valid_i,
    input wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] hpm_load0_tag_i,
    input wire hpm_load1_valid_i,
    input wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] hpm_load1_tag_i,
    input wire hpm_load2_valid_i,
    input wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] hpm_load2_tag_i,
    input wire hpm_div_run_valid_i,
    input wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] hpm_div_run_tag_i,
    input wire hpm_div_result_valid_i,
    input wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] hpm_div_result_tag_i,
    input wire clk_i,
    input wire rst_n_i,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] age_head_i,
    input wire cancel_valid_i,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] cancel_tag_i,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3):0] cancel_stale_count_i,
    input wire [1:0] retire_count_i,
    input wire redirect_valid_i,
    input wire pipeline_stall_i,
    input wire ex0_fire_i,
    input wire ex1_fire_i,
    input wire [2-1:0] csr_fs_i,
    input wire [3-1:0] csr_frm_i,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)+1-1:0] allocate_credit_i,
    input wire div_credit_i,
    input wire lsu_credit_i,
    input wire fp_credit_i,
    output wire allocate_valid_o,
    output wire [2-1:0] allocate_count_o,
    output wire [2-1:0] ib_remove_count_o,
    output wire early_req_valid_o,
    output wire [32-1:0] early_req_addr_o,
    output wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] early_req_tag_o,
    output wire lsu_id_valid_o,
    output wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] lsu_id_tag_o,
    output wire [32-1:0] lsu_id_instr_o,
    output wire lsu_id_early_o,
    output wire [8-1:0] issue_hpm_o,
    output wire [3-1:0] issue_pair_cause_o,
    output wire issue_wait_o,
    input wire ib_head0_valid_i,
    input wire [32-1:0] ib_head0_pc_i,
    input wire [32-1:0] ib_head0_instr_i,
    input wire [21:0] ib_head0_control_i,
    input wire ib_head0_error_i,
    input wire [5-1:0] ib_head0_candidates_i,
    input wire ib_head0_predict_taken_i,
    input wire [32-1:0] ib_head0_predict_target_i,
    input wire [6-1:0] ib_head0_sid_i,
    input wire ib_head0_group_last_i,
    output wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] allocate0_tag_o,
    output wire [32-1:0] allocate0_pc_o,
    output wire [32-1:0] allocate0_instr_o,
    output wire [5-1:0] allocate0_rd_o,
    output wire [2-1:0] allocate0_dest_o,
    output wire allocate0_store_o,
    output wire allocate0_divide_o,
    output wire allocate0_double_beat_o,
    output wire [6-1:0] allocate0_sid_o,
    output wire allocate0_group_last_o,
    output wire execute0_valid_o,
    output wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] execute0_tag_o,
    input wire [31:0] execute0_pc_i,
    output wire id0_valid_o,
    output wire id0_slot_o,
    output wire [31:0] id0_pc_o,
    output wire [31:0] id0_predict_target_o,
    output wire [32-1:0] execute0_instr_o,
    output wire [16:0] execute0_control_o,
    output wire [3-1:0] execute0_class_o,
    output wire [32-1:0] execute0_imm_o,
    output wire execute0_late_o,
    output wire execute0_load_o,
    output wire execute0_store_o,
    output wire execute0_early_o,
    output wire execute0_exception_o,
    output wire [4-1:0] execute0_cause_o,
    output wire [32-1:0] execute0_tval_o,
    output wire execute0_predict_taken_o,
    output wire [6-1:0] execute0_sid_o,
    output wire [3-1:0] execute0_rm_o,
    output wire [2*(FPU_FORMAT == "FD" ? 64 : 32)-1:0] id0_source1_data_o,
    output wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] execute0_source1_tag_o,
    output wire [6-1:0] execute0_source1_select_o,
    output wire [5-1:0] execute0_source1_mem_select_o,
    output wire [2*(FPU_FORMAT == "FD" ? 64 : 32)-1:0] id0_source2_data_o,
    output wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] execute0_source2_tag_o,
    output wire [6-1:0] execute0_source2_select_o,
    output wire [5-1:0] execute0_source2_mem_select_o,
    input wire mem0_valid_i,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] mem0_tag_i,
    input wire [3-1:0] mem0_class_i,
    input wire mem0_load_i,
    input wire mem0_memory_i,
    input wire mem0_late_i,
    input wire wb0_valid_i,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] wb0_tag_i,
    input wire [5-1:0] wb0_rd_i,
    input wire [32-1:0] wb0_data_i,
    input wire ib_head1_valid_i,
    input wire [32-1:0] ib_head1_pc_i,
    input wire [32-1:0] ib_head1_instr_i,
    input wire [21:0] ib_head1_control_i,
    input wire ib_head1_error_i,
    input wire [5-1:0] ib_head1_candidates_i,
    input wire ib_head1_predict_taken_i,
    input wire [32-1:0] ib_head1_predict_target_i,
    input wire [6-1:0] ib_head1_sid_i,
    input wire ib_head1_group_last_i,
    output wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] allocate1_tag_o,
    output wire [32-1:0] allocate1_pc_o,
    output wire [32-1:0] allocate1_instr_o,
    output wire [5-1:0] allocate1_rd_o,
    output wire [2-1:0] allocate1_dest_o,
    output wire allocate1_store_o,
    output wire allocate1_divide_o,
    output wire allocate1_double_beat_o,
    output wire [6-1:0] allocate1_sid_o,
    output wire allocate1_group_last_o,
    output wire execute1_valid_o,
    output wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] execute1_tag_o,
    input wire [31:0] execute1_pc_i,
    output wire id1_valid_o,
    output wire id1_slot_o,
    output wire [31:0] id1_pc_o,
    output wire [31:0] id1_predict_target_o,
    output wire [32-1:0] execute1_instr_o,
    output wire [16:0] execute1_control_o,
    output wire [3-1:0] execute1_class_o,
    output wire [32-1:0] execute1_imm_o,
    output wire execute1_late_o,
    output wire execute1_load_o,
    output wire execute1_store_o,
    output wire execute1_early_o,
    output wire execute1_exception_o,
    output wire [4-1:0] execute1_cause_o,
    output wire [32-1:0] execute1_tval_o,
    output wire execute1_predict_taken_o,
    output wire [6-1:0] execute1_sid_o,
    output wire [3-1:0] execute1_rm_o,
    output wire [2*(FPU_FORMAT == "FD" ? 64 : 32)-1:0] id1_source1_data_o,
    output wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] execute1_source1_tag_o,
    output wire [6-1:0] execute1_source1_select_o,
    output wire [5-1:0] execute1_source1_mem_select_o,
    output wire [2*(FPU_FORMAT == "FD" ? 64 : 32)-1:0] id1_source2_data_o,
    output wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] execute1_source2_tag_o,
    output wire [6-1:0] execute1_source2_select_o,
    output wire [5-1:0] execute1_source2_mem_select_o,
    input wire mem1_valid_i,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] mem1_tag_i,
    input wire [3-1:0] mem1_class_i,
    input wire mem1_load_i,
    input wire mem1_memory_i,
    input wire mem1_late_i,
    input wire wb1_valid_i,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] wb1_tag_i,
    input wire [5-1:0] wb1_rd_i,
    input wire [32-1:0] wb1_data_i,
    input wire mul_due_valid_i,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] mul_due_tag_i,
    input wire fp_wb_valid_i,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] fp_wb_tag_i,
    input wire [5-1:0] fp_wb_rd_i,
    output wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] id0_source3_data_o,
    output wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] execute0_source3_tag_o,
    output wire [6-1:0] execute0_source3_select_o,
    output wire [5-1:0] id_rs0_o,
    output wire id_owner0_o,
    input wire [32-1:0] id_data0_i,
    output wire [5-1:0] id_rs1_o,
    output wire id_owner1_o,
    input wire [32-1:0] id_data1_i,
    output wire [5-1:0] id_rs2_o,
    output wire id_owner2_o,
    input wire [32-1:0] id_data2_i,
    output wire [5-1:0] id_rs3_o,
    output wire id_owner3_o,
    input wire [32-1:0] id_data3_i,
    output wire [5-1:0] fp_read0_addr_o,
    input wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] fp_read0_data_i,
    output wire [5-1:0] fp_read1_addr_o,
    input wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] fp_read1_data_i,
    output wire [5-1:0] fp_read2_addr_o,
    input wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] fp_read2_data_i,
    output wire source0_valid_o,
    output wire source0_domain_o,
    output wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] source0_tag_o,
    input wire source0_ready_i,
    input wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] source0_data_i,
    output wire source1_valid_o,
    output wire source1_domain_o,
    output wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] source1_tag_o,
    input wire source1_ready_i,
    input wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] source1_data_i,
    output wire source2_valid_o,
    output wire source2_domain_o,
    output wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] source2_tag_o,
    input wire source2_ready_i,
    input wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] source2_data_i,
    output wire source3_valid_o,
    output wire source3_domain_o,
    output wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] source3_tag_o,
    input wire source3_ready_i,
    input wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] source3_data_i,
    output wire source4_valid_o,
    output wire source4_domain_o,
    output wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] source4_tag_o,
    input wire source4_ready_i,
    input wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] source4_data_i
);
    localparam T = ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3;
    localparam B = FPU_FORMAT == "FD" ? 64 : 32;
    localparam SID = 6;
    localparam N = 2**T;
    localparam [T:0] N_COUNT = N;
    reg [T-1:0] tail_r;
    reg serial_r;
    reg barrier_valid_r;
    reg [T:0] barrier_remaining_r;
    wire [T-1:0] cancel_age_w = cancel_tag_i-age_head_i;
    wire [T:0] retiring_w = {{(T-1){1'b0}}, retire_count_i};
    wire cancel_drained_w = cancel_stale_count_i <= retiring_w;
    wire clear_stale_w = (barrier_valid_r && barrier_remaining_r <= retiring_w) ||
        (cancel_valid_i && cancel_drained_w);
    wire fire_w;
    // Registered operation controls: result[5:0], A[10:6], immediate,
    // subtract, shift-left, arithmetic, unsigned-compare and late-immediate.
    function [16:0] alu_control;
        input [5:0] code_i;
        input [2:0] class_i;
        input rs2_used_i;
        input [2:0] imm_type_i;
        input memory_i;
        reg memory_op;
        reg register_op;
        reg immediate_op;
        reg zba;
        reg pc_op;
        reg upper_op;
        reg [2:0] operation;
        reg add_op;
        reg shift_op;
        reg compare_op;
        begin
            memory_op = memory_i;
            register_op = class_i == 0 && rs2_used_i;
            immediate_op = class_i == 0 && !rs2_used_i && imm_type_i != 3;
            zba = register_op && code_i[4];
            pc_op = imm_type_i == 3 && !code_i[3];
            upper_op = imm_type_i == 3 && code_i[3];
            operation = memory_op ? 3'd0 : code_i[2:0];
            add_op = memory_op || zba || operation == 0 || pc_op || upper_op;
            shift_op = !add_op && (operation == 1 || operation == 5);
            compare_op = !add_op && (operation == 2 || operation == 3);
            alu_control = 17'd0;
            alu_control[0] = add_op;
            alu_control[1] = shift_op;
            alu_control[2] = !add_op && !shift_op && !compare_op && operation == 4;
            alu_control[3] = !add_op && !shift_op && !compare_op && operation == 6;
            alu_control[4] = !add_op && !shift_op && !compare_op && operation == 7;
            alu_control[5] = compare_op;
            alu_control[6] = !zba && !pc_op && !upper_op;
            alu_control[7] = pc_op;
            alu_control[8] = zba && operation == 2;
            alu_control[9] = zba && operation == 4;
            alu_control[10] = zba && operation == 6;
            alu_control[11] = memory_op || immediate_op || pc_op || upper_op;
            alu_control[12] = (class_i == 1 && rs2_used_i) || (!memory_op && !zba &&
                !pc_op && !upper_op && (operation == 2 || operation == 3 ||
                (register_op && code_i[5] && operation == 0)));
            alu_control[13] = operation == 1;
            alu_control[14] = operation != 1 && code_i[5];
            alu_control[15] = operation[0];
            alu_control[16] = immediate_op;
        end
    endfunction
    wire pair_w;
    wire pair_fire_w;
    wire swap_w;
    wire [1:0] slot_fire_w = {pair_fire_w, fire_w};
    wire [T-1:0] slot_tag_w [0:1];
    assign slot_tag_w[0] = tail_r;
    assign slot_tag_w[1] = tail_r+1'b1;
    wire [3-1:0] d_class_w [0:1];
    wire [5-1:0] d_rs1_w [0:1];
    wire [5-1:0] d_rs2_w [0:1];
    wire [5-1:0] d_rs3_w [0:1];
    wire d_rs1_used_w [0:1];
    wire d_rs2_used_w [0:1];
    wire d_rs3_used_w [0:1];
    wire d_rs1_domain_w [0:1];
    wire d_rs2_domain_w [0:1];
    wire d_rs3_domain_w [0:1];
    wire [5-1:0] d_rd_w [0:1];
    wire [2-1:0] d_dest_w [0:1];
    wire [32-1:0] d_imm_w [0:1];
    wire d_load_w [0:1];
    wire d_store_w [0:1];
    wire d_double_beat_w [0:1];
    wire d_late_supported_w [0:1];
    wire [3-1:0] d_rm_w [0:1];
    wire d_exception_w [0:1];
    wire [4-1:0] d_cause_w [0:1];
    wire ex_valid_w [0:1];
    wire [T-1:0] ex_tag_w [0:1];
    wire [3-1:0] ex_class_w [0:1];
    wire ex_late_w [0:1];
    wire ex_early_w [0:1];
    wire ex_load_w [0:1];
    wire [16:0] d_alu_control_w [0:1];
    assign d_alu_control_w[0] = alu_control({ib_head0_instr_i[30:29],
        ib_head0_instr_i[5],ib_head0_instr_i[14:12]},d_class_w[0],d_rs2_used_w[0],
        ib_head0_control_i[19:17],d_load_w[0] || d_store_w[0]);
    assign d_alu_control_w[1] = alu_control({ib_head1_instr_i[30:29],
        ib_head1_instr_i[5],ib_head1_instr_i[14:12]},d_class_w[1],d_rs2_used_w[1],
        ib_head1_control_i[19:17],d_load_w[1] || d_store_w[1]);

    generate
        begin : g_decode0
            wire [21:0] control_w = ib_head0_control_i;
            wire [31:7] code_w = ib_head0_instr_i[31:7];
            wire active_w = 0 < ISSUE_WIDTH;
            wire [2:0] rounding_w = code_w[14:12] == 7 ? csr_frm_i : code_w[14:12];
            wire fp_illegal_w = FPU_FORMAT != "NONE" &&
                ((control_w[20] && csr_fs_i == 0) || (control_w[21] && rounding_w > 4));
            wire exception_w = control_w[16:14] != 0 || fp_illegal_w;
            assign d_exception_w[0] = active_w && exception_w;
            assign d_cause_w[0] = !active_w || control_w[16:14] == 4 ? 4'd0 :
                control_w[16:14] == 5 ? 4'd1 : fp_illegal_w || control_w[16:14] == 1 ? 4'd2 :
                control_w[16:14] == 2 ? 4'd3 : control_w[16:14] == 3 ? 4'd11 : 4'd0;
            assign d_class_w[0] = active_w ? control_w[2:0] : 3'd0;
            assign d_rs1_w[0] = active_w ? code_w[19:15] : 5'd0;
            assign d_rs2_w[0] = active_w ? code_w[24:20] : 5'd0;
            assign d_rs3_w[0] = active_w && FPU_FORMAT != "NONE" ? code_w[31:27] : 5'd0;
            assign d_rd_w[0] = active_w ? code_w[11:7] : 5'd0;
            assign d_rs1_used_w[0] = active_w && control_w[3] && !fp_illegal_w;
            assign d_rs2_used_w[0] = active_w && control_w[4] && !fp_illegal_w;
            assign d_rs3_used_w[0] = active_w && control_w[5] && !fp_illegal_w;
            assign d_rs1_domain_w[0] = active_w && control_w[6];
            assign d_rs2_domain_w[0] = active_w && control_w[7];
            assign d_rs3_domain_w[0] = active_w && control_w[5];
            assign d_dest_w[0] = active_w && !fp_illegal_w ? control_w[9:8] : 2'd0;
            assign d_load_w[0] = active_w && control_w[10] && !fp_illegal_w;
            assign d_store_w[0] = active_w && control_w[11] && !fp_illegal_w;
            assign d_double_beat_w[0] = active_w && control_w[12] && !fp_illegal_w;
            assign d_late_supported_w[0] = active_w && control_w[13] && !fp_illegal_w;
            assign d_rm_w[0] = active_w && FPU_FORMAT != "NONE" ? rounding_w : 3'd0;
            reg [31:0] immediate_w;
            always @(*) begin
                case (control_w[19:17])
                    3'd1: immediate_w = {{20{code_w[31]}},code_w[31:25],code_w[11:7]};
                    3'd2: immediate_w = {{19{code_w[31]}},code_w[31],code_w[7],
                        code_w[30:25],code_w[11:8],1'b0};
                    3'd3: immediate_w = {code_w[31:12],12'd0};
                    3'd4: immediate_w = {{11{code_w[31]}},code_w[31],code_w[19:12],
                        code_w[20],code_w[30:21],1'b0};
                    default: immediate_w = {{20{code_w[31]}},code_w[31:20]};
                endcase
            end
            assign d_imm_w[0] = active_w ? immediate_w : 32'd0;
        end
    endgenerate
    generate
        begin : g_decode1
            wire [21:0] control_w = ib_head1_control_i;
            wire [31:7] code_w = ib_head1_instr_i[31:7];
            wire active_w = 1 < ISSUE_WIDTH;
            wire [2:0] rounding_w = code_w[14:12] == 7 ? csr_frm_i : code_w[14:12];
            wire fp_illegal_w = FPU_FORMAT != "NONE" &&
                ((control_w[20] && csr_fs_i == 0) || (control_w[21] && rounding_w > 4));
            wire exception_w = control_w[16:14] != 0 || fp_illegal_w;
            assign d_exception_w[1] = active_w && exception_w;
            assign d_cause_w[1] = !active_w || control_w[16:14] == 4 ? 4'd0 :
                control_w[16:14] == 5 ? 4'd1 : fp_illegal_w || control_w[16:14] == 1 ? 4'd2 :
                control_w[16:14] == 2 ? 4'd3 : control_w[16:14] == 3 ? 4'd11 : 4'd0;
            assign d_class_w[1] = active_w ? control_w[2:0] : 3'd0;
            assign d_rs1_w[1] = active_w ? code_w[19:15] : 5'd0;
            assign d_rs2_w[1] = active_w ? code_w[24:20] : 5'd0;
            assign d_rs3_w[1] = active_w && FPU_FORMAT != "NONE" ? code_w[31:27] : 5'd0;
            assign d_rd_w[1] = active_w ? code_w[11:7] : 5'd0;
            assign d_rs1_used_w[1] = active_w && control_w[3] && !fp_illegal_w;
            assign d_rs2_used_w[1] = active_w && control_w[4] && !fp_illegal_w;
            assign d_rs3_used_w[1] = active_w && control_w[5] && !fp_illegal_w;
            assign d_rs1_domain_w[1] = active_w && control_w[6];
            assign d_rs2_domain_w[1] = active_w && control_w[7];
            assign d_rs3_domain_w[1] = active_w && control_w[5];
            assign d_dest_w[1] = active_w && !fp_illegal_w ? control_w[9:8] : 2'd0;
            assign d_load_w[1] = active_w && control_w[10] && !fp_illegal_w;
            assign d_store_w[1] = active_w && control_w[11] && !fp_illegal_w;
            assign d_double_beat_w[1] = active_w && control_w[12] && !fp_illegal_w;
            assign d_late_supported_w[1] = active_w && control_w[13] && !fp_illegal_w;
            assign d_rm_w[1] = active_w && FPU_FORMAT != "NONE" ? rounding_w : 3'd0;
            reg [31:0] immediate_w;
            always @(*) begin
                case (control_w[19:17])
                    3'd1: immediate_w = {{20{code_w[31]}},code_w[31:25],code_w[11:7]};
                    3'd2: immediate_w = {{19{code_w[31]}},code_w[31],code_w[7],
                        code_w[30:25],code_w[11:8],1'b0};
                    3'd3: immediate_w = {code_w[31:12],12'd0};
                    3'd4: immediate_w = {{11{code_w[31]}},code_w[31],code_w[19:12],
                        code_w[20],code_w[30:21],1'b0};
                    default: immediate_w = {{20{code_w[31]}},code_w[31:20]};
                endcase
            end
            assign d_imm_w[1] = active_w ? immediate_w : 32'd0;
        end
    endgenerate
    wire [31:0] x_pending_w;
    wire [31:0] x_stale_w;
    wire [T-1:0] x_tag_w [0:31];
    // WB addresses and tags are registered. Resolve the retiring row's tag
    // before either the row clear or an AGU source query selects its consumer.
    wire wb0_latest_w;
    generate
        if (ISSUE_WIDTH == 2) begin : g_wb0_latest
            wire [63:0] tag_s0_w;
            wire [63:0] wb0_stage0_a_w = {x_tag_w[30],x_tag_w[28],x_tag_w[26],x_tag_w[24],
                x_tag_w[22],x_tag_w[20],x_tag_w[18],x_tag_w[16],x_tag_w[14],x_tag_w[12],x_tag_w[10],
                x_tag_w[8],x_tag_w[6],x_tag_w[4],x_tag_w[2],x_tag_w[0]};
            wire [63:0] wb0_stage0_b_w = {x_tag_w[31],x_tag_w[29],x_tag_w[27],x_tag_w[25],
                x_tag_w[23],x_tag_w[21],x_tag_w[19],x_tag_w[17],x_tag_w[15],x_tag_w[13],x_tag_w[11],
                x_tag_w[9],x_tag_w[7],x_tag_w[5],x_tag_w[3],x_tag_w[1]};
            wire [7:0] wb0_stage0_select_w;
            assign wb0_stage0_select_w[1] = wb0_rd_i[0];
            wire [7:0] wb0_stage0_copy1_q_w;
            wire unused_wb0_stage0_copy1_w = ^(wb0_stage0_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb0_stage0_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{wb0_stage0_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{wb0_stage0_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(wb0_stage0_copy1_q_w)
            );
            assign wb0_stage0_select_w[2 +: 2] = wb0_stage0_copy1_q_w[1:0];
            wire [7:0] wb0_stage0_copy2_q_w;
            wire unused_wb0_stage0_copy2_w = ^(wb0_stage0_copy2_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb0_stage0_copy2 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{wb0_stage0_select_w[2]}}}),
                .data1_i({{6{1'b0}}, {2{wb0_stage0_select_w[2]}}}),
                .select_i(1'b0),
                .data_o(wb0_stage0_copy2_q_w)
            );
            assign wb0_stage0_select_w[4 +: 2] = wb0_stage0_copy2_q_w[1:0];
            wire [7:0] wb0_stage0_copy3_q_w;
            wire unused_wb0_stage0_copy3_w = ^(wb0_stage0_copy3_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb0_stage0_copy3 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{wb0_stage0_select_w[3]}}}),
                .data1_i({{6{1'b0}}, {2{wb0_stage0_select_w[3]}}}),
                .select_i(1'b0),
                .data_o(wb0_stage0_copy3_q_w)
            );
            assign wb0_stage0_select_w[6 +: 2] = wb0_stage0_copy3_q_w[1:0];
            wire [7:0] wb0_stage00_q_w;
            wire unused_wb0_stage00_w = ^(wb0_stage00_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb0_stage00 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, wb0_stage0_a_w[7:0]}),
                .data1_i({{0{1'b0}}, wb0_stage0_b_w[7:0]}),
                .select_i(wb0_stage0_select_w[4]),
                .data_o(wb0_stage00_q_w)
            );
            assign tag_s0_w[7:0] = wb0_stage00_q_w[7:0];
            wire [7:0] wb0_stage08_q_w;
            wire unused_wb0_stage08_w = ^(wb0_stage08_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb0_stage08 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, wb0_stage0_a_w[15:8]}),
                .data1_i({{0{1'b0}}, wb0_stage0_b_w[15:8]}),
                .select_i(wb0_stage0_select_w[4]),
                .data_o(wb0_stage08_q_w)
            );
            assign tag_s0_w[15:8] = wb0_stage08_q_w[7:0];
            wire [7:0] wb0_stage016_q_w;
            wire unused_wb0_stage016_w = ^(wb0_stage016_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb0_stage016 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, wb0_stage0_a_w[23:16]}),
                .data1_i({{0{1'b0}}, wb0_stage0_b_w[23:16]}),
                .select_i(wb0_stage0_select_w[5]),
                .data_o(wb0_stage016_q_w)
            );
            assign tag_s0_w[23:16] = wb0_stage016_q_w[7:0];
            wire [7:0] wb0_stage024_q_w;
            wire unused_wb0_stage024_w = ^(wb0_stage024_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb0_stage024 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, wb0_stage0_a_w[31:24]}),
                .data1_i({{0{1'b0}}, wb0_stage0_b_w[31:24]}),
                .select_i(wb0_stage0_select_w[5]),
                .data_o(wb0_stage024_q_w)
            );
            assign tag_s0_w[31:24] = wb0_stage024_q_w[7:0];
            wire [7:0] wb0_stage032_q_w;
            wire unused_wb0_stage032_w = ^(wb0_stage032_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb0_stage032 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, wb0_stage0_a_w[39:32]}),
                .data1_i({{0{1'b0}}, wb0_stage0_b_w[39:32]}),
                .select_i(wb0_stage0_select_w[6]),
                .data_o(wb0_stage032_q_w)
            );
            assign tag_s0_w[39:32] = wb0_stage032_q_w[7:0];
            wire [7:0] wb0_stage040_q_w;
            wire unused_wb0_stage040_w = ^(wb0_stage040_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb0_stage040 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, wb0_stage0_a_w[47:40]}),
                .data1_i({{0{1'b0}}, wb0_stage0_b_w[47:40]}),
                .select_i(wb0_stage0_select_w[6]),
                .data_o(wb0_stage040_q_w)
            );
            assign tag_s0_w[47:40] = wb0_stage040_q_w[7:0];
            wire [7:0] wb0_stage048_q_w;
            wire unused_wb0_stage048_w = ^(wb0_stage048_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb0_stage048 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, wb0_stage0_a_w[55:48]}),
                .data1_i({{0{1'b0}}, wb0_stage0_b_w[55:48]}),
                .select_i(wb0_stage0_select_w[7]),
                .data_o(wb0_stage048_q_w)
            );
            assign tag_s0_w[55:48] = wb0_stage048_q_w[7:0];
            wire [7:0] wb0_stage056_q_w;
            wire unused_wb0_stage056_w = ^(wb0_stage056_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb0_stage056 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, wb0_stage0_a_w[63:56]}),
                .data1_i({{0{1'b0}}, wb0_stage0_b_w[63:56]}),
                .select_i(wb0_stage0_select_w[7]),
                .data_o(wb0_stage056_q_w)
            );
            assign tag_s0_w[63:56] = wb0_stage056_q_w[7:0];
            wire unused_wb0_stage0_select_w = ^wb0_stage0_select_w;
            assign wb0_stage0_select_w[0] = 1'b0;
            wire [31:0] tag_s1_w;
            wire [31:0] wb0_stage1_a_w = {tag_s0_w[56 +: 4],tag_s0_w[48 +: 4],tag_s0_w[40 +: 4],
                tag_s0_w[32 +: 4],tag_s0_w[24 +: 4],tag_s0_w[16 +: 4],tag_s0_w[8 +: 4],
                tag_s0_w[0 +: 4]};
            wire [31:0] wb0_stage1_b_w = {tag_s0_w[60 +: 4],tag_s0_w[52 +: 4],tag_s0_w[44 +: 4],
                tag_s0_w[36 +: 4],tag_s0_w[28 +: 4],tag_s0_w[20 +: 4],tag_s0_w[12 +: 4],
                tag_s0_w[4 +: 4]};
            wire [3:0] wb0_stage1_select_w;
            assign wb0_stage1_select_w[1] = wb0_rd_i[1];
            wire [7:0] wb0_stage1_copy1_q_w;
            wire unused_wb0_stage1_copy1_w = ^(wb0_stage1_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb0_stage1_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{wb0_stage1_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{wb0_stage1_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(wb0_stage1_copy1_q_w)
            );
            assign wb0_stage1_select_w[2 +: 2] = wb0_stage1_copy1_q_w[1:0];
            wire [7:0] wb0_stage10_q_w;
            wire unused_wb0_stage10_w = ^(wb0_stage10_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb0_stage10 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, wb0_stage1_a_w[7:0]}),
                .data1_i({{0{1'b0}}, wb0_stage1_b_w[7:0]}),
                .select_i(wb0_stage1_select_w[2]),
                .data_o(wb0_stage10_q_w)
            );
            assign tag_s1_w[7:0] = wb0_stage10_q_w[7:0];
            wire [7:0] wb0_stage18_q_w;
            wire unused_wb0_stage18_w = ^(wb0_stage18_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb0_stage18 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, wb0_stage1_a_w[15:8]}),
                .data1_i({{0{1'b0}}, wb0_stage1_b_w[15:8]}),
                .select_i(wb0_stage1_select_w[2]),
                .data_o(wb0_stage18_q_w)
            );
            assign tag_s1_w[15:8] = wb0_stage18_q_w[7:0];
            wire [7:0] wb0_stage116_q_w;
            wire unused_wb0_stage116_w = ^(wb0_stage116_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb0_stage116 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, wb0_stage1_a_w[23:16]}),
                .data1_i({{0{1'b0}}, wb0_stage1_b_w[23:16]}),
                .select_i(wb0_stage1_select_w[3]),
                .data_o(wb0_stage116_q_w)
            );
            assign tag_s1_w[23:16] = wb0_stage116_q_w[7:0];
            wire [7:0] wb0_stage124_q_w;
            wire unused_wb0_stage124_w = ^(wb0_stage124_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb0_stage124 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, wb0_stage1_a_w[31:24]}),
                .data1_i({{0{1'b0}}, wb0_stage1_b_w[31:24]}),
                .select_i(wb0_stage1_select_w[3]),
                .data_o(wb0_stage124_q_w)
            );
            assign tag_s1_w[31:24] = wb0_stage124_q_w[7:0];
            wire unused_wb0_stage1_select_w = ^wb0_stage1_select_w;
            assign wb0_stage1_select_w[0] = 1'b0;
            wire [15:0] tag_s2_w;
            wire [15:0] wb0_stage2_a_w = {tag_s1_w[24 +: 4],tag_s1_w[16 +: 4],tag_s1_w[8 +: 4],
                tag_s1_w[0 +: 4]};
            wire [15:0] wb0_stage2_b_w = {tag_s1_w[28 +: 4],tag_s1_w[20 +: 4],tag_s1_w[12 +: 4],
                tag_s1_w[4 +: 4]};
            wire [3:0] wb0_stage2_select_w;
            assign wb0_stage2_select_w[1] = wb0_rd_i[2];
            wire [7:0] wb0_stage2_copy1_q_w;
            wire unused_wb0_stage2_copy1_w = ^(wb0_stage2_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb0_stage2_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{wb0_stage2_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{wb0_stage2_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(wb0_stage2_copy1_q_w)
            );
            assign wb0_stage2_select_w[2 +: 2] = wb0_stage2_copy1_q_w[1:0];
            wire [7:0] wb0_stage20_q_w;
            wire unused_wb0_stage20_w = ^(wb0_stage20_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb0_stage20 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, wb0_stage2_a_w[7:0]}),
                .data1_i({{0{1'b0}}, wb0_stage2_b_w[7:0]}),
                .select_i(wb0_stage2_select_w[2]),
                .data_o(wb0_stage20_q_w)
            );
            assign tag_s2_w[7:0] = wb0_stage20_q_w[7:0];
            wire [7:0] wb0_stage28_q_w;
            wire unused_wb0_stage28_w = ^(wb0_stage28_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb0_stage28 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, wb0_stage2_a_w[15:8]}),
                .data1_i({{0{1'b0}}, wb0_stage2_b_w[15:8]}),
                .select_i(wb0_stage2_select_w[2]),
                .data_o(wb0_stage28_q_w)
            );
            assign tag_s2_w[15:8] = wb0_stage28_q_w[7:0];
            wire unused_wb0_stage2_select_w = ^wb0_stage2_select_w;
            assign wb0_stage2_select_w[0] = 1'b0;
            wire [7:0] tag_s3_w;
            wire [7:0] wb0_stage3_q_w;
            wire unused_wb0_stage3_w = ^(wb0_stage3_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb0_stage3 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, {tag_s2_w[8 +: 4],tag_s2_w[0 +: 4]}}),
                .data1_i({{0{1'b0}}, {tag_s2_w[12 +: 4],tag_s2_w[4 +: 4]}}),
                .select_i(wb0_rd_i[3]),
                .data_o(wb0_stage3_q_w)
            );
            assign tag_s3_w = wb0_stage3_q_w[7:0];
            wire [3:0] tag_s4_w;
            wire [7:0] wb0_stage4_q_w;
            wire unused_wb0_stage4_w = ^(wb0_stage4_q_w >> 4);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb0_stage4 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{4{1'b0}}, {tag_s3_w[0 +: 4]}}),
                .data1_i({{4{1'b0}}, {tag_s3_w[4 +: 4]}}),
                .select_i(wb0_rd_i[4]),
                .data_o(wb0_stage4_q_w)
            );
            assign tag_s4_w = wb0_stage4_q_w[3:0];
            wire [T+1:0] unequal_w = {1'b0,!wb0_valid_i,
            (tag_s4_w ^ wb0_tag_i)} + {1'b0,{(T+1){1'b1}}};
            wire unused_unequal_w = ^unequal_w[T:0];
            assign wb0_latest_w = !unequal_w[T+1];
        end else begin : g_single_wb0_latest
            assign wb0_latest_w = wb0_valid_i &&
            wb0_tag_i == x_tag_w[wb0_rd_i];
        end
    endgenerate

    wire wb1_latest_w;
    generate
        if (ISSUE_WIDTH == 2) begin : g_wb1_latest
            wire [63:0] tag_s0_w;
            wire [63:0] wb1_stage0_a_w = {x_tag_w[30],x_tag_w[28],x_tag_w[26],x_tag_w[24],
                x_tag_w[22],x_tag_w[20],x_tag_w[18],x_tag_w[16],x_tag_w[14],x_tag_w[12],x_tag_w[10],
                x_tag_w[8],x_tag_w[6],x_tag_w[4],x_tag_w[2],x_tag_w[0]};
            wire [63:0] wb1_stage0_b_w = {x_tag_w[31],x_tag_w[29],x_tag_w[27],x_tag_w[25],
                x_tag_w[23],x_tag_w[21],x_tag_w[19],x_tag_w[17],x_tag_w[15],x_tag_w[13],x_tag_w[11],
                x_tag_w[9],x_tag_w[7],x_tag_w[5],x_tag_w[3],x_tag_w[1]};
            wire [7:0] wb1_stage0_select_w;
            assign wb1_stage0_select_w[1] = wb1_rd_i[0];
            wire [7:0] wb1_stage0_copy1_q_w;
            wire unused_wb1_stage0_copy1_w = ^(wb1_stage0_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb1_stage0_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{wb1_stage0_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{wb1_stage0_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(wb1_stage0_copy1_q_w)
            );
            assign wb1_stage0_select_w[2 +: 2] = wb1_stage0_copy1_q_w[1:0];
            wire [7:0] wb1_stage0_copy2_q_w;
            wire unused_wb1_stage0_copy2_w = ^(wb1_stage0_copy2_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb1_stage0_copy2 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{wb1_stage0_select_w[2]}}}),
                .data1_i({{6{1'b0}}, {2{wb1_stage0_select_w[2]}}}),
                .select_i(1'b0),
                .data_o(wb1_stage0_copy2_q_w)
            );
            assign wb1_stage0_select_w[4 +: 2] = wb1_stage0_copy2_q_w[1:0];
            wire [7:0] wb1_stage0_copy3_q_w;
            wire unused_wb1_stage0_copy3_w = ^(wb1_stage0_copy3_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb1_stage0_copy3 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{wb1_stage0_select_w[3]}}}),
                .data1_i({{6{1'b0}}, {2{wb1_stage0_select_w[3]}}}),
                .select_i(1'b0),
                .data_o(wb1_stage0_copy3_q_w)
            );
            assign wb1_stage0_select_w[6 +: 2] = wb1_stage0_copy3_q_w[1:0];
            wire [7:0] wb1_stage00_q_w;
            wire unused_wb1_stage00_w = ^(wb1_stage00_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb1_stage00 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, wb1_stage0_a_w[7:0]}),
                .data1_i({{0{1'b0}}, wb1_stage0_b_w[7:0]}),
                .select_i(wb1_stage0_select_w[4]),
                .data_o(wb1_stage00_q_w)
            );
            assign tag_s0_w[7:0] = wb1_stage00_q_w[7:0];
            wire [7:0] wb1_stage08_q_w;
            wire unused_wb1_stage08_w = ^(wb1_stage08_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb1_stage08 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, wb1_stage0_a_w[15:8]}),
                .data1_i({{0{1'b0}}, wb1_stage0_b_w[15:8]}),
                .select_i(wb1_stage0_select_w[4]),
                .data_o(wb1_stage08_q_w)
            );
            assign tag_s0_w[15:8] = wb1_stage08_q_w[7:0];
            wire [7:0] wb1_stage016_q_w;
            wire unused_wb1_stage016_w = ^(wb1_stage016_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb1_stage016 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, wb1_stage0_a_w[23:16]}),
                .data1_i({{0{1'b0}}, wb1_stage0_b_w[23:16]}),
                .select_i(wb1_stage0_select_w[5]),
                .data_o(wb1_stage016_q_w)
            );
            assign tag_s0_w[23:16] = wb1_stage016_q_w[7:0];
            wire [7:0] wb1_stage024_q_w;
            wire unused_wb1_stage024_w = ^(wb1_stage024_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb1_stage024 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, wb1_stage0_a_w[31:24]}),
                .data1_i({{0{1'b0}}, wb1_stage0_b_w[31:24]}),
                .select_i(wb1_stage0_select_w[5]),
                .data_o(wb1_stage024_q_w)
            );
            assign tag_s0_w[31:24] = wb1_stage024_q_w[7:0];
            wire [7:0] wb1_stage032_q_w;
            wire unused_wb1_stage032_w = ^(wb1_stage032_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb1_stage032 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, wb1_stage0_a_w[39:32]}),
                .data1_i({{0{1'b0}}, wb1_stage0_b_w[39:32]}),
                .select_i(wb1_stage0_select_w[6]),
                .data_o(wb1_stage032_q_w)
            );
            assign tag_s0_w[39:32] = wb1_stage032_q_w[7:0];
            wire [7:0] wb1_stage040_q_w;
            wire unused_wb1_stage040_w = ^(wb1_stage040_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb1_stage040 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, wb1_stage0_a_w[47:40]}),
                .data1_i({{0{1'b0}}, wb1_stage0_b_w[47:40]}),
                .select_i(wb1_stage0_select_w[6]),
                .data_o(wb1_stage040_q_w)
            );
            assign tag_s0_w[47:40] = wb1_stage040_q_w[7:0];
            wire [7:0] wb1_stage048_q_w;
            wire unused_wb1_stage048_w = ^(wb1_stage048_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb1_stage048 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, wb1_stage0_a_w[55:48]}),
                .data1_i({{0{1'b0}}, wb1_stage0_b_w[55:48]}),
                .select_i(wb1_stage0_select_w[7]),
                .data_o(wb1_stage048_q_w)
            );
            assign tag_s0_w[55:48] = wb1_stage048_q_w[7:0];
            wire [7:0] wb1_stage056_q_w;
            wire unused_wb1_stage056_w = ^(wb1_stage056_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb1_stage056 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, wb1_stage0_a_w[63:56]}),
                .data1_i({{0{1'b0}}, wb1_stage0_b_w[63:56]}),
                .select_i(wb1_stage0_select_w[7]),
                .data_o(wb1_stage056_q_w)
            );
            assign tag_s0_w[63:56] = wb1_stage056_q_w[7:0];
            wire unused_wb1_stage0_select_w = ^wb1_stage0_select_w;
            assign wb1_stage0_select_w[0] = 1'b0;
            wire [31:0] tag_s1_w;
            wire [31:0] wb1_stage1_a_w = {tag_s0_w[56 +: 4],tag_s0_w[48 +: 4],tag_s0_w[40 +: 4],
                tag_s0_w[32 +: 4],tag_s0_w[24 +: 4],tag_s0_w[16 +: 4],tag_s0_w[8 +: 4],
                tag_s0_w[0 +: 4]};
            wire [31:0] wb1_stage1_b_w = {tag_s0_w[60 +: 4],tag_s0_w[52 +: 4],tag_s0_w[44 +: 4],
                tag_s0_w[36 +: 4],tag_s0_w[28 +: 4],tag_s0_w[20 +: 4],tag_s0_w[12 +: 4],
                tag_s0_w[4 +: 4]};
            wire [3:0] wb1_stage1_select_w;
            assign wb1_stage1_select_w[1] = wb1_rd_i[1];
            wire [7:0] wb1_stage1_copy1_q_w;
            wire unused_wb1_stage1_copy1_w = ^(wb1_stage1_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb1_stage1_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{wb1_stage1_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{wb1_stage1_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(wb1_stage1_copy1_q_w)
            );
            assign wb1_stage1_select_w[2 +: 2] = wb1_stage1_copy1_q_w[1:0];
            wire [7:0] wb1_stage10_q_w;
            wire unused_wb1_stage10_w = ^(wb1_stage10_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb1_stage10 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, wb1_stage1_a_w[7:0]}),
                .data1_i({{0{1'b0}}, wb1_stage1_b_w[7:0]}),
                .select_i(wb1_stage1_select_w[2]),
                .data_o(wb1_stage10_q_w)
            );
            assign tag_s1_w[7:0] = wb1_stage10_q_w[7:0];
            wire [7:0] wb1_stage18_q_w;
            wire unused_wb1_stage18_w = ^(wb1_stage18_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb1_stage18 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, wb1_stage1_a_w[15:8]}),
                .data1_i({{0{1'b0}}, wb1_stage1_b_w[15:8]}),
                .select_i(wb1_stage1_select_w[2]),
                .data_o(wb1_stage18_q_w)
            );
            assign tag_s1_w[15:8] = wb1_stage18_q_w[7:0];
            wire [7:0] wb1_stage116_q_w;
            wire unused_wb1_stage116_w = ^(wb1_stage116_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb1_stage116 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, wb1_stage1_a_w[23:16]}),
                .data1_i({{0{1'b0}}, wb1_stage1_b_w[23:16]}),
                .select_i(wb1_stage1_select_w[3]),
                .data_o(wb1_stage116_q_w)
            );
            assign tag_s1_w[23:16] = wb1_stage116_q_w[7:0];
            wire [7:0] wb1_stage124_q_w;
            wire unused_wb1_stage124_w = ^(wb1_stage124_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb1_stage124 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, wb1_stage1_a_w[31:24]}),
                .data1_i({{0{1'b0}}, wb1_stage1_b_w[31:24]}),
                .select_i(wb1_stage1_select_w[3]),
                .data_o(wb1_stage124_q_w)
            );
            assign tag_s1_w[31:24] = wb1_stage124_q_w[7:0];
            wire unused_wb1_stage1_select_w = ^wb1_stage1_select_w;
            assign wb1_stage1_select_w[0] = 1'b0;
            wire [15:0] tag_s2_w;
            wire [15:0] wb1_stage2_a_w = {tag_s1_w[24 +: 4],tag_s1_w[16 +: 4],tag_s1_w[8 +: 4],
                tag_s1_w[0 +: 4]};
            wire [15:0] wb1_stage2_b_w = {tag_s1_w[28 +: 4],tag_s1_w[20 +: 4],tag_s1_w[12 +: 4],
                tag_s1_w[4 +: 4]};
            wire [3:0] wb1_stage2_select_w;
            assign wb1_stage2_select_w[1] = wb1_rd_i[2];
            wire [7:0] wb1_stage2_copy1_q_w;
            wire unused_wb1_stage2_copy1_w = ^(wb1_stage2_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb1_stage2_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{wb1_stage2_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{wb1_stage2_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(wb1_stage2_copy1_q_w)
            );
            assign wb1_stage2_select_w[2 +: 2] = wb1_stage2_copy1_q_w[1:0];
            wire [7:0] wb1_stage20_q_w;
            wire unused_wb1_stage20_w = ^(wb1_stage20_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb1_stage20 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, wb1_stage2_a_w[7:0]}),
                .data1_i({{0{1'b0}}, wb1_stage2_b_w[7:0]}),
                .select_i(wb1_stage2_select_w[2]),
                .data_o(wb1_stage20_q_w)
            );
            assign tag_s2_w[7:0] = wb1_stage20_q_w[7:0];
            wire [7:0] wb1_stage28_q_w;
            wire unused_wb1_stage28_w = ^(wb1_stage28_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb1_stage28 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, wb1_stage2_a_w[15:8]}),
                .data1_i({{0{1'b0}}, wb1_stage2_b_w[15:8]}),
                .select_i(wb1_stage2_select_w[2]),
                .data_o(wb1_stage28_q_w)
            );
            assign tag_s2_w[15:8] = wb1_stage28_q_w[7:0];
            wire unused_wb1_stage2_select_w = ^wb1_stage2_select_w;
            assign wb1_stage2_select_w[0] = 1'b0;
            wire [7:0] tag_s3_w;
            wire [7:0] wb1_stage3_q_w;
            wire unused_wb1_stage3_w = ^(wb1_stage3_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb1_stage3 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, {tag_s2_w[8 +: 4],tag_s2_w[0 +: 4]}}),
                .data1_i({{0{1'b0}}, {tag_s2_w[12 +: 4],tag_s2_w[4 +: 4]}}),
                .select_i(wb1_rd_i[3]),
                .data_o(wb1_stage3_q_w)
            );
            assign tag_s3_w = wb1_stage3_q_w[7:0];
            wire [3:0] tag_s4_w;
            wire [7:0] wb1_stage4_q_w;
            wire unused_wb1_stage4_w = ^(wb1_stage4_q_w >> 4);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb1_stage4 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{4{1'b0}}, {tag_s3_w[0 +: 4]}}),
                .data1_i({{4{1'b0}}, {tag_s3_w[4 +: 4]}}),
                .select_i(wb1_rd_i[4]),
                .data_o(wb1_stage4_q_w)
            );
            assign tag_s4_w = wb1_stage4_q_w[3:0];
            wire [T+1:0] unequal_w = {1'b0,!wb1_valid_i,
            (tag_s4_w ^ wb1_tag_i)} + {1'b0,{(T+1){1'b1}}};
            wire unused_unequal_w = ^unequal_w[T:0];
            assign wb1_latest_w = !unequal_w[T+1];
        end else begin : g_single_wb1_latest
            assign wb1_latest_w = wb1_valid_i &&
            wb1_tag_i == x_tag_w[wb1_rd_i];
        end
    endgenerate

    // Architectural x0 never owns an outstanding producer.
    assign x_pending_w[0] = 1'b0;
    assign x_stale_w[0] = 1'b0;
    assign x_tag_w[0] = {T{1'b0}};
    // The latest sole fixed-pipeline item has left MEM and retires on the next
    // edge. A serial ID may overlap that edge; its EX sees the updated CSR state.
    wire fixed0_w;
    wire latest0_w = ex_tag_w[0] == tail_r-1'b1;
    wire latest1_w = ISSUE_WIDTH == 2 && ex_tag_w[1] == tail_r-1'b1;
    wire fixed_exit_w = !ex_valid_w[0] && !mem0_valid_i && !ex_valid_w[1] && !mem1_valid_i;
    wire sole_retire_credit_w = fixed_exit_w &&
        ((allocate_credit_i == N_COUNT-1'b1 &&
        (latest0_w ? fixed0_w : latest1_w && ex_class_w[1] <= 2)) ||
        (ISSUE_WIDTH == 2 && allocate_credit_i == N_COUNT-{{(T-1){1'b0}},2'd2} &&
        ex_tag_w[0] == tail_r-{{(T-2){1'b0}},2'd2} && latest1_w &&
        ex_class_w[0] <= 2 && ex_class_w[1] <= 2));
    generate
        genvar x_row;
        for (x_row=1; x_row<32; x_row=x_row+1) begin : g_x_row
            localparam [4:0] REGNO = x_row;
            reg pending_r;
            reg stale_r;
            reg [T-1:0] tag_r;
            assign x_pending_w[x_row] = pending_r;
            assign x_stale_w[x_row] = stale_r;
            assign x_tag_w[x_row] = tag_r;
            wire cancel_w = cancel_valid_i && pending_r &&
                (tag_r-age_head_i) >= cancel_age_w;
            wire write0_w = slot_fire_w[0] &&
                d_dest_w[0] == 2'd1 && d_rd_w[0] == REGNO;
            wire write1_w = slot_fire_w[1] &&
                d_dest_w[1] == 2'd1 && d_rd_w[1] == REGNO;
            wire retire_w = (wb0_rd_i == REGNO && wb0_latest_w) ||
            (ISSUE_WIDTH == 2 && wb1_rd_i == REGNO && wb1_latest_w);
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) begin
                    pending_r <= 1'b0;
                    stale_r <= 1'b0;
                end else if (write0_w || write1_w) begin
                    pending_r <= 1'b1;
                    stale_r <= 1'b0;
                end else if (cancel_w) begin
                    pending_r <= 1'b0;
                    stale_r <= !cancel_drained_w;
                end else begin
                    if (retire_w) pending_r <= 1'b0;
                    if (clear_stale_w) stale_r <= 1'b0;
                end
            end
            always @(posedge clk_i) begin
                if (write0_w || write1_w)
                    tag_r <= write1_w ? slot_tag_w[1] : slot_tag_w[0];
            end
        end
    endgenerate
    wire [31:0] f_pending_w;
    wire [31:0] f_stale_w;
    wire [T-1:0] f_tag_w [0:31];
    generate
        if (FPU_FORMAT != "NONE") begin : g_fp_scoreboard
            genvar f_row;
            for (f_row=0; f_row<32; f_row=f_row+1) begin : g_f_row
                localparam [4:0] REGNO = f_row;
                reg pending_r;
                reg stale_r;
                reg [T-1:0] tag_r;
                assign f_pending_w[f_row] = pending_r;
                assign f_stale_w[f_row] = stale_r;
                assign f_tag_w[f_row] = tag_r;
                wire cancel_w = cancel_valid_i && pending_r &&
                    (tag_r-age_head_i) >= cancel_age_w;
                wire write0_w = slot_fire_w[0] &&
                    d_dest_w[0] == 2'd2 && d_rd_w[0] == REGNO;
                wire write1_w = slot_fire_w[1] &&
                    d_dest_w[1] == 2'd2 && d_rd_w[1] == REGNO;
                wire retire_w = fp_wb_valid_i && fp_wb_rd_i == REGNO && fp_wb_tag_i == tag_r;
                always @(posedge clk_i or negedge rst_n_i) begin
                    if (!rst_n_i) begin
                        pending_r <= 1'b0;
                        stale_r <= 1'b0;
                    end else if (write0_w || write1_w) begin
                        pending_r <= 1'b1;
                        stale_r <= 1'b0;
                    end else if (cancel_w) begin
                        pending_r <= 1'b0;
                        stale_r <= !cancel_drained_w;
                    end else begin
                        if (retire_w) pending_r <= 1'b0;
                        if (clear_stale_w) stale_r <= 1'b0;
                    end
                end
                always @(posedge clk_i) begin
                    if (write0_w || write1_w)
                        tag_r <= write1_w ? slot_tag_w[1] : slot_tag_w[0];
                end
            end
        end else begin : g_no_fp_scoreboard
            assign f_pending_w = 32'd0;
            assign f_stale_w = 32'd0;
            genvar no_f_row;
            for (no_f_row=0; no_f_row<32; no_f_row=no_f_row+1) begin : g_row
                assign f_tag_w[no_f_row] = {T{1'b0}};
            end
        end
    endgenerate
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            tail_r <= {T{1'b0}};
            serial_r <= 1'b0;
            barrier_valid_r <= 1'b0;
        end else begin
            if (clear_stale_w) barrier_valid_r <= 1'b0;
            if (allocate_credit_i == N_COUNT || sole_retire_credit_w) serial_r <= 1'b0;
            if (fire_w) begin
                tail_r <= tail_r+{{(T-2){1'b0}}, allocate_count_o};
                if (d_class_w[0] == 7) serial_r <= 1'b1;
            end
            if (cancel_valid_i) begin
                tail_r <= cancel_tag_i;
                serial_r <= 1'b0;
                barrier_valid_r <= !cancel_drained_w;
            end
        end
    end
    always @(posedge clk_i) begin
        if (cancel_valid_i)
            barrier_remaining_r <= cancel_drained_w ? {(T+1){1'b0}} :
                cancel_stale_count_i-retiring_w;
        else if (barrier_valid_r)
            barrier_remaining_r <= clear_stale_w ? {(T+1){1'b0}} :
                barrier_remaining_r-retiring_w;
    end
    wire [4:0] operand_rs_w [0:4];
    wire [4:0] operand_domain_w;
    wire [4:0] operand_used_w;
    wire [4:0] pending_w;
    wire source_idex0_hit_w [0:4];
    wire [4:0] stale_w;
    wire [T-1:0] producer_w [0:4];
    wire [B-1:0] value_w [0:4];
    wire [4:0] ready_w;
    wire [4:0] defer_w;
    wire [5:0] ex_select_w [0:4];
    wire [4:0] mem_select_w [0:4];
    wire fp_slot_w = d_class_w[0] != 6 && d_class_w[1] == 6;
    wire [4:0] fp_rs1_w = fp_slot_w ? d_rs1_w[1] : d_rs1_w[0];
    wire [4:0] fp_rs2_w = fp_slot_w ? d_rs2_w[1] : d_rs2_w[0];
    wire [4:0] fp_rs3_w = fp_slot_w ? d_rs3_w[1] : d_rs3_w[0];
    assign operand_rs_w[0] = d_rs1_w[0];
    assign operand_domain_w[0] = d_rs1_domain_w[0];
    assign operand_used_w[0] = d_rs1_used_w[0];
    assign id_rs0_o = d_rs1_w[0];
    assign id_owner0_o = ib_head0_candidates_i[4] ?
        ib_head0_candidates_i[2] : ib_head0_candidates_i[0];
    assign operand_rs_w[1] = d_rs2_w[0];
    assign operand_domain_w[1] = d_rs2_domain_w[0];
    assign operand_used_w[1] = d_rs2_used_w[0];
    assign id_rs1_o = d_rs2_w[0];
    assign id_owner1_o = ib_head0_candidates_i[4] ?
        ib_head0_candidates_i[3] : ib_head0_candidates_i[1];
    assign operand_rs_w[2] = d_rs1_w[1];
    assign operand_domain_w[2] = d_rs1_domain_w[1];
    assign operand_used_w[2] = d_rs1_used_w[1];
    assign id_rs2_o = d_rs1_w[1];
    assign id_owner2_o = ib_head1_candidates_i[4] ?
        ib_head1_candidates_i[2] : ib_head1_candidates_i[0];
    assign operand_rs_w[3] = d_rs2_w[1];
    assign operand_domain_w[3] = d_rs2_domain_w[1];
    assign operand_used_w[3] = d_rs2_used_w[1];
    assign id_rs3_o = d_rs2_w[1];
    assign id_owner3_o = ib_head1_candidates_i[4] ?
        ib_head1_candidates_i[3] : ib_head1_candidates_i[1];
    assign operand_rs_w[4] = fp_rs3_w;
    assign operand_domain_w[4] = 1'b1;
    assign operand_used_w[4] = fp_slot_w ? d_rs3_used_w[1] : d_rs3_used_w[0];
    assign fp_read0_addr_o = fp_rs1_w;
    assign fp_read1_addr_o = fp_rs2_w;
    assign fp_read2_addr_o = fp_rs3_w;
    generate
        begin : g_source0
            wire [4:0] rs_w = operand_rs_w[0];
            wire domain_w = operand_domain_w[0];
            wire used_w = operand_used_w[0];
            wire integer_w = !domain_w && rs_w != 0;
            assign pending_w[0] = used_w && (domain_w ? f_pending_w[rs_w] :
                integer_w && x_pending_w[rs_w]);
            assign stale_w[0] = used_w && (domain_w ? f_stale_w[rs_w] :
                integer_w && x_stale_w[rs_w]);
            wire [3:0] producer0_integer_w;
            wire [3:0] producer0_selected_w;
            wire [63:0] producer0_x_s0_w;
            wire [63:0] producer0_x_stage0_a_w = {{{(4-T){1'b0}},x_tag_w[30]},{{(4-T){1'b0}},
                x_tag_w[28]},{{(4-T){1'b0}},x_tag_w[26]},{{(4-T){1'b0}},x_tag_w[24]},{{(4-T){1'b0}},
                x_tag_w[22]},{{(4-T){1'b0}},x_tag_w[20]},{{(4-T){1'b0}},x_tag_w[18]},{{(4-T){1'b0}},
                x_tag_w[16]},{{(4-T){1'b0}},x_tag_w[14]},{{(4-T){1'b0}},x_tag_w[12]},{{(4-T){1'b0}},
                x_tag_w[10]},{{(4-T){1'b0}},x_tag_w[8]},{{(4-T){1'b0}},x_tag_w[6]},{{(4-T){1'b0}},
                x_tag_w[4]},{{(4-T){1'b0}},x_tag_w[2]},{{(4-T){1'b0}},x_tag_w[0]}};
            wire [63:0] producer0_x_stage0_b_w = {{{(4-T){1'b0}},x_tag_w[31]},{{(4-T){1'b0}},
                x_tag_w[29]},{{(4-T){1'b0}},x_tag_w[27]},{{(4-T){1'b0}},x_tag_w[25]},{{(4-T){1'b0}},
                x_tag_w[23]},{{(4-T){1'b0}},x_tag_w[21]},{{(4-T){1'b0}},x_tag_w[19]},{{(4-T){1'b0}},
                x_tag_w[17]},{{(4-T){1'b0}},x_tag_w[15]},{{(4-T){1'b0}},x_tag_w[13]},{{(4-T){1'b0}},
                x_tag_w[11]},{{(4-T){1'b0}},x_tag_w[9]},{{(4-T){1'b0}},x_tag_w[7]},{{(4-T){1'b0}},
                x_tag_w[5]},{{(4-T){1'b0}},x_tag_w[3]},{{(4-T){1'b0}},x_tag_w[1]}};
            wire [7:0] producer0_x_stage0_select_w;
            assign producer0_x_stage0_select_w[1] = rs_w[0];
            wire [7:0] producer0_x_stage0_copy1_q_w;
            wire unused_producer0_x_stage0_copy1_w = ^(producer0_x_stage0_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer0_x_stage0_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer0_x_stage0_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{producer0_x_stage0_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(producer0_x_stage0_copy1_q_w)
            );
            assign producer0_x_stage0_select_w[2 +: 2] = producer0_x_stage0_copy1_q_w[1:0];
            wire [7:0] producer0_x_stage0_copy2_q_w;
            wire unused_producer0_x_stage0_copy2_w = ^(producer0_x_stage0_copy2_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer0_x_stage0_copy2 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer0_x_stage0_select_w[2]}}}),
                .data1_i({{6{1'b0}}, {2{producer0_x_stage0_select_w[2]}}}),
                .select_i(1'b0),
                .data_o(producer0_x_stage0_copy2_q_w)
            );
            assign producer0_x_stage0_select_w[4 +: 2] = producer0_x_stage0_copy2_q_w[1:0];
            wire [7:0] producer0_x_stage0_copy3_q_w;
            wire unused_producer0_x_stage0_copy3_w = ^(producer0_x_stage0_copy3_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer0_x_stage0_copy3 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer0_x_stage0_select_w[3]}}}),
                .data1_i({{6{1'b0}}, {2{producer0_x_stage0_select_w[3]}}}),
                .select_i(1'b0),
                .data_o(producer0_x_stage0_copy3_q_w)
            );
            assign producer0_x_stage0_select_w[6 +: 2] = producer0_x_stage0_copy3_q_w[1:0];
            wire [7:0] producer0_x_stage00_q_w;
            wire unused_producer0_x_stage00_w = ^(producer0_x_stage00_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer0_x_stage00 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer0_x_stage0_a_w[7:0]}),
                .data1_i({{0{1'b0}}, producer0_x_stage0_b_w[7:0]}),
                .select_i(producer0_x_stage0_select_w[4]),
                .data_o(producer0_x_stage00_q_w)
            );
            assign producer0_x_s0_w[7:0] = producer0_x_stage00_q_w[7:0];
            wire [7:0] producer0_x_stage08_q_w;
            wire unused_producer0_x_stage08_w = ^(producer0_x_stage08_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer0_x_stage08 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer0_x_stage0_a_w[15:8]}),
                .data1_i({{0{1'b0}}, producer0_x_stage0_b_w[15:8]}),
                .select_i(producer0_x_stage0_select_w[4]),
                .data_o(producer0_x_stage08_q_w)
            );
            assign producer0_x_s0_w[15:8] = producer0_x_stage08_q_w[7:0];
            wire [7:0] producer0_x_stage016_q_w;
            wire unused_producer0_x_stage016_w = ^(producer0_x_stage016_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer0_x_stage016 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer0_x_stage0_a_w[23:16]}),
                .data1_i({{0{1'b0}}, producer0_x_stage0_b_w[23:16]}),
                .select_i(producer0_x_stage0_select_w[5]),
                .data_o(producer0_x_stage016_q_w)
            );
            assign producer0_x_s0_w[23:16] = producer0_x_stage016_q_w[7:0];
            wire [7:0] producer0_x_stage024_q_w;
            wire unused_producer0_x_stage024_w = ^(producer0_x_stage024_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer0_x_stage024 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer0_x_stage0_a_w[31:24]}),
                .data1_i({{0{1'b0}}, producer0_x_stage0_b_w[31:24]}),
                .select_i(producer0_x_stage0_select_w[5]),
                .data_o(producer0_x_stage024_q_w)
            );
            assign producer0_x_s0_w[31:24] = producer0_x_stage024_q_w[7:0];
            wire [7:0] producer0_x_stage032_q_w;
            wire unused_producer0_x_stage032_w = ^(producer0_x_stage032_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer0_x_stage032 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer0_x_stage0_a_w[39:32]}),
                .data1_i({{0{1'b0}}, producer0_x_stage0_b_w[39:32]}),
                .select_i(producer0_x_stage0_select_w[6]),
                .data_o(producer0_x_stage032_q_w)
            );
            assign producer0_x_s0_w[39:32] = producer0_x_stage032_q_w[7:0];
            wire [7:0] producer0_x_stage040_q_w;
            wire unused_producer0_x_stage040_w = ^(producer0_x_stage040_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer0_x_stage040 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer0_x_stage0_a_w[47:40]}),
                .data1_i({{0{1'b0}}, producer0_x_stage0_b_w[47:40]}),
                .select_i(producer0_x_stage0_select_w[6]),
                .data_o(producer0_x_stage040_q_w)
            );
            assign producer0_x_s0_w[47:40] = producer0_x_stage040_q_w[7:0];
            wire [7:0] producer0_x_stage048_q_w;
            wire unused_producer0_x_stage048_w = ^(producer0_x_stage048_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer0_x_stage048 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer0_x_stage0_a_w[55:48]}),
                .data1_i({{0{1'b0}}, producer0_x_stage0_b_w[55:48]}),
                .select_i(producer0_x_stage0_select_w[7]),
                .data_o(producer0_x_stage048_q_w)
            );
            assign producer0_x_s0_w[55:48] = producer0_x_stage048_q_w[7:0];
            wire [7:0] producer0_x_stage056_q_w;
            wire unused_producer0_x_stage056_w = ^(producer0_x_stage056_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer0_x_stage056 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer0_x_stage0_a_w[63:56]}),
                .data1_i({{0{1'b0}}, producer0_x_stage0_b_w[63:56]}),
                .select_i(producer0_x_stage0_select_w[7]),
                .data_o(producer0_x_stage056_q_w)
            );
            assign producer0_x_s0_w[63:56] = producer0_x_stage056_q_w[7:0];
            wire unused_producer0_x_stage0_select_w = ^producer0_x_stage0_select_w;
            assign producer0_x_stage0_select_w[0] = 1'b0;
            wire [31:0] producer0_x_s1_w;
            wire [31:0] producer0_x_stage1_a_w = {producer0_x_s0_w[56 +: 4],
                producer0_x_s0_w[48 +: 4],producer0_x_s0_w[40 +: 4],producer0_x_s0_w[32 +: 4],
                producer0_x_s0_w[24 +: 4],producer0_x_s0_w[16 +: 4],producer0_x_s0_w[8 +: 4],
                producer0_x_s0_w[0 +: 4]};
            wire [31:0] producer0_x_stage1_b_w = {producer0_x_s0_w[60 +: 4],
                producer0_x_s0_w[52 +: 4],producer0_x_s0_w[44 +: 4],producer0_x_s0_w[36 +: 4],
                producer0_x_s0_w[28 +: 4],producer0_x_s0_w[20 +: 4],producer0_x_s0_w[12 +: 4],
                producer0_x_s0_w[4 +: 4]};
            wire [3:0] producer0_x_stage1_select_w;
            assign producer0_x_stage1_select_w[1] = rs_w[1];
            wire [7:0] producer0_x_stage1_copy1_q_w;
            wire unused_producer0_x_stage1_copy1_w = ^(producer0_x_stage1_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer0_x_stage1_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer0_x_stage1_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{producer0_x_stage1_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(producer0_x_stage1_copy1_q_w)
            );
            assign producer0_x_stage1_select_w[2 +: 2] = producer0_x_stage1_copy1_q_w[1:0];
            wire [7:0] producer0_x_stage10_q_w;
            wire unused_producer0_x_stage10_w = ^(producer0_x_stage10_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer0_x_stage10 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer0_x_stage1_a_w[7:0]}),
                .data1_i({{0{1'b0}}, producer0_x_stage1_b_w[7:0]}),
                .select_i(producer0_x_stage1_select_w[2]),
                .data_o(producer0_x_stage10_q_w)
            );
            assign producer0_x_s1_w[7:0] = producer0_x_stage10_q_w[7:0];
            wire [7:0] producer0_x_stage18_q_w;
            wire unused_producer0_x_stage18_w = ^(producer0_x_stage18_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer0_x_stage18 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer0_x_stage1_a_w[15:8]}),
                .data1_i({{0{1'b0}}, producer0_x_stage1_b_w[15:8]}),
                .select_i(producer0_x_stage1_select_w[2]),
                .data_o(producer0_x_stage18_q_w)
            );
            assign producer0_x_s1_w[15:8] = producer0_x_stage18_q_w[7:0];
            wire [7:0] producer0_x_stage116_q_w;
            wire unused_producer0_x_stage116_w = ^(producer0_x_stage116_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer0_x_stage116 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer0_x_stage1_a_w[23:16]}),
                .data1_i({{0{1'b0}}, producer0_x_stage1_b_w[23:16]}),
                .select_i(producer0_x_stage1_select_w[3]),
                .data_o(producer0_x_stage116_q_w)
            );
            assign producer0_x_s1_w[23:16] = producer0_x_stage116_q_w[7:0];
            wire [7:0] producer0_x_stage124_q_w;
            wire unused_producer0_x_stage124_w = ^(producer0_x_stage124_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer0_x_stage124 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer0_x_stage1_a_w[31:24]}),
                .data1_i({{0{1'b0}}, producer0_x_stage1_b_w[31:24]}),
                .select_i(producer0_x_stage1_select_w[3]),
                .data_o(producer0_x_stage124_q_w)
            );
            assign producer0_x_s1_w[31:24] = producer0_x_stage124_q_w[7:0];
            wire unused_producer0_x_stage1_select_w = ^producer0_x_stage1_select_w;
            assign producer0_x_stage1_select_w[0] = 1'b0;
            wire [15:0] producer0_x_s2_w;
            wire [15:0] producer0_x_stage2_a_w = {producer0_x_s1_w[24 +: 4],
                producer0_x_s1_w[16 +: 4],producer0_x_s1_w[8 +: 4],producer0_x_s1_w[0 +: 4]};
            wire [15:0] producer0_x_stage2_b_w = {producer0_x_s1_w[28 +: 4],
                producer0_x_s1_w[20 +: 4],producer0_x_s1_w[12 +: 4],producer0_x_s1_w[4 +: 4]};
            wire [3:0] producer0_x_stage2_select_w;
            assign producer0_x_stage2_select_w[1] = rs_w[2];
            wire [7:0] producer0_x_stage2_copy1_q_w;
            wire unused_producer0_x_stage2_copy1_w = ^(producer0_x_stage2_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer0_x_stage2_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer0_x_stage2_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{producer0_x_stage2_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(producer0_x_stage2_copy1_q_w)
            );
            assign producer0_x_stage2_select_w[2 +: 2] = producer0_x_stage2_copy1_q_w[1:0];
            wire [7:0] producer0_x_stage20_q_w;
            wire unused_producer0_x_stage20_w = ^(producer0_x_stage20_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer0_x_stage20 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer0_x_stage2_a_w[7:0]}),
                .data1_i({{0{1'b0}}, producer0_x_stage2_b_w[7:0]}),
                .select_i(producer0_x_stage2_select_w[2]),
                .data_o(producer0_x_stage20_q_w)
            );
            assign producer0_x_s2_w[7:0] = producer0_x_stage20_q_w[7:0];
            wire [7:0] producer0_x_stage28_q_w;
            wire unused_producer0_x_stage28_w = ^(producer0_x_stage28_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer0_x_stage28 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer0_x_stage2_a_w[15:8]}),
                .data1_i({{0{1'b0}}, producer0_x_stage2_b_w[15:8]}),
                .select_i(producer0_x_stage2_select_w[2]),
                .data_o(producer0_x_stage28_q_w)
            );
            assign producer0_x_s2_w[15:8] = producer0_x_stage28_q_w[7:0];
            wire unused_producer0_x_stage2_select_w = ^producer0_x_stage2_select_w;
            assign producer0_x_stage2_select_w[0] = 1'b0;
            wire [7:0] producer0_x_s3_w;
            wire [7:0] producer0_x_stage3_q_w;
            wire unused_producer0_x_stage3_w = ^(producer0_x_stage3_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_producer0_x_stage3 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, {producer0_x_s2_w[8 +: 4],producer0_x_s2_w[0 +: 4]}}),
                .data1_i({{0{1'b0}}, {producer0_x_s2_w[12 +: 4],producer0_x_s2_w[4 +: 4]}}),
                .select_i(rs_w[3]),
                .data_o(producer0_x_stage3_q_w)
            );
            assign producer0_x_s3_w = producer0_x_stage3_q_w[7:0];
            wire [3:0] producer0_x_s4_w;
            wire [7:0] producer0_x_stage4_q_w;
            wire unused_producer0_x_stage4_w = ^(producer0_x_stage4_q_w >> 4);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_producer0_x_stage4 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{4{1'b0}}, {producer0_x_s3_w[0 +: 4]}}),
                .data1_i({{4{1'b0}}, {producer0_x_s3_w[4 +: 4]}}),
                .select_i(rs_w[4]),
                .data_o(producer0_x_stage4_q_w)
            );
            assign producer0_x_s4_w = producer0_x_stage4_q_w[3:0];
            wire [63:0] producer0_f_s0_w;
            wire [63:0] producer0_f_stage0_a_w = {{{(4-T){1'b0}},f_tag_w[30]},{{(4-T){1'b0}},
                f_tag_w[28]},{{(4-T){1'b0}},f_tag_w[26]},{{(4-T){1'b0}},f_tag_w[24]},{{(4-T){1'b0}},
                f_tag_w[22]},{{(4-T){1'b0}},f_tag_w[20]},{{(4-T){1'b0}},f_tag_w[18]},{{(4-T){1'b0}},
                f_tag_w[16]},{{(4-T){1'b0}},f_tag_w[14]},{{(4-T){1'b0}},f_tag_w[12]},{{(4-T){1'b0}},
                f_tag_w[10]},{{(4-T){1'b0}},f_tag_w[8]},{{(4-T){1'b0}},f_tag_w[6]},{{(4-T){1'b0}},
                f_tag_w[4]},{{(4-T){1'b0}},f_tag_w[2]},{{(4-T){1'b0}},f_tag_w[0]}};
            wire [63:0] producer0_f_stage0_b_w = {{{(4-T){1'b0}},f_tag_w[31]},{{(4-T){1'b0}},
                f_tag_w[29]},{{(4-T){1'b0}},f_tag_w[27]},{{(4-T){1'b0}},f_tag_w[25]},{{(4-T){1'b0}},
                f_tag_w[23]},{{(4-T){1'b0}},f_tag_w[21]},{{(4-T){1'b0}},f_tag_w[19]},{{(4-T){1'b0}},
                f_tag_w[17]},{{(4-T){1'b0}},f_tag_w[15]},{{(4-T){1'b0}},f_tag_w[13]},{{(4-T){1'b0}},
                f_tag_w[11]},{{(4-T){1'b0}},f_tag_w[9]},{{(4-T){1'b0}},f_tag_w[7]},{{(4-T){1'b0}},
                f_tag_w[5]},{{(4-T){1'b0}},f_tag_w[3]},{{(4-T){1'b0}},f_tag_w[1]}};
            wire [7:0] producer0_f_stage0_select_w;
            assign producer0_f_stage0_select_w[1] = rs_w[0];
            wire [7:0] producer0_f_stage0_copy1_q_w;
            wire unused_producer0_f_stage0_copy1_w = ^(producer0_f_stage0_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer0_f_stage0_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer0_f_stage0_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{producer0_f_stage0_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(producer0_f_stage0_copy1_q_w)
            );
            assign producer0_f_stage0_select_w[2 +: 2] = producer0_f_stage0_copy1_q_w[1:0];
            wire [7:0] producer0_f_stage0_copy2_q_w;
            wire unused_producer0_f_stage0_copy2_w = ^(producer0_f_stage0_copy2_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer0_f_stage0_copy2 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer0_f_stage0_select_w[2]}}}),
                .data1_i({{6{1'b0}}, {2{producer0_f_stage0_select_w[2]}}}),
                .select_i(1'b0),
                .data_o(producer0_f_stage0_copy2_q_w)
            );
            assign producer0_f_stage0_select_w[4 +: 2] = producer0_f_stage0_copy2_q_w[1:0];
            wire [7:0] producer0_f_stage0_copy3_q_w;
            wire unused_producer0_f_stage0_copy3_w = ^(producer0_f_stage0_copy3_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer0_f_stage0_copy3 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer0_f_stage0_select_w[3]}}}),
                .data1_i({{6{1'b0}}, {2{producer0_f_stage0_select_w[3]}}}),
                .select_i(1'b0),
                .data_o(producer0_f_stage0_copy3_q_w)
            );
            assign producer0_f_stage0_select_w[6 +: 2] = producer0_f_stage0_copy3_q_w[1:0];
            wire [7:0] producer0_f_stage00_q_w;
            wire unused_producer0_f_stage00_w = ^(producer0_f_stage00_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer0_f_stage00 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer0_f_stage0_a_w[7:0]}),
                .data1_i({{0{1'b0}}, producer0_f_stage0_b_w[7:0]}),
                .select_i(producer0_f_stage0_select_w[4]),
                .data_o(producer0_f_stage00_q_w)
            );
            assign producer0_f_s0_w[7:0] = producer0_f_stage00_q_w[7:0];
            wire [7:0] producer0_f_stage08_q_w;
            wire unused_producer0_f_stage08_w = ^(producer0_f_stage08_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer0_f_stage08 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer0_f_stage0_a_w[15:8]}),
                .data1_i({{0{1'b0}}, producer0_f_stage0_b_w[15:8]}),
                .select_i(producer0_f_stage0_select_w[4]),
                .data_o(producer0_f_stage08_q_w)
            );
            assign producer0_f_s0_w[15:8] = producer0_f_stage08_q_w[7:0];
            wire [7:0] producer0_f_stage016_q_w;
            wire unused_producer0_f_stage016_w = ^(producer0_f_stage016_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer0_f_stage016 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer0_f_stage0_a_w[23:16]}),
                .data1_i({{0{1'b0}}, producer0_f_stage0_b_w[23:16]}),
                .select_i(producer0_f_stage0_select_w[5]),
                .data_o(producer0_f_stage016_q_w)
            );
            assign producer0_f_s0_w[23:16] = producer0_f_stage016_q_w[7:0];
            wire [7:0] producer0_f_stage024_q_w;
            wire unused_producer0_f_stage024_w = ^(producer0_f_stage024_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer0_f_stage024 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer0_f_stage0_a_w[31:24]}),
                .data1_i({{0{1'b0}}, producer0_f_stage0_b_w[31:24]}),
                .select_i(producer0_f_stage0_select_w[5]),
                .data_o(producer0_f_stage024_q_w)
            );
            assign producer0_f_s0_w[31:24] = producer0_f_stage024_q_w[7:0];
            wire [7:0] producer0_f_stage032_q_w;
            wire unused_producer0_f_stage032_w = ^(producer0_f_stage032_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer0_f_stage032 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer0_f_stage0_a_w[39:32]}),
                .data1_i({{0{1'b0}}, producer0_f_stage0_b_w[39:32]}),
                .select_i(producer0_f_stage0_select_w[6]),
                .data_o(producer0_f_stage032_q_w)
            );
            assign producer0_f_s0_w[39:32] = producer0_f_stage032_q_w[7:0];
            wire [7:0] producer0_f_stage040_q_w;
            wire unused_producer0_f_stage040_w = ^(producer0_f_stage040_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer0_f_stage040 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer0_f_stage0_a_w[47:40]}),
                .data1_i({{0{1'b0}}, producer0_f_stage0_b_w[47:40]}),
                .select_i(producer0_f_stage0_select_w[6]),
                .data_o(producer0_f_stage040_q_w)
            );
            assign producer0_f_s0_w[47:40] = producer0_f_stage040_q_w[7:0];
            wire [7:0] producer0_f_stage048_q_w;
            wire unused_producer0_f_stage048_w = ^(producer0_f_stage048_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer0_f_stage048 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer0_f_stage0_a_w[55:48]}),
                .data1_i({{0{1'b0}}, producer0_f_stage0_b_w[55:48]}),
                .select_i(producer0_f_stage0_select_w[7]),
                .data_o(producer0_f_stage048_q_w)
            );
            assign producer0_f_s0_w[55:48] = producer0_f_stage048_q_w[7:0];
            wire [7:0] producer0_f_stage056_q_w;
            wire unused_producer0_f_stage056_w = ^(producer0_f_stage056_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer0_f_stage056 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer0_f_stage0_a_w[63:56]}),
                .data1_i({{0{1'b0}}, producer0_f_stage0_b_w[63:56]}),
                .select_i(producer0_f_stage0_select_w[7]),
                .data_o(producer0_f_stage056_q_w)
            );
            assign producer0_f_s0_w[63:56] = producer0_f_stage056_q_w[7:0];
            wire unused_producer0_f_stage0_select_w = ^producer0_f_stage0_select_w;
            assign producer0_f_stage0_select_w[0] = 1'b0;
            wire [31:0] producer0_f_s1_w;
            wire [31:0] producer0_f_stage1_a_w = {producer0_f_s0_w[56 +: 4],
                producer0_f_s0_w[48 +: 4],producer0_f_s0_w[40 +: 4],producer0_f_s0_w[32 +: 4],
                producer0_f_s0_w[24 +: 4],producer0_f_s0_w[16 +: 4],producer0_f_s0_w[8 +: 4],
                producer0_f_s0_w[0 +: 4]};
            wire [31:0] producer0_f_stage1_b_w = {producer0_f_s0_w[60 +: 4],
                producer0_f_s0_w[52 +: 4],producer0_f_s0_w[44 +: 4],producer0_f_s0_w[36 +: 4],
                producer0_f_s0_w[28 +: 4],producer0_f_s0_w[20 +: 4],producer0_f_s0_w[12 +: 4],
                producer0_f_s0_w[4 +: 4]};
            wire [3:0] producer0_f_stage1_select_w;
            assign producer0_f_stage1_select_w[1] = rs_w[1];
            wire [7:0] producer0_f_stage1_copy1_q_w;
            wire unused_producer0_f_stage1_copy1_w = ^(producer0_f_stage1_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer0_f_stage1_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer0_f_stage1_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{producer0_f_stage1_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(producer0_f_stage1_copy1_q_w)
            );
            assign producer0_f_stage1_select_w[2 +: 2] = producer0_f_stage1_copy1_q_w[1:0];
            wire [7:0] producer0_f_stage10_q_w;
            wire unused_producer0_f_stage10_w = ^(producer0_f_stage10_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer0_f_stage10 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer0_f_stage1_a_w[7:0]}),
                .data1_i({{0{1'b0}}, producer0_f_stage1_b_w[7:0]}),
                .select_i(producer0_f_stage1_select_w[2]),
                .data_o(producer0_f_stage10_q_w)
            );
            assign producer0_f_s1_w[7:0] = producer0_f_stage10_q_w[7:0];
            wire [7:0] producer0_f_stage18_q_w;
            wire unused_producer0_f_stage18_w = ^(producer0_f_stage18_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer0_f_stage18 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer0_f_stage1_a_w[15:8]}),
                .data1_i({{0{1'b0}}, producer0_f_stage1_b_w[15:8]}),
                .select_i(producer0_f_stage1_select_w[2]),
                .data_o(producer0_f_stage18_q_w)
            );
            assign producer0_f_s1_w[15:8] = producer0_f_stage18_q_w[7:0];
            wire [7:0] producer0_f_stage116_q_w;
            wire unused_producer0_f_stage116_w = ^(producer0_f_stage116_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer0_f_stage116 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer0_f_stage1_a_w[23:16]}),
                .data1_i({{0{1'b0}}, producer0_f_stage1_b_w[23:16]}),
                .select_i(producer0_f_stage1_select_w[3]),
                .data_o(producer0_f_stage116_q_w)
            );
            assign producer0_f_s1_w[23:16] = producer0_f_stage116_q_w[7:0];
            wire [7:0] producer0_f_stage124_q_w;
            wire unused_producer0_f_stage124_w = ^(producer0_f_stage124_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer0_f_stage124 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer0_f_stage1_a_w[31:24]}),
                .data1_i({{0{1'b0}}, producer0_f_stage1_b_w[31:24]}),
                .select_i(producer0_f_stage1_select_w[3]),
                .data_o(producer0_f_stage124_q_w)
            );
            assign producer0_f_s1_w[31:24] = producer0_f_stage124_q_w[7:0];
            wire unused_producer0_f_stage1_select_w = ^producer0_f_stage1_select_w;
            assign producer0_f_stage1_select_w[0] = 1'b0;
            wire [15:0] producer0_f_s2_w;
            wire [15:0] producer0_f_stage2_a_w = {producer0_f_s1_w[24 +: 4],
                producer0_f_s1_w[16 +: 4],producer0_f_s1_w[8 +: 4],producer0_f_s1_w[0 +: 4]};
            wire [15:0] producer0_f_stage2_b_w = {producer0_f_s1_w[28 +: 4],
                producer0_f_s1_w[20 +: 4],producer0_f_s1_w[12 +: 4],producer0_f_s1_w[4 +: 4]};
            wire [3:0] producer0_f_stage2_select_w;
            assign producer0_f_stage2_select_w[1] = rs_w[2];
            wire [7:0] producer0_f_stage2_copy1_q_w;
            wire unused_producer0_f_stage2_copy1_w = ^(producer0_f_stage2_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer0_f_stage2_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer0_f_stage2_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{producer0_f_stage2_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(producer0_f_stage2_copy1_q_w)
            );
            assign producer0_f_stage2_select_w[2 +: 2] = producer0_f_stage2_copy1_q_w[1:0];
            wire [7:0] producer0_f_stage20_q_w;
            wire unused_producer0_f_stage20_w = ^(producer0_f_stage20_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer0_f_stage20 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer0_f_stage2_a_w[7:0]}),
                .data1_i({{0{1'b0}}, producer0_f_stage2_b_w[7:0]}),
                .select_i(producer0_f_stage2_select_w[2]),
                .data_o(producer0_f_stage20_q_w)
            );
            assign producer0_f_s2_w[7:0] = producer0_f_stage20_q_w[7:0];
            wire [7:0] producer0_f_stage28_q_w;
            wire unused_producer0_f_stage28_w = ^(producer0_f_stage28_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer0_f_stage28 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer0_f_stage2_a_w[15:8]}),
                .data1_i({{0{1'b0}}, producer0_f_stage2_b_w[15:8]}),
                .select_i(producer0_f_stage2_select_w[2]),
                .data_o(producer0_f_stage28_q_w)
            );
            assign producer0_f_s2_w[15:8] = producer0_f_stage28_q_w[7:0];
            wire unused_producer0_f_stage2_select_w = ^producer0_f_stage2_select_w;
            assign producer0_f_stage2_select_w[0] = 1'b0;
            wire [7:0] producer0_f_s3_w;
            wire [7:0] producer0_f_stage3_q_w;
            wire unused_producer0_f_stage3_w = ^(producer0_f_stage3_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_producer0_f_stage3 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, {producer0_f_s2_w[8 +: 4],producer0_f_s2_w[0 +: 4]}}),
                .data1_i({{0{1'b0}}, {producer0_f_s2_w[12 +: 4],producer0_f_s2_w[4 +: 4]}}),
                .select_i(rs_w[3]),
                .data_o(producer0_f_stage3_q_w)
            );
            assign producer0_f_s3_w = producer0_f_stage3_q_w[7:0];
            wire [3:0] producer0_f_s4_w;
            wire [7:0] producer0_f_stage4_q_w;
            wire unused_producer0_f_stage4_w = ^(producer0_f_stage4_q_w >> 4);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_producer0_f_stage4 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{4{1'b0}}, {producer0_f_s3_w[0 +: 4]}}),
                .data1_i({{4{1'b0}}, {producer0_f_s3_w[4 +: 4]}}),
                .select_i(rs_w[4]),
                .data_o(producer0_f_stage4_q_w)
            );
            assign producer0_f_s4_w = producer0_f_stage4_q_w[3:0];
            wire [7:0] producer0_integer_q_w;
            wire unused_producer0_integer_w = ^(producer0_integer_q_w >> 4);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_producer0_integer (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{4{1'b0}}, 4'd0}),
                .data1_i({{4{1'b0}}, producer0_x_s4_w}),
                .select_i(integer_w),
                .data_o(producer0_integer_q_w)
            );
            assign producer0_integer_w = producer0_integer_q_w[3:0];
            wire [7:0] producer0_domain_q_w;
            wire unused_producer0_domain_w = ^(producer0_domain_q_w >> 4);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_producer0_domain (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{4{1'b0}}, producer0_integer_w}),
                .data1_i({{4{1'b0}}, producer0_f_s4_w}),
                .select_i(domain_w),
                .data_o(producer0_domain_q_w)
            );
            assign producer0_selected_w = producer0_domain_q_w[3:0];
            assign producer_w[0] = producer0_selected_w[T-1:0];
            wire unused_producer0_w = ^(producer0_selected_w >> T);

            wire [T-1:0] tag_w = producer_w[0];
            wire [4:0] ex_hit_w;
            wire [1:0] mem_hit_w;
            wire idex0_hit_w = ex_valid_w[0] && ex_tag_w[0] == tag_w;
            assign source_idex0_hit_w[0] = idex0_hit_w;
            wire idex0_early_w = ex_class_w[0] <= 2 && !ex_late_w[0] ||
                ex_load_w[0] && ex_early_w[0];
            assign ex_hit_w[0] = idex0_hit_w && idex0_early_w;
            assign mem_hit_w[0] = idex0_hit_w && !idex0_early_w &&
                ex_load_w[0];
            assign ex_hit_w[2] = mem0_valid_i && mem0_tag_i == tag_w &&
                (mem0_class_i <= 2 || mem0_load_i || mem0_class_i == 7);
            wire idex1_hit_w = ex_valid_w[1] && ex_tag_w[1] == tag_w;
            wire idex1_early_w = ex_class_w[1] <= 2 && !ex_late_w[1] ||
                ex_load_w[1] && ex_early_w[1];
            assign ex_hit_w[1] = idex1_hit_w && idex1_early_w;
            assign mem_hit_w[1] = idex1_hit_w && !idex1_early_w &&
                ex_load_w[1];
            assign ex_hit_w[3] = mem1_valid_i && mem1_tag_i == tag_w &&
                (mem1_class_i <= 2 || mem1_load_i || mem1_class_i == 7);
            assign ex_hit_w[4] = mul_due_valid_i && mul_due_tag_i == tag_w;
            wire done_w = source0_ready_i;
            assign value_w[0] = pending_w[0] ? source0_data_i :
                domain_w ? fp_read0_data_i : {{(B-32){1'b0}},id_data0_i};
            wire operand0_available_w;
            wire operand0_deferred_w;
            wire [7:0] operand0_available_any_w = {1'b0,!pending_w[0],done_w,ex_hit_w[0],
                ex_hit_w[1],ex_hit_w[2],ex_hit_w[3],ex_hit_w[4]} + {1'b0,{7{1'b1}}};
            wire unused_operand0_available_w = ^operand0_available_any_w[6:0];
            assign operand0_available_w = operand0_available_any_w[7];
            wire [9:0] operand0_deferred_any_w = {1'b0,!pending_w[0],done_w,ex_hit_w[0],ex_hit_w[1],
                ex_hit_w[2],ex_hit_w[3],ex_hit_w[4],mem_hit_w[0],mem_hit_w[1]} + {1'b0,{9{1'b1}}};
            wire unused_operand0_deferred_w = ^operand0_deferred_any_w[8:0];
            assign operand0_deferred_w = operand0_deferred_any_w[9];
            wire [2:0] operand0_ready_fail_w = {1'b0,!(!stale_w[0]),!(operand0_available_w)} +
                {1'b0,{2{1'b1}}};
            wire unused_operand0_ready_w = ^operand0_ready_fail_w[1:0];
            assign ready_w[0] = !operand0_ready_fail_w[2];

            wire [2:0] operand0_defer_fail_w = {1'b0,!(!stale_w[0]),!(operand0_deferred_w)} + {1'b0,
                {2{1'b1}}};
            wire unused_operand0_defer_w = ^operand0_defer_fail_w[1:0];
            assign defer_w[0] = !operand0_defer_fail_w[2];

            wire select_id_w = !pending_w[0] || done_w;
            assign ex_select_w[0] = select_id_w ? 6'b000001 :
                {ex_hit_w[4], ex_hit_w[3:2], ex_hit_w[1:0], 1'b0};
            assign mem_select_w[0] = |mem_hit_w[1:0] && !ready_w[0] ?
                {mem_hit_w[1:0], 3'b000} : 5'b00001;
        end
    endgenerate
    generate
        begin : g_source1
            wire [4:0] rs_w = operand_rs_w[1];
            wire domain_w = operand_domain_w[1];
            wire used_w = operand_used_w[1];
            wire integer_w = !domain_w && rs_w != 0;
            assign pending_w[1] = used_w && (domain_w ? f_pending_w[rs_w] :
                integer_w && x_pending_w[rs_w]);
            assign stale_w[1] = used_w && (domain_w ? f_stale_w[rs_w] :
                integer_w && x_stale_w[rs_w]);
            wire [3:0] producer1_integer_w;
            wire [3:0] producer1_selected_w;
            wire [63:0] producer1_x_s0_w;
            wire [63:0] producer1_x_stage0_a_w = {{{(4-T){1'b0}},x_tag_w[30]},{{(4-T){1'b0}},
                x_tag_w[28]},{{(4-T){1'b0}},x_tag_w[26]},{{(4-T){1'b0}},x_tag_w[24]},{{(4-T){1'b0}},
                x_tag_w[22]},{{(4-T){1'b0}},x_tag_w[20]},{{(4-T){1'b0}},x_tag_w[18]},{{(4-T){1'b0}},
                x_tag_w[16]},{{(4-T){1'b0}},x_tag_w[14]},{{(4-T){1'b0}},x_tag_w[12]},{{(4-T){1'b0}},
                x_tag_w[10]},{{(4-T){1'b0}},x_tag_w[8]},{{(4-T){1'b0}},x_tag_w[6]},{{(4-T){1'b0}},
                x_tag_w[4]},{{(4-T){1'b0}},x_tag_w[2]},{{(4-T){1'b0}},x_tag_w[0]}};
            wire [63:0] producer1_x_stage0_b_w = {{{(4-T){1'b0}},x_tag_w[31]},{{(4-T){1'b0}},
                x_tag_w[29]},{{(4-T){1'b0}},x_tag_w[27]},{{(4-T){1'b0}},x_tag_w[25]},{{(4-T){1'b0}},
                x_tag_w[23]},{{(4-T){1'b0}},x_tag_w[21]},{{(4-T){1'b0}},x_tag_w[19]},{{(4-T){1'b0}},
                x_tag_w[17]},{{(4-T){1'b0}},x_tag_w[15]},{{(4-T){1'b0}},x_tag_w[13]},{{(4-T){1'b0}},
                x_tag_w[11]},{{(4-T){1'b0}},x_tag_w[9]},{{(4-T){1'b0}},x_tag_w[7]},{{(4-T){1'b0}},
                x_tag_w[5]},{{(4-T){1'b0}},x_tag_w[3]},{{(4-T){1'b0}},x_tag_w[1]}};
            wire [7:0] producer1_x_stage0_select_w;
            assign producer1_x_stage0_select_w[1] = rs_w[0];
            wire [7:0] producer1_x_stage0_copy1_q_w;
            wire unused_producer1_x_stage0_copy1_w = ^(producer1_x_stage0_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer1_x_stage0_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer1_x_stage0_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{producer1_x_stage0_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(producer1_x_stage0_copy1_q_w)
            );
            assign producer1_x_stage0_select_w[2 +: 2] = producer1_x_stage0_copy1_q_w[1:0];
            wire [7:0] producer1_x_stage0_copy2_q_w;
            wire unused_producer1_x_stage0_copy2_w = ^(producer1_x_stage0_copy2_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer1_x_stage0_copy2 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer1_x_stage0_select_w[2]}}}),
                .data1_i({{6{1'b0}}, {2{producer1_x_stage0_select_w[2]}}}),
                .select_i(1'b0),
                .data_o(producer1_x_stage0_copy2_q_w)
            );
            assign producer1_x_stage0_select_w[4 +: 2] = producer1_x_stage0_copy2_q_w[1:0];
            wire [7:0] producer1_x_stage0_copy3_q_w;
            wire unused_producer1_x_stage0_copy3_w = ^(producer1_x_stage0_copy3_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer1_x_stage0_copy3 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer1_x_stage0_select_w[3]}}}),
                .data1_i({{6{1'b0}}, {2{producer1_x_stage0_select_w[3]}}}),
                .select_i(1'b0),
                .data_o(producer1_x_stage0_copy3_q_w)
            );
            assign producer1_x_stage0_select_w[6 +: 2] = producer1_x_stage0_copy3_q_w[1:0];
            wire [7:0] producer1_x_stage00_q_w;
            wire unused_producer1_x_stage00_w = ^(producer1_x_stage00_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer1_x_stage00 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer1_x_stage0_a_w[7:0]}),
                .data1_i({{0{1'b0}}, producer1_x_stage0_b_w[7:0]}),
                .select_i(producer1_x_stage0_select_w[4]),
                .data_o(producer1_x_stage00_q_w)
            );
            assign producer1_x_s0_w[7:0] = producer1_x_stage00_q_w[7:0];
            wire [7:0] producer1_x_stage08_q_w;
            wire unused_producer1_x_stage08_w = ^(producer1_x_stage08_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer1_x_stage08 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer1_x_stage0_a_w[15:8]}),
                .data1_i({{0{1'b0}}, producer1_x_stage0_b_w[15:8]}),
                .select_i(producer1_x_stage0_select_w[4]),
                .data_o(producer1_x_stage08_q_w)
            );
            assign producer1_x_s0_w[15:8] = producer1_x_stage08_q_w[7:0];
            wire [7:0] producer1_x_stage016_q_w;
            wire unused_producer1_x_stage016_w = ^(producer1_x_stage016_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer1_x_stage016 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer1_x_stage0_a_w[23:16]}),
                .data1_i({{0{1'b0}}, producer1_x_stage0_b_w[23:16]}),
                .select_i(producer1_x_stage0_select_w[5]),
                .data_o(producer1_x_stage016_q_w)
            );
            assign producer1_x_s0_w[23:16] = producer1_x_stage016_q_w[7:0];
            wire [7:0] producer1_x_stage024_q_w;
            wire unused_producer1_x_stage024_w = ^(producer1_x_stage024_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer1_x_stage024 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer1_x_stage0_a_w[31:24]}),
                .data1_i({{0{1'b0}}, producer1_x_stage0_b_w[31:24]}),
                .select_i(producer1_x_stage0_select_w[5]),
                .data_o(producer1_x_stage024_q_w)
            );
            assign producer1_x_s0_w[31:24] = producer1_x_stage024_q_w[7:0];
            wire [7:0] producer1_x_stage032_q_w;
            wire unused_producer1_x_stage032_w = ^(producer1_x_stage032_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer1_x_stage032 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer1_x_stage0_a_w[39:32]}),
                .data1_i({{0{1'b0}}, producer1_x_stage0_b_w[39:32]}),
                .select_i(producer1_x_stage0_select_w[6]),
                .data_o(producer1_x_stage032_q_w)
            );
            assign producer1_x_s0_w[39:32] = producer1_x_stage032_q_w[7:0];
            wire [7:0] producer1_x_stage040_q_w;
            wire unused_producer1_x_stage040_w = ^(producer1_x_stage040_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer1_x_stage040 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer1_x_stage0_a_w[47:40]}),
                .data1_i({{0{1'b0}}, producer1_x_stage0_b_w[47:40]}),
                .select_i(producer1_x_stage0_select_w[6]),
                .data_o(producer1_x_stage040_q_w)
            );
            assign producer1_x_s0_w[47:40] = producer1_x_stage040_q_w[7:0];
            wire [7:0] producer1_x_stage048_q_w;
            wire unused_producer1_x_stage048_w = ^(producer1_x_stage048_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer1_x_stage048 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer1_x_stage0_a_w[55:48]}),
                .data1_i({{0{1'b0}}, producer1_x_stage0_b_w[55:48]}),
                .select_i(producer1_x_stage0_select_w[7]),
                .data_o(producer1_x_stage048_q_w)
            );
            assign producer1_x_s0_w[55:48] = producer1_x_stage048_q_w[7:0];
            wire [7:0] producer1_x_stage056_q_w;
            wire unused_producer1_x_stage056_w = ^(producer1_x_stage056_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer1_x_stage056 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer1_x_stage0_a_w[63:56]}),
                .data1_i({{0{1'b0}}, producer1_x_stage0_b_w[63:56]}),
                .select_i(producer1_x_stage0_select_w[7]),
                .data_o(producer1_x_stage056_q_w)
            );
            assign producer1_x_s0_w[63:56] = producer1_x_stage056_q_w[7:0];
            wire unused_producer1_x_stage0_select_w = ^producer1_x_stage0_select_w;
            assign producer1_x_stage0_select_w[0] = 1'b0;
            wire [31:0] producer1_x_s1_w;
            wire [31:0] producer1_x_stage1_a_w = {producer1_x_s0_w[56 +: 4],
                producer1_x_s0_w[48 +: 4],producer1_x_s0_w[40 +: 4],producer1_x_s0_w[32 +: 4],
                producer1_x_s0_w[24 +: 4],producer1_x_s0_w[16 +: 4],producer1_x_s0_w[8 +: 4],
                producer1_x_s0_w[0 +: 4]};
            wire [31:0] producer1_x_stage1_b_w = {producer1_x_s0_w[60 +: 4],
                producer1_x_s0_w[52 +: 4],producer1_x_s0_w[44 +: 4],producer1_x_s0_w[36 +: 4],
                producer1_x_s0_w[28 +: 4],producer1_x_s0_w[20 +: 4],producer1_x_s0_w[12 +: 4],
                producer1_x_s0_w[4 +: 4]};
            wire [3:0] producer1_x_stage1_select_w;
            assign producer1_x_stage1_select_w[1] = rs_w[1];
            wire [7:0] producer1_x_stage1_copy1_q_w;
            wire unused_producer1_x_stage1_copy1_w = ^(producer1_x_stage1_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer1_x_stage1_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer1_x_stage1_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{producer1_x_stage1_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(producer1_x_stage1_copy1_q_w)
            );
            assign producer1_x_stage1_select_w[2 +: 2] = producer1_x_stage1_copy1_q_w[1:0];
            wire [7:0] producer1_x_stage10_q_w;
            wire unused_producer1_x_stage10_w = ^(producer1_x_stage10_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer1_x_stage10 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer1_x_stage1_a_w[7:0]}),
                .data1_i({{0{1'b0}}, producer1_x_stage1_b_w[7:0]}),
                .select_i(producer1_x_stage1_select_w[2]),
                .data_o(producer1_x_stage10_q_w)
            );
            assign producer1_x_s1_w[7:0] = producer1_x_stage10_q_w[7:0];
            wire [7:0] producer1_x_stage18_q_w;
            wire unused_producer1_x_stage18_w = ^(producer1_x_stage18_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer1_x_stage18 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer1_x_stage1_a_w[15:8]}),
                .data1_i({{0{1'b0}}, producer1_x_stage1_b_w[15:8]}),
                .select_i(producer1_x_stage1_select_w[2]),
                .data_o(producer1_x_stage18_q_w)
            );
            assign producer1_x_s1_w[15:8] = producer1_x_stage18_q_w[7:0];
            wire [7:0] producer1_x_stage116_q_w;
            wire unused_producer1_x_stage116_w = ^(producer1_x_stage116_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer1_x_stage116 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer1_x_stage1_a_w[23:16]}),
                .data1_i({{0{1'b0}}, producer1_x_stage1_b_w[23:16]}),
                .select_i(producer1_x_stage1_select_w[3]),
                .data_o(producer1_x_stage116_q_w)
            );
            assign producer1_x_s1_w[23:16] = producer1_x_stage116_q_w[7:0];
            wire [7:0] producer1_x_stage124_q_w;
            wire unused_producer1_x_stage124_w = ^(producer1_x_stage124_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer1_x_stage124 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer1_x_stage1_a_w[31:24]}),
                .data1_i({{0{1'b0}}, producer1_x_stage1_b_w[31:24]}),
                .select_i(producer1_x_stage1_select_w[3]),
                .data_o(producer1_x_stage124_q_w)
            );
            assign producer1_x_s1_w[31:24] = producer1_x_stage124_q_w[7:0];
            wire unused_producer1_x_stage1_select_w = ^producer1_x_stage1_select_w;
            assign producer1_x_stage1_select_w[0] = 1'b0;
            wire [15:0] producer1_x_s2_w;
            wire [15:0] producer1_x_stage2_a_w = {producer1_x_s1_w[24 +: 4],
                producer1_x_s1_w[16 +: 4],producer1_x_s1_w[8 +: 4],producer1_x_s1_w[0 +: 4]};
            wire [15:0] producer1_x_stage2_b_w = {producer1_x_s1_w[28 +: 4],
                producer1_x_s1_w[20 +: 4],producer1_x_s1_w[12 +: 4],producer1_x_s1_w[4 +: 4]};
            wire [3:0] producer1_x_stage2_select_w;
            assign producer1_x_stage2_select_w[1] = rs_w[2];
            wire [7:0] producer1_x_stage2_copy1_q_w;
            wire unused_producer1_x_stage2_copy1_w = ^(producer1_x_stage2_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer1_x_stage2_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer1_x_stage2_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{producer1_x_stage2_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(producer1_x_stage2_copy1_q_w)
            );
            assign producer1_x_stage2_select_w[2 +: 2] = producer1_x_stage2_copy1_q_w[1:0];
            wire [7:0] producer1_x_stage20_q_w;
            wire unused_producer1_x_stage20_w = ^(producer1_x_stage20_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer1_x_stage20 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer1_x_stage2_a_w[7:0]}),
                .data1_i({{0{1'b0}}, producer1_x_stage2_b_w[7:0]}),
                .select_i(producer1_x_stage2_select_w[2]),
                .data_o(producer1_x_stage20_q_w)
            );
            assign producer1_x_s2_w[7:0] = producer1_x_stage20_q_w[7:0];
            wire [7:0] producer1_x_stage28_q_w;
            wire unused_producer1_x_stage28_w = ^(producer1_x_stage28_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer1_x_stage28 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer1_x_stage2_a_w[15:8]}),
                .data1_i({{0{1'b0}}, producer1_x_stage2_b_w[15:8]}),
                .select_i(producer1_x_stage2_select_w[2]),
                .data_o(producer1_x_stage28_q_w)
            );
            assign producer1_x_s2_w[15:8] = producer1_x_stage28_q_w[7:0];
            wire unused_producer1_x_stage2_select_w = ^producer1_x_stage2_select_w;
            assign producer1_x_stage2_select_w[0] = 1'b0;
            wire [7:0] producer1_x_s3_w;
            wire [7:0] producer1_x_stage3_q_w;
            wire unused_producer1_x_stage3_w = ^(producer1_x_stage3_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_producer1_x_stage3 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, {producer1_x_s2_w[8 +: 4],producer1_x_s2_w[0 +: 4]}}),
                .data1_i({{0{1'b0}}, {producer1_x_s2_w[12 +: 4],producer1_x_s2_w[4 +: 4]}}),
                .select_i(rs_w[3]),
                .data_o(producer1_x_stage3_q_w)
            );
            assign producer1_x_s3_w = producer1_x_stage3_q_w[7:0];
            wire [3:0] producer1_x_s4_w;
            wire [7:0] producer1_x_stage4_q_w;
            wire unused_producer1_x_stage4_w = ^(producer1_x_stage4_q_w >> 4);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_producer1_x_stage4 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{4{1'b0}}, {producer1_x_s3_w[0 +: 4]}}),
                .data1_i({{4{1'b0}}, {producer1_x_s3_w[4 +: 4]}}),
                .select_i(rs_w[4]),
                .data_o(producer1_x_stage4_q_w)
            );
            assign producer1_x_s4_w = producer1_x_stage4_q_w[3:0];
            wire [63:0] producer1_f_s0_w;
            wire [63:0] producer1_f_stage0_a_w = {{{(4-T){1'b0}},f_tag_w[30]},{{(4-T){1'b0}},
                f_tag_w[28]},{{(4-T){1'b0}},f_tag_w[26]},{{(4-T){1'b0}},f_tag_w[24]},{{(4-T){1'b0}},
                f_tag_w[22]},{{(4-T){1'b0}},f_tag_w[20]},{{(4-T){1'b0}},f_tag_w[18]},{{(4-T){1'b0}},
                f_tag_w[16]},{{(4-T){1'b0}},f_tag_w[14]},{{(4-T){1'b0}},f_tag_w[12]},{{(4-T){1'b0}},
                f_tag_w[10]},{{(4-T){1'b0}},f_tag_w[8]},{{(4-T){1'b0}},f_tag_w[6]},{{(4-T){1'b0}},
                f_tag_w[4]},{{(4-T){1'b0}},f_tag_w[2]},{{(4-T){1'b0}},f_tag_w[0]}};
            wire [63:0] producer1_f_stage0_b_w = {{{(4-T){1'b0}},f_tag_w[31]},{{(4-T){1'b0}},
                f_tag_w[29]},{{(4-T){1'b0}},f_tag_w[27]},{{(4-T){1'b0}},f_tag_w[25]},{{(4-T){1'b0}},
                f_tag_w[23]},{{(4-T){1'b0}},f_tag_w[21]},{{(4-T){1'b0}},f_tag_w[19]},{{(4-T){1'b0}},
                f_tag_w[17]},{{(4-T){1'b0}},f_tag_w[15]},{{(4-T){1'b0}},f_tag_w[13]},{{(4-T){1'b0}},
                f_tag_w[11]},{{(4-T){1'b0}},f_tag_w[9]},{{(4-T){1'b0}},f_tag_w[7]},{{(4-T){1'b0}},
                f_tag_w[5]},{{(4-T){1'b0}},f_tag_w[3]},{{(4-T){1'b0}},f_tag_w[1]}};
            wire [7:0] producer1_f_stage0_select_w;
            assign producer1_f_stage0_select_w[1] = rs_w[0];
            wire [7:0] producer1_f_stage0_copy1_q_w;
            wire unused_producer1_f_stage0_copy1_w = ^(producer1_f_stage0_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer1_f_stage0_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer1_f_stage0_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{producer1_f_stage0_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(producer1_f_stage0_copy1_q_w)
            );
            assign producer1_f_stage0_select_w[2 +: 2] = producer1_f_stage0_copy1_q_w[1:0];
            wire [7:0] producer1_f_stage0_copy2_q_w;
            wire unused_producer1_f_stage0_copy2_w = ^(producer1_f_stage0_copy2_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer1_f_stage0_copy2 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer1_f_stage0_select_w[2]}}}),
                .data1_i({{6{1'b0}}, {2{producer1_f_stage0_select_w[2]}}}),
                .select_i(1'b0),
                .data_o(producer1_f_stage0_copy2_q_w)
            );
            assign producer1_f_stage0_select_w[4 +: 2] = producer1_f_stage0_copy2_q_w[1:0];
            wire [7:0] producer1_f_stage0_copy3_q_w;
            wire unused_producer1_f_stage0_copy3_w = ^(producer1_f_stage0_copy3_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer1_f_stage0_copy3 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer1_f_stage0_select_w[3]}}}),
                .data1_i({{6{1'b0}}, {2{producer1_f_stage0_select_w[3]}}}),
                .select_i(1'b0),
                .data_o(producer1_f_stage0_copy3_q_w)
            );
            assign producer1_f_stage0_select_w[6 +: 2] = producer1_f_stage0_copy3_q_w[1:0];
            wire [7:0] producer1_f_stage00_q_w;
            wire unused_producer1_f_stage00_w = ^(producer1_f_stage00_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer1_f_stage00 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer1_f_stage0_a_w[7:0]}),
                .data1_i({{0{1'b0}}, producer1_f_stage0_b_w[7:0]}),
                .select_i(producer1_f_stage0_select_w[4]),
                .data_o(producer1_f_stage00_q_w)
            );
            assign producer1_f_s0_w[7:0] = producer1_f_stage00_q_w[7:0];
            wire [7:0] producer1_f_stage08_q_w;
            wire unused_producer1_f_stage08_w = ^(producer1_f_stage08_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer1_f_stage08 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer1_f_stage0_a_w[15:8]}),
                .data1_i({{0{1'b0}}, producer1_f_stage0_b_w[15:8]}),
                .select_i(producer1_f_stage0_select_w[4]),
                .data_o(producer1_f_stage08_q_w)
            );
            assign producer1_f_s0_w[15:8] = producer1_f_stage08_q_w[7:0];
            wire [7:0] producer1_f_stage016_q_w;
            wire unused_producer1_f_stage016_w = ^(producer1_f_stage016_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer1_f_stage016 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer1_f_stage0_a_w[23:16]}),
                .data1_i({{0{1'b0}}, producer1_f_stage0_b_w[23:16]}),
                .select_i(producer1_f_stage0_select_w[5]),
                .data_o(producer1_f_stage016_q_w)
            );
            assign producer1_f_s0_w[23:16] = producer1_f_stage016_q_w[7:0];
            wire [7:0] producer1_f_stage024_q_w;
            wire unused_producer1_f_stage024_w = ^(producer1_f_stage024_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer1_f_stage024 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer1_f_stage0_a_w[31:24]}),
                .data1_i({{0{1'b0}}, producer1_f_stage0_b_w[31:24]}),
                .select_i(producer1_f_stage0_select_w[5]),
                .data_o(producer1_f_stage024_q_w)
            );
            assign producer1_f_s0_w[31:24] = producer1_f_stage024_q_w[7:0];
            wire [7:0] producer1_f_stage032_q_w;
            wire unused_producer1_f_stage032_w = ^(producer1_f_stage032_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer1_f_stage032 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer1_f_stage0_a_w[39:32]}),
                .data1_i({{0{1'b0}}, producer1_f_stage0_b_w[39:32]}),
                .select_i(producer1_f_stage0_select_w[6]),
                .data_o(producer1_f_stage032_q_w)
            );
            assign producer1_f_s0_w[39:32] = producer1_f_stage032_q_w[7:0];
            wire [7:0] producer1_f_stage040_q_w;
            wire unused_producer1_f_stage040_w = ^(producer1_f_stage040_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer1_f_stage040 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer1_f_stage0_a_w[47:40]}),
                .data1_i({{0{1'b0}}, producer1_f_stage0_b_w[47:40]}),
                .select_i(producer1_f_stage0_select_w[6]),
                .data_o(producer1_f_stage040_q_w)
            );
            assign producer1_f_s0_w[47:40] = producer1_f_stage040_q_w[7:0];
            wire [7:0] producer1_f_stage048_q_w;
            wire unused_producer1_f_stage048_w = ^(producer1_f_stage048_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer1_f_stage048 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer1_f_stage0_a_w[55:48]}),
                .data1_i({{0{1'b0}}, producer1_f_stage0_b_w[55:48]}),
                .select_i(producer1_f_stage0_select_w[7]),
                .data_o(producer1_f_stage048_q_w)
            );
            assign producer1_f_s0_w[55:48] = producer1_f_stage048_q_w[7:0];
            wire [7:0] producer1_f_stage056_q_w;
            wire unused_producer1_f_stage056_w = ^(producer1_f_stage056_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer1_f_stage056 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer1_f_stage0_a_w[63:56]}),
                .data1_i({{0{1'b0}}, producer1_f_stage0_b_w[63:56]}),
                .select_i(producer1_f_stage0_select_w[7]),
                .data_o(producer1_f_stage056_q_w)
            );
            assign producer1_f_s0_w[63:56] = producer1_f_stage056_q_w[7:0];
            wire unused_producer1_f_stage0_select_w = ^producer1_f_stage0_select_w;
            assign producer1_f_stage0_select_w[0] = 1'b0;
            wire [31:0] producer1_f_s1_w;
            wire [31:0] producer1_f_stage1_a_w = {producer1_f_s0_w[56 +: 4],
                producer1_f_s0_w[48 +: 4],producer1_f_s0_w[40 +: 4],producer1_f_s0_w[32 +: 4],
                producer1_f_s0_w[24 +: 4],producer1_f_s0_w[16 +: 4],producer1_f_s0_w[8 +: 4],
                producer1_f_s0_w[0 +: 4]};
            wire [31:0] producer1_f_stage1_b_w = {producer1_f_s0_w[60 +: 4],
                producer1_f_s0_w[52 +: 4],producer1_f_s0_w[44 +: 4],producer1_f_s0_w[36 +: 4],
                producer1_f_s0_w[28 +: 4],producer1_f_s0_w[20 +: 4],producer1_f_s0_w[12 +: 4],
                producer1_f_s0_w[4 +: 4]};
            wire [3:0] producer1_f_stage1_select_w;
            assign producer1_f_stage1_select_w[1] = rs_w[1];
            wire [7:0] producer1_f_stage1_copy1_q_w;
            wire unused_producer1_f_stage1_copy1_w = ^(producer1_f_stage1_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer1_f_stage1_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer1_f_stage1_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{producer1_f_stage1_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(producer1_f_stage1_copy1_q_w)
            );
            assign producer1_f_stage1_select_w[2 +: 2] = producer1_f_stage1_copy1_q_w[1:0];
            wire [7:0] producer1_f_stage10_q_w;
            wire unused_producer1_f_stage10_w = ^(producer1_f_stage10_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer1_f_stage10 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer1_f_stage1_a_w[7:0]}),
                .data1_i({{0{1'b0}}, producer1_f_stage1_b_w[7:0]}),
                .select_i(producer1_f_stage1_select_w[2]),
                .data_o(producer1_f_stage10_q_w)
            );
            assign producer1_f_s1_w[7:0] = producer1_f_stage10_q_w[7:0];
            wire [7:0] producer1_f_stage18_q_w;
            wire unused_producer1_f_stage18_w = ^(producer1_f_stage18_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer1_f_stage18 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer1_f_stage1_a_w[15:8]}),
                .data1_i({{0{1'b0}}, producer1_f_stage1_b_w[15:8]}),
                .select_i(producer1_f_stage1_select_w[2]),
                .data_o(producer1_f_stage18_q_w)
            );
            assign producer1_f_s1_w[15:8] = producer1_f_stage18_q_w[7:0];
            wire [7:0] producer1_f_stage116_q_w;
            wire unused_producer1_f_stage116_w = ^(producer1_f_stage116_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer1_f_stage116 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer1_f_stage1_a_w[23:16]}),
                .data1_i({{0{1'b0}}, producer1_f_stage1_b_w[23:16]}),
                .select_i(producer1_f_stage1_select_w[3]),
                .data_o(producer1_f_stage116_q_w)
            );
            assign producer1_f_s1_w[23:16] = producer1_f_stage116_q_w[7:0];
            wire [7:0] producer1_f_stage124_q_w;
            wire unused_producer1_f_stage124_w = ^(producer1_f_stage124_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer1_f_stage124 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer1_f_stage1_a_w[31:24]}),
                .data1_i({{0{1'b0}}, producer1_f_stage1_b_w[31:24]}),
                .select_i(producer1_f_stage1_select_w[3]),
                .data_o(producer1_f_stage124_q_w)
            );
            assign producer1_f_s1_w[31:24] = producer1_f_stage124_q_w[7:0];
            wire unused_producer1_f_stage1_select_w = ^producer1_f_stage1_select_w;
            assign producer1_f_stage1_select_w[0] = 1'b0;
            wire [15:0] producer1_f_s2_w;
            wire [15:0] producer1_f_stage2_a_w = {producer1_f_s1_w[24 +: 4],
                producer1_f_s1_w[16 +: 4],producer1_f_s1_w[8 +: 4],producer1_f_s1_w[0 +: 4]};
            wire [15:0] producer1_f_stage2_b_w = {producer1_f_s1_w[28 +: 4],
                producer1_f_s1_w[20 +: 4],producer1_f_s1_w[12 +: 4],producer1_f_s1_w[4 +: 4]};
            wire [3:0] producer1_f_stage2_select_w;
            assign producer1_f_stage2_select_w[1] = rs_w[2];
            wire [7:0] producer1_f_stage2_copy1_q_w;
            wire unused_producer1_f_stage2_copy1_w = ^(producer1_f_stage2_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer1_f_stage2_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer1_f_stage2_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{producer1_f_stage2_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(producer1_f_stage2_copy1_q_w)
            );
            assign producer1_f_stage2_select_w[2 +: 2] = producer1_f_stage2_copy1_q_w[1:0];
            wire [7:0] producer1_f_stage20_q_w;
            wire unused_producer1_f_stage20_w = ^(producer1_f_stage20_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer1_f_stage20 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer1_f_stage2_a_w[7:0]}),
                .data1_i({{0{1'b0}}, producer1_f_stage2_b_w[7:0]}),
                .select_i(producer1_f_stage2_select_w[2]),
                .data_o(producer1_f_stage20_q_w)
            );
            assign producer1_f_s2_w[7:0] = producer1_f_stage20_q_w[7:0];
            wire [7:0] producer1_f_stage28_q_w;
            wire unused_producer1_f_stage28_w = ^(producer1_f_stage28_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer1_f_stage28 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer1_f_stage2_a_w[15:8]}),
                .data1_i({{0{1'b0}}, producer1_f_stage2_b_w[15:8]}),
                .select_i(producer1_f_stage2_select_w[2]),
                .data_o(producer1_f_stage28_q_w)
            );
            assign producer1_f_s2_w[15:8] = producer1_f_stage28_q_w[7:0];
            wire unused_producer1_f_stage2_select_w = ^producer1_f_stage2_select_w;
            assign producer1_f_stage2_select_w[0] = 1'b0;
            wire [7:0] producer1_f_s3_w;
            wire [7:0] producer1_f_stage3_q_w;
            wire unused_producer1_f_stage3_w = ^(producer1_f_stage3_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_producer1_f_stage3 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, {producer1_f_s2_w[8 +: 4],producer1_f_s2_w[0 +: 4]}}),
                .data1_i({{0{1'b0}}, {producer1_f_s2_w[12 +: 4],producer1_f_s2_w[4 +: 4]}}),
                .select_i(rs_w[3]),
                .data_o(producer1_f_stage3_q_w)
            );
            assign producer1_f_s3_w = producer1_f_stage3_q_w[7:0];
            wire [3:0] producer1_f_s4_w;
            wire [7:0] producer1_f_stage4_q_w;
            wire unused_producer1_f_stage4_w = ^(producer1_f_stage4_q_w >> 4);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_producer1_f_stage4 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{4{1'b0}}, {producer1_f_s3_w[0 +: 4]}}),
                .data1_i({{4{1'b0}}, {producer1_f_s3_w[4 +: 4]}}),
                .select_i(rs_w[4]),
                .data_o(producer1_f_stage4_q_w)
            );
            assign producer1_f_s4_w = producer1_f_stage4_q_w[3:0];
            wire [7:0] producer1_integer_q_w;
            wire unused_producer1_integer_w = ^(producer1_integer_q_w >> 4);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_producer1_integer (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{4{1'b0}}, 4'd0}),
                .data1_i({{4{1'b0}}, producer1_x_s4_w}),
                .select_i(integer_w),
                .data_o(producer1_integer_q_w)
            );
            assign producer1_integer_w = producer1_integer_q_w[3:0];
            wire [7:0] producer1_domain_q_w;
            wire unused_producer1_domain_w = ^(producer1_domain_q_w >> 4);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_producer1_domain (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{4{1'b0}}, producer1_integer_w}),
                .data1_i({{4{1'b0}}, producer1_f_s4_w}),
                .select_i(domain_w),
                .data_o(producer1_domain_q_w)
            );
            assign producer1_selected_w = producer1_domain_q_w[3:0];
            assign producer_w[1] = producer1_selected_w[T-1:0];
            wire unused_producer1_w = ^(producer1_selected_w >> T);

            wire [T-1:0] tag_w = producer_w[1];
            wire [4:0] ex_hit_w;
            wire [1:0] mem_hit_w;
            wire idex0_hit_w = ex_valid_w[0] && ex_tag_w[0] == tag_w;
            assign source_idex0_hit_w[1] = idex0_hit_w;
            wire idex0_early_w = ex_class_w[0] <= 2 && !ex_late_w[0] ||
                ex_load_w[0] && ex_early_w[0];
            assign ex_hit_w[0] = idex0_hit_w && idex0_early_w;
            assign mem_hit_w[0] = idex0_hit_w && !idex0_early_w &&
                ex_load_w[0];
            assign ex_hit_w[2] = mem0_valid_i && mem0_tag_i == tag_w &&
                (mem0_class_i <= 2 || mem0_load_i || mem0_class_i == 7);
            wire idex1_hit_w = ex_valid_w[1] && ex_tag_w[1] == tag_w;
            wire idex1_early_w = ex_class_w[1] <= 2 && !ex_late_w[1] ||
                ex_load_w[1] && ex_early_w[1];
            assign ex_hit_w[1] = idex1_hit_w && idex1_early_w;
            assign mem_hit_w[1] = idex1_hit_w && !idex1_early_w &&
                ex_load_w[1];
            assign ex_hit_w[3] = mem1_valid_i && mem1_tag_i == tag_w &&
                (mem1_class_i <= 2 || mem1_load_i || mem1_class_i == 7);
            assign ex_hit_w[4] = mul_due_valid_i && mul_due_tag_i == tag_w;
            wire done_w = source1_ready_i;
            assign value_w[1] = pending_w[1] ? source1_data_i :
                domain_w ? fp_read1_data_i : {{(B-32){1'b0}},id_data1_i};
            wire operand1_available_w;
            wire operand1_deferred_w;
            wire [7:0] operand1_available_any_w = {1'b0,!pending_w[1],done_w,ex_hit_w[0],
                ex_hit_w[1],ex_hit_w[2],ex_hit_w[3],ex_hit_w[4]} + {1'b0,{7{1'b1}}};
            wire unused_operand1_available_w = ^operand1_available_any_w[6:0];
            assign operand1_available_w = operand1_available_any_w[7];
            wire [9:0] operand1_deferred_any_w = {1'b0,!pending_w[1],done_w,ex_hit_w[0],ex_hit_w[1],
                ex_hit_w[2],ex_hit_w[3],ex_hit_w[4],mem_hit_w[0],mem_hit_w[1]} + {1'b0,{9{1'b1}}};
            wire unused_operand1_deferred_w = ^operand1_deferred_any_w[8:0];
            assign operand1_deferred_w = operand1_deferred_any_w[9];
            wire [2:0] operand1_ready_fail_w = {1'b0,!(!stale_w[1]),!(operand1_available_w)} +
                {1'b0,{2{1'b1}}};
            wire unused_operand1_ready_w = ^operand1_ready_fail_w[1:0];
            assign ready_w[1] = !operand1_ready_fail_w[2];

            wire [2:0] operand1_defer_fail_w = {1'b0,!(!stale_w[1]),!(operand1_deferred_w)} + {1'b0,
                {2{1'b1}}};
            wire unused_operand1_defer_w = ^operand1_defer_fail_w[1:0];
            assign defer_w[1] = !operand1_defer_fail_w[2];

            wire select_id_w = !pending_w[1] || done_w;
            assign ex_select_w[1] = select_id_w ? 6'b000001 :
                {ex_hit_w[4], ex_hit_w[3:2], ex_hit_w[1:0], 1'b0};
            assign mem_select_w[1] = |mem_hit_w[1:0] && !ready_w[1] ?
                {mem_hit_w[1:0], 3'b000} : 5'b00001;
        end
    endgenerate
    generate
        begin : g_source2
            wire [4:0] rs_w = operand_rs_w[2];
            wire domain_w = operand_domain_w[2];
            wire used_w = operand_used_w[2];
            wire integer_w = !domain_w && rs_w != 0;
            assign pending_w[2] = used_w && (domain_w ? f_pending_w[rs_w] :
                integer_w && x_pending_w[rs_w]);
            assign stale_w[2] = used_w && (domain_w ? f_stale_w[rs_w] :
                integer_w && x_stale_w[rs_w]);
            wire [3:0] producer2_integer_w;
            wire [3:0] producer2_selected_w;
            wire [63:0] producer2_x_s0_w;
            wire [63:0] producer2_x_stage0_a_w = {{{(4-T){1'b0}},x_tag_w[30]},{{(4-T){1'b0}},
                x_tag_w[28]},{{(4-T){1'b0}},x_tag_w[26]},{{(4-T){1'b0}},x_tag_w[24]},{{(4-T){1'b0}},
                x_tag_w[22]},{{(4-T){1'b0}},x_tag_w[20]},{{(4-T){1'b0}},x_tag_w[18]},{{(4-T){1'b0}},
                x_tag_w[16]},{{(4-T){1'b0}},x_tag_w[14]},{{(4-T){1'b0}},x_tag_w[12]},{{(4-T){1'b0}},
                x_tag_w[10]},{{(4-T){1'b0}},x_tag_w[8]},{{(4-T){1'b0}},x_tag_w[6]},{{(4-T){1'b0}},
                x_tag_w[4]},{{(4-T){1'b0}},x_tag_w[2]},{{(4-T){1'b0}},x_tag_w[0]}};
            wire [63:0] producer2_x_stage0_b_w = {{{(4-T){1'b0}},x_tag_w[31]},{{(4-T){1'b0}},
                x_tag_w[29]},{{(4-T){1'b0}},x_tag_w[27]},{{(4-T){1'b0}},x_tag_w[25]},{{(4-T){1'b0}},
                x_tag_w[23]},{{(4-T){1'b0}},x_tag_w[21]},{{(4-T){1'b0}},x_tag_w[19]},{{(4-T){1'b0}},
                x_tag_w[17]},{{(4-T){1'b0}},x_tag_w[15]},{{(4-T){1'b0}},x_tag_w[13]},{{(4-T){1'b0}},
                x_tag_w[11]},{{(4-T){1'b0}},x_tag_w[9]},{{(4-T){1'b0}},x_tag_w[7]},{{(4-T){1'b0}},
                x_tag_w[5]},{{(4-T){1'b0}},x_tag_w[3]},{{(4-T){1'b0}},x_tag_w[1]}};
            wire [7:0] producer2_x_stage0_select_w;
            assign producer2_x_stage0_select_w[1] = rs_w[0];
            wire [7:0] producer2_x_stage0_copy1_q_w;
            wire unused_producer2_x_stage0_copy1_w = ^(producer2_x_stage0_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer2_x_stage0_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer2_x_stage0_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{producer2_x_stage0_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(producer2_x_stage0_copy1_q_w)
            );
            assign producer2_x_stage0_select_w[2 +: 2] = producer2_x_stage0_copy1_q_w[1:0];
            wire [7:0] producer2_x_stage0_copy2_q_w;
            wire unused_producer2_x_stage0_copy2_w = ^(producer2_x_stage0_copy2_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer2_x_stage0_copy2 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer2_x_stage0_select_w[2]}}}),
                .data1_i({{6{1'b0}}, {2{producer2_x_stage0_select_w[2]}}}),
                .select_i(1'b0),
                .data_o(producer2_x_stage0_copy2_q_w)
            );
            assign producer2_x_stage0_select_w[4 +: 2] = producer2_x_stage0_copy2_q_w[1:0];
            wire [7:0] producer2_x_stage0_copy3_q_w;
            wire unused_producer2_x_stage0_copy3_w = ^(producer2_x_stage0_copy3_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer2_x_stage0_copy3 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer2_x_stage0_select_w[3]}}}),
                .data1_i({{6{1'b0}}, {2{producer2_x_stage0_select_w[3]}}}),
                .select_i(1'b0),
                .data_o(producer2_x_stage0_copy3_q_w)
            );
            assign producer2_x_stage0_select_w[6 +: 2] = producer2_x_stage0_copy3_q_w[1:0];
            wire [7:0] producer2_x_stage00_q_w;
            wire unused_producer2_x_stage00_w = ^(producer2_x_stage00_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer2_x_stage00 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer2_x_stage0_a_w[7:0]}),
                .data1_i({{0{1'b0}}, producer2_x_stage0_b_w[7:0]}),
                .select_i(producer2_x_stage0_select_w[4]),
                .data_o(producer2_x_stage00_q_w)
            );
            assign producer2_x_s0_w[7:0] = producer2_x_stage00_q_w[7:0];
            wire [7:0] producer2_x_stage08_q_w;
            wire unused_producer2_x_stage08_w = ^(producer2_x_stage08_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer2_x_stage08 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer2_x_stage0_a_w[15:8]}),
                .data1_i({{0{1'b0}}, producer2_x_stage0_b_w[15:8]}),
                .select_i(producer2_x_stage0_select_w[4]),
                .data_o(producer2_x_stage08_q_w)
            );
            assign producer2_x_s0_w[15:8] = producer2_x_stage08_q_w[7:0];
            wire [7:0] producer2_x_stage016_q_w;
            wire unused_producer2_x_stage016_w = ^(producer2_x_stage016_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer2_x_stage016 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer2_x_stage0_a_w[23:16]}),
                .data1_i({{0{1'b0}}, producer2_x_stage0_b_w[23:16]}),
                .select_i(producer2_x_stage0_select_w[5]),
                .data_o(producer2_x_stage016_q_w)
            );
            assign producer2_x_s0_w[23:16] = producer2_x_stage016_q_w[7:0];
            wire [7:0] producer2_x_stage024_q_w;
            wire unused_producer2_x_stage024_w = ^(producer2_x_stage024_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer2_x_stage024 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer2_x_stage0_a_w[31:24]}),
                .data1_i({{0{1'b0}}, producer2_x_stage0_b_w[31:24]}),
                .select_i(producer2_x_stage0_select_w[5]),
                .data_o(producer2_x_stage024_q_w)
            );
            assign producer2_x_s0_w[31:24] = producer2_x_stage024_q_w[7:0];
            wire [7:0] producer2_x_stage032_q_w;
            wire unused_producer2_x_stage032_w = ^(producer2_x_stage032_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer2_x_stage032 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer2_x_stage0_a_w[39:32]}),
                .data1_i({{0{1'b0}}, producer2_x_stage0_b_w[39:32]}),
                .select_i(producer2_x_stage0_select_w[6]),
                .data_o(producer2_x_stage032_q_w)
            );
            assign producer2_x_s0_w[39:32] = producer2_x_stage032_q_w[7:0];
            wire [7:0] producer2_x_stage040_q_w;
            wire unused_producer2_x_stage040_w = ^(producer2_x_stage040_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer2_x_stage040 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer2_x_stage0_a_w[47:40]}),
                .data1_i({{0{1'b0}}, producer2_x_stage0_b_w[47:40]}),
                .select_i(producer2_x_stage0_select_w[6]),
                .data_o(producer2_x_stage040_q_w)
            );
            assign producer2_x_s0_w[47:40] = producer2_x_stage040_q_w[7:0];
            wire [7:0] producer2_x_stage048_q_w;
            wire unused_producer2_x_stage048_w = ^(producer2_x_stage048_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer2_x_stage048 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer2_x_stage0_a_w[55:48]}),
                .data1_i({{0{1'b0}}, producer2_x_stage0_b_w[55:48]}),
                .select_i(producer2_x_stage0_select_w[7]),
                .data_o(producer2_x_stage048_q_w)
            );
            assign producer2_x_s0_w[55:48] = producer2_x_stage048_q_w[7:0];
            wire [7:0] producer2_x_stage056_q_w;
            wire unused_producer2_x_stage056_w = ^(producer2_x_stage056_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer2_x_stage056 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer2_x_stage0_a_w[63:56]}),
                .data1_i({{0{1'b0}}, producer2_x_stage0_b_w[63:56]}),
                .select_i(producer2_x_stage0_select_w[7]),
                .data_o(producer2_x_stage056_q_w)
            );
            assign producer2_x_s0_w[63:56] = producer2_x_stage056_q_w[7:0];
            wire unused_producer2_x_stage0_select_w = ^producer2_x_stage0_select_w;
            assign producer2_x_stage0_select_w[0] = 1'b0;
            wire [31:0] producer2_x_s1_w;
            wire [31:0] producer2_x_stage1_a_w = {producer2_x_s0_w[56 +: 4],
                producer2_x_s0_w[48 +: 4],producer2_x_s0_w[40 +: 4],producer2_x_s0_w[32 +: 4],
                producer2_x_s0_w[24 +: 4],producer2_x_s0_w[16 +: 4],producer2_x_s0_w[8 +: 4],
                producer2_x_s0_w[0 +: 4]};
            wire [31:0] producer2_x_stage1_b_w = {producer2_x_s0_w[60 +: 4],
                producer2_x_s0_w[52 +: 4],producer2_x_s0_w[44 +: 4],producer2_x_s0_w[36 +: 4],
                producer2_x_s0_w[28 +: 4],producer2_x_s0_w[20 +: 4],producer2_x_s0_w[12 +: 4],
                producer2_x_s0_w[4 +: 4]};
            wire [3:0] producer2_x_stage1_select_w;
            assign producer2_x_stage1_select_w[1] = rs_w[1];
            wire [7:0] producer2_x_stage1_copy1_q_w;
            wire unused_producer2_x_stage1_copy1_w = ^(producer2_x_stage1_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer2_x_stage1_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer2_x_stage1_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{producer2_x_stage1_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(producer2_x_stage1_copy1_q_w)
            );
            assign producer2_x_stage1_select_w[2 +: 2] = producer2_x_stage1_copy1_q_w[1:0];
            wire [7:0] producer2_x_stage10_q_w;
            wire unused_producer2_x_stage10_w = ^(producer2_x_stage10_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer2_x_stage10 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer2_x_stage1_a_w[7:0]}),
                .data1_i({{0{1'b0}}, producer2_x_stage1_b_w[7:0]}),
                .select_i(producer2_x_stage1_select_w[2]),
                .data_o(producer2_x_stage10_q_w)
            );
            assign producer2_x_s1_w[7:0] = producer2_x_stage10_q_w[7:0];
            wire [7:0] producer2_x_stage18_q_w;
            wire unused_producer2_x_stage18_w = ^(producer2_x_stage18_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer2_x_stage18 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer2_x_stage1_a_w[15:8]}),
                .data1_i({{0{1'b0}}, producer2_x_stage1_b_w[15:8]}),
                .select_i(producer2_x_stage1_select_w[2]),
                .data_o(producer2_x_stage18_q_w)
            );
            assign producer2_x_s1_w[15:8] = producer2_x_stage18_q_w[7:0];
            wire [7:0] producer2_x_stage116_q_w;
            wire unused_producer2_x_stage116_w = ^(producer2_x_stage116_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer2_x_stage116 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer2_x_stage1_a_w[23:16]}),
                .data1_i({{0{1'b0}}, producer2_x_stage1_b_w[23:16]}),
                .select_i(producer2_x_stage1_select_w[3]),
                .data_o(producer2_x_stage116_q_w)
            );
            assign producer2_x_s1_w[23:16] = producer2_x_stage116_q_w[7:0];
            wire [7:0] producer2_x_stage124_q_w;
            wire unused_producer2_x_stage124_w = ^(producer2_x_stage124_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer2_x_stage124 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer2_x_stage1_a_w[31:24]}),
                .data1_i({{0{1'b0}}, producer2_x_stage1_b_w[31:24]}),
                .select_i(producer2_x_stage1_select_w[3]),
                .data_o(producer2_x_stage124_q_w)
            );
            assign producer2_x_s1_w[31:24] = producer2_x_stage124_q_w[7:0];
            wire unused_producer2_x_stage1_select_w = ^producer2_x_stage1_select_w;
            assign producer2_x_stage1_select_w[0] = 1'b0;
            wire [15:0] producer2_x_s2_w;
            wire [15:0] producer2_x_stage2_a_w = {producer2_x_s1_w[24 +: 4],
                producer2_x_s1_w[16 +: 4],producer2_x_s1_w[8 +: 4],producer2_x_s1_w[0 +: 4]};
            wire [15:0] producer2_x_stage2_b_w = {producer2_x_s1_w[28 +: 4],
                producer2_x_s1_w[20 +: 4],producer2_x_s1_w[12 +: 4],producer2_x_s1_w[4 +: 4]};
            wire [3:0] producer2_x_stage2_select_w;
            assign producer2_x_stage2_select_w[1] = rs_w[2];
            wire [7:0] producer2_x_stage2_copy1_q_w;
            wire unused_producer2_x_stage2_copy1_w = ^(producer2_x_stage2_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer2_x_stage2_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer2_x_stage2_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{producer2_x_stage2_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(producer2_x_stage2_copy1_q_w)
            );
            assign producer2_x_stage2_select_w[2 +: 2] = producer2_x_stage2_copy1_q_w[1:0];
            wire [7:0] producer2_x_stage20_q_w;
            wire unused_producer2_x_stage20_w = ^(producer2_x_stage20_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer2_x_stage20 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer2_x_stage2_a_w[7:0]}),
                .data1_i({{0{1'b0}}, producer2_x_stage2_b_w[7:0]}),
                .select_i(producer2_x_stage2_select_w[2]),
                .data_o(producer2_x_stage20_q_w)
            );
            assign producer2_x_s2_w[7:0] = producer2_x_stage20_q_w[7:0];
            wire [7:0] producer2_x_stage28_q_w;
            wire unused_producer2_x_stage28_w = ^(producer2_x_stage28_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer2_x_stage28 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer2_x_stage2_a_w[15:8]}),
                .data1_i({{0{1'b0}}, producer2_x_stage2_b_w[15:8]}),
                .select_i(producer2_x_stage2_select_w[2]),
                .data_o(producer2_x_stage28_q_w)
            );
            assign producer2_x_s2_w[15:8] = producer2_x_stage28_q_w[7:0];
            wire unused_producer2_x_stage2_select_w = ^producer2_x_stage2_select_w;
            assign producer2_x_stage2_select_w[0] = 1'b0;
            wire [7:0] producer2_x_s3_w;
            wire [7:0] producer2_x_stage3_q_w;
            wire unused_producer2_x_stage3_w = ^(producer2_x_stage3_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_producer2_x_stage3 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, {producer2_x_s2_w[8 +: 4],producer2_x_s2_w[0 +: 4]}}),
                .data1_i({{0{1'b0}}, {producer2_x_s2_w[12 +: 4],producer2_x_s2_w[4 +: 4]}}),
                .select_i(rs_w[3]),
                .data_o(producer2_x_stage3_q_w)
            );
            assign producer2_x_s3_w = producer2_x_stage3_q_w[7:0];
            wire [3:0] producer2_x_s4_w;
            wire [7:0] producer2_x_stage4_q_w;
            wire unused_producer2_x_stage4_w = ^(producer2_x_stage4_q_w >> 4);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_producer2_x_stage4 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{4{1'b0}}, {producer2_x_s3_w[0 +: 4]}}),
                .data1_i({{4{1'b0}}, {producer2_x_s3_w[4 +: 4]}}),
                .select_i(rs_w[4]),
                .data_o(producer2_x_stage4_q_w)
            );
            assign producer2_x_s4_w = producer2_x_stage4_q_w[3:0];
            wire [63:0] producer2_f_s0_w;
            wire [63:0] producer2_f_stage0_a_w = {{{(4-T){1'b0}},f_tag_w[30]},{{(4-T){1'b0}},
                f_tag_w[28]},{{(4-T){1'b0}},f_tag_w[26]},{{(4-T){1'b0}},f_tag_w[24]},{{(4-T){1'b0}},
                f_tag_w[22]},{{(4-T){1'b0}},f_tag_w[20]},{{(4-T){1'b0}},f_tag_w[18]},{{(4-T){1'b0}},
                f_tag_w[16]},{{(4-T){1'b0}},f_tag_w[14]},{{(4-T){1'b0}},f_tag_w[12]},{{(4-T){1'b0}},
                f_tag_w[10]},{{(4-T){1'b0}},f_tag_w[8]},{{(4-T){1'b0}},f_tag_w[6]},{{(4-T){1'b0}},
                f_tag_w[4]},{{(4-T){1'b0}},f_tag_w[2]},{{(4-T){1'b0}},f_tag_w[0]}};
            wire [63:0] producer2_f_stage0_b_w = {{{(4-T){1'b0}},f_tag_w[31]},{{(4-T){1'b0}},
                f_tag_w[29]},{{(4-T){1'b0}},f_tag_w[27]},{{(4-T){1'b0}},f_tag_w[25]},{{(4-T){1'b0}},
                f_tag_w[23]},{{(4-T){1'b0}},f_tag_w[21]},{{(4-T){1'b0}},f_tag_w[19]},{{(4-T){1'b0}},
                f_tag_w[17]},{{(4-T){1'b0}},f_tag_w[15]},{{(4-T){1'b0}},f_tag_w[13]},{{(4-T){1'b0}},
                f_tag_w[11]},{{(4-T){1'b0}},f_tag_w[9]},{{(4-T){1'b0}},f_tag_w[7]},{{(4-T){1'b0}},
                f_tag_w[5]},{{(4-T){1'b0}},f_tag_w[3]},{{(4-T){1'b0}},f_tag_w[1]}};
            wire [7:0] producer2_f_stage0_select_w;
            assign producer2_f_stage0_select_w[1] = rs_w[0];
            wire [7:0] producer2_f_stage0_copy1_q_w;
            wire unused_producer2_f_stage0_copy1_w = ^(producer2_f_stage0_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer2_f_stage0_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer2_f_stage0_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{producer2_f_stage0_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(producer2_f_stage0_copy1_q_w)
            );
            assign producer2_f_stage0_select_w[2 +: 2] = producer2_f_stage0_copy1_q_w[1:0];
            wire [7:0] producer2_f_stage0_copy2_q_w;
            wire unused_producer2_f_stage0_copy2_w = ^(producer2_f_stage0_copy2_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer2_f_stage0_copy2 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer2_f_stage0_select_w[2]}}}),
                .data1_i({{6{1'b0}}, {2{producer2_f_stage0_select_w[2]}}}),
                .select_i(1'b0),
                .data_o(producer2_f_stage0_copy2_q_w)
            );
            assign producer2_f_stage0_select_w[4 +: 2] = producer2_f_stage0_copy2_q_w[1:0];
            wire [7:0] producer2_f_stage0_copy3_q_w;
            wire unused_producer2_f_stage0_copy3_w = ^(producer2_f_stage0_copy3_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer2_f_stage0_copy3 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer2_f_stage0_select_w[3]}}}),
                .data1_i({{6{1'b0}}, {2{producer2_f_stage0_select_w[3]}}}),
                .select_i(1'b0),
                .data_o(producer2_f_stage0_copy3_q_w)
            );
            assign producer2_f_stage0_select_w[6 +: 2] = producer2_f_stage0_copy3_q_w[1:0];
            wire [7:0] producer2_f_stage00_q_w;
            wire unused_producer2_f_stage00_w = ^(producer2_f_stage00_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer2_f_stage00 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer2_f_stage0_a_w[7:0]}),
                .data1_i({{0{1'b0}}, producer2_f_stage0_b_w[7:0]}),
                .select_i(producer2_f_stage0_select_w[4]),
                .data_o(producer2_f_stage00_q_w)
            );
            assign producer2_f_s0_w[7:0] = producer2_f_stage00_q_w[7:0];
            wire [7:0] producer2_f_stage08_q_w;
            wire unused_producer2_f_stage08_w = ^(producer2_f_stage08_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer2_f_stage08 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer2_f_stage0_a_w[15:8]}),
                .data1_i({{0{1'b0}}, producer2_f_stage0_b_w[15:8]}),
                .select_i(producer2_f_stage0_select_w[4]),
                .data_o(producer2_f_stage08_q_w)
            );
            assign producer2_f_s0_w[15:8] = producer2_f_stage08_q_w[7:0];
            wire [7:0] producer2_f_stage016_q_w;
            wire unused_producer2_f_stage016_w = ^(producer2_f_stage016_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer2_f_stage016 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer2_f_stage0_a_w[23:16]}),
                .data1_i({{0{1'b0}}, producer2_f_stage0_b_w[23:16]}),
                .select_i(producer2_f_stage0_select_w[5]),
                .data_o(producer2_f_stage016_q_w)
            );
            assign producer2_f_s0_w[23:16] = producer2_f_stage016_q_w[7:0];
            wire [7:0] producer2_f_stage024_q_w;
            wire unused_producer2_f_stage024_w = ^(producer2_f_stage024_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer2_f_stage024 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer2_f_stage0_a_w[31:24]}),
                .data1_i({{0{1'b0}}, producer2_f_stage0_b_w[31:24]}),
                .select_i(producer2_f_stage0_select_w[5]),
                .data_o(producer2_f_stage024_q_w)
            );
            assign producer2_f_s0_w[31:24] = producer2_f_stage024_q_w[7:0];
            wire [7:0] producer2_f_stage032_q_w;
            wire unused_producer2_f_stage032_w = ^(producer2_f_stage032_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer2_f_stage032 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer2_f_stage0_a_w[39:32]}),
                .data1_i({{0{1'b0}}, producer2_f_stage0_b_w[39:32]}),
                .select_i(producer2_f_stage0_select_w[6]),
                .data_o(producer2_f_stage032_q_w)
            );
            assign producer2_f_s0_w[39:32] = producer2_f_stage032_q_w[7:0];
            wire [7:0] producer2_f_stage040_q_w;
            wire unused_producer2_f_stage040_w = ^(producer2_f_stage040_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer2_f_stage040 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer2_f_stage0_a_w[47:40]}),
                .data1_i({{0{1'b0}}, producer2_f_stage0_b_w[47:40]}),
                .select_i(producer2_f_stage0_select_w[6]),
                .data_o(producer2_f_stage040_q_w)
            );
            assign producer2_f_s0_w[47:40] = producer2_f_stage040_q_w[7:0];
            wire [7:0] producer2_f_stage048_q_w;
            wire unused_producer2_f_stage048_w = ^(producer2_f_stage048_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer2_f_stage048 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer2_f_stage0_a_w[55:48]}),
                .data1_i({{0{1'b0}}, producer2_f_stage0_b_w[55:48]}),
                .select_i(producer2_f_stage0_select_w[7]),
                .data_o(producer2_f_stage048_q_w)
            );
            assign producer2_f_s0_w[55:48] = producer2_f_stage048_q_w[7:0];
            wire [7:0] producer2_f_stage056_q_w;
            wire unused_producer2_f_stage056_w = ^(producer2_f_stage056_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer2_f_stage056 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer2_f_stage0_a_w[63:56]}),
                .data1_i({{0{1'b0}}, producer2_f_stage0_b_w[63:56]}),
                .select_i(producer2_f_stage0_select_w[7]),
                .data_o(producer2_f_stage056_q_w)
            );
            assign producer2_f_s0_w[63:56] = producer2_f_stage056_q_w[7:0];
            wire unused_producer2_f_stage0_select_w = ^producer2_f_stage0_select_w;
            assign producer2_f_stage0_select_w[0] = 1'b0;
            wire [31:0] producer2_f_s1_w;
            wire [31:0] producer2_f_stage1_a_w = {producer2_f_s0_w[56 +: 4],
                producer2_f_s0_w[48 +: 4],producer2_f_s0_w[40 +: 4],producer2_f_s0_w[32 +: 4],
                producer2_f_s0_w[24 +: 4],producer2_f_s0_w[16 +: 4],producer2_f_s0_w[8 +: 4],
                producer2_f_s0_w[0 +: 4]};
            wire [31:0] producer2_f_stage1_b_w = {producer2_f_s0_w[60 +: 4],
                producer2_f_s0_w[52 +: 4],producer2_f_s0_w[44 +: 4],producer2_f_s0_w[36 +: 4],
                producer2_f_s0_w[28 +: 4],producer2_f_s0_w[20 +: 4],producer2_f_s0_w[12 +: 4],
                producer2_f_s0_w[4 +: 4]};
            wire [3:0] producer2_f_stage1_select_w;
            assign producer2_f_stage1_select_w[1] = rs_w[1];
            wire [7:0] producer2_f_stage1_copy1_q_w;
            wire unused_producer2_f_stage1_copy1_w = ^(producer2_f_stage1_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer2_f_stage1_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer2_f_stage1_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{producer2_f_stage1_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(producer2_f_stage1_copy1_q_w)
            );
            assign producer2_f_stage1_select_w[2 +: 2] = producer2_f_stage1_copy1_q_w[1:0];
            wire [7:0] producer2_f_stage10_q_w;
            wire unused_producer2_f_stage10_w = ^(producer2_f_stage10_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer2_f_stage10 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer2_f_stage1_a_w[7:0]}),
                .data1_i({{0{1'b0}}, producer2_f_stage1_b_w[7:0]}),
                .select_i(producer2_f_stage1_select_w[2]),
                .data_o(producer2_f_stage10_q_w)
            );
            assign producer2_f_s1_w[7:0] = producer2_f_stage10_q_w[7:0];
            wire [7:0] producer2_f_stage18_q_w;
            wire unused_producer2_f_stage18_w = ^(producer2_f_stage18_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer2_f_stage18 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer2_f_stage1_a_w[15:8]}),
                .data1_i({{0{1'b0}}, producer2_f_stage1_b_w[15:8]}),
                .select_i(producer2_f_stage1_select_w[2]),
                .data_o(producer2_f_stage18_q_w)
            );
            assign producer2_f_s1_w[15:8] = producer2_f_stage18_q_w[7:0];
            wire [7:0] producer2_f_stage116_q_w;
            wire unused_producer2_f_stage116_w = ^(producer2_f_stage116_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer2_f_stage116 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer2_f_stage1_a_w[23:16]}),
                .data1_i({{0{1'b0}}, producer2_f_stage1_b_w[23:16]}),
                .select_i(producer2_f_stage1_select_w[3]),
                .data_o(producer2_f_stage116_q_w)
            );
            assign producer2_f_s1_w[23:16] = producer2_f_stage116_q_w[7:0];
            wire [7:0] producer2_f_stage124_q_w;
            wire unused_producer2_f_stage124_w = ^(producer2_f_stage124_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer2_f_stage124 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer2_f_stage1_a_w[31:24]}),
                .data1_i({{0{1'b0}}, producer2_f_stage1_b_w[31:24]}),
                .select_i(producer2_f_stage1_select_w[3]),
                .data_o(producer2_f_stage124_q_w)
            );
            assign producer2_f_s1_w[31:24] = producer2_f_stage124_q_w[7:0];
            wire unused_producer2_f_stage1_select_w = ^producer2_f_stage1_select_w;
            assign producer2_f_stage1_select_w[0] = 1'b0;
            wire [15:0] producer2_f_s2_w;
            wire [15:0] producer2_f_stage2_a_w = {producer2_f_s1_w[24 +: 4],
                producer2_f_s1_w[16 +: 4],producer2_f_s1_w[8 +: 4],producer2_f_s1_w[0 +: 4]};
            wire [15:0] producer2_f_stage2_b_w = {producer2_f_s1_w[28 +: 4],
                producer2_f_s1_w[20 +: 4],producer2_f_s1_w[12 +: 4],producer2_f_s1_w[4 +: 4]};
            wire [3:0] producer2_f_stage2_select_w;
            assign producer2_f_stage2_select_w[1] = rs_w[2];
            wire [7:0] producer2_f_stage2_copy1_q_w;
            wire unused_producer2_f_stage2_copy1_w = ^(producer2_f_stage2_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer2_f_stage2_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer2_f_stage2_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{producer2_f_stage2_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(producer2_f_stage2_copy1_q_w)
            );
            assign producer2_f_stage2_select_w[2 +: 2] = producer2_f_stage2_copy1_q_w[1:0];
            wire [7:0] producer2_f_stage20_q_w;
            wire unused_producer2_f_stage20_w = ^(producer2_f_stage20_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer2_f_stage20 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer2_f_stage2_a_w[7:0]}),
                .data1_i({{0{1'b0}}, producer2_f_stage2_b_w[7:0]}),
                .select_i(producer2_f_stage2_select_w[2]),
                .data_o(producer2_f_stage20_q_w)
            );
            assign producer2_f_s2_w[7:0] = producer2_f_stage20_q_w[7:0];
            wire [7:0] producer2_f_stage28_q_w;
            wire unused_producer2_f_stage28_w = ^(producer2_f_stage28_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer2_f_stage28 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer2_f_stage2_a_w[15:8]}),
                .data1_i({{0{1'b0}}, producer2_f_stage2_b_w[15:8]}),
                .select_i(producer2_f_stage2_select_w[2]),
                .data_o(producer2_f_stage28_q_w)
            );
            assign producer2_f_s2_w[15:8] = producer2_f_stage28_q_w[7:0];
            wire unused_producer2_f_stage2_select_w = ^producer2_f_stage2_select_w;
            assign producer2_f_stage2_select_w[0] = 1'b0;
            wire [7:0] producer2_f_s3_w;
            wire [7:0] producer2_f_stage3_q_w;
            wire unused_producer2_f_stage3_w = ^(producer2_f_stage3_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_producer2_f_stage3 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, {producer2_f_s2_w[8 +: 4],producer2_f_s2_w[0 +: 4]}}),
                .data1_i({{0{1'b0}}, {producer2_f_s2_w[12 +: 4],producer2_f_s2_w[4 +: 4]}}),
                .select_i(rs_w[3]),
                .data_o(producer2_f_stage3_q_w)
            );
            assign producer2_f_s3_w = producer2_f_stage3_q_w[7:0];
            wire [3:0] producer2_f_s4_w;
            wire [7:0] producer2_f_stage4_q_w;
            wire unused_producer2_f_stage4_w = ^(producer2_f_stage4_q_w >> 4);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_producer2_f_stage4 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{4{1'b0}}, {producer2_f_s3_w[0 +: 4]}}),
                .data1_i({{4{1'b0}}, {producer2_f_s3_w[4 +: 4]}}),
                .select_i(rs_w[4]),
                .data_o(producer2_f_stage4_q_w)
            );
            assign producer2_f_s4_w = producer2_f_stage4_q_w[3:0];
            wire [7:0] producer2_integer_q_w;
            wire unused_producer2_integer_w = ^(producer2_integer_q_w >> 4);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_producer2_integer (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{4{1'b0}}, 4'd0}),
                .data1_i({{4{1'b0}}, producer2_x_s4_w}),
                .select_i(integer_w),
                .data_o(producer2_integer_q_w)
            );
            assign producer2_integer_w = producer2_integer_q_w[3:0];
            wire [7:0] producer2_domain_q_w;
            wire unused_producer2_domain_w = ^(producer2_domain_q_w >> 4);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_producer2_domain (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{4{1'b0}}, producer2_integer_w}),
                .data1_i({{4{1'b0}}, producer2_f_s4_w}),
                .select_i(domain_w),
                .data_o(producer2_domain_q_w)
            );
            assign producer2_selected_w = producer2_domain_q_w[3:0];
            assign producer_w[2] = producer2_selected_w[T-1:0];
            wire unused_producer2_w = ^(producer2_selected_w >> T);

            wire [T-1:0] tag_w = producer_w[2];
            wire [4:0] ex_hit_w;
            wire [1:0] mem_hit_w;
            wire idex0_hit_w = ex_valid_w[0] && ex_tag_w[0] == tag_w;
            assign source_idex0_hit_w[2] = idex0_hit_w;
            wire idex0_early_w = ex_class_w[0] <= 2 && !ex_late_w[0] ||
                ex_load_w[0] && ex_early_w[0];
            assign ex_hit_w[0] = idex0_hit_w && idex0_early_w;
            assign mem_hit_w[0] = idex0_hit_w && !idex0_early_w &&
                ex_load_w[0];
            assign ex_hit_w[2] = mem0_valid_i && mem0_tag_i == tag_w &&
                (mem0_class_i <= 2 || mem0_load_i || mem0_class_i == 7);
            wire idex1_hit_w = ex_valid_w[1] && ex_tag_w[1] == tag_w;
            wire idex1_early_w = ex_class_w[1] <= 2 && !ex_late_w[1] ||
                ex_load_w[1] && ex_early_w[1];
            assign ex_hit_w[1] = idex1_hit_w && idex1_early_w;
            assign mem_hit_w[1] = idex1_hit_w && !idex1_early_w &&
                ex_load_w[1];
            assign ex_hit_w[3] = mem1_valid_i && mem1_tag_i == tag_w &&
                (mem1_class_i <= 2 || mem1_load_i || mem1_class_i == 7);
            assign ex_hit_w[4] = mul_due_valid_i && mul_due_tag_i == tag_w;
            wire done_w = source2_ready_i;
            assign value_w[2] = pending_w[2] ? source2_data_i :
                domain_w ? fp_read0_data_i : {{(B-32){1'b0}},id_data2_i};
            wire operand2_available_w;
            wire operand2_deferred_w;
            wire [7:0] operand2_available_any_w = {1'b0,!pending_w[2],done_w,ex_hit_w[0],
                ex_hit_w[1],ex_hit_w[2],ex_hit_w[3],ex_hit_w[4]} + {1'b0,{7{1'b1}}};
            wire unused_operand2_available_w = ^operand2_available_any_w[6:0];
            assign operand2_available_w = operand2_available_any_w[7];
            wire [9:0] operand2_deferred_any_w = {1'b0,!pending_w[2],done_w,ex_hit_w[0],ex_hit_w[1],
                ex_hit_w[2],ex_hit_w[3],ex_hit_w[4],mem_hit_w[0],mem_hit_w[1]} + {1'b0,{9{1'b1}}};
            wire unused_operand2_deferred_w = ^operand2_deferred_any_w[8:0];
            assign operand2_deferred_w = operand2_deferred_any_w[9];
            wire [2:0] operand2_ready_fail_w = {1'b0,!(!stale_w[2]),!(operand2_available_w)} +
                {1'b0,{2{1'b1}}};
            wire unused_operand2_ready_w = ^operand2_ready_fail_w[1:0];
            assign ready_w[2] = !operand2_ready_fail_w[2];

            wire [2:0] operand2_defer_fail_w = {1'b0,!(!stale_w[2]),!(operand2_deferred_w)} + {1'b0,
                {2{1'b1}}};
            wire unused_operand2_defer_w = ^operand2_defer_fail_w[1:0];
            assign defer_w[2] = !operand2_defer_fail_w[2];

            wire select_id_w = !pending_w[2] || done_w;
            assign ex_select_w[2] = select_id_w ? 6'b000001 :
                {ex_hit_w[4], ex_hit_w[3:2], ex_hit_w[1:0], 1'b0};
            assign mem_select_w[2] = |mem_hit_w[1:0] && !ready_w[2] ?
                {mem_hit_w[1:0], 3'b000} : 5'b00001;
        end
    endgenerate
    generate
        begin : g_source3
            wire [4:0] rs_w = operand_rs_w[3];
            wire domain_w = operand_domain_w[3];
            wire used_w = operand_used_w[3];
            wire integer_w = !domain_w && rs_w != 0;
            assign pending_w[3] = used_w && (domain_w ? f_pending_w[rs_w] :
                integer_w && x_pending_w[rs_w]);
            assign stale_w[3] = used_w && (domain_w ? f_stale_w[rs_w] :
                integer_w && x_stale_w[rs_w]);
            wire [3:0] producer3_integer_w;
            wire [3:0] producer3_selected_w;
            wire [63:0] producer3_x_s0_w;
            wire [63:0] producer3_x_stage0_a_w = {{{(4-T){1'b0}},x_tag_w[30]},{{(4-T){1'b0}},
                x_tag_w[28]},{{(4-T){1'b0}},x_tag_w[26]},{{(4-T){1'b0}},x_tag_w[24]},{{(4-T){1'b0}},
                x_tag_w[22]},{{(4-T){1'b0}},x_tag_w[20]},{{(4-T){1'b0}},x_tag_w[18]},{{(4-T){1'b0}},
                x_tag_w[16]},{{(4-T){1'b0}},x_tag_w[14]},{{(4-T){1'b0}},x_tag_w[12]},{{(4-T){1'b0}},
                x_tag_w[10]},{{(4-T){1'b0}},x_tag_w[8]},{{(4-T){1'b0}},x_tag_w[6]},{{(4-T){1'b0}},
                x_tag_w[4]},{{(4-T){1'b0}},x_tag_w[2]},{{(4-T){1'b0}},x_tag_w[0]}};
            wire [63:0] producer3_x_stage0_b_w = {{{(4-T){1'b0}},x_tag_w[31]},{{(4-T){1'b0}},
                x_tag_w[29]},{{(4-T){1'b0}},x_tag_w[27]},{{(4-T){1'b0}},x_tag_w[25]},{{(4-T){1'b0}},
                x_tag_w[23]},{{(4-T){1'b0}},x_tag_w[21]},{{(4-T){1'b0}},x_tag_w[19]},{{(4-T){1'b0}},
                x_tag_w[17]},{{(4-T){1'b0}},x_tag_w[15]},{{(4-T){1'b0}},x_tag_w[13]},{{(4-T){1'b0}},
                x_tag_w[11]},{{(4-T){1'b0}},x_tag_w[9]},{{(4-T){1'b0}},x_tag_w[7]},{{(4-T){1'b0}},
                x_tag_w[5]},{{(4-T){1'b0}},x_tag_w[3]},{{(4-T){1'b0}},x_tag_w[1]}};
            wire [7:0] producer3_x_stage0_select_w;
            assign producer3_x_stage0_select_w[1] = rs_w[0];
            wire [7:0] producer3_x_stage0_copy1_q_w;
            wire unused_producer3_x_stage0_copy1_w = ^(producer3_x_stage0_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer3_x_stage0_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer3_x_stage0_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{producer3_x_stage0_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(producer3_x_stage0_copy1_q_w)
            );
            assign producer3_x_stage0_select_w[2 +: 2] = producer3_x_stage0_copy1_q_w[1:0];
            wire [7:0] producer3_x_stage0_copy2_q_w;
            wire unused_producer3_x_stage0_copy2_w = ^(producer3_x_stage0_copy2_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer3_x_stage0_copy2 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer3_x_stage0_select_w[2]}}}),
                .data1_i({{6{1'b0}}, {2{producer3_x_stage0_select_w[2]}}}),
                .select_i(1'b0),
                .data_o(producer3_x_stage0_copy2_q_w)
            );
            assign producer3_x_stage0_select_w[4 +: 2] = producer3_x_stage0_copy2_q_w[1:0];
            wire [7:0] producer3_x_stage0_copy3_q_w;
            wire unused_producer3_x_stage0_copy3_w = ^(producer3_x_stage0_copy3_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer3_x_stage0_copy3 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer3_x_stage0_select_w[3]}}}),
                .data1_i({{6{1'b0}}, {2{producer3_x_stage0_select_w[3]}}}),
                .select_i(1'b0),
                .data_o(producer3_x_stage0_copy3_q_w)
            );
            assign producer3_x_stage0_select_w[6 +: 2] = producer3_x_stage0_copy3_q_w[1:0];
            wire [7:0] producer3_x_stage00_q_w;
            wire unused_producer3_x_stage00_w = ^(producer3_x_stage00_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer3_x_stage00 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer3_x_stage0_a_w[7:0]}),
                .data1_i({{0{1'b0}}, producer3_x_stage0_b_w[7:0]}),
                .select_i(producer3_x_stage0_select_w[4]),
                .data_o(producer3_x_stage00_q_w)
            );
            assign producer3_x_s0_w[7:0] = producer3_x_stage00_q_w[7:0];
            wire [7:0] producer3_x_stage08_q_w;
            wire unused_producer3_x_stage08_w = ^(producer3_x_stage08_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer3_x_stage08 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer3_x_stage0_a_w[15:8]}),
                .data1_i({{0{1'b0}}, producer3_x_stage0_b_w[15:8]}),
                .select_i(producer3_x_stage0_select_w[4]),
                .data_o(producer3_x_stage08_q_w)
            );
            assign producer3_x_s0_w[15:8] = producer3_x_stage08_q_w[7:0];
            wire [7:0] producer3_x_stage016_q_w;
            wire unused_producer3_x_stage016_w = ^(producer3_x_stage016_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer3_x_stage016 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer3_x_stage0_a_w[23:16]}),
                .data1_i({{0{1'b0}}, producer3_x_stage0_b_w[23:16]}),
                .select_i(producer3_x_stage0_select_w[5]),
                .data_o(producer3_x_stage016_q_w)
            );
            assign producer3_x_s0_w[23:16] = producer3_x_stage016_q_w[7:0];
            wire [7:0] producer3_x_stage024_q_w;
            wire unused_producer3_x_stage024_w = ^(producer3_x_stage024_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer3_x_stage024 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer3_x_stage0_a_w[31:24]}),
                .data1_i({{0{1'b0}}, producer3_x_stage0_b_w[31:24]}),
                .select_i(producer3_x_stage0_select_w[5]),
                .data_o(producer3_x_stage024_q_w)
            );
            assign producer3_x_s0_w[31:24] = producer3_x_stage024_q_w[7:0];
            wire [7:0] producer3_x_stage032_q_w;
            wire unused_producer3_x_stage032_w = ^(producer3_x_stage032_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer3_x_stage032 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer3_x_stage0_a_w[39:32]}),
                .data1_i({{0{1'b0}}, producer3_x_stage0_b_w[39:32]}),
                .select_i(producer3_x_stage0_select_w[6]),
                .data_o(producer3_x_stage032_q_w)
            );
            assign producer3_x_s0_w[39:32] = producer3_x_stage032_q_w[7:0];
            wire [7:0] producer3_x_stage040_q_w;
            wire unused_producer3_x_stage040_w = ^(producer3_x_stage040_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer3_x_stage040 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer3_x_stage0_a_w[47:40]}),
                .data1_i({{0{1'b0}}, producer3_x_stage0_b_w[47:40]}),
                .select_i(producer3_x_stage0_select_w[6]),
                .data_o(producer3_x_stage040_q_w)
            );
            assign producer3_x_s0_w[47:40] = producer3_x_stage040_q_w[7:0];
            wire [7:0] producer3_x_stage048_q_w;
            wire unused_producer3_x_stage048_w = ^(producer3_x_stage048_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer3_x_stage048 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer3_x_stage0_a_w[55:48]}),
                .data1_i({{0{1'b0}}, producer3_x_stage0_b_w[55:48]}),
                .select_i(producer3_x_stage0_select_w[7]),
                .data_o(producer3_x_stage048_q_w)
            );
            assign producer3_x_s0_w[55:48] = producer3_x_stage048_q_w[7:0];
            wire [7:0] producer3_x_stage056_q_w;
            wire unused_producer3_x_stage056_w = ^(producer3_x_stage056_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer3_x_stage056 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer3_x_stage0_a_w[63:56]}),
                .data1_i({{0{1'b0}}, producer3_x_stage0_b_w[63:56]}),
                .select_i(producer3_x_stage0_select_w[7]),
                .data_o(producer3_x_stage056_q_w)
            );
            assign producer3_x_s0_w[63:56] = producer3_x_stage056_q_w[7:0];
            wire unused_producer3_x_stage0_select_w = ^producer3_x_stage0_select_w;
            assign producer3_x_stage0_select_w[0] = 1'b0;
            wire [31:0] producer3_x_s1_w;
            wire [31:0] producer3_x_stage1_a_w = {producer3_x_s0_w[56 +: 4],
                producer3_x_s0_w[48 +: 4],producer3_x_s0_w[40 +: 4],producer3_x_s0_w[32 +: 4],
                producer3_x_s0_w[24 +: 4],producer3_x_s0_w[16 +: 4],producer3_x_s0_w[8 +: 4],
                producer3_x_s0_w[0 +: 4]};
            wire [31:0] producer3_x_stage1_b_w = {producer3_x_s0_w[60 +: 4],
                producer3_x_s0_w[52 +: 4],producer3_x_s0_w[44 +: 4],producer3_x_s0_w[36 +: 4],
                producer3_x_s0_w[28 +: 4],producer3_x_s0_w[20 +: 4],producer3_x_s0_w[12 +: 4],
                producer3_x_s0_w[4 +: 4]};
            wire [3:0] producer3_x_stage1_select_w;
            assign producer3_x_stage1_select_w[1] = rs_w[1];
            wire [7:0] producer3_x_stage1_copy1_q_w;
            wire unused_producer3_x_stage1_copy1_w = ^(producer3_x_stage1_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer3_x_stage1_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer3_x_stage1_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{producer3_x_stage1_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(producer3_x_stage1_copy1_q_w)
            );
            assign producer3_x_stage1_select_w[2 +: 2] = producer3_x_stage1_copy1_q_w[1:0];
            wire [7:0] producer3_x_stage10_q_w;
            wire unused_producer3_x_stage10_w = ^(producer3_x_stage10_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer3_x_stage10 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer3_x_stage1_a_w[7:0]}),
                .data1_i({{0{1'b0}}, producer3_x_stage1_b_w[7:0]}),
                .select_i(producer3_x_stage1_select_w[2]),
                .data_o(producer3_x_stage10_q_w)
            );
            assign producer3_x_s1_w[7:0] = producer3_x_stage10_q_w[7:0];
            wire [7:0] producer3_x_stage18_q_w;
            wire unused_producer3_x_stage18_w = ^(producer3_x_stage18_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer3_x_stage18 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer3_x_stage1_a_w[15:8]}),
                .data1_i({{0{1'b0}}, producer3_x_stage1_b_w[15:8]}),
                .select_i(producer3_x_stage1_select_w[2]),
                .data_o(producer3_x_stage18_q_w)
            );
            assign producer3_x_s1_w[15:8] = producer3_x_stage18_q_w[7:0];
            wire [7:0] producer3_x_stage116_q_w;
            wire unused_producer3_x_stage116_w = ^(producer3_x_stage116_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer3_x_stage116 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer3_x_stage1_a_w[23:16]}),
                .data1_i({{0{1'b0}}, producer3_x_stage1_b_w[23:16]}),
                .select_i(producer3_x_stage1_select_w[3]),
                .data_o(producer3_x_stage116_q_w)
            );
            assign producer3_x_s1_w[23:16] = producer3_x_stage116_q_w[7:0];
            wire [7:0] producer3_x_stage124_q_w;
            wire unused_producer3_x_stage124_w = ^(producer3_x_stage124_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer3_x_stage124 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer3_x_stage1_a_w[31:24]}),
                .data1_i({{0{1'b0}}, producer3_x_stage1_b_w[31:24]}),
                .select_i(producer3_x_stage1_select_w[3]),
                .data_o(producer3_x_stage124_q_w)
            );
            assign producer3_x_s1_w[31:24] = producer3_x_stage124_q_w[7:0];
            wire unused_producer3_x_stage1_select_w = ^producer3_x_stage1_select_w;
            assign producer3_x_stage1_select_w[0] = 1'b0;
            wire [15:0] producer3_x_s2_w;
            wire [15:0] producer3_x_stage2_a_w = {producer3_x_s1_w[24 +: 4],
                producer3_x_s1_w[16 +: 4],producer3_x_s1_w[8 +: 4],producer3_x_s1_w[0 +: 4]};
            wire [15:0] producer3_x_stage2_b_w = {producer3_x_s1_w[28 +: 4],
                producer3_x_s1_w[20 +: 4],producer3_x_s1_w[12 +: 4],producer3_x_s1_w[4 +: 4]};
            wire [3:0] producer3_x_stage2_select_w;
            assign producer3_x_stage2_select_w[1] = rs_w[2];
            wire [7:0] producer3_x_stage2_copy1_q_w;
            wire unused_producer3_x_stage2_copy1_w = ^(producer3_x_stage2_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer3_x_stage2_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer3_x_stage2_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{producer3_x_stage2_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(producer3_x_stage2_copy1_q_w)
            );
            assign producer3_x_stage2_select_w[2 +: 2] = producer3_x_stage2_copy1_q_w[1:0];
            wire [7:0] producer3_x_stage20_q_w;
            wire unused_producer3_x_stage20_w = ^(producer3_x_stage20_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer3_x_stage20 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer3_x_stage2_a_w[7:0]}),
                .data1_i({{0{1'b0}}, producer3_x_stage2_b_w[7:0]}),
                .select_i(producer3_x_stage2_select_w[2]),
                .data_o(producer3_x_stage20_q_w)
            );
            assign producer3_x_s2_w[7:0] = producer3_x_stage20_q_w[7:0];
            wire [7:0] producer3_x_stage28_q_w;
            wire unused_producer3_x_stage28_w = ^(producer3_x_stage28_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer3_x_stage28 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer3_x_stage2_a_w[15:8]}),
                .data1_i({{0{1'b0}}, producer3_x_stage2_b_w[15:8]}),
                .select_i(producer3_x_stage2_select_w[2]),
                .data_o(producer3_x_stage28_q_w)
            );
            assign producer3_x_s2_w[15:8] = producer3_x_stage28_q_w[7:0];
            wire unused_producer3_x_stage2_select_w = ^producer3_x_stage2_select_w;
            assign producer3_x_stage2_select_w[0] = 1'b0;
            wire [7:0] producer3_x_s3_w;
            wire [7:0] producer3_x_stage3_q_w;
            wire unused_producer3_x_stage3_w = ^(producer3_x_stage3_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_producer3_x_stage3 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, {producer3_x_s2_w[8 +: 4],producer3_x_s2_w[0 +: 4]}}),
                .data1_i({{0{1'b0}}, {producer3_x_s2_w[12 +: 4],producer3_x_s2_w[4 +: 4]}}),
                .select_i(rs_w[3]),
                .data_o(producer3_x_stage3_q_w)
            );
            assign producer3_x_s3_w = producer3_x_stage3_q_w[7:0];
            wire [3:0] producer3_x_s4_w;
            wire [7:0] producer3_x_stage4_q_w;
            wire unused_producer3_x_stage4_w = ^(producer3_x_stage4_q_w >> 4);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_producer3_x_stage4 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{4{1'b0}}, {producer3_x_s3_w[0 +: 4]}}),
                .data1_i({{4{1'b0}}, {producer3_x_s3_w[4 +: 4]}}),
                .select_i(rs_w[4]),
                .data_o(producer3_x_stage4_q_w)
            );
            assign producer3_x_s4_w = producer3_x_stage4_q_w[3:0];
            wire [63:0] producer3_f_s0_w;
            wire [63:0] producer3_f_stage0_a_w = {{{(4-T){1'b0}},f_tag_w[30]},{{(4-T){1'b0}},
                f_tag_w[28]},{{(4-T){1'b0}},f_tag_w[26]},{{(4-T){1'b0}},f_tag_w[24]},{{(4-T){1'b0}},
                f_tag_w[22]},{{(4-T){1'b0}},f_tag_w[20]},{{(4-T){1'b0}},f_tag_w[18]},{{(4-T){1'b0}},
                f_tag_w[16]},{{(4-T){1'b0}},f_tag_w[14]},{{(4-T){1'b0}},f_tag_w[12]},{{(4-T){1'b0}},
                f_tag_w[10]},{{(4-T){1'b0}},f_tag_w[8]},{{(4-T){1'b0}},f_tag_w[6]},{{(4-T){1'b0}},
                f_tag_w[4]},{{(4-T){1'b0}},f_tag_w[2]},{{(4-T){1'b0}},f_tag_w[0]}};
            wire [63:0] producer3_f_stage0_b_w = {{{(4-T){1'b0}},f_tag_w[31]},{{(4-T){1'b0}},
                f_tag_w[29]},{{(4-T){1'b0}},f_tag_w[27]},{{(4-T){1'b0}},f_tag_w[25]},{{(4-T){1'b0}},
                f_tag_w[23]},{{(4-T){1'b0}},f_tag_w[21]},{{(4-T){1'b0}},f_tag_w[19]},{{(4-T){1'b0}},
                f_tag_w[17]},{{(4-T){1'b0}},f_tag_w[15]},{{(4-T){1'b0}},f_tag_w[13]},{{(4-T){1'b0}},
                f_tag_w[11]},{{(4-T){1'b0}},f_tag_w[9]},{{(4-T){1'b0}},f_tag_w[7]},{{(4-T){1'b0}},
                f_tag_w[5]},{{(4-T){1'b0}},f_tag_w[3]},{{(4-T){1'b0}},f_tag_w[1]}};
            wire [7:0] producer3_f_stage0_select_w;
            assign producer3_f_stage0_select_w[1] = rs_w[0];
            wire [7:0] producer3_f_stage0_copy1_q_w;
            wire unused_producer3_f_stage0_copy1_w = ^(producer3_f_stage0_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer3_f_stage0_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer3_f_stage0_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{producer3_f_stage0_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(producer3_f_stage0_copy1_q_w)
            );
            assign producer3_f_stage0_select_w[2 +: 2] = producer3_f_stage0_copy1_q_w[1:0];
            wire [7:0] producer3_f_stage0_copy2_q_w;
            wire unused_producer3_f_stage0_copy2_w = ^(producer3_f_stage0_copy2_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer3_f_stage0_copy2 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer3_f_stage0_select_w[2]}}}),
                .data1_i({{6{1'b0}}, {2{producer3_f_stage0_select_w[2]}}}),
                .select_i(1'b0),
                .data_o(producer3_f_stage0_copy2_q_w)
            );
            assign producer3_f_stage0_select_w[4 +: 2] = producer3_f_stage0_copy2_q_w[1:0];
            wire [7:0] producer3_f_stage0_copy3_q_w;
            wire unused_producer3_f_stage0_copy3_w = ^(producer3_f_stage0_copy3_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer3_f_stage0_copy3 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer3_f_stage0_select_w[3]}}}),
                .data1_i({{6{1'b0}}, {2{producer3_f_stage0_select_w[3]}}}),
                .select_i(1'b0),
                .data_o(producer3_f_stage0_copy3_q_w)
            );
            assign producer3_f_stage0_select_w[6 +: 2] = producer3_f_stage0_copy3_q_w[1:0];
            wire [7:0] producer3_f_stage00_q_w;
            wire unused_producer3_f_stage00_w = ^(producer3_f_stage00_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer3_f_stage00 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer3_f_stage0_a_w[7:0]}),
                .data1_i({{0{1'b0}}, producer3_f_stage0_b_w[7:0]}),
                .select_i(producer3_f_stage0_select_w[4]),
                .data_o(producer3_f_stage00_q_w)
            );
            assign producer3_f_s0_w[7:0] = producer3_f_stage00_q_w[7:0];
            wire [7:0] producer3_f_stage08_q_w;
            wire unused_producer3_f_stage08_w = ^(producer3_f_stage08_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer3_f_stage08 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer3_f_stage0_a_w[15:8]}),
                .data1_i({{0{1'b0}}, producer3_f_stage0_b_w[15:8]}),
                .select_i(producer3_f_stage0_select_w[4]),
                .data_o(producer3_f_stage08_q_w)
            );
            assign producer3_f_s0_w[15:8] = producer3_f_stage08_q_w[7:0];
            wire [7:0] producer3_f_stage016_q_w;
            wire unused_producer3_f_stage016_w = ^(producer3_f_stage016_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer3_f_stage016 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer3_f_stage0_a_w[23:16]}),
                .data1_i({{0{1'b0}}, producer3_f_stage0_b_w[23:16]}),
                .select_i(producer3_f_stage0_select_w[5]),
                .data_o(producer3_f_stage016_q_w)
            );
            assign producer3_f_s0_w[23:16] = producer3_f_stage016_q_w[7:0];
            wire [7:0] producer3_f_stage024_q_w;
            wire unused_producer3_f_stage024_w = ^(producer3_f_stage024_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer3_f_stage024 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer3_f_stage0_a_w[31:24]}),
                .data1_i({{0{1'b0}}, producer3_f_stage0_b_w[31:24]}),
                .select_i(producer3_f_stage0_select_w[5]),
                .data_o(producer3_f_stage024_q_w)
            );
            assign producer3_f_s0_w[31:24] = producer3_f_stage024_q_w[7:0];
            wire [7:0] producer3_f_stage032_q_w;
            wire unused_producer3_f_stage032_w = ^(producer3_f_stage032_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer3_f_stage032 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer3_f_stage0_a_w[39:32]}),
                .data1_i({{0{1'b0}}, producer3_f_stage0_b_w[39:32]}),
                .select_i(producer3_f_stage0_select_w[6]),
                .data_o(producer3_f_stage032_q_w)
            );
            assign producer3_f_s0_w[39:32] = producer3_f_stage032_q_w[7:0];
            wire [7:0] producer3_f_stage040_q_w;
            wire unused_producer3_f_stage040_w = ^(producer3_f_stage040_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer3_f_stage040 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer3_f_stage0_a_w[47:40]}),
                .data1_i({{0{1'b0}}, producer3_f_stage0_b_w[47:40]}),
                .select_i(producer3_f_stage0_select_w[6]),
                .data_o(producer3_f_stage040_q_w)
            );
            assign producer3_f_s0_w[47:40] = producer3_f_stage040_q_w[7:0];
            wire [7:0] producer3_f_stage048_q_w;
            wire unused_producer3_f_stage048_w = ^(producer3_f_stage048_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer3_f_stage048 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer3_f_stage0_a_w[55:48]}),
                .data1_i({{0{1'b0}}, producer3_f_stage0_b_w[55:48]}),
                .select_i(producer3_f_stage0_select_w[7]),
                .data_o(producer3_f_stage048_q_w)
            );
            assign producer3_f_s0_w[55:48] = producer3_f_stage048_q_w[7:0];
            wire [7:0] producer3_f_stage056_q_w;
            wire unused_producer3_f_stage056_w = ^(producer3_f_stage056_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer3_f_stage056 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer3_f_stage0_a_w[63:56]}),
                .data1_i({{0{1'b0}}, producer3_f_stage0_b_w[63:56]}),
                .select_i(producer3_f_stage0_select_w[7]),
                .data_o(producer3_f_stage056_q_w)
            );
            assign producer3_f_s0_w[63:56] = producer3_f_stage056_q_w[7:0];
            wire unused_producer3_f_stage0_select_w = ^producer3_f_stage0_select_w;
            assign producer3_f_stage0_select_w[0] = 1'b0;
            wire [31:0] producer3_f_s1_w;
            wire [31:0] producer3_f_stage1_a_w = {producer3_f_s0_w[56 +: 4],
                producer3_f_s0_w[48 +: 4],producer3_f_s0_w[40 +: 4],producer3_f_s0_w[32 +: 4],
                producer3_f_s0_w[24 +: 4],producer3_f_s0_w[16 +: 4],producer3_f_s0_w[8 +: 4],
                producer3_f_s0_w[0 +: 4]};
            wire [31:0] producer3_f_stage1_b_w = {producer3_f_s0_w[60 +: 4],
                producer3_f_s0_w[52 +: 4],producer3_f_s0_w[44 +: 4],producer3_f_s0_w[36 +: 4],
                producer3_f_s0_w[28 +: 4],producer3_f_s0_w[20 +: 4],producer3_f_s0_w[12 +: 4],
                producer3_f_s0_w[4 +: 4]};
            wire [3:0] producer3_f_stage1_select_w;
            assign producer3_f_stage1_select_w[1] = rs_w[1];
            wire [7:0] producer3_f_stage1_copy1_q_w;
            wire unused_producer3_f_stage1_copy1_w = ^(producer3_f_stage1_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer3_f_stage1_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer3_f_stage1_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{producer3_f_stage1_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(producer3_f_stage1_copy1_q_w)
            );
            assign producer3_f_stage1_select_w[2 +: 2] = producer3_f_stage1_copy1_q_w[1:0];
            wire [7:0] producer3_f_stage10_q_w;
            wire unused_producer3_f_stage10_w = ^(producer3_f_stage10_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer3_f_stage10 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer3_f_stage1_a_w[7:0]}),
                .data1_i({{0{1'b0}}, producer3_f_stage1_b_w[7:0]}),
                .select_i(producer3_f_stage1_select_w[2]),
                .data_o(producer3_f_stage10_q_w)
            );
            assign producer3_f_s1_w[7:0] = producer3_f_stage10_q_w[7:0];
            wire [7:0] producer3_f_stage18_q_w;
            wire unused_producer3_f_stage18_w = ^(producer3_f_stage18_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer3_f_stage18 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer3_f_stage1_a_w[15:8]}),
                .data1_i({{0{1'b0}}, producer3_f_stage1_b_w[15:8]}),
                .select_i(producer3_f_stage1_select_w[2]),
                .data_o(producer3_f_stage18_q_w)
            );
            assign producer3_f_s1_w[15:8] = producer3_f_stage18_q_w[7:0];
            wire [7:0] producer3_f_stage116_q_w;
            wire unused_producer3_f_stage116_w = ^(producer3_f_stage116_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer3_f_stage116 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer3_f_stage1_a_w[23:16]}),
                .data1_i({{0{1'b0}}, producer3_f_stage1_b_w[23:16]}),
                .select_i(producer3_f_stage1_select_w[3]),
                .data_o(producer3_f_stage116_q_w)
            );
            assign producer3_f_s1_w[23:16] = producer3_f_stage116_q_w[7:0];
            wire [7:0] producer3_f_stage124_q_w;
            wire unused_producer3_f_stage124_w = ^(producer3_f_stage124_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer3_f_stage124 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer3_f_stage1_a_w[31:24]}),
                .data1_i({{0{1'b0}}, producer3_f_stage1_b_w[31:24]}),
                .select_i(producer3_f_stage1_select_w[3]),
                .data_o(producer3_f_stage124_q_w)
            );
            assign producer3_f_s1_w[31:24] = producer3_f_stage124_q_w[7:0];
            wire unused_producer3_f_stage1_select_w = ^producer3_f_stage1_select_w;
            assign producer3_f_stage1_select_w[0] = 1'b0;
            wire [15:0] producer3_f_s2_w;
            wire [15:0] producer3_f_stage2_a_w = {producer3_f_s1_w[24 +: 4],
                producer3_f_s1_w[16 +: 4],producer3_f_s1_w[8 +: 4],producer3_f_s1_w[0 +: 4]};
            wire [15:0] producer3_f_stage2_b_w = {producer3_f_s1_w[28 +: 4],
                producer3_f_s1_w[20 +: 4],producer3_f_s1_w[12 +: 4],producer3_f_s1_w[4 +: 4]};
            wire [3:0] producer3_f_stage2_select_w;
            assign producer3_f_stage2_select_w[1] = rs_w[2];
            wire [7:0] producer3_f_stage2_copy1_q_w;
            wire unused_producer3_f_stage2_copy1_w = ^(producer3_f_stage2_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer3_f_stage2_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer3_f_stage2_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{producer3_f_stage2_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(producer3_f_stage2_copy1_q_w)
            );
            assign producer3_f_stage2_select_w[2 +: 2] = producer3_f_stage2_copy1_q_w[1:0];
            wire [7:0] producer3_f_stage20_q_w;
            wire unused_producer3_f_stage20_w = ^(producer3_f_stage20_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer3_f_stage20 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer3_f_stage2_a_w[7:0]}),
                .data1_i({{0{1'b0}}, producer3_f_stage2_b_w[7:0]}),
                .select_i(producer3_f_stage2_select_w[2]),
                .data_o(producer3_f_stage20_q_w)
            );
            assign producer3_f_s2_w[7:0] = producer3_f_stage20_q_w[7:0];
            wire [7:0] producer3_f_stage28_q_w;
            wire unused_producer3_f_stage28_w = ^(producer3_f_stage28_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer3_f_stage28 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer3_f_stage2_a_w[15:8]}),
                .data1_i({{0{1'b0}}, producer3_f_stage2_b_w[15:8]}),
                .select_i(producer3_f_stage2_select_w[2]),
                .data_o(producer3_f_stage28_q_w)
            );
            assign producer3_f_s2_w[15:8] = producer3_f_stage28_q_w[7:0];
            wire unused_producer3_f_stage2_select_w = ^producer3_f_stage2_select_w;
            assign producer3_f_stage2_select_w[0] = 1'b0;
            wire [7:0] producer3_f_s3_w;
            wire [7:0] producer3_f_stage3_q_w;
            wire unused_producer3_f_stage3_w = ^(producer3_f_stage3_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_producer3_f_stage3 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, {producer3_f_s2_w[8 +: 4],producer3_f_s2_w[0 +: 4]}}),
                .data1_i({{0{1'b0}}, {producer3_f_s2_w[12 +: 4],producer3_f_s2_w[4 +: 4]}}),
                .select_i(rs_w[3]),
                .data_o(producer3_f_stage3_q_w)
            );
            assign producer3_f_s3_w = producer3_f_stage3_q_w[7:0];
            wire [3:0] producer3_f_s4_w;
            wire [7:0] producer3_f_stage4_q_w;
            wire unused_producer3_f_stage4_w = ^(producer3_f_stage4_q_w >> 4);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_producer3_f_stage4 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{4{1'b0}}, {producer3_f_s3_w[0 +: 4]}}),
                .data1_i({{4{1'b0}}, {producer3_f_s3_w[4 +: 4]}}),
                .select_i(rs_w[4]),
                .data_o(producer3_f_stage4_q_w)
            );
            assign producer3_f_s4_w = producer3_f_stage4_q_w[3:0];
            wire [7:0] producer3_integer_q_w;
            wire unused_producer3_integer_w = ^(producer3_integer_q_w >> 4);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_producer3_integer (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{4{1'b0}}, 4'd0}),
                .data1_i({{4{1'b0}}, producer3_x_s4_w}),
                .select_i(integer_w),
                .data_o(producer3_integer_q_w)
            );
            assign producer3_integer_w = producer3_integer_q_w[3:0];
            wire [7:0] producer3_domain_q_w;
            wire unused_producer3_domain_w = ^(producer3_domain_q_w >> 4);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_producer3_domain (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{4{1'b0}}, producer3_integer_w}),
                .data1_i({{4{1'b0}}, producer3_f_s4_w}),
                .select_i(domain_w),
                .data_o(producer3_domain_q_w)
            );
            assign producer3_selected_w = producer3_domain_q_w[3:0];
            assign producer_w[3] = producer3_selected_w[T-1:0];
            wire unused_producer3_w = ^(producer3_selected_w >> T);

            wire [T-1:0] tag_w = producer_w[3];
            wire [4:0] ex_hit_w;
            wire [1:0] mem_hit_w;
            wire idex0_hit_w = ex_valid_w[0] && ex_tag_w[0] == tag_w;
            assign source_idex0_hit_w[3] = idex0_hit_w;
            wire idex0_early_w = ex_class_w[0] <= 2 && !ex_late_w[0] ||
                ex_load_w[0] && ex_early_w[0];
            assign ex_hit_w[0] = idex0_hit_w && idex0_early_w;
            assign mem_hit_w[0] = idex0_hit_w && !idex0_early_w &&
                ex_load_w[0];
            assign ex_hit_w[2] = mem0_valid_i && mem0_tag_i == tag_w &&
                (mem0_class_i <= 2 || mem0_load_i || mem0_class_i == 7);
            wire idex1_hit_w = ex_valid_w[1] && ex_tag_w[1] == tag_w;
            wire idex1_early_w = ex_class_w[1] <= 2 && !ex_late_w[1] ||
                ex_load_w[1] && ex_early_w[1];
            assign ex_hit_w[1] = idex1_hit_w && idex1_early_w;
            assign mem_hit_w[1] = idex1_hit_w && !idex1_early_w &&
                ex_load_w[1];
            assign ex_hit_w[3] = mem1_valid_i && mem1_tag_i == tag_w &&
                (mem1_class_i <= 2 || mem1_load_i || mem1_class_i == 7);
            assign ex_hit_w[4] = mul_due_valid_i && mul_due_tag_i == tag_w;
            wire done_w = source3_ready_i;
            assign value_w[3] = pending_w[3] ? source3_data_i :
                domain_w ? fp_read1_data_i : {{(B-32){1'b0}},id_data3_i};
            wire operand3_available_w;
            wire operand3_deferred_w;
            wire [7:0] operand3_available_any_w = {1'b0,!pending_w[3],done_w,ex_hit_w[0],
                ex_hit_w[1],ex_hit_w[2],ex_hit_w[3],ex_hit_w[4]} + {1'b0,{7{1'b1}}};
            wire unused_operand3_available_w = ^operand3_available_any_w[6:0];
            assign operand3_available_w = operand3_available_any_w[7];
            wire [9:0] operand3_deferred_any_w = {1'b0,!pending_w[3],done_w,ex_hit_w[0],ex_hit_w[1],
                ex_hit_w[2],ex_hit_w[3],ex_hit_w[4],mem_hit_w[0],mem_hit_w[1]} + {1'b0,{9{1'b1}}};
            wire unused_operand3_deferred_w = ^operand3_deferred_any_w[8:0];
            assign operand3_deferred_w = operand3_deferred_any_w[9];
            wire [2:0] operand3_ready_fail_w = {1'b0,!(!stale_w[3]),!(operand3_available_w)} +
                {1'b0,{2{1'b1}}};
            wire unused_operand3_ready_w = ^operand3_ready_fail_w[1:0];
            assign ready_w[3] = !operand3_ready_fail_w[2];

            wire [2:0] operand3_defer_fail_w = {1'b0,!(!stale_w[3]),!(operand3_deferred_w)} + {1'b0,
                {2{1'b1}}};
            wire unused_operand3_defer_w = ^operand3_defer_fail_w[1:0];
            assign defer_w[3] = !operand3_defer_fail_w[2];

            wire select_id_w = !pending_w[3] || done_w;
            assign ex_select_w[3] = select_id_w ? 6'b000001 :
                {ex_hit_w[4], ex_hit_w[3:2], ex_hit_w[1:0], 1'b0};
            assign mem_select_w[3] = |mem_hit_w[1:0] && !ready_w[3] ?
                {mem_hit_w[1:0], 3'b000} : 5'b00001;
        end
    endgenerate
    generate
        begin : g_source4
            wire [4:0] rs_w = operand_rs_w[4];
            wire domain_w = operand_domain_w[4];
            wire used_w = operand_used_w[4];
            wire integer_w = !domain_w && rs_w != 0;
            assign pending_w[4] = used_w && (domain_w ? f_pending_w[rs_w] :
                integer_w && x_pending_w[rs_w]);
            assign stale_w[4] = used_w && (domain_w ? f_stale_w[rs_w] :
                integer_w && x_stale_w[rs_w]);
            wire [3:0] producer4_integer_w;
            wire [3:0] producer4_selected_w;
            wire [63:0] producer4_x_s0_w;
            wire [63:0] producer4_x_stage0_a_w = {{{(4-T){1'b0}},x_tag_w[30]},{{(4-T){1'b0}},
                x_tag_w[28]},{{(4-T){1'b0}},x_tag_w[26]},{{(4-T){1'b0}},x_tag_w[24]},{{(4-T){1'b0}},
                x_tag_w[22]},{{(4-T){1'b0}},x_tag_w[20]},{{(4-T){1'b0}},x_tag_w[18]},{{(4-T){1'b0}},
                x_tag_w[16]},{{(4-T){1'b0}},x_tag_w[14]},{{(4-T){1'b0}},x_tag_w[12]},{{(4-T){1'b0}},
                x_tag_w[10]},{{(4-T){1'b0}},x_tag_w[8]},{{(4-T){1'b0}},x_tag_w[6]},{{(4-T){1'b0}},
                x_tag_w[4]},{{(4-T){1'b0}},x_tag_w[2]},{{(4-T){1'b0}},x_tag_w[0]}};
            wire [63:0] producer4_x_stage0_b_w = {{{(4-T){1'b0}},x_tag_w[31]},{{(4-T){1'b0}},
                x_tag_w[29]},{{(4-T){1'b0}},x_tag_w[27]},{{(4-T){1'b0}},x_tag_w[25]},{{(4-T){1'b0}},
                x_tag_w[23]},{{(4-T){1'b0}},x_tag_w[21]},{{(4-T){1'b0}},x_tag_w[19]},{{(4-T){1'b0}},
                x_tag_w[17]},{{(4-T){1'b0}},x_tag_w[15]},{{(4-T){1'b0}},x_tag_w[13]},{{(4-T){1'b0}},
                x_tag_w[11]},{{(4-T){1'b0}},x_tag_w[9]},{{(4-T){1'b0}},x_tag_w[7]},{{(4-T){1'b0}},
                x_tag_w[5]},{{(4-T){1'b0}},x_tag_w[3]},{{(4-T){1'b0}},x_tag_w[1]}};
            wire [7:0] producer4_x_stage0_select_w;
            assign producer4_x_stage0_select_w[1] = rs_w[0];
            wire [7:0] producer4_x_stage0_copy1_q_w;
            wire unused_producer4_x_stage0_copy1_w = ^(producer4_x_stage0_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer4_x_stage0_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer4_x_stage0_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{producer4_x_stage0_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(producer4_x_stage0_copy1_q_w)
            );
            assign producer4_x_stage0_select_w[2 +: 2] = producer4_x_stage0_copy1_q_w[1:0];
            wire [7:0] producer4_x_stage0_copy2_q_w;
            wire unused_producer4_x_stage0_copy2_w = ^(producer4_x_stage0_copy2_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer4_x_stage0_copy2 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer4_x_stage0_select_w[2]}}}),
                .data1_i({{6{1'b0}}, {2{producer4_x_stage0_select_w[2]}}}),
                .select_i(1'b0),
                .data_o(producer4_x_stage0_copy2_q_w)
            );
            assign producer4_x_stage0_select_w[4 +: 2] = producer4_x_stage0_copy2_q_w[1:0];
            wire [7:0] producer4_x_stage0_copy3_q_w;
            wire unused_producer4_x_stage0_copy3_w = ^(producer4_x_stage0_copy3_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer4_x_stage0_copy3 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer4_x_stage0_select_w[3]}}}),
                .data1_i({{6{1'b0}}, {2{producer4_x_stage0_select_w[3]}}}),
                .select_i(1'b0),
                .data_o(producer4_x_stage0_copy3_q_w)
            );
            assign producer4_x_stage0_select_w[6 +: 2] = producer4_x_stage0_copy3_q_w[1:0];
            wire [7:0] producer4_x_stage00_q_w;
            wire unused_producer4_x_stage00_w = ^(producer4_x_stage00_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer4_x_stage00 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer4_x_stage0_a_w[7:0]}),
                .data1_i({{0{1'b0}}, producer4_x_stage0_b_w[7:0]}),
                .select_i(producer4_x_stage0_select_w[4]),
                .data_o(producer4_x_stage00_q_w)
            );
            assign producer4_x_s0_w[7:0] = producer4_x_stage00_q_w[7:0];
            wire [7:0] producer4_x_stage08_q_w;
            wire unused_producer4_x_stage08_w = ^(producer4_x_stage08_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer4_x_stage08 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer4_x_stage0_a_w[15:8]}),
                .data1_i({{0{1'b0}}, producer4_x_stage0_b_w[15:8]}),
                .select_i(producer4_x_stage0_select_w[4]),
                .data_o(producer4_x_stage08_q_w)
            );
            assign producer4_x_s0_w[15:8] = producer4_x_stage08_q_w[7:0];
            wire [7:0] producer4_x_stage016_q_w;
            wire unused_producer4_x_stage016_w = ^(producer4_x_stage016_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer4_x_stage016 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer4_x_stage0_a_w[23:16]}),
                .data1_i({{0{1'b0}}, producer4_x_stage0_b_w[23:16]}),
                .select_i(producer4_x_stage0_select_w[5]),
                .data_o(producer4_x_stage016_q_w)
            );
            assign producer4_x_s0_w[23:16] = producer4_x_stage016_q_w[7:0];
            wire [7:0] producer4_x_stage024_q_w;
            wire unused_producer4_x_stage024_w = ^(producer4_x_stage024_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer4_x_stage024 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer4_x_stage0_a_w[31:24]}),
                .data1_i({{0{1'b0}}, producer4_x_stage0_b_w[31:24]}),
                .select_i(producer4_x_stage0_select_w[5]),
                .data_o(producer4_x_stage024_q_w)
            );
            assign producer4_x_s0_w[31:24] = producer4_x_stage024_q_w[7:0];
            wire [7:0] producer4_x_stage032_q_w;
            wire unused_producer4_x_stage032_w = ^(producer4_x_stage032_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer4_x_stage032 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer4_x_stage0_a_w[39:32]}),
                .data1_i({{0{1'b0}}, producer4_x_stage0_b_w[39:32]}),
                .select_i(producer4_x_stage0_select_w[6]),
                .data_o(producer4_x_stage032_q_w)
            );
            assign producer4_x_s0_w[39:32] = producer4_x_stage032_q_w[7:0];
            wire [7:0] producer4_x_stage040_q_w;
            wire unused_producer4_x_stage040_w = ^(producer4_x_stage040_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer4_x_stage040 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer4_x_stage0_a_w[47:40]}),
                .data1_i({{0{1'b0}}, producer4_x_stage0_b_w[47:40]}),
                .select_i(producer4_x_stage0_select_w[6]),
                .data_o(producer4_x_stage040_q_w)
            );
            assign producer4_x_s0_w[47:40] = producer4_x_stage040_q_w[7:0];
            wire [7:0] producer4_x_stage048_q_w;
            wire unused_producer4_x_stage048_w = ^(producer4_x_stage048_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer4_x_stage048 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer4_x_stage0_a_w[55:48]}),
                .data1_i({{0{1'b0}}, producer4_x_stage0_b_w[55:48]}),
                .select_i(producer4_x_stage0_select_w[7]),
                .data_o(producer4_x_stage048_q_w)
            );
            assign producer4_x_s0_w[55:48] = producer4_x_stage048_q_w[7:0];
            wire [7:0] producer4_x_stage056_q_w;
            wire unused_producer4_x_stage056_w = ^(producer4_x_stage056_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer4_x_stage056 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer4_x_stage0_a_w[63:56]}),
                .data1_i({{0{1'b0}}, producer4_x_stage0_b_w[63:56]}),
                .select_i(producer4_x_stage0_select_w[7]),
                .data_o(producer4_x_stage056_q_w)
            );
            assign producer4_x_s0_w[63:56] = producer4_x_stage056_q_w[7:0];
            wire unused_producer4_x_stage0_select_w = ^producer4_x_stage0_select_w;
            assign producer4_x_stage0_select_w[0] = 1'b0;
            wire [31:0] producer4_x_s1_w;
            wire [31:0] producer4_x_stage1_a_w = {producer4_x_s0_w[56 +: 4],
                producer4_x_s0_w[48 +: 4],producer4_x_s0_w[40 +: 4],producer4_x_s0_w[32 +: 4],
                producer4_x_s0_w[24 +: 4],producer4_x_s0_w[16 +: 4],producer4_x_s0_w[8 +: 4],
                producer4_x_s0_w[0 +: 4]};
            wire [31:0] producer4_x_stage1_b_w = {producer4_x_s0_w[60 +: 4],
                producer4_x_s0_w[52 +: 4],producer4_x_s0_w[44 +: 4],producer4_x_s0_w[36 +: 4],
                producer4_x_s0_w[28 +: 4],producer4_x_s0_w[20 +: 4],producer4_x_s0_w[12 +: 4],
                producer4_x_s0_w[4 +: 4]};
            wire [3:0] producer4_x_stage1_select_w;
            assign producer4_x_stage1_select_w[1] = rs_w[1];
            wire [7:0] producer4_x_stage1_copy1_q_w;
            wire unused_producer4_x_stage1_copy1_w = ^(producer4_x_stage1_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer4_x_stage1_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer4_x_stage1_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{producer4_x_stage1_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(producer4_x_stage1_copy1_q_w)
            );
            assign producer4_x_stage1_select_w[2 +: 2] = producer4_x_stage1_copy1_q_w[1:0];
            wire [7:0] producer4_x_stage10_q_w;
            wire unused_producer4_x_stage10_w = ^(producer4_x_stage10_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer4_x_stage10 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer4_x_stage1_a_w[7:0]}),
                .data1_i({{0{1'b0}}, producer4_x_stage1_b_w[7:0]}),
                .select_i(producer4_x_stage1_select_w[2]),
                .data_o(producer4_x_stage10_q_w)
            );
            assign producer4_x_s1_w[7:0] = producer4_x_stage10_q_w[7:0];
            wire [7:0] producer4_x_stage18_q_w;
            wire unused_producer4_x_stage18_w = ^(producer4_x_stage18_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer4_x_stage18 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer4_x_stage1_a_w[15:8]}),
                .data1_i({{0{1'b0}}, producer4_x_stage1_b_w[15:8]}),
                .select_i(producer4_x_stage1_select_w[2]),
                .data_o(producer4_x_stage18_q_w)
            );
            assign producer4_x_s1_w[15:8] = producer4_x_stage18_q_w[7:0];
            wire [7:0] producer4_x_stage116_q_w;
            wire unused_producer4_x_stage116_w = ^(producer4_x_stage116_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer4_x_stage116 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer4_x_stage1_a_w[23:16]}),
                .data1_i({{0{1'b0}}, producer4_x_stage1_b_w[23:16]}),
                .select_i(producer4_x_stage1_select_w[3]),
                .data_o(producer4_x_stage116_q_w)
            );
            assign producer4_x_s1_w[23:16] = producer4_x_stage116_q_w[7:0];
            wire [7:0] producer4_x_stage124_q_w;
            wire unused_producer4_x_stage124_w = ^(producer4_x_stage124_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer4_x_stage124 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer4_x_stage1_a_w[31:24]}),
                .data1_i({{0{1'b0}}, producer4_x_stage1_b_w[31:24]}),
                .select_i(producer4_x_stage1_select_w[3]),
                .data_o(producer4_x_stage124_q_w)
            );
            assign producer4_x_s1_w[31:24] = producer4_x_stage124_q_w[7:0];
            wire unused_producer4_x_stage1_select_w = ^producer4_x_stage1_select_w;
            assign producer4_x_stage1_select_w[0] = 1'b0;
            wire [15:0] producer4_x_s2_w;
            wire [15:0] producer4_x_stage2_a_w = {producer4_x_s1_w[24 +: 4],
                producer4_x_s1_w[16 +: 4],producer4_x_s1_w[8 +: 4],producer4_x_s1_w[0 +: 4]};
            wire [15:0] producer4_x_stage2_b_w = {producer4_x_s1_w[28 +: 4],
                producer4_x_s1_w[20 +: 4],producer4_x_s1_w[12 +: 4],producer4_x_s1_w[4 +: 4]};
            wire [3:0] producer4_x_stage2_select_w;
            assign producer4_x_stage2_select_w[1] = rs_w[2];
            wire [7:0] producer4_x_stage2_copy1_q_w;
            wire unused_producer4_x_stage2_copy1_w = ^(producer4_x_stage2_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer4_x_stage2_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer4_x_stage2_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{producer4_x_stage2_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(producer4_x_stage2_copy1_q_w)
            );
            assign producer4_x_stage2_select_w[2 +: 2] = producer4_x_stage2_copy1_q_w[1:0];
            wire [7:0] producer4_x_stage20_q_w;
            wire unused_producer4_x_stage20_w = ^(producer4_x_stage20_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer4_x_stage20 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer4_x_stage2_a_w[7:0]}),
                .data1_i({{0{1'b0}}, producer4_x_stage2_b_w[7:0]}),
                .select_i(producer4_x_stage2_select_w[2]),
                .data_o(producer4_x_stage20_q_w)
            );
            assign producer4_x_s2_w[7:0] = producer4_x_stage20_q_w[7:0];
            wire [7:0] producer4_x_stage28_q_w;
            wire unused_producer4_x_stage28_w = ^(producer4_x_stage28_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer4_x_stage28 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer4_x_stage2_a_w[15:8]}),
                .data1_i({{0{1'b0}}, producer4_x_stage2_b_w[15:8]}),
                .select_i(producer4_x_stage2_select_w[2]),
                .data_o(producer4_x_stage28_q_w)
            );
            assign producer4_x_s2_w[15:8] = producer4_x_stage28_q_w[7:0];
            wire unused_producer4_x_stage2_select_w = ^producer4_x_stage2_select_w;
            assign producer4_x_stage2_select_w[0] = 1'b0;
            wire [7:0] producer4_x_s3_w;
            wire [7:0] producer4_x_stage3_q_w;
            wire unused_producer4_x_stage3_w = ^(producer4_x_stage3_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_producer4_x_stage3 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, {producer4_x_s2_w[8 +: 4],producer4_x_s2_w[0 +: 4]}}),
                .data1_i({{0{1'b0}}, {producer4_x_s2_w[12 +: 4],producer4_x_s2_w[4 +: 4]}}),
                .select_i(rs_w[3]),
                .data_o(producer4_x_stage3_q_w)
            );
            assign producer4_x_s3_w = producer4_x_stage3_q_w[7:0];
            wire [3:0] producer4_x_s4_w;
            wire [7:0] producer4_x_stage4_q_w;
            wire unused_producer4_x_stage4_w = ^(producer4_x_stage4_q_w >> 4);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_producer4_x_stage4 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{4{1'b0}}, {producer4_x_s3_w[0 +: 4]}}),
                .data1_i({{4{1'b0}}, {producer4_x_s3_w[4 +: 4]}}),
                .select_i(rs_w[4]),
                .data_o(producer4_x_stage4_q_w)
            );
            assign producer4_x_s4_w = producer4_x_stage4_q_w[3:0];
            wire [63:0] producer4_f_s0_w;
            wire [63:0] producer4_f_stage0_a_w = {{{(4-T){1'b0}},f_tag_w[30]},{{(4-T){1'b0}},
                f_tag_w[28]},{{(4-T){1'b0}},f_tag_w[26]},{{(4-T){1'b0}},f_tag_w[24]},{{(4-T){1'b0}},
                f_tag_w[22]},{{(4-T){1'b0}},f_tag_w[20]},{{(4-T){1'b0}},f_tag_w[18]},{{(4-T){1'b0}},
                f_tag_w[16]},{{(4-T){1'b0}},f_tag_w[14]},{{(4-T){1'b0}},f_tag_w[12]},{{(4-T){1'b0}},
                f_tag_w[10]},{{(4-T){1'b0}},f_tag_w[8]},{{(4-T){1'b0}},f_tag_w[6]},{{(4-T){1'b0}},
                f_tag_w[4]},{{(4-T){1'b0}},f_tag_w[2]},{{(4-T){1'b0}},f_tag_w[0]}};
            wire [63:0] producer4_f_stage0_b_w = {{{(4-T){1'b0}},f_tag_w[31]},{{(4-T){1'b0}},
                f_tag_w[29]},{{(4-T){1'b0}},f_tag_w[27]},{{(4-T){1'b0}},f_tag_w[25]},{{(4-T){1'b0}},
                f_tag_w[23]},{{(4-T){1'b0}},f_tag_w[21]},{{(4-T){1'b0}},f_tag_w[19]},{{(4-T){1'b0}},
                f_tag_w[17]},{{(4-T){1'b0}},f_tag_w[15]},{{(4-T){1'b0}},f_tag_w[13]},{{(4-T){1'b0}},
                f_tag_w[11]},{{(4-T){1'b0}},f_tag_w[9]},{{(4-T){1'b0}},f_tag_w[7]},{{(4-T){1'b0}},
                f_tag_w[5]},{{(4-T){1'b0}},f_tag_w[3]},{{(4-T){1'b0}},f_tag_w[1]}};
            wire [7:0] producer4_f_stage0_select_w;
            assign producer4_f_stage0_select_w[1] = rs_w[0];
            wire [7:0] producer4_f_stage0_copy1_q_w;
            wire unused_producer4_f_stage0_copy1_w = ^(producer4_f_stage0_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer4_f_stage0_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer4_f_stage0_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{producer4_f_stage0_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(producer4_f_stage0_copy1_q_w)
            );
            assign producer4_f_stage0_select_w[2 +: 2] = producer4_f_stage0_copy1_q_w[1:0];
            wire [7:0] producer4_f_stage0_copy2_q_w;
            wire unused_producer4_f_stage0_copy2_w = ^(producer4_f_stage0_copy2_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer4_f_stage0_copy2 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer4_f_stage0_select_w[2]}}}),
                .data1_i({{6{1'b0}}, {2{producer4_f_stage0_select_w[2]}}}),
                .select_i(1'b0),
                .data_o(producer4_f_stage0_copy2_q_w)
            );
            assign producer4_f_stage0_select_w[4 +: 2] = producer4_f_stage0_copy2_q_w[1:0];
            wire [7:0] producer4_f_stage0_copy3_q_w;
            wire unused_producer4_f_stage0_copy3_w = ^(producer4_f_stage0_copy3_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer4_f_stage0_copy3 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer4_f_stage0_select_w[3]}}}),
                .data1_i({{6{1'b0}}, {2{producer4_f_stage0_select_w[3]}}}),
                .select_i(1'b0),
                .data_o(producer4_f_stage0_copy3_q_w)
            );
            assign producer4_f_stage0_select_w[6 +: 2] = producer4_f_stage0_copy3_q_w[1:0];
            wire [7:0] producer4_f_stage00_q_w;
            wire unused_producer4_f_stage00_w = ^(producer4_f_stage00_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer4_f_stage00 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer4_f_stage0_a_w[7:0]}),
                .data1_i({{0{1'b0}}, producer4_f_stage0_b_w[7:0]}),
                .select_i(producer4_f_stage0_select_w[4]),
                .data_o(producer4_f_stage00_q_w)
            );
            assign producer4_f_s0_w[7:0] = producer4_f_stage00_q_w[7:0];
            wire [7:0] producer4_f_stage08_q_w;
            wire unused_producer4_f_stage08_w = ^(producer4_f_stage08_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer4_f_stage08 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer4_f_stage0_a_w[15:8]}),
                .data1_i({{0{1'b0}}, producer4_f_stage0_b_w[15:8]}),
                .select_i(producer4_f_stage0_select_w[4]),
                .data_o(producer4_f_stage08_q_w)
            );
            assign producer4_f_s0_w[15:8] = producer4_f_stage08_q_w[7:0];
            wire [7:0] producer4_f_stage016_q_w;
            wire unused_producer4_f_stage016_w = ^(producer4_f_stage016_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer4_f_stage016 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer4_f_stage0_a_w[23:16]}),
                .data1_i({{0{1'b0}}, producer4_f_stage0_b_w[23:16]}),
                .select_i(producer4_f_stage0_select_w[5]),
                .data_o(producer4_f_stage016_q_w)
            );
            assign producer4_f_s0_w[23:16] = producer4_f_stage016_q_w[7:0];
            wire [7:0] producer4_f_stage024_q_w;
            wire unused_producer4_f_stage024_w = ^(producer4_f_stage024_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer4_f_stage024 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer4_f_stage0_a_w[31:24]}),
                .data1_i({{0{1'b0}}, producer4_f_stage0_b_w[31:24]}),
                .select_i(producer4_f_stage0_select_w[5]),
                .data_o(producer4_f_stage024_q_w)
            );
            assign producer4_f_s0_w[31:24] = producer4_f_stage024_q_w[7:0];
            wire [7:0] producer4_f_stage032_q_w;
            wire unused_producer4_f_stage032_w = ^(producer4_f_stage032_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer4_f_stage032 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer4_f_stage0_a_w[39:32]}),
                .data1_i({{0{1'b0}}, producer4_f_stage0_b_w[39:32]}),
                .select_i(producer4_f_stage0_select_w[6]),
                .data_o(producer4_f_stage032_q_w)
            );
            assign producer4_f_s0_w[39:32] = producer4_f_stage032_q_w[7:0];
            wire [7:0] producer4_f_stage040_q_w;
            wire unused_producer4_f_stage040_w = ^(producer4_f_stage040_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer4_f_stage040 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer4_f_stage0_a_w[47:40]}),
                .data1_i({{0{1'b0}}, producer4_f_stage0_b_w[47:40]}),
                .select_i(producer4_f_stage0_select_w[6]),
                .data_o(producer4_f_stage040_q_w)
            );
            assign producer4_f_s0_w[47:40] = producer4_f_stage040_q_w[7:0];
            wire [7:0] producer4_f_stage048_q_w;
            wire unused_producer4_f_stage048_w = ^(producer4_f_stage048_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer4_f_stage048 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer4_f_stage0_a_w[55:48]}),
                .data1_i({{0{1'b0}}, producer4_f_stage0_b_w[55:48]}),
                .select_i(producer4_f_stage0_select_w[7]),
                .data_o(producer4_f_stage048_q_w)
            );
            assign producer4_f_s0_w[55:48] = producer4_f_stage048_q_w[7:0];
            wire [7:0] producer4_f_stage056_q_w;
            wire unused_producer4_f_stage056_w = ^(producer4_f_stage056_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer4_f_stage056 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer4_f_stage0_a_w[63:56]}),
                .data1_i({{0{1'b0}}, producer4_f_stage0_b_w[63:56]}),
                .select_i(producer4_f_stage0_select_w[7]),
                .data_o(producer4_f_stage056_q_w)
            );
            assign producer4_f_s0_w[63:56] = producer4_f_stage056_q_w[7:0];
            wire unused_producer4_f_stage0_select_w = ^producer4_f_stage0_select_w;
            assign producer4_f_stage0_select_w[0] = 1'b0;
            wire [31:0] producer4_f_s1_w;
            wire [31:0] producer4_f_stage1_a_w = {producer4_f_s0_w[56 +: 4],
                producer4_f_s0_w[48 +: 4],producer4_f_s0_w[40 +: 4],producer4_f_s0_w[32 +: 4],
                producer4_f_s0_w[24 +: 4],producer4_f_s0_w[16 +: 4],producer4_f_s0_w[8 +: 4],
                producer4_f_s0_w[0 +: 4]};
            wire [31:0] producer4_f_stage1_b_w = {producer4_f_s0_w[60 +: 4],
                producer4_f_s0_w[52 +: 4],producer4_f_s0_w[44 +: 4],producer4_f_s0_w[36 +: 4],
                producer4_f_s0_w[28 +: 4],producer4_f_s0_w[20 +: 4],producer4_f_s0_w[12 +: 4],
                producer4_f_s0_w[4 +: 4]};
            wire [3:0] producer4_f_stage1_select_w;
            assign producer4_f_stage1_select_w[1] = rs_w[1];
            wire [7:0] producer4_f_stage1_copy1_q_w;
            wire unused_producer4_f_stage1_copy1_w = ^(producer4_f_stage1_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer4_f_stage1_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer4_f_stage1_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{producer4_f_stage1_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(producer4_f_stage1_copy1_q_w)
            );
            assign producer4_f_stage1_select_w[2 +: 2] = producer4_f_stage1_copy1_q_w[1:0];
            wire [7:0] producer4_f_stage10_q_w;
            wire unused_producer4_f_stage10_w = ^(producer4_f_stage10_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer4_f_stage10 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer4_f_stage1_a_w[7:0]}),
                .data1_i({{0{1'b0}}, producer4_f_stage1_b_w[7:0]}),
                .select_i(producer4_f_stage1_select_w[2]),
                .data_o(producer4_f_stage10_q_w)
            );
            assign producer4_f_s1_w[7:0] = producer4_f_stage10_q_w[7:0];
            wire [7:0] producer4_f_stage18_q_w;
            wire unused_producer4_f_stage18_w = ^(producer4_f_stage18_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer4_f_stage18 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer4_f_stage1_a_w[15:8]}),
                .data1_i({{0{1'b0}}, producer4_f_stage1_b_w[15:8]}),
                .select_i(producer4_f_stage1_select_w[2]),
                .data_o(producer4_f_stage18_q_w)
            );
            assign producer4_f_s1_w[15:8] = producer4_f_stage18_q_w[7:0];
            wire [7:0] producer4_f_stage116_q_w;
            wire unused_producer4_f_stage116_w = ^(producer4_f_stage116_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer4_f_stage116 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer4_f_stage1_a_w[23:16]}),
                .data1_i({{0{1'b0}}, producer4_f_stage1_b_w[23:16]}),
                .select_i(producer4_f_stage1_select_w[3]),
                .data_o(producer4_f_stage116_q_w)
            );
            assign producer4_f_s1_w[23:16] = producer4_f_stage116_q_w[7:0];
            wire [7:0] producer4_f_stage124_q_w;
            wire unused_producer4_f_stage124_w = ^(producer4_f_stage124_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer4_f_stage124 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer4_f_stage1_a_w[31:24]}),
                .data1_i({{0{1'b0}}, producer4_f_stage1_b_w[31:24]}),
                .select_i(producer4_f_stage1_select_w[3]),
                .data_o(producer4_f_stage124_q_w)
            );
            assign producer4_f_s1_w[31:24] = producer4_f_stage124_q_w[7:0];
            wire unused_producer4_f_stage1_select_w = ^producer4_f_stage1_select_w;
            assign producer4_f_stage1_select_w[0] = 1'b0;
            wire [15:0] producer4_f_s2_w;
            wire [15:0] producer4_f_stage2_a_w = {producer4_f_s1_w[24 +: 4],
                producer4_f_s1_w[16 +: 4],producer4_f_s1_w[8 +: 4],producer4_f_s1_w[0 +: 4]};
            wire [15:0] producer4_f_stage2_b_w = {producer4_f_s1_w[28 +: 4],
                producer4_f_s1_w[20 +: 4],producer4_f_s1_w[12 +: 4],producer4_f_s1_w[4 +: 4]};
            wire [3:0] producer4_f_stage2_select_w;
            assign producer4_f_stage2_select_w[1] = rs_w[2];
            wire [7:0] producer4_f_stage2_copy1_q_w;
            wire unused_producer4_f_stage2_copy1_w = ^(producer4_f_stage2_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer4_f_stage2_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{producer4_f_stage2_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{producer4_f_stage2_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(producer4_f_stage2_copy1_q_w)
            );
            assign producer4_f_stage2_select_w[2 +: 2] = producer4_f_stage2_copy1_q_w[1:0];
            wire [7:0] producer4_f_stage20_q_w;
            wire unused_producer4_f_stage20_w = ^(producer4_f_stage20_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer4_f_stage20 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer4_f_stage2_a_w[7:0]}),
                .data1_i({{0{1'b0}}, producer4_f_stage2_b_w[7:0]}),
                .select_i(producer4_f_stage2_select_w[2]),
                .data_o(producer4_f_stage20_q_w)
            );
            assign producer4_f_s2_w[7:0] = producer4_f_stage20_q_w[7:0];
            wire [7:0] producer4_f_stage28_q_w;
            wire unused_producer4_f_stage28_w = ^(producer4_f_stage28_q_w >> 8);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_producer4_f_stage28 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, producer4_f_stage2_a_w[15:8]}),
                .data1_i({{0{1'b0}}, producer4_f_stage2_b_w[15:8]}),
                .select_i(producer4_f_stage2_select_w[2]),
                .data_o(producer4_f_stage28_q_w)
            );
            assign producer4_f_s2_w[15:8] = producer4_f_stage28_q_w[7:0];
            wire unused_producer4_f_stage2_select_w = ^producer4_f_stage2_select_w;
            assign producer4_f_stage2_select_w[0] = 1'b0;
            wire [7:0] producer4_f_s3_w;
            wire [7:0] producer4_f_stage3_q_w;
            wire unused_producer4_f_stage3_w = ^(producer4_f_stage3_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_producer4_f_stage3 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, {producer4_f_s2_w[8 +: 4],producer4_f_s2_w[0 +: 4]}}),
                .data1_i({{0{1'b0}}, {producer4_f_s2_w[12 +: 4],producer4_f_s2_w[4 +: 4]}}),
                .select_i(rs_w[3]),
                .data_o(producer4_f_stage3_q_w)
            );
            assign producer4_f_s3_w = producer4_f_stage3_q_w[7:0];
            wire [3:0] producer4_f_s4_w;
            wire [7:0] producer4_f_stage4_q_w;
            wire unused_producer4_f_stage4_w = ^(producer4_f_stage4_q_w >> 4);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_producer4_f_stage4 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{4{1'b0}}, {producer4_f_s3_w[0 +: 4]}}),
                .data1_i({{4{1'b0}}, {producer4_f_s3_w[4 +: 4]}}),
                .select_i(rs_w[4]),
                .data_o(producer4_f_stage4_q_w)
            );
            assign producer4_f_s4_w = producer4_f_stage4_q_w[3:0];
            wire [7:0] producer4_integer_q_w;
            wire unused_producer4_integer_w = ^(producer4_integer_q_w >> 4);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_producer4_integer (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{4{1'b0}}, 4'd0}),
                .data1_i({{4{1'b0}}, producer4_x_s4_w}),
                .select_i(integer_w),
                .data_o(producer4_integer_q_w)
            );
            assign producer4_integer_w = producer4_integer_q_w[3:0];
            wire [7:0] producer4_domain_q_w;
            wire unused_producer4_domain_w = ^(producer4_domain_q_w >> 4);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_producer4_domain (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{4{1'b0}}, producer4_integer_w}),
                .data1_i({{4{1'b0}}, producer4_f_s4_w}),
                .select_i(domain_w),
                .data_o(producer4_domain_q_w)
            );
            assign producer4_selected_w = producer4_domain_q_w[3:0];
            assign producer_w[4] = producer4_selected_w[T-1:0];
            wire unused_producer4_w = ^(producer4_selected_w >> T);

            wire [T-1:0] tag_w = producer_w[4];
            wire [4:0] ex_hit_w;
            wire [1:0] mem_hit_w;
            wire idex0_hit_w = ex_valid_w[0] && ex_tag_w[0] == tag_w;
            assign source_idex0_hit_w[4] = idex0_hit_w;
            wire idex0_early_w = ex_class_w[0] <= 2 && !ex_late_w[0] ||
                ex_load_w[0] && ex_early_w[0];
            assign ex_hit_w[0] = idex0_hit_w && idex0_early_w;
            assign mem_hit_w[0] = idex0_hit_w && !idex0_early_w &&
                ex_load_w[0];
            assign ex_hit_w[2] = mem0_valid_i && mem0_tag_i == tag_w &&
                (mem0_class_i <= 2 || mem0_load_i || mem0_class_i == 7);
            wire idex1_hit_w = ex_valid_w[1] && ex_tag_w[1] == tag_w;
            wire idex1_early_w = ex_class_w[1] <= 2 && !ex_late_w[1] ||
                ex_load_w[1] && ex_early_w[1];
            assign ex_hit_w[1] = idex1_hit_w && idex1_early_w;
            assign mem_hit_w[1] = idex1_hit_w && !idex1_early_w &&
                ex_load_w[1];
            assign ex_hit_w[3] = mem1_valid_i && mem1_tag_i == tag_w &&
                (mem1_class_i <= 2 || mem1_load_i || mem1_class_i == 7);
            assign ex_hit_w[4] = mul_due_valid_i && mul_due_tag_i == tag_w;
            wire done_w = (ISSUE_WIDTH == 2 ? source4_ready_i : source2_ready_i);
            assign value_w[4] = pending_w[4] ? (ISSUE_WIDTH == 2 ?
                source4_data_i :
                source2_data_i) :
                used_w && (domain_w || integer_w) ? fp_read2_data_i : {B{1'b0}};
            wire operand4_available_w;
            wire operand4_deferred_w;
            wire [7:0] operand4_available_any_w = {1'b0,!pending_w[4],done_w,ex_hit_w[0],
                ex_hit_w[1],ex_hit_w[2],ex_hit_w[3],ex_hit_w[4]} + {1'b0,{7{1'b1}}};
            wire unused_operand4_available_w = ^operand4_available_any_w[6:0];
            assign operand4_available_w = operand4_available_any_w[7];
            wire [9:0] operand4_deferred_any_w = {1'b0,!pending_w[4],done_w,ex_hit_w[0],ex_hit_w[1],
                ex_hit_w[2],ex_hit_w[3],ex_hit_w[4],mem_hit_w[0],mem_hit_w[1]} + {1'b0,{9{1'b1}}};
            wire unused_operand4_deferred_w = ^operand4_deferred_any_w[8:0];
            assign operand4_deferred_w = operand4_deferred_any_w[9];
            wire [2:0] operand4_ready_fail_w = {1'b0,!(!stale_w[4]),!(operand4_available_w)} +
                {1'b0,{2{1'b1}}};
            wire unused_operand4_ready_w = ^operand4_ready_fail_w[1:0];
            assign ready_w[4] = !operand4_ready_fail_w[2];

            wire [2:0] operand4_defer_fail_w = {1'b0,!(!stale_w[4]),!(operand4_deferred_w)} + {1'b0,
                {2{1'b1}}};
            wire unused_operand4_defer_w = ^operand4_defer_fail_w[1:0];
            assign defer_w[4] = !operand4_defer_fail_w[2];

            wire select_id_w = !pending_w[4] || done_w;
            assign ex_select_w[4] = select_id_w ? 6'b000001 :
                {ex_hit_w[4], ex_hit_w[3:2], ex_hit_w[1:0], 1'b0};
            assign mem_select_w[4] = |mem_hit_w[1:0] && !ready_w[4] ?
                {mem_hit_w[1:0], 3'b000} : 5'b00001;
        end
    endgenerate
    assign source0_valid_o = pending_w[0];
    assign source0_domain_o = operand_domain_w[0];
    assign source0_tag_o = producer_w[0];
    assign source1_valid_o = pending_w[1];
    assign source1_domain_o = operand_domain_w[1];
    assign source1_tag_o = producer_w[1];
    assign source2_valid_o = ISSUE_WIDTH == 1 && FPU_FORMAT != "NONE" ? pending_w[4] : pending_w[2];
    assign source2_domain_o = ISSUE_WIDTH == 1 && FPU_FORMAT != "NONE" ?
        operand_domain_w[4] : operand_domain_w[2];
    assign source2_tag_o = ISSUE_WIDTH == 1 && FPU_FORMAT != "NONE" ? producer_w[4] : producer_w[2];
    assign source3_valid_o = pending_w[3];
    assign source3_domain_o = operand_domain_w[3];
    assign source3_tag_o = producer_w[3];
    assign source4_valid_o = pending_w[4];
    assign source4_domain_o = operand_domain_w[4];
    assign source4_tag_o = producer_w[4];
    wire [1:0] eligible_early_w;
    wire [1:0] agu_pending_w;
    wire [1:0] agu0_retired_w;
    wire agu0_wb0_match_w = wb0_rd_i == d_rs1_w[0];
    wire [7:0] agu0_wb0_retired_q_w;
    wire unused_agu0_wb0_retired_w = ^(agu0_wb0_retired_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_agu0_wb0_retired (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, 1'b0}),
        .data1_i({{7{1'b0}}, agu0_wb0_match_w}),
        .select_i(wb0_latest_w),
        .data_o(agu0_wb0_retired_q_w)
    );
    assign agu0_retired_w[0] = agu0_wb0_retired_q_w[0:0];
    wire agu0_wb1_match_w = wb1_rd_i == d_rs1_w[0];
    wire [7:0] agu0_wb1_retired_q_w;
    wire unused_agu0_wb1_retired_w = ^(agu0_wb1_retired_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_agu0_wb1_retired (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, 1'b0}),
        .data1_i({{7{1'b0}}, agu0_wb1_match_w}),
        .select_i((ISSUE_WIDTH == 2 && wb1_latest_w)),
        .data_o(agu0_wb1_retired_q_w)
    );
    assign agu0_retired_w[1] = agu0_wb1_retired_q_w[0:0];
    wire [2:0] agu0_any_retired_w = {1'b0,agu0_retired_w} + 3'd3;
    wire unused_agu0_retired_w = ^agu0_any_retired_w[1:0];
    wire [7:0] agu0_pending_q_w;
    wire unused_agu0_pending_w = ^(agu0_pending_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_agu0_pending (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, x_pending_w[d_rs1_w[0]]}),
        .data1_i({{7{1'b0}}, 1'b0}),
        .select_i(agu0_any_retired_w[2]),
        .data_o(agu0_pending_q_w)
    );
    assign agu_pending_w[0] = agu0_pending_q_w[0:0];

    wire [1:0] agu1_retired_w;
    wire agu1_wb0_match_w = wb0_rd_i == d_rs1_w[1];
    wire [7:0] agu1_wb0_retired_q_w;
    wire unused_agu1_wb0_retired_w = ^(agu1_wb0_retired_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_agu1_wb0_retired (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, 1'b0}),
        .data1_i({{7{1'b0}}, agu1_wb0_match_w}),
        .select_i(wb0_latest_w),
        .data_o(agu1_wb0_retired_q_w)
    );
    assign agu1_retired_w[0] = agu1_wb0_retired_q_w[0:0];
    wire agu1_wb1_match_w = wb1_rd_i == d_rs1_w[1];
    wire [7:0] agu1_wb1_retired_q_w;
    wire unused_agu1_wb1_retired_w = ^(agu1_wb1_retired_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_agu1_wb1_retired (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, 1'b0}),
        .data1_i({{7{1'b0}}, agu1_wb1_match_w}),
        .select_i((ISSUE_WIDTH == 2 && wb1_latest_w)),
        .data_o(agu1_wb1_retired_q_w)
    );
    assign agu1_retired_w[1] = agu1_wb1_retired_q_w[0:0];
    wire [2:0] agu1_any_retired_w = {1'b0,agu1_retired_w} + 3'd3;
    wire unused_agu1_retired_w = ^agu1_any_retired_w[1:0];
    wire [7:0] agu1_pending_q_w;
    wire unused_agu1_pending_w = ^(agu1_pending_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_agu1_pending (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, x_pending_w[d_rs1_w[1]]}),
        .data1_i({{7{1'b0}}, 1'b0}),
        .select_i(agu1_any_retired_w[2]),
        .data_o(agu1_pending_q_w)
    );
    assign agu_pending_w[1] = agu1_pending_q_w[0:0];

    wire [31:0] early_addr_w [0:1];
    // CPU 3.7/5.2: bank arbitration stays in D$; it cannot change ID pairing.
    wire [2:0] raw_w;
    wire late0_w;
    wire late1_w;
    wire [1:0] sources_ready_w;
    wire [1:0] units_ready_w;
    wire div_available_w = div_credit_i && !(ex_valid_w[0] && ex_class_w[0] == 5);
    wire fp_available_w = fp_credit_i && !(ex_valid_w[0] && ex_class_w[0] == 6);
    wire head1_pipe1_w = d_class_w[1] <= 2 || d_class_w[1] == 4;
    // The two registered three-bit classes are one six-input pairing table.
    localparam [63:0] PAIR_TYPES = 64'h0001172f1739397f;
    wire types_pair_w = PAIR_TYPES[{d_class_w[0],d_class_w[1]}];
    assign raw_w[0] = d_rs1_used_w[1] &&
        d_dest_w[0] == (d_rs1_domain_w[1] ? 2'd2 : 2'd1) &&
        (d_dest_w[0] == 2 || d_rd_w[0] != 0) && d_rd_w[0] == d_rs1_w[1];
    assign raw_w[1] = d_rs2_used_w[1] &&
        d_dest_w[0] == (d_rs2_domain_w[1] ? 2'd2 : 2'd1) &&
        (d_dest_w[0] == 2 || d_rd_w[0] != 0) && d_rd_w[0] == d_rs2_w[1];
    assign raw_w[2] = d_rs3_used_w[1] &&
        d_dest_w[0] == (d_rs3_domain_w[1] ? 2'd2 : 2'd1) &&
        (d_dest_w[0] == 2 || d_rd_w[0] != 0) && d_rd_w[0] == d_rs3_w[1];
    wire raw_late_type_w = d_late_supported_w[1] && d_dest_w[0] == 1 &&
        (d_class_w[0] == 0 || (d_class_w[0] == 3 && eligible_early_w[0]));
    wire group_late_w = |raw_w && !raw_w[2] && raw_late_type_w;
    wire raw_pair_w = !(|raw_w) || (group_late_w && ready_w[0] && ready_w[1]);
    wire serial_ready_w = !serial_r || allocate_credit_i == N_COUNT || sole_retire_credit_w;
    // The source-admission predicates already enforce deferred readiness.
    // Late flags describe the admitted operation; they do not feed admission.
    assign late0_w = ISSUE_WIDTH == 2 && d_late_supported_w[0] &&
        (!ready_w[0] || !ready_w[1]);
    wire [1:0] source_third_w;
    wire source0_now_w;
    wire source0_deferred_w;
    wire source0_pair_w;
    wire [7:0] source0_third_q_w;
    wire unused_source0_third_w = ^(source0_third_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_source0_third (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, 1'b1}),
        .data1_i({{7{1'b0}}, ready_w[4]}),
        .select_i(d_rs3_used_w[0]),
        .data_o(source0_third_q_w)
    );
    assign source_third_w[0] = source0_third_q_w[0:0];
    wire [7:0] source1_third_q_w;
    wire unused_source1_third_w = ^(source1_third_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_source1_third (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, 1'b1}),
        .data1_i({{7{1'b0}}, ready_w[4]}),
        .select_i(d_rs3_used_w[1]),
        .data_o(source1_third_q_w)
    );
    assign source_third_w[1] = source1_third_q_w[0:0];
    wire [2:0] source0_now_fail_w = {1'b0,!(ready_w[0]),!(ready_w[1])} + {1'b0,{2{1'b1}}};
    wire unused_source0_now_w = ^source0_now_fail_w[1:0];
    assign source0_now_w = !source0_now_fail_w[2];
    wire [2:0] source0_deferred_fail_w = {1'b0,!(defer_w[0]),!(defer_w[1])} + {1'b0,{2{1'b1}}};
    wire unused_source0_deferred_w = ^source0_deferred_fail_w[1:0];
    assign source0_deferred_w = !source0_deferred_fail_w[2];
    wire [7:0] source0_pair_q_w;
    wire unused_source0_pair_w = ^(source0_pair_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_source0_pair (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, source0_now_w}),
        .data1_i({{7{1'b0}}, source0_deferred_w}),
        .select_i(ISSUE_WIDTH == 2 && d_late_supported_w[0]),
        .data_o(source0_pair_q_w)
    );
    assign source0_pair_w = source0_pair_q_w[0:0];
    wire [2:0] source0_all_fail_w = {1'b0,!(source0_pair_w),!(source_third_w[0])} + {1'b0,
        {2{1'b1}}};
    wire unused_source0_all_w = ^source0_all_fail_w[1:0];
    assign sources_ready_w[0] = !source0_all_fail_w[2];

    assign units_ready_w[0] = d_exception_w[0] ||
        ((d_class_w[0] != 5 || div_available_w) &&
        (!(d_load_w[0] || d_store_w[0]) || lsu_credit_i) &&
        (d_class_w[0] != 6 || d_load_w[0] || d_store_w[0] || fp_available_w) &&
        (d_class_w[0] != 7 || allocate_credit_i == N_COUNT || sole_retire_credit_w));
    wire [2:0] agu0_unavailable_w = {1'b0,agu_pending_w[0],stale_w[0]} + 3'd3;
    wire [3:0] agu1_unavailable_w = {1'b0,agu_pending_w[1],stale_w[2],raw_w[0]} + 4'd7;
    wire unused_agu_unavailable_w = ^{agu0_unavailable_w[1:0],agu1_unavailable_w[2:0]};
    wire unused_early0_valid_w;
    wire [31:0] unused_early0_addr_w;
    wire [T-1:0] unused_early0_tag_w;
    edrv32_cpu2_id_agu #(
        .ISSUE_WIDTH(ISSUE_WIDTH),
        .FPU_FORMAT(FPU_FORMAT)
    ) u_agu0 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .id_valid_i(slot_fire_w[0]),
        .id_load_i(d_load_w[0] && !d_double_beat_w[0] && !d_exception_w[0]),
        .id_store_i(d_store_w[0]),
        .id_rs1_i(d_rs1_w[0]),
        .id_candidates_i(ib_head0_candidates_i),
        .id_imm_i(d_imm_w[0]),
        .id_tag_i(slot_tag_w[0]),
        .rs1_pending_i(agu0_unavailable_w[2]),
        .wb0_valid_i(wb0_valid_i),
        .wb0_rd_i(wb0_rd_i),
        .wb0_data_i(wb0_data_i),
        .wb1_valid_i(wb1_valid_i),
        .wb1_rd_i(wb1_rd_i),
        .wb1_data_i(wb1_data_i),
        .id_eligible_o(eligible_early_w[0]),
        .id_addr_o(early_addr_w[0]),
        .early_req_valid_o(unused_early0_valid_w),
        .early_req_addr_o(unused_early0_addr_w),
        .early_req_tag_o(unused_early0_tag_w)
    );
    assign late1_w = ISSUE_WIDTH == 2 && d_late_supported_w[1] &&
        (!ready_w[2] || !ready_w[3] || group_late_w);
    wire source1_pair_ready_w;
    wire source1_without_raw_w;
    wire [7:0] source1_without_raw_q_w;
    wire unused_source1_without_raw_w = ^(source1_without_raw_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_source1_without_raw (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, ready_w[2]}),
        .data1_i({{7{1'b0}}, defer_w[2]}),
        .select_i(d_late_supported_w[1]),
        .data_o(source1_without_raw_q_w)
    );
    assign source1_without_raw_w = source1_without_raw_q_w[0:0];
    wire [7:0] source1_pair_ready_q_w;
    wire unused_source1_pair_ready_w = ^(source1_pair_ready_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_source1_pair_ready (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, source1_without_raw_w}),
        .data1_i({{7{1'b0}}, raw_late_type_w}),
        .select_i(raw_w[0]),
        .data_o(source1_pair_ready_q_w)
    );
    assign source1_pair_ready_w = source1_pair_ready_q_w[0:0];

    wire source2_pair_ready_w;
    wire source2_without_raw_w;
    wire [7:0] source2_without_raw_q_w;
    wire unused_source2_without_raw_w = ^(source2_without_raw_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_source2_without_raw (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, ready_w[3]}),
        .data1_i({{7{1'b0}}, defer_w[3]}),
        .select_i(d_late_supported_w[1]),
        .data_o(source2_without_raw_q_w)
    );
    assign source2_without_raw_w = source2_without_raw_q_w[0:0];
    wire [7:0] source2_pair_ready_q_w;
    wire unused_source2_pair_ready_w = ^(source2_pair_ready_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_source2_pair_ready (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, source2_without_raw_w}),
        .data1_i({{7{1'b0}}, raw_late_type_w}),
        .select_i(raw_w[1]),
        .data_o(source2_pair_ready_q_w)
    );
    assign source2_pair_ready_w = source2_pair_ready_q_w[0:0];

    wire [4:0] source1_all_fail_w = {1'b0,!(!raw_w[2]),!(source1_pair_ready_w),!(
        source2_pair_ready_w),!(source_third_w[1])} + {1'b0,{4{1'b1}}};
    wire unused_source1_all_w = ^source1_all_fail_w[3:0];
    assign sources_ready_w[1] = !source1_all_fail_w[4];

    assign units_ready_w[1] = d_exception_w[1] ||
        ((d_class_w[1] != 5 || div_available_w) &&
        (!(d_load_w[1] || d_store_w[1]) || lsu_credit_i) &&
        (d_class_w[1] != 6 || d_load_w[1] || d_store_w[1] || fp_available_w) &&
        (d_class_w[1] != 7 || allocate_credit_i == N_COUNT || sole_retire_credit_w));
    wire unused_early1_valid_w;
    wire [31:0] unused_early1_addr_w;
    wire [T-1:0] unused_early1_tag_w;
    edrv32_cpu2_id_agu #(
        .ISSUE_WIDTH(ISSUE_WIDTH),
        .FPU_FORMAT(FPU_FORMAT)
    ) u_agu1 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .id_valid_i(slot_fire_w[1]),
        .id_load_i(d_load_w[1] && !d_double_beat_w[1] && !d_exception_w[1]),
        .id_store_i(d_store_w[1]),
        .id_rs1_i(d_rs1_w[1]),
        .id_candidates_i(ib_head1_candidates_i),
        .id_imm_i(d_imm_w[1]),
        .id_tag_i(slot_tag_w[1]),
        .rs1_pending_i(agu1_unavailable_w[3]),
        .wb0_valid_i(wb0_valid_i),
        .wb0_rd_i(wb0_rd_i),
        .wb0_data_i(wb0_data_i),
        .wb1_valid_i(wb1_valid_i),
        .wb1_rd_i(wb1_rd_i),
        .wb1_data_i(wb1_data_i),
        .id_eligible_o(eligible_early_w[1]),
        .id_addr_o(early_addr_w[1]),
        .early_req_valid_o(unused_early1_valid_w),
        .early_req_addr_o(unused_early1_addr_w),
        .early_req_tag_o(unused_early1_tag_w)
    );
    // RAW pairs require an early older producer. For independent pairs the
    // older instruction may use its own late stage. Admission is parallel;
    // the younger fire does not pass through the older source-ready reduction.
    wire older_pair_ready_w;
    wire older_strict_ready_w;
    wire [3:0] older_strict_fail_w = {1'b0,!(ready_w[0]),!(ready_w[1]),!(source_third_w[0])} +
        {1'b0,{3{1'b1}}};
    wire unused_older_strict_w = ^older_strict_fail_w[2:0];
    assign older_strict_ready_w = !older_strict_fail_w[3];
    wire [7:0] older_pair_ready_q_w;
    wire unused_older_pair_ready_w = ^(older_pair_ready_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_older_pair_ready (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, sources_ready_w[0]}),
        .data1_i({{7{1'b0}}, older_strict_ready_w}),
        .select_i((|raw_w)),
        .data_o(older_pair_ready_q_w)
    );
    assign older_pair_ready_w = older_pair_ready_q_w[0:0];

    wire [7:0] pair_admission_fail_w = {1'b0,!(ISSUE_WIDTH == 2),!(ib_head1_valid_i),!(
        allocate_credit_i >= 2),!(types_pair_w),!(older_pair_ready_w),!(sources_ready_w[1]),!(
        units_ready_w[1])} + {1'b0,{7{1'b1}}};
    wire unused_pair_admission_w = ^pair_admission_fail_w[6:0];
    assign pair_w = !pair_admission_fail_w[7];

    assign swap_w = pair_w && !head1_pipe1_w;
    wire common_fire_w;
    wire [7:0] common_admission_fail_w = {1'b0,!(ib_head0_valid_i),!(allocate_credit_i != 0),!(
        serial_ready_w),!(units_ready_w[0]),!(!pipeline_stall_i),!(!cancel_valid_i),!(
        !redirect_valid_i)} + {1'b0,{7{1'b1}}};
    wire unused_common_admission_w = ^common_admission_fail_w[6:0];
    assign common_fire_w = !common_admission_fail_w[7];

    wire [2:0] old_admission_fail_w = {1'b0,!(common_fire_w),!(sources_ready_w[0])} + {1'b0,
        {2{1'b1}}};
    wire unused_old_admission_w = ^old_admission_fail_w[1:0];
    assign fire_w = !old_admission_fail_w[2];

    wire [2:0] young_admission_fail_w = {1'b0,!(common_fire_w),!(pair_w)} + {1'b0,{2{1'b1}}};
    wire unused_young_admission_w = ^young_admission_fail_w[1:0];
    assign pair_fire_w = !young_admission_fail_w[2];

    assign id0_valid_o = fire_w;
    assign id0_slot_o = swap_w;
    assign id0_pc_o = 0 < ISSUE_WIDTH ?
        (swap_w ? ib_head1_pc_i : ib_head0_pc_i) : 32'd0;
    assign id0_predict_target_o = 0 < ISSUE_WIDTH ?
        (swap_w ? ib_head1_predict_target_i : ib_head0_predict_target_i) : 32'd0;
    assign id1_valid_o = pair_fire_w;
    assign id1_slot_o = ISSUE_WIDTH == 2 && !swap_w;
    assign id1_pc_o = 1 < ISSUE_WIDTH ?
        (!swap_w ? ib_head1_pc_i : ib_head0_pc_i) : 32'd0;
    assign id1_predict_target_o = 1 < ISSUE_WIDTH ?
        (!swap_w ? ib_head1_predict_target_i : ib_head0_predict_target_i) : 32'd0;
    assign allocate_valid_o = fire_w;
    wire [7:0] allocate_count_q_w;
    wire unused_allocate_count_w = ^(allocate_count_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_allocate_count (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {1'b0,fire_w}}),
        .data1_i({{6{1'b0}}, {fire_w,1'b0}}),
        .select_i(pair_w),
        .data_o(allocate_count_q_w)
    );
    assign allocate_count_o = allocate_count_q_w[1:0];

    assign ib_remove_count_o = allocate_count_o;
    wire memory_slot_w = pair_w && (d_load_w[1] || d_store_w[1]);
    assign lsu_id_valid_o = fire_w && (memory_slot_w ? !d_exception_w[1] :
        !d_exception_w[0] && (d_load_w[0] || d_store_w[0]));
    assign lsu_id_tag_o = memory_slot_w ? slot_tag_w[1] : slot_tag_w[0];
    assign lsu_id_instr_o = memory_slot_w ? ib_head1_instr_i : ib_head0_instr_i;
    assign lsu_id_early_o = memory_slot_w ? eligible_early_w[1] : eligible_early_w[0];
    assign early_req_valid_o = lsu_id_valid_o && lsu_id_early_o;
    // Only one LSU instruction can issue in a group. Its early payload slot
    // therefore follows the registered instruction classes, without the ID
    // ready/pair decision in front of AGU and store-conflict comparison.
    wire early_slot_w = ISSUE_WIDTH == 2 && d_load_w[1] &&
        !(d_load_w[0] || d_store_w[0]);
    assign early_req_tag_o = early_slot_w ? slot_tag_w[1] : slot_tag_w[0];
    generate
        if (ISSUE_WIDTH == 2) begin : g_early_slot_addr
            wire [31:0] early_slot_addr_a_w = early_addr_w[0];
            wire [31:0] early_slot_addr_b_w = early_addr_w[1];
            wire [3:0] early_slot_addr_select_w;
            assign early_slot_addr_select_w[1] = early_slot_w;
            wire [7:0] early_slot_addr_copy1_q_w;
            wire unused_early_slot_addr_copy1_w = ^(early_slot_addr_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_early_slot_addr_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{early_slot_addr_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{early_slot_addr_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(early_slot_addr_copy1_q_w)
            );
            assign early_slot_addr_select_w[2 +: 2] = early_slot_addr_copy1_q_w[1:0];
            wire [7:0] early_slot_addr0_q_w;
            wire unused_early_slot_addr0_w = ^(early_slot_addr0_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_early_slot_addr0 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, early_slot_addr_a_w[7:0]}),
                .data1_i({{0{1'b0}}, early_slot_addr_b_w[7:0]}),
                .select_i(early_slot_addr_select_w[2]),
                .data_o(early_slot_addr0_q_w)
            );
            assign early_req_addr_o[7:0] = early_slot_addr0_q_w[7:0];
            wire [7:0] early_slot_addr8_q_w;
            wire unused_early_slot_addr8_w = ^(early_slot_addr8_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_early_slot_addr8 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, early_slot_addr_a_w[15:8]}),
                .data1_i({{0{1'b0}}, early_slot_addr_b_w[15:8]}),
                .select_i(early_slot_addr_select_w[2]),
                .data_o(early_slot_addr8_q_w)
            );
            assign early_req_addr_o[15:8] = early_slot_addr8_q_w[7:0];
            wire [7:0] early_slot_addr16_q_w;
            wire unused_early_slot_addr16_w = ^(early_slot_addr16_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_early_slot_addr16 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, early_slot_addr_a_w[23:16]}),
                .data1_i({{0{1'b0}}, early_slot_addr_b_w[23:16]}),
                .select_i(early_slot_addr_select_w[3]),
                .data_o(early_slot_addr16_q_w)
            );
            assign early_req_addr_o[23:16] = early_slot_addr16_q_w[7:0];
            wire [7:0] early_slot_addr24_q_w;
            wire unused_early_slot_addr24_w = ^(early_slot_addr24_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_early_slot_addr24 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, early_slot_addr_a_w[31:24]}),
                .data1_i({{0{1'b0}}, early_slot_addr_b_w[31:24]}),
                .select_i(early_slot_addr_select_w[3]),
                .data_o(early_slot_addr24_q_w)
            );
            assign early_req_addr_o[31:24] = early_slot_addr24_q_w[7:0];
            wire unused_early_slot_addr_select_w = ^early_slot_addr_select_w;
            assign early_slot_addr_select_w[0] = 1'b0;
        end else begin : g_single_early_slot_addr
            assign early_req_addr_o = early_addr_w[0];
        end
    endgenerate

    assign allocate0_tag_o = slot_tag_w[0];
    assign allocate0_pc_o = ib_head0_pc_i;
    assign allocate0_instr_o = ib_head0_instr_i;
    assign allocate0_rd_o = d_rd_w[0];
    assign allocate0_dest_o = d_dest_w[0];
    assign allocate0_store_o = d_store_w[0];
    assign allocate0_divide_o = (d_class_w[0] == 5);
    assign allocate0_double_beat_o = d_double_beat_w[0];
    assign allocate0_sid_o = ib_head0_sid_i;
    assign allocate0_group_last_o = ib_head0_group_last_i;
    assign allocate1_tag_o = slot_tag_w[1];
    assign allocate1_pc_o = ib_head1_pc_i;
    assign allocate1_instr_o = ib_head1_instr_i;
    assign allocate1_rd_o = d_rd_w[1];
    assign allocate1_dest_o = d_dest_w[1];
    assign allocate1_store_o = d_store_w[1];
    assign allocate1_divide_o = (d_class_w[1] == 5);
    assign allocate1_double_beat_o = d_double_beat_w[1];
    assign allocate1_sid_o = ib_head1_sid_i;
    assign allocate1_group_last_o = ib_head1_group_last_i;
    generate
        if (0 < ISSUE_WIDTH) begin : g_pipe0
            wire slot_w = swap_w;
            wire take_w = fire_w;
            reg valid_r;
            reg [T-1:0] tag_r;
            reg [31:0] instr_r;
            reg [31:0] imm_r;
            reg [16:0] control_r;
            reg [2:0] class_r;
            reg late_r;
            reg early_r;
            reg load_r;
            reg store_r;
            reg fixed_r;
            reg exception_r;
            reg [3:0] cause_r;
            reg predict_taken_r;
            reg [SID-1:0] sid_r;
            reg [2:0] rm_r;
            wire killed_w = cancel_valid_i && (tag_r-age_head_i) >= cancel_age_w;
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) valid_r <= 1'b0;
                else if (killed_w) valid_r <= 1'b0;
                else if (ISSUE_WIDTH == 2 && ex0_fire_i) valid_r <= take_w;
                else if (!pipeline_stall_i) valid_r <= take_w;
            end
            always @(posedge clk_i) begin
                if (take_w) begin
                    tag_r <= slot_w ? slot_tag_w[1] : slot_tag_w[0];
                    instr_r <= slot_w ? ib_head1_instr_i : ib_head0_instr_i;
                    imm_r <= slot_w ? d_imm_w[1] : d_imm_w[0];
                    control_r <= slot_w ? d_alu_control_w[1] : d_alu_control_w[0];
                    class_r <= d_class_w[slot_w];
                    late_r <= (slot_w ? late1_w : late0_w);
                    early_r <= eligible_early_w[slot_w];
                    load_r <= d_load_w[slot_w];
                    store_r <= d_store_w[slot_w];
                    fixed_r <= d_class_w[slot_w] <= 2 || (d_class_w[slot_w] == 7 &&
                        (slot_w ? ib_head1_instr_i[6] : ib_head0_instr_i[6]) &&
                        (slot_w ? ib_head1_instr_i[14:12] : ib_head0_instr_i[14:12]) != 0);
                    exception_r <= d_exception_w[slot_w];
                    cause_r <= d_cause_w[slot_w];
                    predict_taken_r <= slot_w ? ib_head1_predict_taken_i : ib_head0_predict_taken_i;
                    sid_r <= slot_w ? ib_head1_sid_i : ib_head0_sid_i;
                    rm_r <= FPU_FORMAT == "NONE" ? 3'd0 : d_rm_w[slot_w];
                end
            end
            begin : g_operand1
                reg [T-1:0] producer_r;
                reg [5:0] select_r;
                reg [4:0] mem_select_r;
                wire unused_mem_select_w = ^mem_select_r;
                wire raw_wanted_w = slot_w && group_late_w && raw_w[0];
                wire [4:0] raw_select_w = swap_w ? 5'b00100 : 5'b00010;
                always @(posedge clk_i) begin
                    if (take_w) begin
                        producer_r <= raw_wanted_w ? slot_tag_w[0] :
                            slot_w ? producer_w[2] : producer_w[0];
                        select_r <= raw_wanted_w ? 6'b000001 :
                            slot_w ? ex_select_w[2] : ex_select_w[0];
                        mem_select_r <= raw_wanted_w ? raw_select_w :
                            slot_w ? mem_select_w[2] : mem_select_w[0];
                    end
                end
                assign id0_source1_data_o = {value_w[2],value_w[0]};
                assign execute0_source1_tag_o = producer_r;
                assign execute0_source1_select_o = select_r;
                assign execute0_source1_mem_select_o =
                    ISSUE_WIDTH == 2 ? mem_select_r : 5'b00001;
            end
            begin : g_operand2
                reg [T-1:0] producer_r;
                reg [5:0] select_r;
                reg [4:0] mem_select_r;
                wire unused_mem_select_w = ^mem_select_r;
                wire raw_wanted_w = slot_w && group_late_w && raw_w[1];
                wire [4:0] raw_select_w = swap_w ? 5'b00100 : 5'b00010;
                always @(posedge clk_i) begin
                    if (take_w) begin
                        producer_r <= raw_wanted_w ? slot_tag_w[0] :
                            slot_w ? producer_w[3] : producer_w[1];
                        select_r <= raw_wanted_w ? 6'b000001 :
                            slot_w ? ex_select_w[3] : ex_select_w[1];
                        mem_select_r <= raw_wanted_w ? raw_select_w :
                            slot_w ? mem_select_w[3] : mem_select_w[1];
                    end
                end
                assign id0_source2_data_o = {value_w[3],value_w[1]};
                assign execute0_source2_tag_o = producer_r;
                assign execute0_source2_select_o = select_r;
                assign execute0_source2_mem_select_o =
                    ISSUE_WIDTH == 2 ? mem_select_r : 5'b00001;
            end
            assign execute0_valid_o = valid_r;
            assign execute0_tag_o = tag_r;
            assign execute0_instr_o = instr_r;
            assign execute0_control_o = control_r;
            assign execute0_class_o = class_r;
            assign execute0_late_o = late_r;
            assign execute0_early_o = early_r;
            assign execute0_load_o = load_r;
            assign fixed0_w = fixed_r;
            assign execute0_store_o = store_r;
            assign execute0_exception_o = exception_r;
            assign execute0_cause_o = cause_r;
            assign execute0_tval_o = cause_r == 2 ? instr_r :
                cause_r == 11 ? 32'd0 : execute0_pc_i;
            assign execute0_predict_taken_o = predict_taken_r;
            assign execute0_sid_o = sid_r;
            assign execute0_rm_o = rm_r;
            // Microarchitecture 6.5: immediate assembly precedes the ID/EX edge.
            assign execute0_imm_o = imm_r;
            assign ex_valid_w[0] = execute0_valid_o;
            assign ex_tag_w[0] = execute0_tag_o;
            assign ex_class_w[0] = execute0_class_o;
            assign ex_late_w[0] = execute0_late_o;
            assign ex_early_w[0] = execute0_early_o;
            assign ex_load_w[0] = execute0_load_o;
            if (FPU_FORMAT != "NONE") begin : g_third
                reg [T-1:0] producer_r;
                reg [5:0] select_r;
                always @(posedge clk_i) begin
                    if (take_w) begin
                        producer_r <= producer_w[4];
                        select_r <= ex_select_w[4];
                    end
                end
                assign id0_source3_data_o = value_w[4];
                assign execute0_source3_tag_o = producer_r;
                assign execute0_source3_select_o = select_r;
            end else begin : g_no_third
                assign id0_source3_data_o = {B{1'b0}};
                assign execute0_source3_tag_o = {T{1'b0}};
                assign execute0_source3_select_o = 6'b000001;
            end
        end else begin : g_no_pipe0
            assign execute0_valid_o = 1'b0;
            assign execute0_tag_o = {T{1'b0}};
            assign execute0_instr_o = {32{1'b0}};
            assign execute0_control_o = 17'd0;
            assign execute0_class_o = {3{1'b0}};
            assign execute0_imm_o = {32{1'b0}};
            assign execute0_late_o = 1'b0;
            assign execute0_load_o = 1'b0;
            assign fixed0_w = 1'b0;
            assign execute0_store_o = 1'b0;
            assign execute0_early_o = 1'b0;
            assign execute0_exception_o = 1'b0;
            assign execute0_cause_o = {4{1'b0}};
            assign execute0_tval_o = {32{1'b0}};
            assign execute0_predict_taken_o = 1'b0;
            assign execute0_sid_o = {SID{1'b0}};
            assign execute0_rm_o = {3{1'b0}};
            assign id0_source1_data_o = {(2*B){1'b0}};
            assign execute0_source1_tag_o = {T{1'b0}};
            assign execute0_source1_select_o = {6{1'b0}};
            assign execute0_source1_mem_select_o = {5{1'b0}};
            assign id0_source2_data_o = {(2*B){1'b0}};
            assign execute0_source2_tag_o = {T{1'b0}};
            assign execute0_source2_select_o = {6{1'b0}};
            assign execute0_source2_mem_select_o = {5{1'b0}};
            assign id0_source3_data_o = {B{1'b0}};
            assign execute0_source3_tag_o = {T{1'b0}};
            assign execute0_source3_select_o = {6{1'b0}};
            assign ex_valid_w[0] = 1'b0;
            assign ex_tag_w[0] = {T{1'b0}};
            assign ex_class_w[0] = {3{1'b0}};
            assign ex_late_w[0] = 1'b0;
            assign ex_early_w[0] = 1'b0;
            assign ex_load_w[0] = 1'b0;
        end
    endgenerate
    generate
        if (1 < ISSUE_WIDTH) begin : g_pipe1
            wire slot_w = !swap_w;
            wire take_w = pair_fire_w;
            reg valid_r;
            reg [T-1:0] tag_r;
            reg [31:0] instr_r;
            reg [31:0] imm_r;
            reg [16:0] control_r;
            reg [2:0] class_r;
            reg late_r;
            reg exception_r;
            reg [3:0] cause_r;
            reg predict_taken_r;
            reg [SID-1:0] sid_r;
            reg [2:0] rm_r;
            wire killed_w = cancel_valid_i && (tag_r-age_head_i) >= cancel_age_w;
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) valid_r <= 1'b0;
                else if (killed_w) valid_r <= 1'b0;
                else if (ISSUE_WIDTH == 2 && ex1_fire_i) valid_r <= take_w;
                else if (!pipeline_stall_i) valid_r <= take_w;
            end
            always @(posedge clk_i) begin
                if (take_w) begin
                    tag_r <= slot_w ? slot_tag_w[1] : slot_tag_w[0];
                    instr_r <= slot_w ? ib_head1_instr_i : ib_head0_instr_i;
                    imm_r <= slot_w ? d_imm_w[1] : d_imm_w[0];
                    control_r <= slot_w ? d_alu_control_w[1] : d_alu_control_w[0];
                    class_r <= d_class_w[slot_w];
                    late_r <= (slot_w ? late1_w : late0_w);
                    exception_r <= d_exception_w[slot_w];
                    cause_r <= d_cause_w[slot_w];
                    predict_taken_r <= slot_w ? ib_head1_predict_taken_i : ib_head0_predict_taken_i;
                    sid_r <= slot_w ? ib_head1_sid_i : ib_head0_sid_i;
                    rm_r <= FPU_FORMAT == "NONE" ? 3'd0 : d_rm_w[slot_w];
                end
            end
            begin : g_operand1
                reg [T-1:0] producer_r;
                reg [5:0] select_r;
                reg [4:0] mem_select_r;
                wire unused_mem_select_w = ^mem_select_r;
                wire raw_wanted_w = slot_w && group_late_w && raw_w[0];
                wire [4:0] raw_select_w = swap_w ? 5'b00100 : 5'b00010;
                always @(posedge clk_i) begin
                    if (take_w) begin
                        producer_r <= raw_wanted_w ? slot_tag_w[0] :
                            slot_w ? producer_w[2] : producer_w[0];
                        select_r <= raw_wanted_w ? 6'b000001 :
                            slot_w ? ex_select_w[2] : ex_select_w[0];
                        mem_select_r <= raw_wanted_w ? raw_select_w :
                            slot_w ? mem_select_w[2] : mem_select_w[0];
                    end
                end
                assign id1_source1_data_o = {value_w[2],value_w[0]};
                assign execute1_source1_tag_o = producer_r;
                assign execute1_source1_select_o = select_r;
                assign execute1_source1_mem_select_o =
                    ISSUE_WIDTH == 2 ? mem_select_r : 5'b00001;
            end
            begin : g_operand2
                reg [T-1:0] producer_r;
                reg [5:0] select_r;
                reg [4:0] mem_select_r;
                wire unused_mem_select_w = ^mem_select_r;
                wire raw_wanted_w = slot_w && group_late_w && raw_w[1];
                wire [4:0] raw_select_w = swap_w ? 5'b00100 : 5'b00010;
                always @(posedge clk_i) begin
                    if (take_w) begin
                        producer_r <= raw_wanted_w ? slot_tag_w[0] :
                            slot_w ? producer_w[3] : producer_w[1];
                        select_r <= raw_wanted_w ? 6'b000001 :
                            slot_w ? ex_select_w[3] : ex_select_w[1];
                        mem_select_r <= raw_wanted_w ? raw_select_w :
                            slot_w ? mem_select_w[3] : mem_select_w[1];
                    end
                end
                assign id1_source2_data_o = {value_w[3],value_w[1]};
                assign execute1_source2_tag_o = producer_r;
                assign execute1_source2_select_o = select_r;
                assign execute1_source2_mem_select_o =
                    ISSUE_WIDTH == 2 ? mem_select_r : 5'b00001;
            end
            assign execute1_valid_o = valid_r;
            assign execute1_tag_o = tag_r;
            assign execute1_instr_o = instr_r;
            assign execute1_control_o = control_r;
            assign execute1_class_o = class_r;
            assign execute1_late_o = late_r;
            assign execute1_early_o = 1'b0;
            assign execute1_load_o = 1'b0;
            assign execute1_store_o = 1'b0;
            assign execute1_exception_o = exception_r;
            assign execute1_cause_o = cause_r;
            assign execute1_tval_o = cause_r == 2 ? instr_r :
                cause_r == 11 ? 32'd0 : execute1_pc_i;
            assign execute1_predict_taken_o = predict_taken_r;
            assign execute1_sid_o = sid_r;
            assign execute1_rm_o = rm_r;
            // Microarchitecture 6.5: immediate assembly precedes the ID/EX edge.
            assign execute1_imm_o = imm_r;
            assign ex_valid_w[1] = execute1_valid_o;
            assign ex_tag_w[1] = execute1_tag_o;
            assign ex_class_w[1] = execute1_class_o;
            assign ex_late_w[1] = execute1_late_o;
            assign ex_early_w[1] = execute1_early_o;
            assign ex_load_w[1] = execute1_load_o;
        end else begin : g_no_pipe1
            assign execute1_valid_o = 1'b0;
            assign execute1_tag_o = {T{1'b0}};
            assign execute1_instr_o = {32{1'b0}};
            assign execute1_control_o = 17'd0;
            assign execute1_class_o = {3{1'b0}};
            assign execute1_imm_o = {32{1'b0}};
            assign execute1_late_o = 1'b0;
            assign execute1_load_o = 1'b0;
            assign execute1_store_o = 1'b0;
            assign execute1_early_o = 1'b0;
            assign execute1_exception_o = 1'b0;
            assign execute1_cause_o = {4{1'b0}};
            assign execute1_tval_o = {32{1'b0}};
            assign execute1_predict_taken_o = 1'b0;
            assign execute1_sid_o = {SID{1'b0}};
            assign execute1_rm_o = {3{1'b0}};
            assign id1_source1_data_o = {(2*B){1'b0}};
            assign execute1_source1_tag_o = {T{1'b0}};
            assign execute1_source1_select_o = {6{1'b0}};
            assign execute1_source1_mem_select_o = {5{1'b0}};
            assign id1_source2_data_o = {(2*B){1'b0}};
            assign execute1_source2_tag_o = {T{1'b0}};
            assign execute1_source2_select_o = {6{1'b0}};
            assign execute1_source2_mem_select_o = {5{1'b0}};
            assign ex_valid_w[1] = 1'b0;
            assign ex_tag_w[1] = {T{1'b0}};
            assign ex_class_w[1] = {3{1'b0}};
            assign ex_late_w[1] = 1'b0;
            assign ex_early_w[1] = 1'b0;
            assign ex_load_w[1] = 1'b0;
        end
    endgenerate
    // Observation matches end at CSR event_r before the existing counters.
    // They have no path into source readiness, pairing or execution selection.
    wire [2:0] hpm_load_wait_w;
    wire [2:0] hpm_div_wait_w;
    generate
        begin : g_hpm_source0
            wire stalled_w = 1'b1 && pending_w[0] && !ready_w[0];
            wire [2:0] load_hit_w;
            assign load_hit_w[0] = hpm_load0_valid_i &&
                producer_w[0] == hpm_load0_tag_i;
            assign load_hit_w[1] = hpm_load1_valid_i &&
                producer_w[0] == hpm_load1_tag_i;
            assign load_hit_w[2] = hpm_load2_valid_i &&
                producer_w[0] == hpm_load2_tag_i;
            wire div_hit_w = (hpm_div_run_valid_i && producer_w[0] == hpm_div_run_tag_i) ||
                (hpm_div_result_valid_i && producer_w[0] == hpm_div_result_tag_i) ||
                (source_idex0_hit_w[0] && ex_class_w[0] == 5);
            assign hpm_load_wait_w[0] = stalled_w && |load_hit_w;
            assign hpm_div_wait_w[0] = stalled_w && div_hit_w;
        end
    endgenerate
    generate
        begin : g_hpm_source1
            wire stalled_w = 1'b1 && pending_w[1] && !ready_w[1];
            wire [2:0] load_hit_w;
            assign load_hit_w[0] = hpm_load0_valid_i &&
                producer_w[1] == hpm_load0_tag_i;
            assign load_hit_w[1] = hpm_load1_valid_i &&
                producer_w[1] == hpm_load1_tag_i;
            assign load_hit_w[2] = hpm_load2_valid_i &&
                producer_w[1] == hpm_load2_tag_i;
            wire div_hit_w = (hpm_div_run_valid_i && producer_w[1] == hpm_div_run_tag_i) ||
                (hpm_div_result_valid_i && producer_w[1] == hpm_div_result_tag_i) ||
                (source_idex0_hit_w[1] && ex_class_w[0] == 5);
            assign hpm_load_wait_w[1] = stalled_w && |load_hit_w;
            assign hpm_div_wait_w[1] = stalled_w && div_hit_w;
        end
    endgenerate
    generate
        begin : g_hpm_source4
            wire stalled_w = FPU_FORMAT != "NONE" && d_rs3_used_w[0] && pending_w[4] && !ready_w[4];
            wire [2:0] load_hit_w;
            assign load_hit_w[0] = hpm_load0_valid_i &&
                producer_w[4] == hpm_load0_tag_i;
            assign load_hit_w[1] = hpm_load1_valid_i &&
                producer_w[4] == hpm_load1_tag_i;
            assign load_hit_w[2] = hpm_load2_valid_i &&
                producer_w[4] == hpm_load2_tag_i;
            wire div_hit_w = (hpm_div_run_valid_i && producer_w[4] == hpm_div_run_tag_i) ||
                (hpm_div_result_valid_i && producer_w[4] == hpm_div_result_tag_i) ||
                (source_idex0_hit_w[4] && ex_class_w[0] == 5);
            assign hpm_load_wait_w[2] = stalled_w && |load_hit_w;
            assign hpm_div_wait_w[2] = stalled_w && div_hit_w;
        end
    endgenerate
    wire observe_single_w = ISSUE_WIDTH == 2 && fire_w && !pair_w;
    wire observe_raw_w = observe_single_w && ib_head1_valid_i && !raw_pair_w;
    wire observe_structure_w = observe_single_w && ib_head1_valid_i &&
        (allocate_credit_i < 2 || !sources_ready_w[1] || !units_ready_w[1]);
    wire observe_type_w = observe_single_w && ib_head1_valid_i && !types_pair_w;
    wire observe_wait_w = ib_head0_valid_i && !fire_w && !cancel_valid_i && !redirect_valid_i;
    assign issue_hpm_o = {
        !ib_head0_valid_i && allocate_credit_i != 0 && !cancel_valid_i,
        1'b0,
        observe_wait_w && ((|hpm_div_wait_w) || (d_class_w[0] == 5 && !div_available_w)),
        observe_wait_w && (|hpm_load_wait_w),
        observe_single_w && !ib_head1_valid_i,
        !observe_raw_w && !observe_structure_w && observe_type_w,
        !observe_raw_w && observe_structure_w, observe_raw_w};
    reg [2:0] pair_cause_r;
    reg wait_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin pair_cause_r <= 3'd0; wait_r <= 1'b0; end
        else begin
            wait_r <= ib_head0_valid_i && !fire_w;
            pair_cause_r <= observe_raw_w ? 3'd1 : observe_structure_w ? 3'd2 :
                observe_type_w ? 3'd3 : observe_single_w ? 3'd4 : 3'd0;
        end
    end
    assign issue_pair_cause_o = pair_cause_r;
    assign issue_wait_o = wait_r;
    wire unused_configuration_w = ^{execute0_pc_i, execute1_pc_i,
        defer_w[4], clk_i, rst_n_i, age_head_i, cancel_valid_i,
        cancel_tag_i, redirect_valid_i, pipeline_stall_i, ex0_fire_i, ex1_fire_i,
        csr_fs_i, csr_frm_i,
        allocate_credit_i, div_credit_i, lsu_credit_i, fp_credit_i, ib_head0_valid_i,
        ib_head0_pc_i, ib_head0_instr_i, ib_head0_error_i, ib_head0_candidates_i,
        ib_head0_predict_taken_i, ib_head0_predict_target_i, ib_head0_sid_i,
        ib_head0_group_last_i, mem0_valid_i, mem0_tag_i, mem0_class_i, mem0_load_i,
        mem0_memory_i, mem0_late_i, wb0_valid_i, wb0_tag_i, wb0_rd_i, wb0_data_i,
        ib_head1_valid_i, ib_head1_pc_i, ib_head1_instr_i, ib_head1_error_i,
        ib_head1_candidates_i, ib_head1_predict_taken_i, ib_head1_predict_target_i,
        ib_head1_sid_i, ib_head1_group_last_i, mem1_valid_i, mem1_tag_i,
        mem1_class_i, mem1_load_i, mem1_memory_i, mem1_late_i, wb1_valid_i, wb1_tag_i,
        wb1_rd_i, wb1_data_i, mul_due_valid_i, mul_due_tag_i, fp_wb_valid_i, fp_wb_tag_i,
        fp_wb_rd_i, id_data0_i, id_data1_i, id_data2_i, id_data3_i, fp_read0_data_i,
        fp_read1_data_i, fp_read2_data_i, source0_ready_i, source1_ready_i,
        source2_ready_i, source2_data_i, source3_ready_i,
        source4_ready_i, source4_data_i,

        d_class_w[0], d_class_w[1], d_rs1_w[0], d_rs1_w[1],
        d_rs2_w[0], d_rs2_w[1], d_rs3_w[0], d_rs3_w[1], d_rs1_used_w[0], d_rs1_used_w[1],
        d_rs2_used_w[0], d_rs2_used_w[1], d_rs3_used_w[0], d_rs3_used_w[1], d_rs1_domain_w[0],
        d_rs1_domain_w[1], d_rs2_domain_w[0], d_rs2_domain_w[1], d_rs3_domain_w[0],
        d_rs3_domain_w[1], d_rd_w[0], d_rd_w[1], d_dest_w[0], d_dest_w[1], d_imm_w[0],
        d_imm_w[1], d_load_w[0], d_load_w[1], d_store_w[0], d_store_w[1], d_double_beat_w[0],
        d_double_beat_w[1], d_late_supported_w[0], d_late_supported_w[1], d_rm_w[0], d_rm_w[1],
        d_exception_w[0], d_exception_w[1], d_cause_w[0], d_cause_w[1]};
endmodule
