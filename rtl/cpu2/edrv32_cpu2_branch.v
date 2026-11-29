// File: edrv32_cpu2_branch.v
// Spec: cpu-v2-spec 5.2/5.3; backend microarchitecture 8 (R1).
// Description: EX/MEM resolution sharing ALU comparisons and one oldest redirect register.
// Snapshot training fields are read and registered by frontend at resolution.
// Clock domain: clk_sys.
module edrv32_cpu2_branch #(
    parameter ISSUE_WIDTH = 2,
    parameter [31:0] FPU_FORMAT = "NONE"
) (
    input wire clk_i,
    input wire rst_n_i,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] age_head_i,
    input wire cancel_valid_i,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] cancel_tag_i,
    output wire [32-1:0] ex_branch_target_o,
    output wire [32-1:0] ex_branch_link_o,
    output wire ex_branch_exception_o,
    output wire mem_branch_exception_o,
    input wire ex0_fire_i,
    input wire ex0_valid_i,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] ex0_tag_i,
    input wire [32-1:0] ex0_pc_i,
    input wire [32-1:0] ex0_instr_i,
    input wire [32-1:0] ex0_imm_i,
    input wire ex0_late_i,
    input wire ex0_exception_i,
    input wire [32-1:0] ex0_src1_i,
    input wire [3-1:0] ex0_compare_i,
    input wire ex0_predict_taken_i,
    input wire id0_valid_i,
    input wire [31:0] id0_predict_target_i,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 6 : 5)-1:0] ex0_sid_i,
    input wire mem0_valid_i,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] mem0_tag_i,
    input wire mem0_branch_ready_i,
    input wire [32-1:0] mem0_branch_target_i,
    input wire [3-1:0] mem0_compare_i,
    input wire ex1_fire_i,
    input wire ex1_valid_i,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] ex1_tag_i,
    input wire [32-1:0] ex1_pc_i,
    input wire [32-1:0] ex1_instr_i,
    input wire [32-1:0] ex1_imm_i,
    input wire ex1_late_i,
    input wire ex1_exception_i,
    input wire [32-1:0] ex1_src1_i,
    input wire [3-1:0] ex1_compare_i,
    input wire ex1_predict_taken_i,
    input wire id1_valid_i,
    input wire [31:0] id1_predict_target_i,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 6 : 5)-1:0] ex1_sid_i,
    input wire mem1_valid_i,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] mem1_tag_i,
    input wire mem1_branch_ready_i,
    input wire [32-1:0] mem1_branch_target_i,
    input wire [3-1:0] mem1_compare_i,
    output wire ex_predict_train_valid_o,
    output wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] ex_predict_train_tag_o,
    output wire [32-1:0] ex_predict_train_pc_o,
    output wire ex_predict_train_taken_o,
    output wire [32-1:0] ex_predict_train_target_o,
    output wire [3-1:0] ex_predict_train_type_o,
    output wire ex_predict_train_prediction_o,
    output wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 6 : 5)-1:0] snapshot_ex_sid_o,
    output wire mem_predict_train_valid_o,
    output wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] mem_predict_train_tag_o,
    output wire [32-1:0] mem_predict_train_pc_o,
    output wire mem_predict_train_taken_o,
    output wire [32-1:0] mem_predict_train_target_o,
    output wire [3-1:0] mem_predict_train_type_o,
    output wire mem_predict_train_prediction_o,
    output wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 6 : 5)-1:0] snapshot_mem_sid_o,
    output wire branch_redirect_valid_o,
    output wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] branch_redirect_tag_o,
    output wire [32-1:0] branch_redirect_pc_o,
    output wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 6 : 5)-1:0] branch_redirect_sid_o,
    output wire branch_redirect_ras_pop_o,
    output wire branch_redirect_ras_push_o,
    output wire [32-1:0] branch_redirect_link_o,
    output wire [32-1:0] trace_branch_pc_o,
    output wire [2-1:0] trace_branch_stage_o,
    output wire [2-1:0] trace_branch_cause_o,
    output wire [2-1:0] debug_mem_valid_o
);
    localparam T = ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3;
    localparam SID = ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 6 : 5;
    reg [31:0] ex0_predict_target_r;
    always @(posedge clk_i) begin
        if (id0_valid_i) ex0_predict_target_r <= id0_predict_target_i;
    end
    reg [31:0] ex1_predict_target_r;
    always @(posedge clk_i) begin
        if (id1_valid_i) ex1_predict_target_r <= id1_predict_target_i;
    end
    wire [T-1:0] cancel_age_w = cancel_tag_i-age_head_i;
    wire [1:0] ex_candidate_w;
    wire ex0_control_w = ex0_instr_i[6:0] == 7'h63 ||
        ex0_instr_i[6:0] == 7'h6f || ex0_instr_i[6:0] == 7'h67;
    wire ex0_cancel_w = cancel_valid_i &&
        (ex0_tag_i-age_head_i) >= cancel_age_w;
    assign ex_candidate_w[0] = 0 < ISSUE_WIDTH && ex0_valid_i &&
        !ex0_exception_i && !ex0_cancel_w &&
        (ex0_control_w || ex0_predict_taken_i);
    wire ex1_control_w = ex1_instr_i[6:0] == 7'h63 ||
        ex1_instr_i[6:0] == 7'h6f || ex1_instr_i[6:0] == 7'h67;
    wire ex1_cancel_w = cancel_valid_i &&
        (ex1_tag_i-age_head_i) >= cancel_age_w;
    assign ex_candidate_w[1] = 1 < ISSUE_WIDTH && ex1_valid_i &&
        !ex1_exception_i && !ex1_cancel_w &&
        (ex1_control_w || ex1_predict_taken_i);
    wire ex_pick1_w = ex_candidate_w[1] && (!ex_candidate_w[0] ||
        (ex1_tag_i-age_head_i) < (ex0_tag_i-age_head_i));
    wire [T-1:0] ex_tag_w = ex_pick1_w ? ex1_tag_i : ex0_tag_i;
    wire [32-1:0] ex_pc_w = ex_pick1_w ? ex1_pc_i : ex0_pc_i;
    wire [32-1:0] ex_instr_w = ex_pick1_w ? ex1_instr_i : ex0_instr_i;
    wire [32-1:0] ex_imm_w = ex_pick1_w ? ex1_imm_i : ex0_imm_i;
    wire ex_late_w = ex_pick1_w ? ex1_late_i : ex0_late_i;
    wire [32-1:0] ex_src1_w = ex_pick1_w ? ex1_src1_i : ex0_src1_i;
    wire [3-1:0] ex_compare_w = ex_pick1_w ? ex1_compare_i : ex0_compare_i;
    wire ex_predict_taken_w = ex_pick1_w ? ex1_predict_taken_i : ex0_predict_taken_i;
    wire [32-1:0] ex_predict_target_w = ex_pick1_w ? ex1_predict_target_r : ex0_predict_target_r;
    wire [SID-1:0] ex_sid_w = ex_pick1_w ? ex1_sid_i : ex0_sid_i;
    wire ex_control_w = ex_pick1_w ? ex1_control_w : ex0_control_w;
    wire ex_conditional_w = ex_instr_w[6:0] == 7'h63;
    wire ex_jalr_w = ex_instr_w[6:0] == 7'h67;
    wire [31:0] ex_target_sum_w = (ex_jalr_w ? ex_src1_w : ex_pc_w)+ex_imm_w;
    wire [31:0] ex_target_w = {ex_target_sum_w[31:1], !ex_jalr_w && ex_target_sum_w[0]};
    wire [31:0] ex_link_w = ex_pc_w+32'd4;
    wire ex_condition_w = ex_instr_w[14:13] == 0 ? ex_compare_w[0] :
        ex_instr_w[14:13] == 2 ? ex_compare_w[1] : ex_compare_w[2];
    wire ex_taken_w = ex_control_w && (!ex_conditional_w ||
        (ex_condition_w ^ ex_instr_w[12]));
    wire ex_exception_w = ex_taken_w && ex_target_w[1];
    // Select branch data from registered stage presence. Fire qualifies state
    // changes only, so a stalled MEM cannot enter the EX target/link datapath.
    wire ex_fire_w = ex_pick1_w ? ex1_fire_i : ex0_fire_i;
    wire ex_resolve_w = |ex_candidate_w && ex_fire_w && !ex_late_w;
    wire [31:0] ex_actual_w = ex_taken_w ? ex_target_w : ex_link_w;
    wire ex_direction_miss_w = ex_predict_taken_w != ex_taken_w;
    wire ex_miss_w = ex_resolve_w && !ex_exception_w &&
        (ex_direction_miss_w || (ex_taken_w && ex_predict_target_w != ex_target_w));
    wire ex_rd_link_w = ex_instr_w[11:7] == 1 || ex_instr_w[11:7] == 5;
    wire ex_rs1_link_w = ex_instr_w[19:15] == 1 || ex_instr_w[19:15] == 5;
    wire ex_pop_w = ex_jalr_w && ex_rs1_link_w &&
        (!ex_rd_link_w || ex_instr_w[11:7] != ex_instr_w[19:15]);
    wire ex_push_w = !ex_conditional_w && ex_control_w && ex_rd_link_w;
    wire [2:0] ex_type_w = ex_conditional_w ? 3'd0 :
        ex_pop_w && ex_push_w ? 3'd5 : ex_pop_w ? 3'd4 :
        ex_push_w ? 3'd3 : ex_jalr_w ? 3'd2 : 3'd1;
    wire mem_resolve_w;
    wire [T-1:0] mem_tag_w;
    wire [SID-1:0] mem_sid_w;
    wire [31:0] mem_pc_w;
    wire [31:0] mem_target_w;
    wire [31:0] mem_link_w;
    wire mem_taken_w;
    wire mem_prediction_w;
    wire mem_exception_w;
    wire mem_direction_miss_w;
    wire mem_miss_w;
    generate
        if (ISSUE_WIDTH == 2) begin : g_mem
            reg valid_r;
            reg pipe_r;
            reg [31:0] pc_r;
            reg [31:0] predicted_target_r;
            reg predicted_taken_r;
            reg [SID-1:0] sid_r;
            reg [3:0] condition_r;
            wire stage_valid_w = pipe_r ? mem1_valid_i : mem0_valid_i;
            wire ready_w = pipe_r ? mem1_branch_ready_i : mem0_branch_ready_i;
            wire taken0_w = (|(condition_r[3:1] & mem0_compare_i)) ^ condition_r[0];
            wire taken1_w = (|(condition_r[3:1] & mem1_compare_i)) ^ condition_r[0];
            wire target_diff0_w = predicted_target_r != mem0_branch_target_i;
            wire target_diff1_w = predicted_target_r != mem1_branch_target_i;
            wire target_diff_w = pipe_r ? target_diff1_w : target_diff0_w;
            wire canceled_w = cancel_valid_i && (mem_tag_w-age_head_i) >= cancel_age_w;
            wire enter_w = |ex_candidate_w && ex_fire_w && ex_control_w && ex_late_w;
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) valid_r <= 1'b0;
                else if (enter_w) valid_r <= 1'b1;
                else if (mem_resolve_w || canceled_w) valid_r <= 1'b0;
            end
            always @(posedge clk_i) begin
                if (enter_w) begin
                    pipe_r <= ex_pick1_w;
                    pc_r <= ex_pc_w;
                    predicted_target_r <= ex_predict_target_w;
                    predicted_taken_r <= ex_predict_taken_w;
                    sid_r <= ex_sid_w;
                    condition_r <= {ex_instr_w[14:13] == 3,
                        ex_instr_w[14:13] == 2, ex_instr_w[14:13] == 0,
                        ex_instr_w[12]};
                end
            end
            assign mem_tag_w = pipe_r ? mem1_tag_i : mem0_tag_i;
            assign mem_resolve_w = valid_r && stage_valid_w && ready_w && !canceled_w;
            assign mem_sid_w = sid_r;
            assign mem_pc_w = pc_r;
            assign mem_target_w = pipe_r ? mem1_branch_target_i : mem0_branch_target_i;
            assign mem_link_w = pc_r+32'd4;
            assign mem_taken_w = pipe_r ? taken1_w : taken0_w;
            assign mem_prediction_w = predicted_taken_r;
            assign mem_exception_w = mem_taken_w && mem_target_w[1];
            assign mem_direction_miss_w = predicted_taken_r != mem_taken_w;
            assign mem_miss_w = mem_resolve_w && !mem_exception_w &&
                (mem_direction_miss_w || (mem_taken_w && target_diff_w));
            assign debug_mem_valid_o = {valid_r && pipe_r, valid_r && !pipe_r};
        end else begin : g_no_mem
            assign mem_resolve_w = 1'b0;
            assign mem_tag_w = {T{1'b0}};
            assign mem_sid_w = {SID{1'b0}};
            assign mem_pc_w = 32'd0;
            assign mem_target_w = 32'd0;
            assign mem_link_w = 32'd0;
            assign mem_taken_w = 1'b0;
            assign mem_prediction_w = 1'b0;
            assign mem_exception_w = 1'b0;
            assign mem_direction_miss_w = 1'b0;
            assign mem_miss_w = 1'b0;
            assign debug_mem_valid_o = 2'd0;
        end
    endgenerate
    assign ex_branch_target_o = ex_target_w;
    assign ex_branch_link_o = ex_link_w;
    assign ex_branch_exception_o = ex_exception_w;
    assign mem_branch_exception_o = mem_exception_w;
    assign snapshot_ex_sid_o = ex_sid_w;
    assign snapshot_mem_sid_o = mem_sid_w;
    assign ex_predict_train_valid_o = ex_resolve_w && ex_control_w &&
        !ex_exception_w && !mem_miss_w;
    assign ex_predict_train_tag_o = ex_tag_w;
    assign ex_predict_train_pc_o = ex_pc_w;
    assign ex_predict_train_taken_o = ex_taken_w;
    assign ex_predict_train_target_o = ex_target_w;
    assign ex_predict_train_type_o = ex_type_w;
    assign ex_predict_train_prediction_o = ex_predict_taken_w;
    assign mem_predict_train_valid_o = mem_resolve_w && !mem_exception_w;
    assign mem_predict_train_tag_o = mem_tag_w;
    assign mem_predict_train_pc_o = mem_pc_w;
    assign mem_predict_train_taken_o = mem_taken_w;
    assign mem_predict_train_target_o = mem_target_w;
    assign mem_predict_train_type_o = 3'd0;
    assign mem_predict_train_prediction_o = mem_prediction_w;
    reg redirect_valid_r;
    reg [T-1:0] redirect_tag_r;
    reg [31:0] redirect_pc_r;
    reg [SID-1:0] redirect_sid_r;
    reg pop_r;
    reg push_r;
    reg [31:0] link_r;
    reg [31:0] trace_pc_r;
    reg [1:0] trace_stage_r;
    reg [1:0] trace_cause_r;
    wire redirect_w = mem_miss_w || ex_miss_w;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) redirect_valid_r <= 1'b0;
        else redirect_valid_r <= redirect_w;
    end
    always @(posedge clk_i) begin
        if (redirect_w) begin
            redirect_tag_r <= mem_miss_w ? mem_tag_w : ex_tag_w;
            redirect_pc_r <= mem_miss_w ? (mem_taken_w ? mem_target_w : mem_link_w) : ex_actual_w;
            redirect_sid_r <= mem_miss_w ? mem_sid_w : ex_sid_w;
            pop_r <= !mem_miss_w && ex_pop_w;
            push_r <= !mem_miss_w && ex_push_w;
            link_r <= mem_miss_w ? mem_link_w : ex_link_w;
            trace_pc_r <= mem_miss_w ? mem_pc_w : ex_pc_w;
            trace_stage_r <= mem_miss_w ? 2'd3 : 2'd2;
            trace_cause_r <= mem_miss_w ? (mem_direction_miss_w ? 2'd1 : 2'd2) :
                !ex_control_w ? 2'd3 : ex_direction_miss_w ? 2'd1 : 2'd2;
        end
    end
    assign branch_redirect_valid_o = redirect_valid_r;
    assign branch_redirect_tag_o = redirect_tag_r;
    assign branch_redirect_pc_o = redirect_pc_r;
    assign branch_redirect_sid_o = redirect_sid_r;
    assign branch_redirect_ras_pop_o = pop_r;
    assign branch_redirect_ras_push_o = push_r;
    assign branch_redirect_link_o = link_r;
    assign trace_branch_pc_o = trace_pc_r;
    assign trace_branch_stage_o = trace_stage_r;
    assign trace_branch_cause_o = trace_cause_r;
    wire unused_configuration_w = ^{ex_instr_w[31:20],
        clk_i, rst_n_i, age_head_i, cancel_valid_i, cancel_tag_i,
        ex0_fire_i, ex0_tag_i, ex0_pc_i, ex0_instr_i, ex0_imm_i, ex0_late_i, ex0_exception_i,
        ex0_src1_i, ex0_compare_i, ex0_predict_taken_i, id0_valid_i, id0_predict_target_i,
        ex0_sid_i,
        mem0_valid_i, mem0_tag_i, mem0_branch_ready_i, mem0_branch_target_i, mem0_compare_i,
        ex1_fire_i, ex1_tag_i, ex1_pc_i, ex1_instr_i, ex1_imm_i, ex1_late_i, ex1_exception_i,
        ex1_src1_i, ex1_compare_i, ex1_predict_taken_i, id1_valid_i, id1_predict_target_i,
        ex1_sid_i,
        mem1_valid_i, mem1_tag_i, mem1_branch_ready_i, mem1_branch_target_i, mem1_compare_i};
endmodule
