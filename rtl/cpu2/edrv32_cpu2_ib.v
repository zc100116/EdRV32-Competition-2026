// File: edrv32_cpu2_ib.v
// Spec: cpu-v2-spec 3.3, 5.2, 5.5.
// Description: Fixed-head IB with physical in-flight credits and same-edge owner repair.
// Private interfaces carry frontend context and explicit credit reservation events.
// Clock domain: clk_sys.
module edrv32_cpu2_ib #(
    parameter ISSUE_WIDTH = 2,
    parameter [31:0] FPU_FORMAT = "NONE"
) (
    clk_i,
    rst_n_i,
    fetch_push0_predict_token_i,
    fetch_push0_predict_index0_i,
    fetch_push0_predict_index1_i,
    fetch_push0_predict_index2_i,
    fetch_push0_predict_index3_i,
    fetch_push0_predict_base_index_i,
    fetch_push1_predict_token_i,
    fetch_push1_predict_index0_i,
    fetch_push1_predict_index1_i,
    fetch_push1_predict_index2_i,
    fetch_push1_predict_index3_i,
    fetch_push1_predict_base_index_i,
    ib_head0_predict_token_o,
    ib_head0_predict_index0_o,
    ib_head0_predict_index1_o,
    ib_head0_predict_index2_o,
    ib_head0_predict_index3_o,
    ib_head0_predict_base_index_o,
    ib_head1_predict_token_o,
    ib_head1_predict_index0_o,
    ib_head1_predict_index1_o,
    ib_head1_predict_index2_o,
    ib_head1_predict_index3_o,
    ib_head1_predict_base_index_o,
    fetch_push_valid_i,
    fetch_push_ready_o,
    fetch_push_count_i,
    fetch_push0_pc_i,
    fetch_push0_instr_i,
    fetch_push0_error_i,
    fetch_push0_candidates_i,
    fetch_push0_predict_taken_i,
    fetch_push0_predict_target_i,
    fetch_push0_sid_i,
    fetch_push0_group_last_i,
    fetch_push1_pc_i,
    fetch_push1_instr_i,
    fetch_push1_error_i,
    fetch_push1_candidates_i,
    fetch_push1_predict_taken_i,
    fetch_push1_predict_target_i,
    fetch_push1_sid_i,
    fetch_push1_group_last_i,
    ib_remove_count_i,
    ib_credit_o,
    frontend_flush_i,
    reserve_valid_i,
    reserve_cancel_count_i,
    wb0_valid_i,
    wb0_rd_i,
    wb1_valid_i,
    wb1_rd_i,
    wb0_valid_copy_i,
    wb0_rd_copy_i,
    wb1_valid_copy_i,
    wb1_rd_copy_i,
    ib_head0_valid_o,
    ib_head1_valid_o,
    ib_head0_pc_o,
    ib_head0_instr_o,
    ib_head0_error_o,
    ib_head0_candidates_o,
    ib_head0_predict_taken_o,
    ib_head0_predict_target_o,
    ib_head0_sid_o,
    ib_head0_group_last_o,
    ib_head1_pc_o,
    ib_head1_instr_o,
    ib_head1_error_o,
    ib_head1_candidates_o,
    ib_head1_predict_taken_o,
    ib_head1_predict_target_o,
    ib_head1_sid_o,
    ib_head1_group_last_o,
    ib_count_o
);
    localparam SID = (ISSUE_WIDTH == 2 || FPU_FORMAT == "FD") ? 6 : 5;
    localparam PHYSICAL = (ISSUE_WIDTH == 2) ? 12 : 8;
    localparam [3:0] CAPACITY = (ISSUE_WIDTH == 2) ? 4'd12 : 4'd8;
    input wire fetch_push0_predict_token_i;
    input wire [9-1:0] fetch_push0_predict_index0_i;
    input wire [9-1:0] fetch_push0_predict_index1_i;
    input wire [9-1:0] fetch_push0_predict_index2_i;
    input wire [9-1:0] fetch_push0_predict_index3_i;
    input wire [12-1:0] fetch_push0_predict_base_index_i;
    input wire fetch_push1_predict_token_i;
    input wire [9-1:0] fetch_push1_predict_index0_i;
    input wire [9-1:0] fetch_push1_predict_index1_i;
    input wire [9-1:0] fetch_push1_predict_index2_i;
    input wire [9-1:0] fetch_push1_predict_index3_i;
    input wire [12-1:0] fetch_push1_predict_base_index_i;
    output wire ib_head0_predict_token_o;
    output wire [9-1:0] ib_head0_predict_index0_o;
    output wire [9-1:0] ib_head0_predict_index1_o;
    output wire [9-1:0] ib_head0_predict_index2_o;
    output wire [9-1:0] ib_head0_predict_index3_o;
    output wire [12-1:0] ib_head0_predict_base_index_o;
    output wire ib_head1_predict_token_o;
    output wire [9-1:0] ib_head1_predict_index0_o;
    output wire [9-1:0] ib_head1_predict_index1_o;
    output wire [9-1:0] ib_head1_predict_index2_o;
    output wire [9-1:0] ib_head1_predict_index3_o;
    output wire [12-1:0] ib_head1_predict_base_index_o;
    wire [PHYSICAL*1-1:0] predict_token_flat_w;
    wire [PHYSICAL*9-1:0] predict_index0_flat_w;
    wire [PHYSICAL*9-1:0] predict_index1_flat_w;
    wire [PHYSICAL*9-1:0] predict_index2_flat_w;
    wire [PHYSICAL*9-1:0] predict_index3_flat_w;
    wire [PHYSICAL*12-1:0] predict_base_index_flat_w;
    input wire clk_i;
    input wire rst_n_i;

    // Each accepted group already owns two reserved physical entries; it cannot be blocked.
    input wire fetch_push_valid_i;
    output wire fetch_push_ready_o;
    input wire [2-1:0] fetch_push_count_i;
    input wire [32-1:0] fetch_push0_pc_i;
    input wire [32-1:0] fetch_push0_instr_i;
    input wire fetch_push0_error_i;
    input wire [5-1:0] fetch_push0_candidates_i;
    input wire fetch_push0_predict_taken_i;
    input wire [32-1:0] fetch_push0_predict_target_i;
    input wire [SID-1:0] fetch_push0_sid_i;
    input wire [1-1:0] fetch_push0_group_last_i;
    input wire [32-1:0] fetch_push1_pc_i;
    input wire [32-1:0] fetch_push1_instr_i;
    input wire fetch_push1_error_i;
    input wire [5-1:0] fetch_push1_candidates_i;
    input wire fetch_push1_predict_taken_i;
    input wire [32-1:0] fetch_push1_predict_target_i;
    input wire [SID-1:0] fetch_push1_sid_i;
    input wire [1-1:0] fetch_push1_group_last_i;
    input wire [2-1:0] ib_remove_count_i;
    output wire [4-1:0] ib_credit_o;
    input wire frontend_flush_i;

    // Private IF credits: reserve_valid consumes two slots at I$ acceptance.
    // A push returns its unused reservation; reserve_cancel_count returns whole canceled groups.
    input wire reserve_valid_i;
    input wire [2-1:0] reserve_cancel_count_i;

    // WB copies are registered by commit on the same edge, never delayed locally.
    input wire wb0_valid_i;
    input wire [5-1:0] wb0_rd_i;
    input wire wb1_valid_i;
    input wire [5-1:0] wb1_rd_i;
    input wire wb0_valid_copy_i;
    input wire [4:0] wb0_rd_copy_i;
    input wire wb1_valid_copy_i;
    input wire [4:0] wb1_rd_copy_i;
    output wire ib_head0_valid_o;
    output wire ib_head1_valid_o;
    output wire [32-1:0] ib_head0_pc_o;
    output wire [32-1:0] ib_head0_instr_o;
    output wire ib_head0_error_o;
    output wire [5-1:0] ib_head0_candidates_o;
    output wire ib_head0_predict_taken_o;
    output wire [32-1:0] ib_head0_predict_target_o;
    output wire [SID-1:0] ib_head0_sid_o;
    output wire [1-1:0] ib_head0_group_last_o;
    output wire [32-1:0] ib_head1_pc_o;
    output wire [32-1:0] ib_head1_instr_o;
    output wire ib_head1_error_o;
    output wire [5-1:0] ib_head1_candidates_o;
    output wire ib_head1_predict_taken_o;
    output wire [32-1:0] ib_head1_predict_target_o;
    output wire [SID-1:0] ib_head1_sid_o;
    output wire [1-1:0] ib_head1_group_last_o;

    // I06: expose existing occupancy without another counter.
    output wire [$clog2((ISSUE_WIDTH == 2 ? 8 : 4)+5)-1:0] ib_count_o;
    assign ib_count_o = count_r;
    reg [3:0] count_r;
    reg [3:0] credit_r;
    reg [PHYSICAL:0] occupancy_r;
    wire push_w;
    wire [PHYSICAL:0] retained_w;
    wire [1:0] push_count_w;
    wire [PHYSICAL*32-1:0] pc_flat_w;
    wire [PHYSICAL*32-1:0] instr_flat_w;
    wire [PHYSICAL*1-1:0] error_flat_w;
    wire [PHYSICAL*5-1:0] candidates_flat_w;
    wire [PHYSICAL*1-1:0] predict_taken_flat_w;
    wire [PHYSICAL*32-1:0] predict_target_flat_w;
    wire [PHYSICAL*SID-1:0] sid_flat_w;
    wire [PHYSICAL*1-1:0] group_last_flat_w;
    wire [PHYSICAL*5-1:0] corrected_candidates_w;
    genvar slot;
    wire unused_w;

    // CPU5.1: an empty IB lets the synchronous F2 result enter ID directly.
    // Only the unconsumed prefix is stored; IF ready and credit remain registered-capacity paths.
    wire empty_w = count_r == 4'd0;
    wire [1:0] bypass_remove_count_w = empty_w ? ib_remove_count_i : 2'd0;
    wire [1:0] queued_push_count_w = push_count_w - bypass_remove_count_w;
    assign push_w = fetch_push_valid_i;
    assign push_count_w = push_w ? fetch_push_count_i : 2'd0;
    assign retained_w = empty_w ? occupancy_r : occupancy_r >> ib_remove_count_i;
    assign fetch_push_ready_o = 1'b1;
    assign ib_credit_o = credit_r;
    assign ib_head0_valid_o = !empty_w || fetch_push_valid_i;
    assign ib_head1_valid_o = (ISSUE_WIDTH == 2) &&
        (empty_w ? fetch_push_valid_i && fetch_push_count_i == 2'd2 : count_r >= 4'd2);
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            count_r <= 4'd0;
            credit_r <= CAPACITY;
            occupancy_r <= {{PHYSICAL{1'b0}}, 1'b1};
        end else if (frontend_flush_i) begin
            count_r <= 4'd0;
            credit_r <= CAPACITY - {2'b0, reserve_valid_i, 1'b0};
            occupancy_r <= {{PHYSICAL{1'b0}}, 1'b1};
        end else begin
            count_r <= count_r - {2'b0, ib_remove_count_i} + {2'b0, push_count_w};
            credit_r <= credit_r + {2'b0, ib_remove_count_i} - {2'b0, reserve_valid_i, 1'b0} +
                {1'b0, reserve_cancel_count_i, 1'b0} + (push_w ? 4'd2 -
                {2'b0, fetch_push_count_i} : 4'd0);
            occupancy_r <= retained_w << queued_push_count_w;
        end
    end
    generate
        for (slot = 0; slot < PHYSICAL; slot = slot + 1) begin : g_slot
            wire insert0_w;
            wire insert1_w;
            assign insert0_w = push_w && queued_push_count_w != 0 &&
                bypass_remove_count_w != 2'd1 && retained_w[slot];
            if (slot == 0) begin : g_first
                assign insert1_w = push_w && bypass_remove_count_w == 2'd1;
            end else begin : g_later
                assign insert1_w = push_w && queued_push_count_w == 2'd2 && retained_w[slot-1];
            end
            reg [32-1:0] pc_r;
            wire [32-1:0] pc_next1_w;
            wire [32-1:0] pc_next2_w;
            wire [32-1:0] pc_selected_w;
            assign pc_flat_w[32*slot +: 32] = pc_r;
            if (slot < PHYSICAL-1) begin : g_pc_next1
                assign pc_next1_w = pc_flat_w[32*(slot+1) +: 32];
            end else begin : g_pc_end1
                assign pc_next1_w = {32{1'b0}};
            end
            if (slot < PHYSICAL-2) begin : g_pc_next2
                assign pc_next2_w = pc_flat_w[32*(slot+2) +: 32];
            end else begin : g_pc_end2
                assign pc_next2_w = {32{1'b0}};
            end
            assign pc_selected_w = insert0_w ? fetch_push0_pc_i :
                insert1_w ? fetch_push1_pc_i :
                ib_remove_count_i == 2'd2 ? pc_next2_w :
                ib_remove_count_i == 2'd1 ? pc_next1_w : pc_r;
            always @(posedge clk_i) begin
                pc_r <= pc_selected_w;
            end
            reg [32-1:0] instr_r;
            wire [32-1:0] instr_next1_w;
            wire [32-1:0] instr_next2_w;
            wire [32-1:0] instr_selected_w;
            assign instr_flat_w[32*slot +: 32] = instr_r;
            if (slot < PHYSICAL-1) begin : g_instr_next1
                assign instr_next1_w = instr_flat_w[32*(slot+1) +: 32];
            end else begin : g_instr_end1
                assign instr_next1_w = {32{1'b0}};
            end
            if (slot < PHYSICAL-2) begin : g_instr_next2
                assign instr_next2_w = instr_flat_w[32*(slot+2) +: 32];
            end else begin : g_instr_end2
                assign instr_next2_w = {32{1'b0}};
            end
            assign instr_selected_w = insert0_w ? fetch_push0_instr_i :
                insert1_w ? fetch_push1_instr_i :
                ib_remove_count_i == 2'd2 ? instr_next2_w :
                ib_remove_count_i == 2'd1 ? instr_next1_w : instr_r;
            always @(posedge clk_i) begin
                instr_r <= instr_selected_w;
            end
            reg [1-1:0] error_r;
            wire [1-1:0] error_next1_w;
            wire [1-1:0] error_next2_w;
            wire [1-1:0] error_selected_w;
            assign error_flat_w[1*slot +: 1] = error_r;
            if (slot < PHYSICAL-1) begin : g_error_next1
                assign error_next1_w = error_flat_w[1*(slot+1) +: 1];
            end else begin : g_error_end1
                assign error_next1_w = {1{1'b0}};
            end
            if (slot < PHYSICAL-2) begin : g_error_next2
                assign error_next2_w = error_flat_w[1*(slot+2) +: 1];
            end else begin : g_error_end2
                assign error_next2_w = {1{1'b0}};
            end
            assign error_selected_w = insert0_w ? fetch_push0_error_i :
                insert1_w ? fetch_push1_error_i :
                ib_remove_count_i == 2'd2 ? error_next2_w :
                ib_remove_count_i == 2'd1 ? error_next1_w : error_r;
            always @(posedge clk_i) begin
                error_r <= error_selected_w;
            end
            reg [5-1:0] candidates_r;
            wire [5-1:0] candidates_next1_w;
            wire [5-1:0] candidates_next2_w;
            wire [5-1:0] candidates_selected_w;
            assign candidates_flat_w[5*slot +: 5] = candidates_r;
            if (slot < PHYSICAL-1) begin : g_candidates_next1
                assign candidates_next1_w = corrected_candidates_w[5*(slot+1) +: 5];
            end else begin : g_candidates_end1
                assign candidates_next1_w = {5{1'b0}};
            end
            if (slot < PHYSICAL-2) begin : g_candidates_next2
                assign candidates_next2_w = corrected_candidates_w[5*(slot+2) +: 5];
            end else begin : g_candidates_end2
                assign candidates_next2_w = {5{1'b0}};
            end
            assign candidates_selected_w = insert0_w ? fetch_push0_candidates_i :
                insert1_w ? fetch_push1_candidates_i :
                ib_remove_count_i == 2'd2 ? candidates_next2_w :
                ib_remove_count_i == 2'd1 ? candidates_next1_w :
                corrected_candidates_w[5*slot +: 5];
            wire [1-1:0] region_wb0_valid_w;
            wire [5-1:0] region_wb0_rd_w;
            wire [1-1:0] region_wb1_valid_w;
            wire [5-1:0] region_wb1_rd_w;
            if (slot < PHYSICAL/2) begin : g_wb_region0
                assign region_wb0_valid_w = wb0_valid_i;
                assign region_wb0_rd_w = wb0_rd_i;
                assign region_wb1_valid_w = wb1_valid_i;
                assign region_wb1_rd_w = wb1_rd_i;
            end else begin : g_wb_region1
                assign region_wb0_valid_w = wb0_valid_copy_i;
                assign region_wb0_rd_w = wb0_rd_copy_i;
                assign region_wb1_valid_w = wb1_valid_copy_i;
                assign region_wb1_rd_w = wb1_rd_copy_i;
            end
            wire [4:0] rs1_w;
            wire [4:0] rs2_w;
            wire [1:0] owner1_w;
            wire [1:0] owner2_w;
            assign rs1_w = instr_r[19:15];
            assign rs2_w = instr_r[24:20];
            assign owner1_w = rs1_w == 5'd0 ? 2'b00 :
                region_wb1_valid_w && region_wb1_rd_w == rs1_w ? 2'b11 :
                region_wb0_valid_w && region_wb0_rd_w == rs1_w ? 2'b00 :
                {candidates_r[2], candidates_r[0]};
            assign owner2_w = rs2_w == 5'd0 ? 2'b00 :
                region_wb1_valid_w && region_wb1_rd_w == rs2_w ? 2'b11 :
                region_wb0_valid_w && region_wb0_rd_w == rs2_w ? 2'b00 :
                {candidates_r[3], candidates_r[1]};
            assign corrected_candidates_w[5*slot +: 5] = {candidates_r[4],
                owner2_w[1], owner1_w[1], owner2_w[0], owner1_w[0]};
            always @(posedge clk_i) begin
                candidates_r <= (ISSUE_WIDTH == 2) ? candidates_selected_w : 5'd0;
            end
            reg [1-1:0] predict_taken_r;
            wire [1-1:0] predict_taken_next1_w;
            wire [1-1:0] predict_taken_next2_w;
            wire [1-1:0] predict_taken_selected_w;
            assign predict_taken_flat_w[1*slot +: 1] = predict_taken_r;
            if (slot < PHYSICAL-1) begin : g_predict_taken_next1
                assign predict_taken_next1_w = predict_taken_flat_w[1*(slot+1) +: 1];
            end else begin : g_predict_taken_end1
                assign predict_taken_next1_w = {1{1'b0}};
            end
            if (slot < PHYSICAL-2) begin : g_predict_taken_next2
                assign predict_taken_next2_w = predict_taken_flat_w[1*(slot+2) +: 1];
            end else begin : g_predict_taken_end2
                assign predict_taken_next2_w = {1{1'b0}};
            end
            assign predict_taken_selected_w = insert0_w ? fetch_push0_predict_taken_i :
                insert1_w ? fetch_push1_predict_taken_i :
                ib_remove_count_i == 2'd2 ? predict_taken_next2_w :
                ib_remove_count_i == 2'd1 ? predict_taken_next1_w : predict_taken_r;
            always @(posedge clk_i) begin
                predict_taken_r <= predict_taken_selected_w;
            end
            reg [32-1:0] predict_target_r;
            wire [32-1:0] predict_target_next1_w;
            wire [32-1:0] predict_target_next2_w;
            wire [32-1:0] predict_target_selected_w;
            assign predict_target_flat_w[32*slot +: 32] = predict_target_r;
            if (slot < PHYSICAL-1) begin : g_predict_target_next1
                assign predict_target_next1_w = predict_target_flat_w[32*(slot+1) +: 32];
            end else begin : g_predict_target_end1
                assign predict_target_next1_w = {32{1'b0}};
            end
            if (slot < PHYSICAL-2) begin : g_predict_target_next2
                assign predict_target_next2_w = predict_target_flat_w[32*(slot+2) +: 32];
            end else begin : g_predict_target_end2
                assign predict_target_next2_w = {32{1'b0}};
            end
            assign predict_target_selected_w = insert0_w ? fetch_push0_predict_target_i :
                insert1_w ? fetch_push1_predict_target_i :
                ib_remove_count_i == 2'd2 ? predict_target_next2_w :
                ib_remove_count_i == 2'd1 ? predict_target_next1_w : predict_target_r;
            always @(posedge clk_i) begin
                predict_target_r <= predict_target_selected_w;
            end
            reg [1-1:0] predict_token_r;
            wire [1-1:0] predict_token_next1_w;
            wire [1-1:0] predict_token_next2_w;
            wire [1-1:0] predict_token_selected_w;
            assign predict_token_flat_w[1*slot +: 1] = predict_token_r;
            if (slot < PHYSICAL-1) begin : g_predict_token_next1
                assign predict_token_next1_w = predict_token_flat_w[1*(slot+1) +: 1];
            end else begin : g_predict_token_end1
                assign predict_token_next1_w = {1{1'b0}};
            end
            if (slot < PHYSICAL-2) begin : g_predict_token_next2
                assign predict_token_next2_w = predict_token_flat_w[1*(slot+2) +: 1];
            end else begin : g_predict_token_end2
                assign predict_token_next2_w = {1{1'b0}};
            end
            assign predict_token_selected_w = insert0_w ? fetch_push0_predict_token_i :
                insert1_w ? fetch_push1_predict_token_i :
                ib_remove_count_i == 2'd2 ? predict_token_next2_w :
                ib_remove_count_i == 2'd1 ? predict_token_next1_w : predict_token_r;
            always @(posedge clk_i) begin
                predict_token_r <= (ISSUE_WIDTH == 2) ? predict_token_selected_w : {1{1'b0}};
            end
            reg [9-1:0] predict_index0_r;
            wire [9-1:0] predict_index0_next1_w;
            wire [9-1:0] predict_index0_next2_w;
            wire [9-1:0] predict_index0_selected_w;
            assign predict_index0_flat_w[9*slot +: 9] = predict_index0_r;
            if (slot < PHYSICAL-1) begin : g_predict_index0_next1
                assign predict_index0_next1_w = predict_index0_flat_w[9*(slot+1) +: 9];
            end else begin : g_predict_index0_end1
                assign predict_index0_next1_w = {9{1'b0}};
            end
            if (slot < PHYSICAL-2) begin : g_predict_index0_next2
                assign predict_index0_next2_w = predict_index0_flat_w[9*(slot+2) +: 9];
            end else begin : g_predict_index0_end2
                assign predict_index0_next2_w = {9{1'b0}};
            end
            assign predict_index0_selected_w = insert0_w ? fetch_push0_predict_index0_i :
                insert1_w ? fetch_push1_predict_index0_i :
                ib_remove_count_i == 2'd2 ? predict_index0_next2_w :
                ib_remove_count_i == 2'd1 ? predict_index0_next1_w : predict_index0_r;
            always @(posedge clk_i) begin
                predict_index0_r <= (ISSUE_WIDTH == 2) ? predict_index0_selected_w : {9{1'b0}};
            end
            reg [9-1:0] predict_index1_r;
            wire [9-1:0] predict_index1_next1_w;
            wire [9-1:0] predict_index1_next2_w;
            wire [9-1:0] predict_index1_selected_w;
            assign predict_index1_flat_w[9*slot +: 9] = predict_index1_r;
            if (slot < PHYSICAL-1) begin : g_predict_index1_next1
                assign predict_index1_next1_w = predict_index1_flat_w[9*(slot+1) +: 9];
            end else begin : g_predict_index1_end1
                assign predict_index1_next1_w = {9{1'b0}};
            end
            if (slot < PHYSICAL-2) begin : g_predict_index1_next2
                assign predict_index1_next2_w = predict_index1_flat_w[9*(slot+2) +: 9];
            end else begin : g_predict_index1_end2
                assign predict_index1_next2_w = {9{1'b0}};
            end
            assign predict_index1_selected_w = insert0_w ? fetch_push0_predict_index1_i :
                insert1_w ? fetch_push1_predict_index1_i :
                ib_remove_count_i == 2'd2 ? predict_index1_next2_w :
                ib_remove_count_i == 2'd1 ? predict_index1_next1_w : predict_index1_r;
            always @(posedge clk_i) begin
                predict_index1_r <= (ISSUE_WIDTH == 2) ? predict_index1_selected_w : {9{1'b0}};
            end
            reg [9-1:0] predict_index2_r;
            wire [9-1:0] predict_index2_next1_w;
            wire [9-1:0] predict_index2_next2_w;
            wire [9-1:0] predict_index2_selected_w;
            assign predict_index2_flat_w[9*slot +: 9] = predict_index2_r;
            if (slot < PHYSICAL-1) begin : g_predict_index2_next1
                assign predict_index2_next1_w = predict_index2_flat_w[9*(slot+1) +: 9];
            end else begin : g_predict_index2_end1
                assign predict_index2_next1_w = {9{1'b0}};
            end
            if (slot < PHYSICAL-2) begin : g_predict_index2_next2
                assign predict_index2_next2_w = predict_index2_flat_w[9*(slot+2) +: 9];
            end else begin : g_predict_index2_end2
                assign predict_index2_next2_w = {9{1'b0}};
            end
            assign predict_index2_selected_w = insert0_w ? fetch_push0_predict_index2_i :
                insert1_w ? fetch_push1_predict_index2_i :
                ib_remove_count_i == 2'd2 ? predict_index2_next2_w :
                ib_remove_count_i == 2'd1 ? predict_index2_next1_w : predict_index2_r;
            always @(posedge clk_i) begin
                predict_index2_r <= (ISSUE_WIDTH == 2) ? predict_index2_selected_w : {9{1'b0}};
            end
            reg [9-1:0] predict_index3_r;
            wire [9-1:0] predict_index3_next1_w;
            wire [9-1:0] predict_index3_next2_w;
            wire [9-1:0] predict_index3_selected_w;
            assign predict_index3_flat_w[9*slot +: 9] = predict_index3_r;
            if (slot < PHYSICAL-1) begin : g_predict_index3_next1
                assign predict_index3_next1_w = predict_index3_flat_w[9*(slot+1) +: 9];
            end else begin : g_predict_index3_end1
                assign predict_index3_next1_w = {9{1'b0}};
            end
            if (slot < PHYSICAL-2) begin : g_predict_index3_next2
                assign predict_index3_next2_w = predict_index3_flat_w[9*(slot+2) +: 9];
            end else begin : g_predict_index3_end2
                assign predict_index3_next2_w = {9{1'b0}};
            end
            assign predict_index3_selected_w = insert0_w ? fetch_push0_predict_index3_i :
                insert1_w ? fetch_push1_predict_index3_i :
                ib_remove_count_i == 2'd2 ? predict_index3_next2_w :
                ib_remove_count_i == 2'd1 ? predict_index3_next1_w : predict_index3_r;
            always @(posedge clk_i) begin
                predict_index3_r <= (ISSUE_WIDTH == 2) ? predict_index3_selected_w : {9{1'b0}};
            end
            reg [12-1:0] predict_base_index_r;
            wire [12-1:0] predict_base_index_next1_w;
            wire [12-1:0] predict_base_index_next2_w;
            wire [12-1:0] predict_base_index_selected_w;
            assign predict_base_index_flat_w[12*slot +: 12] = predict_base_index_r;
            if (slot < PHYSICAL-1) begin : g_predict_base_index_next1
                assign predict_base_index_next1_w = predict_base_index_flat_w[12*(slot+1) +: 12];
            end else begin : g_predict_base_index_end1
                assign predict_base_index_next1_w = {12{1'b0}};
            end
            if (slot < PHYSICAL-2) begin : g_predict_base_index_next2
                assign predict_base_index_next2_w = predict_base_index_flat_w[12*(slot+2) +: 12];
            end else begin : g_predict_base_index_end2
                assign predict_base_index_next2_w = {12{1'b0}};
            end
            assign predict_base_index_selected_w = insert0_w ? fetch_push0_predict_base_index_i :
                insert1_w ? fetch_push1_predict_base_index_i :
                ib_remove_count_i == 2'd2 ? predict_base_index_next2_w :
                ib_remove_count_i == 2'd1 ? predict_base_index_next1_w : predict_base_index_r;
            always @(posedge clk_i) begin
                predict_base_index_r <= (ISSUE_WIDTH == 2) ? predict_base_index_selected_w :
                    {12{1'b0}};
            end
            reg [SID-1:0] sid_r;
            wire [SID-1:0] sid_next1_w;
            wire [SID-1:0] sid_next2_w;
            wire [SID-1:0] sid_selected_w;
            assign sid_flat_w[SID*slot +: SID] = sid_r;
            if (slot < PHYSICAL-1) begin : g_sid_next1
                assign sid_next1_w = sid_flat_w[SID*(slot+1) +: SID];
            end else begin : g_sid_end1
                assign sid_next1_w = {SID{1'b0}};
            end
            if (slot < PHYSICAL-2) begin : g_sid_next2
                assign sid_next2_w = sid_flat_w[SID*(slot+2) +: SID];
            end else begin : g_sid_end2
                assign sid_next2_w = {SID{1'b0}};
            end
            assign sid_selected_w = insert0_w ? fetch_push0_sid_i :
                insert1_w ? fetch_push1_sid_i :
                ib_remove_count_i == 2'd2 ? sid_next2_w :
                ib_remove_count_i == 2'd1 ? sid_next1_w : sid_r;
            always @(posedge clk_i) begin
                sid_r <= sid_selected_w;
            end
            reg [1-1:0] group_last_r;
            wire [1-1:0] group_last_next1_w;
            wire [1-1:0] group_last_next2_w;
            wire [1-1:0] group_last_selected_w;
            assign group_last_flat_w[1*slot +: 1] = group_last_r;
            if (slot < PHYSICAL-1) begin : g_group_last_next1
                assign group_last_next1_w = group_last_flat_w[1*(slot+1) +: 1];
            end else begin : g_group_last_end1
                assign group_last_next1_w = {1{1'b0}};
            end
            if (slot < PHYSICAL-2) begin : g_group_last_next2
                assign group_last_next2_w = group_last_flat_w[1*(slot+2) +: 1];
            end else begin : g_group_last_end2
                assign group_last_next2_w = {1{1'b0}};
            end
            assign group_last_selected_w = insert0_w ? fetch_push0_group_last_i :
                insert1_w ? fetch_push1_group_last_i :
                ib_remove_count_i == 2'd2 ? group_last_next2_w :
                ib_remove_count_i == 2'd1 ? group_last_next1_w : group_last_r;
            always @(posedge clk_i) begin
                group_last_r <= group_last_selected_w;
            end
        end
    endgenerate
    // Eight regional occupancy copies keep the new head mux control local.
    // Per-16-bit preserved empty copies align with count_r without adding a data stage.
    wire [3:0] region_count_w [0:7];
    wire [3:0] region_next_count_w [0:7];
    genvar area;
    generate
        for (area = 0; area < 8; area = area+1) begin : g_head_region
            localparam ORIGINAL = area == 0;
            if (ORIGINAL) begin : g_original
                assign region_count_w[area] = count_r;
            end else begin : g_copy
                (* keep = "true", syn_preserve = 1 *) reg [3:0] count_copy_r;
                always @(posedge clk_i or negedge rst_n_i) begin
                    if (!rst_n_i)
                        count_copy_r <= 4'd0;
                    else
                        count_copy_r <= region_next_count_w[area];
                end
                assign region_count_w[area] = count_copy_r;
            end
            assign region_next_count_w[area] = frontend_flush_i ? 4'd0 :
                region_count_w[area] - {2'b0, ib_remove_count_i} + {2'b0, push_count_w};
        end
    endgenerate
    localparam HEAD_BITS = 32 + 32 + 1 + 5 + 1 + 32 + SID + 1 + 49;
    wire [2*HEAD_BITS-1:0] stored_head_w;
    wire [2*HEAD_BITS-1:0] incoming_head_w;
    wire [2*HEAD_BITS-1:0] selected_head_w;
    assign stored_head_w[HEAD_BITS*0 +: HEAD_BITS] = {
        pc_flat_w[32*0 +: 32],
        instr_flat_w[32*0 +: 32],
        error_flat_w[1*0 +: 1],
        candidates_flat_w[5*0 +: 5],
        predict_taken_flat_w[1*0 +: 1],
        predict_target_flat_w[32*0 +: 32],
        predict_token_flat_w[1*0 +: 1],
        predict_index0_flat_w[9*0 +: 9],
        predict_index1_flat_w[9*0 +: 9],
        predict_index2_flat_w[9*0 +: 9],
        predict_index3_flat_w[9*0 +: 9],
        predict_base_index_flat_w[12*0 +: 12],
        sid_flat_w[SID*0 +: SID],
        group_last_flat_w[1*0 +: 1]
    };
    assign incoming_head_w[HEAD_BITS*0 +: HEAD_BITS] = {
        fetch_push0_pc_i,
        fetch_push0_instr_i,
        fetch_push0_error_i,
        fetch_push0_candidates_i,
        fetch_push0_predict_taken_i,
        fetch_push0_predict_target_i,
        fetch_push0_predict_token_i,
        fetch_push0_predict_index0_i,
        fetch_push0_predict_index1_i,
        fetch_push0_predict_index2_i,
        fetch_push0_predict_index3_i,
        fetch_push0_predict_base_index_i,
        fetch_push0_sid_i,
        fetch_push0_group_last_i
    };
    assign {
        ib_head0_pc_o,
        ib_head0_instr_o,
        ib_head0_error_o,
        ib_head0_candidates_o,
        ib_head0_predict_taken_o,
        ib_head0_predict_target_o,
        ib_head0_predict_token_o,
        ib_head0_predict_index0_o,
        ib_head0_predict_index1_o,
        ib_head0_predict_index2_o,
        ib_head0_predict_index3_o,
        ib_head0_predict_base_index_o,
        ib_head0_sid_o,
        ib_head0_group_last_o
    } = selected_head_w[HEAD_BITS*0 +: HEAD_BITS];
    assign stored_head_w[HEAD_BITS*1 +: HEAD_BITS] = {
        pc_flat_w[32*1 +: 32],
        instr_flat_w[32*1 +: 32],
        error_flat_w[1*1 +: 1],
        candidates_flat_w[5*1 +: 5],
        predict_taken_flat_w[1*1 +: 1],
        predict_target_flat_w[32*1 +: 32],
        predict_token_flat_w[1*1 +: 1],
        predict_index0_flat_w[9*1 +: 9],
        predict_index1_flat_w[9*1 +: 9],
        predict_index2_flat_w[9*1 +: 9],
        predict_index3_flat_w[9*1 +: 9],
        predict_base_index_flat_w[12*1 +: 12],
        sid_flat_w[SID*1 +: SID],
        group_last_flat_w[1*1 +: 1]
    };
    assign incoming_head_w[HEAD_BITS*1 +: HEAD_BITS] = {
        fetch_push1_pc_i,
        fetch_push1_instr_i,
        fetch_push1_error_i,
        fetch_push1_candidates_i,
        fetch_push1_predict_taken_i,
        fetch_push1_predict_target_i,
        fetch_push1_predict_token_i,
        fetch_push1_predict_index0_i,
        fetch_push1_predict_index1_i,
        fetch_push1_predict_index2_i,
        fetch_push1_predict_index3_i,
        fetch_push1_predict_base_index_i,
        fetch_push1_sid_i,
        fetch_push1_group_last_i
    };
    assign {
        ib_head1_pc_o,
        ib_head1_instr_o,
        ib_head1_error_o,
        ib_head1_candidates_o,
        ib_head1_predict_taken_o,
        ib_head1_predict_target_o,
        ib_head1_predict_token_o,
        ib_head1_predict_index0_o,
        ib_head1_predict_index1_o,
        ib_head1_predict_index2_o,
        ib_head1_predict_index3_o,
        ib_head1_predict_base_index_o,
        ib_head1_sid_o,
        ib_head1_group_last_o
    } = selected_head_w[HEAD_BITS*1 +: HEAD_BITS];
    genvar head;
    genvar chunk;
    generate
        for (head = 0; head < 2; head = head+1) begin : g_head
            localparam ACTIVE = ISSUE_WIDTH > head;
            if (ACTIVE) begin : g_active
                localparam CHUNKS = (HEAD_BITS+15)/16;
                for (chunk = 0; chunk < CHUNKS; chunk = chunk+1) begin : g_slice
                    localparam WIDTH = HEAD_BITS-16*chunk < 16 ? HEAD_BITS-16*chunk : 16;
                    localparam OFFSET = HEAD_BITS*head+16*chunk;
                    localparam REGION = (head+chunk)%8;
                    (* keep = "true", syn_preserve = 1 *) reg empty_r;
                    always @(posedge clk_i or negedge rst_n_i) begin
                        if (!rst_n_i)
                            empty_r <= 1'b1;
                        else
                            empty_r <= region_next_count_w[REGION] == 4'd0;
                    end
                    assign selected_head_w[OFFSET +: WIDTH] = empty_r ?
                        incoming_head_w[OFFSET +: WIDTH] : stored_head_w[OFFSET +: WIDTH];
                end
            end else begin : g_unused
                assign selected_head_w[HEAD_BITS*head +: HEAD_BITS] = {HEAD_BITS{1'b0}};
            end
        end
    endgenerate
    assign unused_w = ^{candidates_flat_w, stored_head_w, incoming_head_w};
endmodule
