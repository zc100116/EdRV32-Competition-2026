// File: edrv32_cpu2_ib.v
// Spec: cpu-v2-spec 3.3, 5.2, 5.5.
// Description: Two-bank LUTRAM instruction buffer with cached heads and owner candidates.
// Private interfaces carry frontend context and explicit credit reservation events.
// Clock domain: clk_sys.
module edrv32_cpu2_ib #(
    parameter ISSUE_WIDTH = 2
) (
    clk_i,
    rst_n_i,
    fetch_push_valid_i,
    fetch_push_miss_i,
    fetch_push_ready_o,
    fetch_push_count_i,
    fetch_push0_pc_i,
    fetch_push0_instr_i,
    fetch_push0_control_i,
    fetch_push0_error_i,
    fetch_push0_candidates_i,
    fetch_push0_predict_taken_i,
    fetch_push0_predict_target_i,
    fetch_push0_sid_i,
    fetch_push0_group_last_i,
    fetch_push1_pc_i,
    fetch_push1_instr_i,
    fetch_push1_control_i,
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
    ib_head0_control_o,
    ib_head0_error_o,
    ib_head0_candidates_o,
    ib_head0_predict_taken_o,
    ib_head0_predict_target_o,
    ib_head0_sid_o,
    ib_head0_group_last_o,
    ib_head1_pc_o,
    ib_head1_instr_o,
    ib_head1_control_o,
    ib_head1_error_o,
    ib_head1_candidates_o,
    ib_head1_predict_taken_o,
    ib_head1_predict_target_o,
    ib_head1_sid_o,
    ib_head1_group_last_o,
    ib_count_o
);
    localparam SID = 6;
    localparam PHYSICAL = 12;
    localparam PT = 4;
    localparam ROW = PT-1;
    localparam CONTROL = 22;
    localparam PAYLOAD = 99+CONTROL+SID;
    localparam CHUNKS = (PAYLOAD+31)/32;
    localparam [PT:0] WRAP = PHYSICAL;
    localparam [3:0] CAPACITY = 4'd12;
    input wire clk_i;
    input wire rst_n_i;
    input wire fetch_push_valid_i;
    input wire fetch_push_miss_i;
    output wire fetch_push_ready_o;
    input wire [2-1:0] fetch_push_count_i;
    input wire [32-1:0] fetch_push0_pc_i;
    input wire [32-1:0] fetch_push0_instr_i;
    input wire [21:0] fetch_push0_control_i;
    input wire fetch_push0_error_i;
    input wire [5-1:0] fetch_push0_candidates_i;
    input wire fetch_push0_predict_taken_i;
    input wire [32-1:0] fetch_push0_predict_target_i;
    input wire [SID-1:0] fetch_push0_sid_i;
    input wire [1-1:0] fetch_push0_group_last_i;
    input wire [32-1:0] fetch_push1_pc_i;
    input wire [32-1:0] fetch_push1_instr_i;
    input wire [21:0] fetch_push1_control_i;
    input wire fetch_push1_error_i;
    input wire [5-1:0] fetch_push1_candidates_i;
    input wire fetch_push1_predict_taken_i;
    input wire [32-1:0] fetch_push1_predict_target_i;
    input wire [SID-1:0] fetch_push1_sid_i;
    input wire [1-1:0] fetch_push1_group_last_i;
    input wire [2-1:0] ib_remove_count_i;
    output wire [4-1:0] ib_credit_o;
    input wire frontend_flush_i;
    input wire reserve_valid_i;
    input wire [2-1:0] reserve_cancel_count_i;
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
    output wire [21:0] ib_head0_control_o;
    output wire ib_head0_error_o;
    output wire [5-1:0] ib_head0_candidates_o;
    output wire ib_head0_predict_taken_o;
    output wire [32-1:0] ib_head0_predict_target_o;
    output wire [SID-1:0] ib_head0_sid_o;
    output wire [1-1:0] ib_head0_group_last_o;
    output wire [32-1:0] ib_head1_pc_o;
    output wire [32-1:0] ib_head1_instr_o;
    output wire [21:0] ib_head1_control_o;
    output wire ib_head1_error_o;
    output wire [5-1:0] ib_head1_candidates_o;
    output wire ib_head1_predict_taken_o;
    output wire [32-1:0] ib_head1_predict_target_o;
    output wire [SID-1:0] ib_head1_sid_o;
    output wire [1-1:0] ib_head1_group_last_o;
    output wire [4-1:0] ib_count_o;

    reg [PT-1:0] head_r;
    reg [PT-1:0] tail_r;
    reg [3:0] count_r;
    reg [3:0] credit_r;
    reg rollback_valid_r;
    reg [PT-1:0] rollback_tail_r;
    reg [1:0] rollback_count_r;
    wire rollback_miss_w;
    wire [7:0] rollback_miss_q_w;
    wire unused_rollback_miss_w = ^(rollback_miss_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_rollback_miss (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, 1'b0}),
        .data1_i({{7{1'b0}}, !frontend_flush_i}),
        .select_i(fetch_push_miss_i),
        .data_o(rollback_miss_q_w)
    );
    assign rollback_miss_w = rollback_miss_q_w[0:0];
    // A failed newest group never receives a snapshot allocation. Keep its
    // original two-entry request reservation for the later refill response.
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            rollback_valid_r <= 1'b0;
        else
        rollback_valid_r <= rollback_miss_w;
    end
    always @(posedge clk_i) begin
        rollback_tail_r <= tail_r;
        rollback_count_r <= fetch_push_count_i;
    end
    wire [1:0] pushed_w = fetch_push_valid_i ? fetch_push_count_i : 2'd0;
    wire [3:0] count_next_w = count_r + {2'b0,pushed_w} - {2'b0,ib_remove_count_i};
    wire empty_w = count_r == 4'd0;
    wire [PT-1:0] tail_next_w;
    wire [PT-1:0] head_next_w;
    wire [PT-1:0] prefetch0_w;
    wire [PT-1:0] prefetch1_w;
    wire [PAYLOAD-1:0] incoming_w [0:1];
    wire [PAYLOAD-1:0] bank_data_w [0:1];
    wire [PAYLOAD-1:0] bank_write_w [0:1];
    wire [PAYLOAD-1:0] cached_w [0:1];
    wire [4:0] head_candidates_w [0:1];
    wire [4:0] bank_candidates_w [0:1];
    wire [4:0] corrected_w [0:PHYSICAL-1];
    wire [ROW-1:0] write_row_w [0:1];
    wire [ROW-1:0] read_row_w [0:1];
    wire [1:0] bank_enable_w;
    wire unused_w;

    // Pointer arithmetic is at most five bits; exactly one wrap subtraction.
    function [PT-1:0] advance;
        input [PT-1:0] pointer_i;
        input [1:0] amount_i;
        reg [PT:0] sum;
        begin
            sum = {1'b0,pointer_i} + {{(PT-1){1'b0}},amount_i};
            if (sum >= WRAP)
                sum = sum - WRAP;
            advance = sum[PT-1:0];
        end
    endfunction
    wire [1:0] tail_high_next_w = tail_r[3:2] == 2'd2 ?
    2'd0 : tail_r[3:2] + 2'd1;
    wire [11:0] state_selected_w;
    wire [2:0] push0_copy_w;
    wire [2:0] push1_copy_w;
    generate
        wire [7:0] push_copy0_q_w;
        wire unused_push_copy0_w = ^(push_copy0_q_w >> 3);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_push_copy0 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{5{1'b0}}, {3{fetch_push_count_i[0]}}}),
            .data1_i({{5{1'b0}}, {3{fetch_push_count_i[0]}}}),
            .select_i(1'b0),
            .data_o(push_copy0_q_w)
        );
        assign push0_copy_w = push_copy0_q_w[2:0];
        wire [7:0] push_copy1_q_w;
        wire unused_push_copy1_w = ^(push_copy1_q_w >> 3);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_push_copy1 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{5{1'b0}}, {3{fetch_push_count_i[1]}}}),
            .data1_i({{5{1'b0}}, {3{fetch_push_count_i[1]}}}),
            .select_i(1'b0),
            .data_o(push_copy1_q_w)
        );
        assign push1_copy_w = push_copy1_q_w[2:0];
        wire [1:0] pushed0_w = fetch_push_valid_i ? 2'd0 : 2'd0;
        wire [2:0] tail0_low_w = {1'b0,tail_r[1:0]} + {1'b0,pushed0_w};
        wire [PT-1:0] tail0_w = rollback_valid_r ? rollback_tail_r :
        {tail0_low_w[2] ? tail_high_next_w : tail_r[3:2], tail0_low_w[1:0]};
        wire [3:0] count_p0_i0_w = rollback_valid_r ?
        count_r - {2'b0,rollback_count_r} : count_r + {2'b0,pushed0_w} - 4'd0;
        wire [3:0] credit_p0_i0_w = credit_r + 4'd0 -
        {2'b0,reserve_valid_i,1'b0} + {1'b0,reserve_cancel_count_i,1'b0} +
        (fetch_push_valid_i ? 4'd2-4'd0 : 4'd0) -
        (rollback_valid_r ? 4'd2-{2'b0,rollback_count_r} : 4'd0);
        wire [11:0] state_p0_i0_w = {
        frontend_flush_i ? CAPACITY-{2'b0,reserve_valid_i,1'b0} : credit_p0_i0_w,
        frontend_flush_i ? 4'd0 : count_p0_i0_w,
        frontend_flush_i ? {PT{1'b0}} : tail0_w};
        wire [3:0] count_p0_i1_w = rollback_valid_r ?
        count_r - {2'b0,rollback_count_r} : count_r + {2'b0,pushed0_w} - 4'd1;
        wire [3:0] credit_p0_i1_w = credit_r + 4'd1 -
        {2'b0,reserve_valid_i,1'b0} + {1'b0,reserve_cancel_count_i,1'b0} +
        (fetch_push_valid_i ? 4'd2-4'd0 : 4'd0) -
        (rollback_valid_r ? 4'd2-{2'b0,rollback_count_r} : 4'd0);
        wire [11:0] state_p0_i1_w = {
        frontend_flush_i ? CAPACITY-{2'b0,reserve_valid_i,1'b0} : credit_p0_i1_w,
        frontend_flush_i ? 4'd0 : count_p0_i1_w,
        frontend_flush_i ? {PT{1'b0}} : tail0_w};
        wire [3:0] count_p0_i2_w = rollback_valid_r ?
        count_r - {2'b0,rollback_count_r} : count_r + {2'b0,pushed0_w} - 4'd2;
        wire [3:0] credit_p0_i2_w = credit_r + 4'd2 -
        {2'b0,reserve_valid_i,1'b0} + {1'b0,reserve_cancel_count_i,1'b0} +
        (fetch_push_valid_i ? 4'd2-4'd0 : 4'd0) -
        (rollback_valid_r ? 4'd2-{2'b0,rollback_count_r} : 4'd0);
        wire [11:0] state_p0_i2_w = {
        frontend_flush_i ? CAPACITY-{2'b0,reserve_valid_i,1'b0} : credit_p0_i2_w,
        frontend_flush_i ? 4'd0 : count_p0_i2_w,
        frontend_flush_i ? {PT{1'b0}} : tail0_w};
        wire [3:0] count_p0_i3_w = rollback_valid_r ?
        count_r - {2'b0,rollback_count_r} : count_r + {2'b0,pushed0_w} - 4'd3;
        wire [3:0] credit_p0_i3_w = credit_r + 4'd3 -
        {2'b0,reserve_valid_i,1'b0} + {1'b0,reserve_cancel_count_i,1'b0} +
        (fetch_push_valid_i ? 4'd2-4'd0 : 4'd0) -
        (rollback_valid_r ? 4'd2-{2'b0,rollback_count_r} : 4'd0);
        wire [11:0] state_p0_i3_w = {
        frontend_flush_i ? CAPACITY-{2'b0,reserve_valid_i,1'b0} : credit_p0_i3_w,
        frontend_flush_i ? 4'd0 : count_p0_i3_w,
        frontend_flush_i ? {PT{1'b0}} : tail0_w};
        wire [11:0] state_p0_a_w;
        wire [11:0] state_p0_b_w;
        wire [11:0] state_p0_w;
        wire [15:0] state_p0_a_a_w = {{4{1'b0}}, state_p0_i0_w};
        wire [15:0] state_p0_a_b_w = {{4{1'b0}}, state_p0_i1_w};
        wire [15:0] state_p0_a_q_w;
        wire unused_state_p0_a_w = ^(state_p0_a_q_w >> 12);
        genvar state_p0_a_part;
        for (state_p0_a_part = 0; state_p0_a_part < 1; state_p0_a_part =
            state_p0_a_part+1) begin : g_state_p0_a
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i(state_p0_a_a_w[16*state_p0_a_part +: 16]),
                .data1_i(state_p0_a_b_w[16*state_p0_a_part +: 16]),
                .live_i(1'b1),
                .known_way1_i(1'b0),
                .late_way1_i(ib_remove_count_i[0]),
                .data_o(state_p0_a_q_w[16*state_p0_a_part +: 16])
            );
        end
        assign state_p0_a_w = state_p0_a_q_w[11:0];
        wire [15:0] state_p0_b_a_w = {{4{1'b0}}, state_p0_i2_w};
        wire [15:0] state_p0_b_b_w = {{4{1'b0}}, state_p0_i3_w};
        wire [15:0] state_p0_b_q_w;
        wire unused_state_p0_b_w = ^(state_p0_b_q_w >> 12);
        genvar state_p0_b_part;
        for (state_p0_b_part = 0; state_p0_b_part < 1; state_p0_b_part =
            state_p0_b_part+1) begin : g_state_p0_b
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i(state_p0_b_a_w[16*state_p0_b_part +: 16]),
                .data1_i(state_p0_b_b_w[16*state_p0_b_part +: 16]),
                .live_i(1'b1),
                .known_way1_i(1'b0),
                .late_way1_i(ib_remove_count_i[0]),
                .data_o(state_p0_b_q_w[16*state_p0_b_part +: 16])
            );
        end
        assign state_p0_b_w = state_p0_b_q_w[11:0];
        wire [15:0] state_p0_high_a_w = {{4{1'b0}}, state_p0_a_w};
        wire [15:0] state_p0_high_b_w = {{4{1'b0}}, state_p0_b_w};
        wire [15:0] state_p0_high_q_w;
        wire unused_state_p0_high_w = ^(state_p0_high_q_w >> 12);
        genvar state_p0_high_part;
        for (state_p0_high_part = 0; state_p0_high_part < 1; state_p0_high_part =
            state_p0_high_part+1) begin : g_state_p0_high
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i(state_p0_high_a_w[16*state_p0_high_part +: 16]),
                .data1_i(state_p0_high_b_w[16*state_p0_high_part +: 16]),
                .live_i(1'b1),
                .known_way1_i(1'b0),
                .late_way1_i(ib_remove_count_i[1]),
                .data_o(state_p0_high_q_w[16*state_p0_high_part +: 16])
            );
        end
        assign state_p0_w = state_p0_high_q_w[11:0];
        wire [1:0] pushed1_w = fetch_push_valid_i ? 2'd1 : 2'd0;
        wire [2:0] tail1_low_w = {1'b0,tail_r[1:0]} + {1'b0,pushed1_w};
        wire [PT-1:0] tail1_w = rollback_valid_r ? rollback_tail_r :
        {tail1_low_w[2] ? tail_high_next_w : tail_r[3:2], tail1_low_w[1:0]};
        wire [3:0] count_p1_i0_w = rollback_valid_r ?
        count_r - {2'b0,rollback_count_r} : count_r + {2'b0,pushed1_w} - 4'd0;
        wire [3:0] credit_p1_i0_w = credit_r + 4'd0 -
        {2'b0,reserve_valid_i,1'b0} + {1'b0,reserve_cancel_count_i,1'b0} +
        (fetch_push_valid_i ? 4'd2-4'd1 : 4'd0) -
        (rollback_valid_r ? 4'd2-{2'b0,rollback_count_r} : 4'd0);
        wire [11:0] state_p1_i0_w = {
        frontend_flush_i ? CAPACITY-{2'b0,reserve_valid_i,1'b0} : credit_p1_i0_w,
        frontend_flush_i ? 4'd0 : count_p1_i0_w,
        frontend_flush_i ? {PT{1'b0}} : tail1_w};
        wire [3:0] count_p1_i1_w = rollback_valid_r ?
        count_r - {2'b0,rollback_count_r} : count_r + {2'b0,pushed1_w} - 4'd1;
        wire [3:0] credit_p1_i1_w = credit_r + 4'd1 -
        {2'b0,reserve_valid_i,1'b0} + {1'b0,reserve_cancel_count_i,1'b0} +
        (fetch_push_valid_i ? 4'd2-4'd1 : 4'd0) -
        (rollback_valid_r ? 4'd2-{2'b0,rollback_count_r} : 4'd0);
        wire [11:0] state_p1_i1_w = {
        frontend_flush_i ? CAPACITY-{2'b0,reserve_valid_i,1'b0} : credit_p1_i1_w,
        frontend_flush_i ? 4'd0 : count_p1_i1_w,
        frontend_flush_i ? {PT{1'b0}} : tail1_w};
        wire [3:0] count_p1_i2_w = rollback_valid_r ?
        count_r - {2'b0,rollback_count_r} : count_r + {2'b0,pushed1_w} - 4'd2;
        wire [3:0] credit_p1_i2_w = credit_r + 4'd2 -
        {2'b0,reserve_valid_i,1'b0} + {1'b0,reserve_cancel_count_i,1'b0} +
        (fetch_push_valid_i ? 4'd2-4'd1 : 4'd0) -
        (rollback_valid_r ? 4'd2-{2'b0,rollback_count_r} : 4'd0);
        wire [11:0] state_p1_i2_w = {
        frontend_flush_i ? CAPACITY-{2'b0,reserve_valid_i,1'b0} : credit_p1_i2_w,
        frontend_flush_i ? 4'd0 : count_p1_i2_w,
        frontend_flush_i ? {PT{1'b0}} : tail1_w};
        wire [3:0] count_p1_i3_w = rollback_valid_r ?
        count_r - {2'b0,rollback_count_r} : count_r + {2'b0,pushed1_w} - 4'd3;
        wire [3:0] credit_p1_i3_w = credit_r + 4'd3 -
        {2'b0,reserve_valid_i,1'b0} + {1'b0,reserve_cancel_count_i,1'b0} +
        (fetch_push_valid_i ? 4'd2-4'd1 : 4'd0) -
        (rollback_valid_r ? 4'd2-{2'b0,rollback_count_r} : 4'd0);
        wire [11:0] state_p1_i3_w = {
        frontend_flush_i ? CAPACITY-{2'b0,reserve_valid_i,1'b0} : credit_p1_i3_w,
        frontend_flush_i ? 4'd0 : count_p1_i3_w,
        frontend_flush_i ? {PT{1'b0}} : tail1_w};
        wire [11:0] state_p1_a_w;
        wire [11:0] state_p1_b_w;
        wire [11:0] state_p1_w;
        wire [15:0] state_p1_a_a_w = {{4{1'b0}}, state_p1_i0_w};
        wire [15:0] state_p1_a_b_w = {{4{1'b0}}, state_p1_i1_w};
        wire [15:0] state_p1_a_q_w;
        wire unused_state_p1_a_w = ^(state_p1_a_q_w >> 12);
        genvar state_p1_a_part;
        for (state_p1_a_part = 0; state_p1_a_part < 1; state_p1_a_part =
            state_p1_a_part+1) begin : g_state_p1_a
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i(state_p1_a_a_w[16*state_p1_a_part +: 16]),
                .data1_i(state_p1_a_b_w[16*state_p1_a_part +: 16]),
                .live_i(1'b1),
                .known_way1_i(1'b0),
                .late_way1_i(ib_remove_count_i[0]),
                .data_o(state_p1_a_q_w[16*state_p1_a_part +: 16])
            );
        end
        assign state_p1_a_w = state_p1_a_q_w[11:0];
        wire [15:0] state_p1_b_a_w = {{4{1'b0}}, state_p1_i2_w};
        wire [15:0] state_p1_b_b_w = {{4{1'b0}}, state_p1_i3_w};
        wire [15:0] state_p1_b_q_w;
        wire unused_state_p1_b_w = ^(state_p1_b_q_w >> 12);
        genvar state_p1_b_part;
        for (state_p1_b_part = 0; state_p1_b_part < 1; state_p1_b_part =
            state_p1_b_part+1) begin : g_state_p1_b
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i(state_p1_b_a_w[16*state_p1_b_part +: 16]),
                .data1_i(state_p1_b_b_w[16*state_p1_b_part +: 16]),
                .live_i(1'b1),
                .known_way1_i(1'b0),
                .late_way1_i(ib_remove_count_i[0]),
                .data_o(state_p1_b_q_w[16*state_p1_b_part +: 16])
            );
        end
        assign state_p1_b_w = state_p1_b_q_w[11:0];
        wire [15:0] state_p1_high_a_w = {{4{1'b0}}, state_p1_a_w};
        wire [15:0] state_p1_high_b_w = {{4{1'b0}}, state_p1_b_w};
        wire [15:0] state_p1_high_q_w;
        wire unused_state_p1_high_w = ^(state_p1_high_q_w >> 12);
        genvar state_p1_high_part;
        for (state_p1_high_part = 0; state_p1_high_part < 1; state_p1_high_part =
            state_p1_high_part+1) begin : g_state_p1_high
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i(state_p1_high_a_w[16*state_p1_high_part +: 16]),
                .data1_i(state_p1_high_b_w[16*state_p1_high_part +: 16]),
                .live_i(1'b1),
                .known_way1_i(1'b0),
                .late_way1_i(ib_remove_count_i[1]),
                .data_o(state_p1_high_q_w[16*state_p1_high_part +: 16])
            );
        end
        assign state_p1_w = state_p1_high_q_w[11:0];
        wire [1:0] pushed2_w = fetch_push_valid_i ? 2'd2 : 2'd0;
        wire [2:0] tail2_low_w = {1'b0,tail_r[1:0]} + {1'b0,pushed2_w};
        wire [PT-1:0] tail2_w = rollback_valid_r ? rollback_tail_r :
        {tail2_low_w[2] ? tail_high_next_w : tail_r[3:2], tail2_low_w[1:0]};
        wire [3:0] count_p2_i0_w = rollback_valid_r ?
        count_r - {2'b0,rollback_count_r} : count_r + {2'b0,pushed2_w} - 4'd0;
        wire [3:0] credit_p2_i0_w = credit_r + 4'd0 -
        {2'b0,reserve_valid_i,1'b0} + {1'b0,reserve_cancel_count_i,1'b0} +
        (fetch_push_valid_i ? 4'd2-4'd2 : 4'd0) -
        (rollback_valid_r ? 4'd2-{2'b0,rollback_count_r} : 4'd0);
        wire [11:0] state_p2_i0_w = {
        frontend_flush_i ? CAPACITY-{2'b0,reserve_valid_i,1'b0} : credit_p2_i0_w,
        frontend_flush_i ? 4'd0 : count_p2_i0_w,
        frontend_flush_i ? {PT{1'b0}} : tail2_w};
        wire [3:0] count_p2_i1_w = rollback_valid_r ?
        count_r - {2'b0,rollback_count_r} : count_r + {2'b0,pushed2_w} - 4'd1;
        wire [3:0] credit_p2_i1_w = credit_r + 4'd1 -
        {2'b0,reserve_valid_i,1'b0} + {1'b0,reserve_cancel_count_i,1'b0} +
        (fetch_push_valid_i ? 4'd2-4'd2 : 4'd0) -
        (rollback_valid_r ? 4'd2-{2'b0,rollback_count_r} : 4'd0);
        wire [11:0] state_p2_i1_w = {
        frontend_flush_i ? CAPACITY-{2'b0,reserve_valid_i,1'b0} : credit_p2_i1_w,
        frontend_flush_i ? 4'd0 : count_p2_i1_w,
        frontend_flush_i ? {PT{1'b0}} : tail2_w};
        wire [3:0] count_p2_i2_w = rollback_valid_r ?
        count_r - {2'b0,rollback_count_r} : count_r + {2'b0,pushed2_w} - 4'd2;
        wire [3:0] credit_p2_i2_w = credit_r + 4'd2 -
        {2'b0,reserve_valid_i,1'b0} + {1'b0,reserve_cancel_count_i,1'b0} +
        (fetch_push_valid_i ? 4'd2-4'd2 : 4'd0) -
        (rollback_valid_r ? 4'd2-{2'b0,rollback_count_r} : 4'd0);
        wire [11:0] state_p2_i2_w = {
        frontend_flush_i ? CAPACITY-{2'b0,reserve_valid_i,1'b0} : credit_p2_i2_w,
        frontend_flush_i ? 4'd0 : count_p2_i2_w,
        frontend_flush_i ? {PT{1'b0}} : tail2_w};
        wire [3:0] count_p2_i3_w = rollback_valid_r ?
        count_r - {2'b0,rollback_count_r} : count_r + {2'b0,pushed2_w} - 4'd3;
        wire [3:0] credit_p2_i3_w = credit_r + 4'd3 -
        {2'b0,reserve_valid_i,1'b0} + {1'b0,reserve_cancel_count_i,1'b0} +
        (fetch_push_valid_i ? 4'd2-4'd2 : 4'd0) -
        (rollback_valid_r ? 4'd2-{2'b0,rollback_count_r} : 4'd0);
        wire [11:0] state_p2_i3_w = {
        frontend_flush_i ? CAPACITY-{2'b0,reserve_valid_i,1'b0} : credit_p2_i3_w,
        frontend_flush_i ? 4'd0 : count_p2_i3_w,
        frontend_flush_i ? {PT{1'b0}} : tail2_w};
        wire [11:0] state_p2_a_w;
        wire [11:0] state_p2_b_w;
        wire [11:0] state_p2_w;
        wire [15:0] state_p2_a_a_w = {{4{1'b0}}, state_p2_i0_w};
        wire [15:0] state_p2_a_b_w = {{4{1'b0}}, state_p2_i1_w};
        wire [15:0] state_p2_a_q_w;
        wire unused_state_p2_a_w = ^(state_p2_a_q_w >> 12);
        genvar state_p2_a_part;
        for (state_p2_a_part = 0; state_p2_a_part < 1; state_p2_a_part =
            state_p2_a_part+1) begin : g_state_p2_a
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i(state_p2_a_a_w[16*state_p2_a_part +: 16]),
                .data1_i(state_p2_a_b_w[16*state_p2_a_part +: 16]),
                .live_i(1'b1),
                .known_way1_i(1'b0),
                .late_way1_i(ib_remove_count_i[0]),
                .data_o(state_p2_a_q_w[16*state_p2_a_part +: 16])
            );
        end
        assign state_p2_a_w = state_p2_a_q_w[11:0];
        wire [15:0] state_p2_b_a_w = {{4{1'b0}}, state_p2_i2_w};
        wire [15:0] state_p2_b_b_w = {{4{1'b0}}, state_p2_i3_w};
        wire [15:0] state_p2_b_q_w;
        wire unused_state_p2_b_w = ^(state_p2_b_q_w >> 12);
        genvar state_p2_b_part;
        for (state_p2_b_part = 0; state_p2_b_part < 1; state_p2_b_part =
            state_p2_b_part+1) begin : g_state_p2_b
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i(state_p2_b_a_w[16*state_p2_b_part +: 16]),
                .data1_i(state_p2_b_b_w[16*state_p2_b_part +: 16]),
                .live_i(1'b1),
                .known_way1_i(1'b0),
                .late_way1_i(ib_remove_count_i[0]),
                .data_o(state_p2_b_q_w[16*state_p2_b_part +: 16])
            );
        end
        assign state_p2_b_w = state_p2_b_q_w[11:0];
        wire [15:0] state_p2_high_a_w = {{4{1'b0}}, state_p2_a_w};
        wire [15:0] state_p2_high_b_w = {{4{1'b0}}, state_p2_b_w};
        wire [15:0] state_p2_high_q_w;
        wire unused_state_p2_high_w = ^(state_p2_high_q_w >> 12);
        genvar state_p2_high_part;
        for (state_p2_high_part = 0; state_p2_high_part < 1; state_p2_high_part =
            state_p2_high_part+1) begin : g_state_p2_high
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i(state_p2_high_a_w[16*state_p2_high_part +: 16]),
                .data1_i(state_p2_high_b_w[16*state_p2_high_part +: 16]),
                .live_i(1'b1),
                .known_way1_i(1'b0),
                .late_way1_i(ib_remove_count_i[1]),
                .data_o(state_p2_high_q_w[16*state_p2_high_part +: 16])
            );
        end
        assign state_p2_w = state_p2_high_q_w[11:0];
        wire [1:0] pushed3_w = fetch_push_valid_i ? 2'd3 : 2'd0;
        wire [2:0] tail3_low_w = {1'b0,tail_r[1:0]} + {1'b0,pushed3_w};
        wire [PT-1:0] tail3_w = rollback_valid_r ? rollback_tail_r :
        {tail3_low_w[2] ? tail_high_next_w : tail_r[3:2], tail3_low_w[1:0]};
        wire [3:0] count_p3_i0_w = rollback_valid_r ?
        count_r - {2'b0,rollback_count_r} : count_r + {2'b0,pushed3_w} - 4'd0;
        wire [3:0] credit_p3_i0_w = credit_r + 4'd0 -
        {2'b0,reserve_valid_i,1'b0} + {1'b0,reserve_cancel_count_i,1'b0} +
        (fetch_push_valid_i ? 4'd2-4'd3 : 4'd0) -
        (rollback_valid_r ? 4'd2-{2'b0,rollback_count_r} : 4'd0);
        wire [11:0] state_p3_i0_w = {
        frontend_flush_i ? CAPACITY-{2'b0,reserve_valid_i,1'b0} : credit_p3_i0_w,
        frontend_flush_i ? 4'd0 : count_p3_i0_w,
        frontend_flush_i ? {PT{1'b0}} : tail3_w};
        wire [3:0] count_p3_i1_w = rollback_valid_r ?
        count_r - {2'b0,rollback_count_r} : count_r + {2'b0,pushed3_w} - 4'd1;
        wire [3:0] credit_p3_i1_w = credit_r + 4'd1 -
        {2'b0,reserve_valid_i,1'b0} + {1'b0,reserve_cancel_count_i,1'b0} +
        (fetch_push_valid_i ? 4'd2-4'd3 : 4'd0) -
        (rollback_valid_r ? 4'd2-{2'b0,rollback_count_r} : 4'd0);
        wire [11:0] state_p3_i1_w = {
        frontend_flush_i ? CAPACITY-{2'b0,reserve_valid_i,1'b0} : credit_p3_i1_w,
        frontend_flush_i ? 4'd0 : count_p3_i1_w,
        frontend_flush_i ? {PT{1'b0}} : tail3_w};
        wire [3:0] count_p3_i2_w = rollback_valid_r ?
        count_r - {2'b0,rollback_count_r} : count_r + {2'b0,pushed3_w} - 4'd2;
        wire [3:0] credit_p3_i2_w = credit_r + 4'd2 -
        {2'b0,reserve_valid_i,1'b0} + {1'b0,reserve_cancel_count_i,1'b0} +
        (fetch_push_valid_i ? 4'd2-4'd3 : 4'd0) -
        (rollback_valid_r ? 4'd2-{2'b0,rollback_count_r} : 4'd0);
        wire [11:0] state_p3_i2_w = {
        frontend_flush_i ? CAPACITY-{2'b0,reserve_valid_i,1'b0} : credit_p3_i2_w,
        frontend_flush_i ? 4'd0 : count_p3_i2_w,
        frontend_flush_i ? {PT{1'b0}} : tail3_w};
        wire [3:0] count_p3_i3_w = rollback_valid_r ?
        count_r - {2'b0,rollback_count_r} : count_r + {2'b0,pushed3_w} - 4'd3;
        wire [3:0] credit_p3_i3_w = credit_r + 4'd3 -
        {2'b0,reserve_valid_i,1'b0} + {1'b0,reserve_cancel_count_i,1'b0} +
        (fetch_push_valid_i ? 4'd2-4'd3 : 4'd0) -
        (rollback_valid_r ? 4'd2-{2'b0,rollback_count_r} : 4'd0);
        wire [11:0] state_p3_i3_w = {
        frontend_flush_i ? CAPACITY-{2'b0,reserve_valid_i,1'b0} : credit_p3_i3_w,
        frontend_flush_i ? 4'd0 : count_p3_i3_w,
        frontend_flush_i ? {PT{1'b0}} : tail3_w};
        wire [11:0] state_p3_a_w;
        wire [11:0] state_p3_b_w;
        wire [11:0] state_p3_w;
        wire [15:0] state_p3_a_a_w = {{4{1'b0}}, state_p3_i0_w};
        wire [15:0] state_p3_a_b_w = {{4{1'b0}}, state_p3_i1_w};
        wire [15:0] state_p3_a_q_w;
        wire unused_state_p3_a_w = ^(state_p3_a_q_w >> 12);
        genvar state_p3_a_part;
        for (state_p3_a_part = 0; state_p3_a_part < 1; state_p3_a_part =
            state_p3_a_part+1) begin : g_state_p3_a
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i(state_p3_a_a_w[16*state_p3_a_part +: 16]),
                .data1_i(state_p3_a_b_w[16*state_p3_a_part +: 16]),
                .live_i(1'b1),
                .known_way1_i(1'b0),
                .late_way1_i(ib_remove_count_i[0]),
                .data_o(state_p3_a_q_w[16*state_p3_a_part +: 16])
            );
        end
        assign state_p3_a_w = state_p3_a_q_w[11:0];
        wire [15:0] state_p3_b_a_w = {{4{1'b0}}, state_p3_i2_w};
        wire [15:0] state_p3_b_b_w = {{4{1'b0}}, state_p3_i3_w};
        wire [15:0] state_p3_b_q_w;
        wire unused_state_p3_b_w = ^(state_p3_b_q_w >> 12);
        genvar state_p3_b_part;
        for (state_p3_b_part = 0; state_p3_b_part < 1; state_p3_b_part =
            state_p3_b_part+1) begin : g_state_p3_b
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i(state_p3_b_a_w[16*state_p3_b_part +: 16]),
                .data1_i(state_p3_b_b_w[16*state_p3_b_part +: 16]),
                .live_i(1'b1),
                .known_way1_i(1'b0),
                .late_way1_i(ib_remove_count_i[0]),
                .data_o(state_p3_b_q_w[16*state_p3_b_part +: 16])
            );
        end
        assign state_p3_b_w = state_p3_b_q_w[11:0];
        wire [15:0] state_p3_high_a_w = {{4{1'b0}}, state_p3_a_w};
        wire [15:0] state_p3_high_b_w = {{4{1'b0}}, state_p3_b_w};
        wire [15:0] state_p3_high_q_w;
        wire unused_state_p3_high_w = ^(state_p3_high_q_w >> 12);
        genvar state_p3_high_part;
        for (state_p3_high_part = 0; state_p3_high_part < 1; state_p3_high_part =
            state_p3_high_part+1) begin : g_state_p3_high
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i(state_p3_high_a_w[16*state_p3_high_part +: 16]),
                .data1_i(state_p3_high_b_w[16*state_p3_high_part +: 16]),
                .live_i(1'b1),
                .known_way1_i(1'b0),
                .late_way1_i(ib_remove_count_i[1]),
                .data_o(state_p3_high_q_w[16*state_p3_high_part +: 16])
            );
        end
        assign state_p3_w = state_p3_high_q_w[11:0];
        wire [11:0] state_push01_w;
        wire [11:0] state_push23_w;
        wire [7:0] push010_q_w;
        wire unused_push010_w = ^(push010_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_push010 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, state_p0_w[7:0]}),
            .data1_i({{0{1'b0}}, state_p1_w[7:0]}),
            .select_i(push0_copy_w[0]),
            .data_o(push010_q_w)
        );
        assign state_push01_w[7:0] = push010_q_w[7:0];
        wire [7:0] push230_q_w;
        wire unused_push230_w = ^(push230_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_push230 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, state_p2_w[7:0]}),
            .data1_i({{0{1'b0}}, state_p3_w[7:0]}),
            .select_i(push0_copy_w[1]),
            .data_o(push230_q_w)
        );
        assign state_push23_w[7:0] = push230_q_w[7:0];
        wire [7:0] push_high0_q_w;
        wire unused_push_high0_w = ^(push_high0_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_push_high0 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, state_push01_w[7:0]}),
            .data1_i({{0{1'b0}}, state_push23_w[7:0]}),
            .select_i(push1_copy_w[0]),
            .data_o(push_high0_q_w)
        );
        assign state_selected_w[7:0] = push_high0_q_w[7:0];
        wire [7:0] push018_q_w;
        wire unused_push018_w = ^(push018_q_w >> 4);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_push018 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{4{1'b0}}, state_p0_w[11:8]}),
            .data1_i({{4{1'b0}}, state_p1_w[11:8]}),
            .select_i(push0_copy_w[0]),
            .data_o(push018_q_w)
        );
        assign state_push01_w[11:8] = push018_q_w[3:0];
        wire [7:0] push238_q_w;
        wire unused_push238_w = ^(push238_q_w >> 4);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_push238 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{4{1'b0}}, state_p2_w[11:8]}),
            .data1_i({{4{1'b0}}, state_p3_w[11:8]}),
            .select_i(push0_copy_w[1]),
            .data_o(push238_q_w)
        );
        assign state_push23_w[11:8] = push238_q_w[3:0];
        wire [7:0] push_high8_q_w;
        wire unused_push_high8_w = ^(push_high8_q_w >> 4);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_push_high8 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{4{1'b0}}, state_push01_w[11:8]}),
            .data1_i({{4{1'b0}}, state_push23_w[11:8]}),
            .select_i(push1_copy_w[0]),
            .data_o(push_high8_q_w)
        );
        assign state_selected_w[11:8] = push_high8_q_w[3:0];
        wire unused_push_copy_w = ^{push0_copy_w[2],push1_copy_w[2:1]};
    endgenerate
    assign tail_next_w = advance(tail_r,pushed_w);
    assign head_next_w = advance(head_r,ib_remove_count_i);
    // RAM addresses start at the registered head, independently of ID removal.
    assign prefetch0_w = advance(head_r,ISSUE_WIDTH == 2 ? 2'd2 : 2'd1);
    assign prefetch1_w = advance(head_r,ISSUE_WIDTH == 2 ? 2'd3 : 2'd2);
    assign fetch_push_ready_o = 1'b1;
    assign ib_credit_o = credit_r;
    assign ib_count_o = count_r;
    // Spec 5.1: an enqueue becomes visible to ID only after its capture edge.
    assign ib_head0_valid_o = !empty_w && !rollback_valid_r;
    assign ib_head1_valid_o = ISSUE_WIDTH == 2 && count_r >= 4'd2 &&
        !rollback_valid_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            head_r <= {PT{1'b0}};
            tail_r <= {PT{1'b0}};
            count_r <= 4'd0;
            credit_r <= CAPACITY;
        end else begin
            head_r <= frontend_flush_i ? {PT{1'b0}} : head_next_w;
            tail_r <= state_selected_w[3:0];
            count_r <= state_selected_w[7:4];
            credit_r <= state_selected_w[11:8];
        end
    end
    assign incoming_w[0] = {fetch_push0_control_i, fetch_push0_pc_i,
        fetch_push0_instr_i, fetch_push0_error_i,
        fetch_push0_predict_taken_i, fetch_push0_predict_target_i, fetch_push0_sid_i,
        fetch_push0_group_last_i};
    assign incoming_w[1] = {fetch_push1_control_i, fetch_push1_pc_i,
        fetch_push1_instr_i, fetch_push1_error_i,
        fetch_push1_predict_taken_i, fetch_push1_predict_target_i, fetch_push1_sid_i,
        fetch_push1_group_last_i};
    genvar bank;
    genvar chunk;
    genvar row;
    generate
        for (bank = 0; bank < 2; bank = bank+1) begin : g_bank
            wire [PT-1:0] bank_tail_w;
            wire unused_bank_w;
            wire [CHUNKS*32-1:0] write_padded_w;
            wire [CHUNKS*32-1:0] read_padded_w;
            assign unused_bank_w = ^{bank_tail_w[0],read_padded_w[CHUNKS*32-1:PAYLOAD]};
            assign bank_tail_w = advance(tail_r,{1'b0,tail_r[0] != (bank == 1)});
            assign write_row_w[bank] = bank_tail_w[PT-1:1];
            assign read_row_w[bank] = prefetch0_w[0] == (bank == 1) ?
                prefetch0_w[PT-1:1] : prefetch1_w[PT-1:1];
            // Vacant rows may be overwritten before a response is valid. The
            // registered count protects resident words; tag/hit never drives CE.
            assign bank_enable_w[bank] = count_r < CAPACITY &&
                (count_r < CAPACITY-4'd1 || tail_r[0] == (bank == 1));
            // Both words belong to the same snapshot group; only slot/last differ.
            wire [31:0] bank_target_w;
            wire bank_taken_w;
            wire [1:0] bank_low_w;
            wire [31:0] bank_target_a_w = {{0{1'b0}}, incoming_w[0][38:7]};
            wire [31:0] bank_target_b_w = {{0{1'b0}}, incoming_w[1][38:7]};
            wire [31:0] bank_target_q_w;
            wire unused_bank_target_w = ^(bank_target_q_w >> 32);
            genvar bank_target_part;
            for (bank_target_part = 0; bank_target_part < 2; bank_target_part =
                bank_target_part+1) begin : g_bank_target
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i(bank_target_a_w[16*bank_target_part +: 16]),
                    .data1_i(bank_target_b_w[16*bank_target_part +: 16]),
                    .live_i(1'b1),
                    .known_way1_i(1'b0),
                    .late_way1_i(tail_r[0] != (bank == 1)),
                    .data_o(bank_target_q_w[16*bank_target_part +: 16])
                );
            end
            assign bank_target_w = bank_target_q_w[31:0];
            wire [15:0] bank_taken_a_w = {{15{1'b0}}, incoming_w[0][39:39]};
            wire [15:0] bank_taken_b_w = {{15{1'b0}}, incoming_w[1][39:39]};
            wire [15:0] bank_taken_q_w;
            wire unused_bank_taken_w = ^(bank_taken_q_w >> 1);
            genvar bank_taken_part;
            for (bank_taken_part = 0; bank_taken_part < 1; bank_taken_part =
                bank_taken_part+1) begin : g_bank_taken
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i(bank_taken_a_w[16*bank_taken_part +: 16]),
                    .data1_i(bank_taken_b_w[16*bank_taken_part +: 16]),
                    .live_i(1'b1),
                    .known_way1_i(1'b0),
                    .late_way1_i(tail_r[0] != (bank == 1)),
                    .data_o(bank_taken_q_w[16*bank_taken_part +: 16])
                );
            end
            assign bank_taken_w = bank_taken_q_w[0:0];
            wire [15:0] bank_low_a_w = {{14{1'b0}}, incoming_w[0][1:0]};
            wire [15:0] bank_low_b_w = {{14{1'b0}}, incoming_w[1][1:0]};
            wire [15:0] bank_low_q_w;
            wire unused_bank_low_w = ^(bank_low_q_w >> 2);
            genvar bank_low_part;
            for (bank_low_part = 0; bank_low_part < 1; bank_low_part =
                bank_low_part+1) begin : g_bank_low
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i(bank_low_a_w[16*bank_low_part +: 16]),
                    .data1_i(bank_low_b_w[16*bank_low_part +: 16]),
                    .live_i(1'b1),
                    .known_way1_i(1'b0),
                    .late_way1_i(tail_r[0] != (bank == 1)),
                    .data_o(bank_low_q_w[16*bank_low_part +: 16])
                );
            end
            assign bank_low_w = bank_low_q_w[1:0];
            wire [31:0] bank_instr_w;
            wire [21:0] bank_control_w;
            wire [31:0] bank_instr_a_w = {{0{1'b0}}, incoming_w[0][72:41]};
            wire [31:0] bank_instr_b_w = {{0{1'b0}}, incoming_w[1][72:41]};
            wire [31:0] bank_instr_q_w;
            wire unused_bank_instr_w = ^(bank_instr_q_w >> 32);
            genvar bank_instr_part;
            for (bank_instr_part = 0; bank_instr_part < 2; bank_instr_part =
                bank_instr_part+1) begin : g_bank_instr
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i(bank_instr_a_w[16*bank_instr_part +: 16]),
                    .data1_i(bank_instr_b_w[16*bank_instr_part +: 16]),
                    .live_i(1'b1),
                    .known_way1_i(1'b0),
                    .late_way1_i(tail_r[0] != (bank == 1)),
                    .data_o(bank_instr_q_w[16*bank_instr_part +: 16])
                );
            end
            assign bank_instr_w = bank_instr_q_w[31:0];
            wire [31:0] bank_control_a_w = {{10{1'b0}}, incoming_w[0][126:105]};
            wire [31:0] bank_control_b_w = {{10{1'b0}}, incoming_w[1][126:105]};
            wire [31:0] bank_control_q_w;
            wire unused_bank_control_w = ^(bank_control_q_w >> 22);
            genvar bank_control_part;
            for (bank_control_part = 0; bank_control_part < 2; bank_control_part =
                bank_control_part+1) begin : g_bank_control
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i(bank_control_a_w[16*bank_control_part +: 16]),
                    .data1_i(bank_control_b_w[16*bank_control_part +: 16]),
                    .live_i(1'b1),
                    .known_way1_i(1'b0),
                    .late_way1_i(tail_r[0] != (bank == 1)),
                    .data_o(bank_control_q_w[16*bank_control_part +: 16])
                );
            end
            assign bank_control_w = bank_control_q_w[21:0];
            assign bank_write_w[bank][PAYLOAD-1:SID+1] = {
            bank_control_w,
            tail_r[0] == (bank == 1) ? incoming_w[0][104:73] : incoming_w[1][104:73],
            bank_instr_w,
            tail_r[0] == (bank == 1) ? incoming_w[0][40] : incoming_w[1][40],
            bank_taken_w, bank_target_w};
            assign bank_write_w[bank][SID:2] = fetch_push0_sid_i[SID-1:1];
            assign bank_write_w[bank][1:0] = bank_low_w;
            wire [15:0] bank_owner_a_w = {{11{1'b0}}, fetch_push0_candidates_i};
            wire [15:0] bank_owner_b_w = {{11{1'b0}}, fetch_push1_candidates_i};
            wire [15:0] bank_owner_q_w;
            wire unused_bank_owner_w = ^(bank_owner_q_w >> 5);
            genvar bank_owner_part;
            for (bank_owner_part = 0; bank_owner_part < 1; bank_owner_part =
                bank_owner_part+1) begin : g_bank_owner
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i(bank_owner_a_w[16*bank_owner_part +: 16]),
                    .data1_i(bank_owner_b_w[16*bank_owner_part +: 16]),
                    .live_i(1'b1),
                    .known_way1_i(1'b0),
                    .late_way1_i(tail_r[0] != (bank == 1)),
                    .data_o(bank_owner_q_w[16*bank_owner_part +: 16])
                );
            end
            assign bank_candidates_w[bank] = bank_owner_q_w[4:0];

            assign write_padded_w = {{(CHUNKS*32-PAYLOAD){1'b0}},bank_write_w[bank]};
            assign bank_data_w[bank] = read_padded_w[PAYLOAD-1:0];
            for (chunk = 0; chunk < CHUNKS; chunk = chunk+1) begin : g_word
                edrv32_ram_cpu2_rf u_payload (
                    .clk_i(clk_i),
                    .wr_en_i(bank_enable_w[bank]),
                    .wr_addr_i({{(5-ROW){1'b0}},write_row_w[bank]}),
                    .wr_data_i(write_padded_w[32*chunk +: 32]),
                    .rd_addr_i({{(5-ROW){1'b0}},read_row_w[bank]}),
                    .rd_data_o(read_padded_w[32*chunk +: 32])
                );
            end
            if (ISSUE_WIDTH == 2) begin : g_owners
                wire [9:0] sources_w = bank_write_w[bank][PAYLOAD-CONTROL-40 -: 10];
                for (row = 0; row < PHYSICAL/2; row = row+1) begin : g_row
                    localparam POSITION = 2*row+bank;
                    localparam [ROW-1:0] ADDRESS = row;
                    reg [4:0] candidates_r;
                    reg [9:0] source_r;
                    wire wb0_valid_w;
                    wire [4:0] wb0_rd_w;
                    wire wb1_valid_w;
                    wire [4:0] wb1_rd_w;
                    wire [1:0] owner1_w;
                    wire [1:0] owner2_w;
                    if (POSITION < PHYSICAL/2) begin : g_main
                        assign wb0_valid_w = wb0_valid_i;
                        assign wb0_rd_w = wb0_rd_i;
                        assign wb1_valid_w = wb1_valid_i;
                        assign wb1_rd_w = wb1_rd_i;
                    end else begin : g_copy
                        assign wb0_valid_w = wb0_valid_copy_i;
                        assign wb0_rd_w = wb0_rd_copy_i;
                        assign wb1_valid_w = wb1_valid_copy_i;
                        assign wb1_rd_w = wb1_rd_copy_i;
                    end
                    assign owner1_w = source_r[4:0] == 5'd0 ? 2'b00 :
                        wb1_valid_w && wb1_rd_w == source_r[4:0] ? 2'b11 :
                        wb0_valid_w && wb0_rd_w == source_r[4:0] ? 2'b00 :
                        {candidates_r[2],candidates_r[0]};
                    assign owner2_w = source_r[9:5] == 5'd0 ? 2'b00 :
                        wb1_valid_w && wb1_rd_w == source_r[9:5] ? 2'b11 :
                        wb0_valid_w && wb0_rd_w == source_r[9:5] ? 2'b00 :
                        {candidates_r[3],candidates_r[1]};
                    assign corrected_w[POSITION] = {candidates_r[4],owner2_w[1],owner1_w[1],
                        owner2_w[0],owner1_w[0]};
                    wire [4:0] next_candidates_w;
                    wire [15:0] candidate_capture_a_w = {{11{1'b0}}, corrected_w[POSITION]};
                    wire [15:0] candidate_capture_b_w = {{11{1'b0}}, bank_candidates_w[bank]};
                    wire [15:0] candidate_capture_q_w;
                    wire unused_candidate_capture_w = ^(candidate_capture_q_w >> 5);
                    genvar candidate_capture_part;
                    for (candidate_capture_part = 0; candidate_capture_part < 1;
                        candidate_capture_part =
                        candidate_capture_part+1) begin : g_candidate_capture
                        (* keep = "true", keep_hierarchy =
                            "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                            .clk_i(clk_i),
                            .rst_n_i(rst_n_i),
                            .data0_i(candidate_capture_a_w[16*candidate_capture_part +: 16]),
                            .data1_i(candidate_capture_b_w[16*candidate_capture_part +: 16]),
                            .live_i(1'b1),
                            .known_way1_i(1'b0),
                            .late_way1_i(bank_enable_w[bank] && write_row_w[bank] == ADDRESS),
                            .data_o(candidate_capture_q_w[16*candidate_capture_part +: 16])
                        );
                    end
                    assign next_candidates_w = candidate_capture_q_w[4:0];
                    always @(posedge clk_i) begin
                        if (bank_enable_w[bank] && write_row_w[bank] == ADDRESS)
                        source_r <= sources_w;
                        candidates_r <= next_candidates_w;
                    end
                end
            end else begin : g_no_owners
                assign corrected_w[bank] = 5'd0;
                assign corrected_w[2+bank] = 5'd0;
                assign corrected_w[4+bank] = 5'd0;
                assign corrected_w[6+bank] = 5'd0;
                assign corrected_w[8+bank] = 5'd0;
                assign corrected_w[10+bank] = 5'd0;
            end
        end
    endgenerate
    generate
        if (ISSUE_WIDTH == 2) begin : g_dual_head
            // Registered head/count form every possible next candidate record
            // in parallel. ID removal only selects the completed alternatives.
            wire [19:0] candidates_by_offset_w;
            genvar candidate_offset;
            for (candidate_offset = 0; candidate_offset < 4;
                candidate_offset = candidate_offset+1) begin : g_candidate_offset
                localparam [1:0] OFFSET = candidate_offset;
                wire from_input_w = {2'b0,OFFSET} >= count_r;
                wire input_slot_w = OFFSET[0] ^ count_r[0];
                wire [PT-1:0] position_w = advance(head_r,OFFSET);
                wire [4:0] input_candidates_w;
                wire [15:0] offset_input_a_w = {{11{1'b0}}, fetch_push0_candidates_i};
                wire [15:0] offset_input_b_w = {{11{1'b0}}, fetch_push1_candidates_i};
                wire [15:0] offset_input_q_w;
                wire unused_offset_input_w = ^(offset_input_q_w >> 5);
                genvar offset_input_part;
                for (offset_input_part = 0; offset_input_part < 1; offset_input_part =
                    offset_input_part+1) begin : g_offset_input
                    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(offset_input_a_w[16*offset_input_part +: 16]),
                        .data1_i(offset_input_b_w[16*offset_input_part +: 16]),
                        .live_i(1'b1),
                        .known_way1_i(1'b0),
                        .late_way1_i(input_slot_w),
                        .data_o(offset_input_q_w[16*offset_input_part +: 16])
                    );
                end
                assign input_candidates_w = offset_input_q_w[4:0];
                wire [15:0] offset_source_a_w = {{11{1'b0}}, corrected_w[position_w]};
                wire [15:0] offset_source_b_w = {{11{1'b0}}, input_candidates_w};
                wire [15:0] offset_source_q_w;
                wire unused_offset_source_w = ^(offset_source_q_w >> 5);
                genvar offset_source_part;
                for (offset_source_part = 0; offset_source_part < 1; offset_source_part =
                    offset_source_part+1) begin : g_offset_source
                    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(offset_source_a_w[16*offset_source_part +: 16]),
                        .data1_i(offset_source_b_w[16*offset_source_part +: 16]),
                        .live_i(1'b1),
                        .known_way1_i(1'b0),
                        .late_way1_i(from_input_w),
                        .data_o(offset_source_q_w[16*offset_source_part +: 16])
                    );
                end
                assign candidates_by_offset_w[5*candidate_offset +: 5] = offset_source_q_w[4:0];

            end
            assign ib_head0_candidates_o = head_candidates_w[0];
            assign ib_head1_candidates_o = head_candidates_w[1];
            for (bank = 0; bank < 2; bank = bank+1) begin : g_cache
                localparam [2:0] RANK = bank;
                reg [PAYLOAD-1:0] payload_r;
                reg [4:0] candidates_r;
                wire [2:0] offset_w = {1'b0,ib_remove_count_i} + RANK;
                wire from_input_w = {1'b0,offset_w} >= count_r;
                wire position_w = head_next_w[0] ^ (bank == 1);
                reg [PAYLOAD-1:0] next_payload_w;
                wire unused_next_payload_w = ^next_payload_w;
                wire input_slot_w = offset_w[0] ^ count_r[0];
                wire [1:0] payload_source_w = {from_input_w,
                    from_input_w ? input_slot_w : position_w};
                always @(*) begin
                    if (bank == 0 && !from_input_w && ib_remove_count_i == 1)
                        next_payload_w = cached_w[1];
                    else begin
                        case (payload_source_w)
                            2'd0: next_payload_w = bank_data_w[0];
                            2'd1: next_payload_w = bank_data_w[1];
                            2'd2: next_payload_w = incoming_w[0];
                            default: next_payload_w = incoming_w[1];
                        endcase
                    end
                end
                wire [37:0] head_rest_w;
                wire [37:0] bank_rest_w;
                wire [37:0] input_rest_w;
                wire [37:0] source_rest_w;
                wire [37:0] head_bank_rest_a_w = {bank_data_w[0][104:73],bank_data_w[0][40],
                    bank_data_w[0][6:2]};
                wire [37:0] head_bank_rest_b_w = {bank_data_w[1][104:73],bank_data_w[1][40],
                    bank_data_w[1][6:2]};
                wire [7:0] head_bank_rest_select_w;
                assign head_bank_rest_select_w[1] = position_w;
                wire [7:0] head_bank_rest_copy1_q_w;
                wire unused_head_bank_rest_copy1_w = ^(head_bank_rest_copy1_q_w >> 2);
                (* keep = "true", keep_hierarchy =
                    "yes" *) edrv32_cpu2_late_mux8 u_head_bank_rest_copy1 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{6{1'b0}}, {2{head_bank_rest_select_w[1]}}}),
                    .data1_i({{6{1'b0}}, {2{head_bank_rest_select_w[1]}}}),
                    .select_i(1'b0),
                    .data_o(head_bank_rest_copy1_q_w)
                );
                assign head_bank_rest_select_w[2 +: 2] = head_bank_rest_copy1_q_w[1:0];
                wire [7:0] head_bank_rest_copy2_q_w;
                wire unused_head_bank_rest_copy2_w = ^(head_bank_rest_copy2_q_w >> 2);
                (* keep = "true", keep_hierarchy =
                    "yes" *) edrv32_cpu2_late_mux8 u_head_bank_rest_copy2 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{6{1'b0}}, {2{head_bank_rest_select_w[2]}}}),
                    .data1_i({{6{1'b0}}, {2{head_bank_rest_select_w[2]}}}),
                    .select_i(1'b0),
                    .data_o(head_bank_rest_copy2_q_w)
                );
                assign head_bank_rest_select_w[4 +: 2] = head_bank_rest_copy2_q_w[1:0];
                wire [7:0] head_bank_rest_copy3_q_w;
                wire unused_head_bank_rest_copy3_w = ^(head_bank_rest_copy3_q_w >> 2);
                (* keep = "true", keep_hierarchy =
                    "yes" *) edrv32_cpu2_late_mux8 u_head_bank_rest_copy3 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{6{1'b0}}, {2{head_bank_rest_select_w[3]}}}),
                    .data1_i({{6{1'b0}}, {2{head_bank_rest_select_w[3]}}}),
                    .select_i(1'b0),
                    .data_o(head_bank_rest_copy3_q_w)
                );
                assign head_bank_rest_select_w[6 +: 2] = head_bank_rest_copy3_q_w[1:0];
                wire [7:0] head_bank_rest0_q_w;
                wire unused_head_bank_rest0_w = ^(head_bank_rest0_q_w >> 8);
                (* keep = "true", keep_hierarchy =
                    "yes" *) edrv32_cpu2_late_mux8 u_head_bank_rest0 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, head_bank_rest_a_w[7:0]}),
                    .data1_i({{0{1'b0}}, head_bank_rest_b_w[7:0]}),
                    .select_i(head_bank_rest_select_w[4]),
                    .data_o(head_bank_rest0_q_w)
                );
                assign bank_rest_w[7:0] = head_bank_rest0_q_w[7:0];
                wire [7:0] head_bank_rest8_q_w;
                wire unused_head_bank_rest8_w = ^(head_bank_rest8_q_w >> 8);
                (* keep = "true", keep_hierarchy =
                    "yes" *) edrv32_cpu2_late_mux8 u_head_bank_rest8 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, head_bank_rest_a_w[15:8]}),
                    .data1_i({{0{1'b0}}, head_bank_rest_b_w[15:8]}),
                    .select_i(head_bank_rest_select_w[4]),
                    .data_o(head_bank_rest8_q_w)
                );
                assign bank_rest_w[15:8] = head_bank_rest8_q_w[7:0];
                wire [7:0] head_bank_rest16_q_w;
                wire unused_head_bank_rest16_w = ^(head_bank_rest16_q_w >> 8);
                (* keep = "true", keep_hierarchy =
                    "yes" *) edrv32_cpu2_late_mux8 u_head_bank_rest16 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, head_bank_rest_a_w[23:16]}),
                    .data1_i({{0{1'b0}}, head_bank_rest_b_w[23:16]}),
                    .select_i(head_bank_rest_select_w[5]),
                    .data_o(head_bank_rest16_q_w)
                );
                assign bank_rest_w[23:16] = head_bank_rest16_q_w[7:0];
                wire [7:0] head_bank_rest24_q_w;
                wire unused_head_bank_rest24_w = ^(head_bank_rest24_q_w >> 8);
                (* keep = "true", keep_hierarchy =
                    "yes" *) edrv32_cpu2_late_mux8 u_head_bank_rest24 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, head_bank_rest_a_w[31:24]}),
                    .data1_i({{0{1'b0}}, head_bank_rest_b_w[31:24]}),
                    .select_i(head_bank_rest_select_w[5]),
                    .data_o(head_bank_rest24_q_w)
                );
                assign bank_rest_w[31:24] = head_bank_rest24_q_w[7:0];
                wire [7:0] head_bank_rest32_q_w;
                wire unused_head_bank_rest32_w = ^(head_bank_rest32_q_w >> 6);
                (* keep = "true", keep_hierarchy =
                    "yes" *) edrv32_cpu2_late_mux8 u_head_bank_rest32 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{2{1'b0}}, head_bank_rest_a_w[37:32]}),
                    .data1_i({{2{1'b0}}, head_bank_rest_b_w[37:32]}),
                    .select_i(head_bank_rest_select_w[6]),
                    .data_o(head_bank_rest32_q_w)
                );
                assign bank_rest_w[37:32] = head_bank_rest32_q_w[5:0];
                wire unused_head_bank_rest_select_w = ^head_bank_rest_select_w;
                assign head_bank_rest_select_w[0] = 1'b0;
                wire [37:0] head_input_rest_a_w = {incoming_w[0][104:73],incoming_w[0][40],
                    incoming_w[0][6:2]};
                wire [37:0] head_input_rest_b_w = {incoming_w[1][104:73],incoming_w[1][40],
                    incoming_w[1][6:2]};
                wire [7:0] head_input_rest_select_w;
                assign head_input_rest_select_w[1] = input_slot_w;
                wire [7:0] head_input_rest_copy1_q_w;
                wire unused_head_input_rest_copy1_w = ^(head_input_rest_copy1_q_w >> 2);
                (* keep = "true", keep_hierarchy =
                    "yes" *) edrv32_cpu2_late_mux8 u_head_input_rest_copy1 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{6{1'b0}}, {2{head_input_rest_select_w[1]}}}),
                    .data1_i({{6{1'b0}}, {2{head_input_rest_select_w[1]}}}),
                    .select_i(1'b0),
                    .data_o(head_input_rest_copy1_q_w)
                );
                assign head_input_rest_select_w[2 +: 2] = head_input_rest_copy1_q_w[1:0];
                wire [7:0] head_input_rest_copy2_q_w;
                wire unused_head_input_rest_copy2_w = ^(head_input_rest_copy2_q_w >> 2);
                (* keep = "true", keep_hierarchy =
                    "yes" *) edrv32_cpu2_late_mux8 u_head_input_rest_copy2 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{6{1'b0}}, {2{head_input_rest_select_w[2]}}}),
                    .data1_i({{6{1'b0}}, {2{head_input_rest_select_w[2]}}}),
                    .select_i(1'b0),
                    .data_o(head_input_rest_copy2_q_w)
                );
                assign head_input_rest_select_w[4 +: 2] = head_input_rest_copy2_q_w[1:0];
                wire [7:0] head_input_rest_copy3_q_w;
                wire unused_head_input_rest_copy3_w = ^(head_input_rest_copy3_q_w >> 2);
                (* keep = "true", keep_hierarchy =
                    "yes" *) edrv32_cpu2_late_mux8 u_head_input_rest_copy3 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{6{1'b0}}, {2{head_input_rest_select_w[3]}}}),
                    .data1_i({{6{1'b0}}, {2{head_input_rest_select_w[3]}}}),
                    .select_i(1'b0),
                    .data_o(head_input_rest_copy3_q_w)
                );
                assign head_input_rest_select_w[6 +: 2] = head_input_rest_copy3_q_w[1:0];
                wire [7:0] head_input_rest0_q_w;
                wire unused_head_input_rest0_w = ^(head_input_rest0_q_w >> 8);
                (* keep = "true", keep_hierarchy =
                    "yes" *) edrv32_cpu2_late_mux8 u_head_input_rest0 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, head_input_rest_a_w[7:0]}),
                    .data1_i({{0{1'b0}}, head_input_rest_b_w[7:0]}),
                    .select_i(head_input_rest_select_w[4]),
                    .data_o(head_input_rest0_q_w)
                );
                assign input_rest_w[7:0] = head_input_rest0_q_w[7:0];
                wire [7:0] head_input_rest8_q_w;
                wire unused_head_input_rest8_w = ^(head_input_rest8_q_w >> 8);
                (* keep = "true", keep_hierarchy =
                    "yes" *) edrv32_cpu2_late_mux8 u_head_input_rest8 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, head_input_rest_a_w[15:8]}),
                    .data1_i({{0{1'b0}}, head_input_rest_b_w[15:8]}),
                    .select_i(head_input_rest_select_w[4]),
                    .data_o(head_input_rest8_q_w)
                );
                assign input_rest_w[15:8] = head_input_rest8_q_w[7:0];
                wire [7:0] head_input_rest16_q_w;
                wire unused_head_input_rest16_w = ^(head_input_rest16_q_w >> 8);
                (* keep = "true", keep_hierarchy =
                    "yes" *) edrv32_cpu2_late_mux8 u_head_input_rest16 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, head_input_rest_a_w[23:16]}),
                    .data1_i({{0{1'b0}}, head_input_rest_b_w[23:16]}),
                    .select_i(head_input_rest_select_w[5]),
                    .data_o(head_input_rest16_q_w)
                );
                assign input_rest_w[23:16] = head_input_rest16_q_w[7:0];
                wire [7:0] head_input_rest24_q_w;
                wire unused_head_input_rest24_w = ^(head_input_rest24_q_w >> 8);
                (* keep = "true", keep_hierarchy =
                    "yes" *) edrv32_cpu2_late_mux8 u_head_input_rest24 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, head_input_rest_a_w[31:24]}),
                    .data1_i({{0{1'b0}}, head_input_rest_b_w[31:24]}),
                    .select_i(head_input_rest_select_w[5]),
                    .data_o(head_input_rest24_q_w)
                );
                assign input_rest_w[31:24] = head_input_rest24_q_w[7:0];
                wire [7:0] head_input_rest32_q_w;
                wire unused_head_input_rest32_w = ^(head_input_rest32_q_w >> 6);
                (* keep = "true", keep_hierarchy =
                    "yes" *) edrv32_cpu2_late_mux8 u_head_input_rest32 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{2{1'b0}}, head_input_rest_a_w[37:32]}),
                    .data1_i({{2{1'b0}}, head_input_rest_b_w[37:32]}),
                    .select_i(head_input_rest_select_w[6]),
                    .data_o(head_input_rest32_q_w)
                );
                assign input_rest_w[37:32] = head_input_rest32_q_w[5:0];
                wire unused_head_input_rest_select_w = ^head_input_rest_select_w;
                assign head_input_rest_select_w[0] = 1'b0;
                wire [37:0] head_source_rest_a_w = bank_rest_w;
                wire [37:0] head_source_rest_b_w = input_rest_w;
                wire [7:0] head_source_rest_select_w;
                assign head_source_rest_select_w[1] = from_input_w;
                wire [7:0] head_source_rest_copy1_q_w;
                wire unused_head_source_rest_copy1_w = ^(head_source_rest_copy1_q_w >> 2);
                (* keep = "true", keep_hierarchy =
                    "yes" *) edrv32_cpu2_late_mux8 u_head_source_rest_copy1 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{6{1'b0}}, {2{head_source_rest_select_w[1]}}}),
                    .data1_i({{6{1'b0}}, {2{head_source_rest_select_w[1]}}}),
                    .select_i(1'b0),
                    .data_o(head_source_rest_copy1_q_w)
                );
                assign head_source_rest_select_w[2 +: 2] = head_source_rest_copy1_q_w[1:0];
                wire [7:0] head_source_rest_copy2_q_w;
                wire unused_head_source_rest_copy2_w = ^(head_source_rest_copy2_q_w >> 2);
                (* keep = "true", keep_hierarchy =
                    "yes" *) edrv32_cpu2_late_mux8 u_head_source_rest_copy2 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{6{1'b0}}, {2{head_source_rest_select_w[2]}}}),
                    .data1_i({{6{1'b0}}, {2{head_source_rest_select_w[2]}}}),
                    .select_i(1'b0),
                    .data_o(head_source_rest_copy2_q_w)
                );
                assign head_source_rest_select_w[4 +: 2] = head_source_rest_copy2_q_w[1:0];
                wire [7:0] head_source_rest_copy3_q_w;
                wire unused_head_source_rest_copy3_w = ^(head_source_rest_copy3_q_w >> 2);
                (* keep = "true", keep_hierarchy =
                    "yes" *) edrv32_cpu2_late_mux8 u_head_source_rest_copy3 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{6{1'b0}}, {2{head_source_rest_select_w[3]}}}),
                    .data1_i({{6{1'b0}}, {2{head_source_rest_select_w[3]}}}),
                    .select_i(1'b0),
                    .data_o(head_source_rest_copy3_q_w)
                );
                assign head_source_rest_select_w[6 +: 2] = head_source_rest_copy3_q_w[1:0];
                wire [7:0] head_source_rest0_q_w;
                wire unused_head_source_rest0_w = ^(head_source_rest0_q_w >> 8);
                (* keep = "true", keep_hierarchy =
                    "yes" *) edrv32_cpu2_late_mux8 u_head_source_rest0 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, head_source_rest_a_w[7:0]}),
                    .data1_i({{0{1'b0}}, head_source_rest_b_w[7:0]}),
                    .select_i(head_source_rest_select_w[4]),
                    .data_o(head_source_rest0_q_w)
                );
                assign source_rest_w[7:0] = head_source_rest0_q_w[7:0];
                wire [7:0] head_source_rest8_q_w;
                wire unused_head_source_rest8_w = ^(head_source_rest8_q_w >> 8);
                (* keep = "true", keep_hierarchy =
                    "yes" *) edrv32_cpu2_late_mux8 u_head_source_rest8 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, head_source_rest_a_w[15:8]}),
                    .data1_i({{0{1'b0}}, head_source_rest_b_w[15:8]}),
                    .select_i(head_source_rest_select_w[4]),
                    .data_o(head_source_rest8_q_w)
                );
                assign source_rest_w[15:8] = head_source_rest8_q_w[7:0];
                wire [7:0] head_source_rest16_q_w;
                wire unused_head_source_rest16_w = ^(head_source_rest16_q_w >> 8);
                (* keep = "true", keep_hierarchy =
                    "yes" *) edrv32_cpu2_late_mux8 u_head_source_rest16 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, head_source_rest_a_w[23:16]}),
                    .data1_i({{0{1'b0}}, head_source_rest_b_w[23:16]}),
                    .select_i(head_source_rest_select_w[5]),
                    .data_o(head_source_rest16_q_w)
                );
                assign source_rest_w[23:16] = head_source_rest16_q_w[7:0];
                wire [7:0] head_source_rest24_q_w;
                wire unused_head_source_rest24_w = ^(head_source_rest24_q_w >> 8);
                (* keep = "true", keep_hierarchy =
                    "yes" *) edrv32_cpu2_late_mux8 u_head_source_rest24 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, head_source_rest_a_w[31:24]}),
                    .data1_i({{0{1'b0}}, head_source_rest_b_w[31:24]}),
                    .select_i(head_source_rest_select_w[5]),
                    .data_o(head_source_rest24_q_w)
                );
                assign source_rest_w[31:24] = head_source_rest24_q_w[7:0];
                wire [7:0] head_source_rest32_q_w;
                wire unused_head_source_rest32_w = ^(head_source_rest32_q_w >> 6);
                (* keep = "true", keep_hierarchy =
                    "yes" *) edrv32_cpu2_late_mux8 u_head_source_rest32 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{2{1'b0}}, head_source_rest_a_w[37:32]}),
                    .data1_i({{2{1'b0}}, head_source_rest_b_w[37:32]}),
                    .select_i(head_source_rest_select_w[6]),
                    .data_o(head_source_rest32_q_w)
                );
                assign source_rest_w[37:32] = head_source_rest32_q_w[5:0];
                wire unused_head_source_rest_select_w = ^head_source_rest_select_w;
                assign head_source_rest_select_w[0] = 1'b0;
                wire [37:0] head_move_rest_a_w = source_rest_w;
                wire [37:0] head_move_rest_b_w = {cached_w[1][104:73],cached_w[1][40],
                    cached_w[1][6:2]};
                wire [7:0] head_move_rest_select_w;
                assign head_move_rest_select_w[1] = bank == 0 && !from_input_w &&
                    ib_remove_count_i == 1;
                wire [7:0] head_move_rest_copy1_q_w;
                wire unused_head_move_rest_copy1_w = ^(head_move_rest_copy1_q_w >> 2);
                (* keep = "true", keep_hierarchy =
                    "yes" *) edrv32_cpu2_late_mux8 u_head_move_rest_copy1 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{6{1'b0}}, {2{head_move_rest_select_w[1]}}}),
                    .data1_i({{6{1'b0}}, {2{head_move_rest_select_w[1]}}}),
                    .select_i(1'b0),
                    .data_o(head_move_rest_copy1_q_w)
                );
                assign head_move_rest_select_w[2 +: 2] = head_move_rest_copy1_q_w[1:0];
                wire [7:0] head_move_rest_copy2_q_w;
                wire unused_head_move_rest_copy2_w = ^(head_move_rest_copy2_q_w >> 2);
                (* keep = "true", keep_hierarchy =
                    "yes" *) edrv32_cpu2_late_mux8 u_head_move_rest_copy2 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{6{1'b0}}, {2{head_move_rest_select_w[2]}}}),
                    .data1_i({{6{1'b0}}, {2{head_move_rest_select_w[2]}}}),
                    .select_i(1'b0),
                    .data_o(head_move_rest_copy2_q_w)
                );
                assign head_move_rest_select_w[4 +: 2] = head_move_rest_copy2_q_w[1:0];
                wire [7:0] head_move_rest_copy3_q_w;
                wire unused_head_move_rest_copy3_w = ^(head_move_rest_copy3_q_w >> 2);
                (* keep = "true", keep_hierarchy =
                    "yes" *) edrv32_cpu2_late_mux8 u_head_move_rest_copy3 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{6{1'b0}}, {2{head_move_rest_select_w[3]}}}),
                    .data1_i({{6{1'b0}}, {2{head_move_rest_select_w[3]}}}),
                    .select_i(1'b0),
                    .data_o(head_move_rest_copy3_q_w)
                );
                assign head_move_rest_select_w[6 +: 2] = head_move_rest_copy3_q_w[1:0];
                wire [7:0] head_move_rest0_q_w;
                wire unused_head_move_rest0_w = ^(head_move_rest0_q_w >> 8);
                (* keep = "true", keep_hierarchy =
                    "yes" *) edrv32_cpu2_late_mux8 u_head_move_rest0 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, head_move_rest_a_w[7:0]}),
                    .data1_i({{0{1'b0}}, head_move_rest_b_w[7:0]}),
                    .select_i(head_move_rest_select_w[4]),
                    .data_o(head_move_rest0_q_w)
                );
                assign head_rest_w[7:0] = head_move_rest0_q_w[7:0];
                wire [7:0] head_move_rest8_q_w;
                wire unused_head_move_rest8_w = ^(head_move_rest8_q_w >> 8);
                (* keep = "true", keep_hierarchy =
                    "yes" *) edrv32_cpu2_late_mux8 u_head_move_rest8 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, head_move_rest_a_w[15:8]}),
                    .data1_i({{0{1'b0}}, head_move_rest_b_w[15:8]}),
                    .select_i(head_move_rest_select_w[4]),
                    .data_o(head_move_rest8_q_w)
                );
                assign head_rest_w[15:8] = head_move_rest8_q_w[7:0];
                wire [7:0] head_move_rest16_q_w;
                wire unused_head_move_rest16_w = ^(head_move_rest16_q_w >> 8);
                (* keep = "true", keep_hierarchy =
                    "yes" *) edrv32_cpu2_late_mux8 u_head_move_rest16 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, head_move_rest_a_w[23:16]}),
                    .data1_i({{0{1'b0}}, head_move_rest_b_w[23:16]}),
                    .select_i(head_move_rest_select_w[5]),
                    .data_o(head_move_rest16_q_w)
                );
                assign head_rest_w[23:16] = head_move_rest16_q_w[7:0];
                wire [7:0] head_move_rest24_q_w;
                wire unused_head_move_rest24_w = ^(head_move_rest24_q_w >> 8);
                (* keep = "true", keep_hierarchy =
                    "yes" *) edrv32_cpu2_late_mux8 u_head_move_rest24 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, head_move_rest_a_w[31:24]}),
                    .data1_i({{0{1'b0}}, head_move_rest_b_w[31:24]}),
                    .select_i(head_move_rest_select_w[5]),
                    .data_o(head_move_rest24_q_w)
                );
                assign head_rest_w[31:24] = head_move_rest24_q_w[7:0];
                wire [7:0] head_move_rest32_q_w;
                wire unused_head_move_rest32_w = ^(head_move_rest32_q_w >> 6);
                (* keep = "true", keep_hierarchy =
                    "yes" *) edrv32_cpu2_late_mux8 u_head_move_rest32 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{2{1'b0}}, head_move_rest_a_w[37:32]}),
                    .data1_i({{2{1'b0}}, head_move_rest_b_w[37:32]}),
                    .select_i(head_move_rest_select_w[6]),
                    .data_o(head_move_rest32_q_w)
                );
                assign head_rest_w[37:32] = head_move_rest32_q_w[5:0];
                wire unused_head_move_rest_select_w = ^head_move_rest_select_w;
                assign head_move_rest_select_w[0] = 1'b0;
                wire [31:0] head_instr_w;
                wire [31:0] bank_instr_w;
                wire [31:0] input_instr_w;
                wire [31:0] selected_instr_w;
                wire [31:0] head_bank_instr_a_w = {{0{1'b0}}, bank_data_w[0][72:41]};
                wire [31:0] head_bank_instr_b_w = {{0{1'b0}}, bank_data_w[1][72:41]};
                wire [31:0] head_bank_instr_q_w;
                wire unused_head_bank_instr_w = ^(head_bank_instr_q_w >> 32);
                genvar head_bank_instr_part;
                for (head_bank_instr_part = 0; head_bank_instr_part < 2; head_bank_instr_part =
                    head_bank_instr_part+1) begin : g_head_bank_instr
                    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(head_bank_instr_a_w[16*head_bank_instr_part +: 16]),
                        .data1_i(head_bank_instr_b_w[16*head_bank_instr_part +: 16]),
                        .live_i(1'b1),
                        .known_way1_i(1'b0),
                        .late_way1_i(position_w),
                        .data_o(head_bank_instr_q_w[16*head_bank_instr_part +: 16])
                    );
                end
                assign bank_instr_w = head_bank_instr_q_w[31:0];
                wire [31:0] head_input_instr_a_w = {{0{1'b0}}, incoming_w[0][72:41]};
                wire [31:0] head_input_instr_b_w = {{0{1'b0}}, incoming_w[1][72:41]};
                wire [31:0] head_input_instr_q_w;
                wire unused_head_input_instr_w = ^(head_input_instr_q_w >> 32);
                genvar head_input_instr_part;
                for (head_input_instr_part = 0; head_input_instr_part < 2; head_input_instr_part =
                    head_input_instr_part+1) begin : g_head_input_instr
                    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(head_input_instr_a_w[16*head_input_instr_part +: 16]),
                        .data1_i(head_input_instr_b_w[16*head_input_instr_part +: 16]),
                        .live_i(1'b1),
                        .known_way1_i(1'b0),
                        .late_way1_i(input_slot_w),
                        .data_o(head_input_instr_q_w[16*head_input_instr_part +: 16])
                    );
                end
                assign input_instr_w = head_input_instr_q_w[31:0];
                wire [31:0] head_source_instr_a_w = {{0{1'b0}}, bank_instr_w};
                wire [31:0] head_source_instr_b_w = {{0{1'b0}}, input_instr_w};
                wire [31:0] head_source_instr_q_w;
                wire unused_head_source_instr_w = ^(head_source_instr_q_w >> 32);
                genvar head_source_instr_part;
                for (head_source_instr_part = 0; head_source_instr_part < 2;
                    head_source_instr_part = head_source_instr_part+1) begin : g_head_source_instr
                    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(head_source_instr_a_w[16*head_source_instr_part +: 16]),
                        .data1_i(head_source_instr_b_w[16*head_source_instr_part +: 16]),
                        .live_i(1'b1),
                        .known_way1_i(1'b0),
                        .late_way1_i(from_input_w),
                        .data_o(head_source_instr_q_w[16*head_source_instr_part +: 16])
                    );
                end
                assign selected_instr_w = head_source_instr_q_w[31:0];
                wire [31:0] head_move_instr_a_w = {{0{1'b0}}, selected_instr_w};
                wire [31:0] head_move_instr_b_w = {{0{1'b0}}, cached_w[1][72:41]};
                wire [31:0] head_move_instr_q_w;
                wire unused_head_move_instr_w = ^(head_move_instr_q_w >> 32);
                genvar head_move_instr_part;
                for (head_move_instr_part = 0; head_move_instr_part < 2; head_move_instr_part =
                    head_move_instr_part+1) begin : g_head_move_instr
                    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(head_move_instr_a_w[16*head_move_instr_part +: 16]),
                        .data1_i(head_move_instr_b_w[16*head_move_instr_part +: 16]),
                        .live_i(1'b1),
                        .known_way1_i(1'b0),
                        .late_way1_i(bank == 0 && !from_input_w && ib_remove_count_i == 1),
                        .data_o(head_move_instr_q_w[16*head_move_instr_part +: 16])
                    );
                end
                assign head_instr_w = head_move_instr_q_w[31:0];
                wire [21:0] head_control_w;
                wire [21:0] bank_control_w;
                wire [21:0] input_control_w;
                wire [21:0] selected_control_w;
                wire [31:0] head_bank_control_a_w = {{10{1'b0}}, bank_data_w[0][126:105]};
                wire [31:0] head_bank_control_b_w = {{10{1'b0}}, bank_data_w[1][126:105]};
                wire [31:0] head_bank_control_q_w;
                wire unused_head_bank_control_w = ^(head_bank_control_q_w >> 22);
                genvar head_bank_control_part;
                for (head_bank_control_part = 0; head_bank_control_part < 2;
                    head_bank_control_part = head_bank_control_part+1) begin : g_head_bank_control
                    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(head_bank_control_a_w[16*head_bank_control_part +: 16]),
                        .data1_i(head_bank_control_b_w[16*head_bank_control_part +: 16]),
                        .live_i(1'b1),
                        .known_way1_i(1'b0),
                        .late_way1_i(position_w),
                        .data_o(head_bank_control_q_w[16*head_bank_control_part +: 16])
                    );
                end
                assign bank_control_w = head_bank_control_q_w[21:0];
                wire [31:0] head_input_control_a_w = {{10{1'b0}}, incoming_w[0][126:105]};
                wire [31:0] head_input_control_b_w = {{10{1'b0}}, incoming_w[1][126:105]};
                wire [31:0] head_input_control_q_w;
                wire unused_head_input_control_w = ^(head_input_control_q_w >> 22);
                genvar head_input_control_part;
                for (head_input_control_part = 0; head_input_control_part < 2;
                    head_input_control_part =
                    head_input_control_part+1) begin : g_head_input_control
                    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(head_input_control_a_w[16*head_input_control_part +: 16]),
                        .data1_i(head_input_control_b_w[16*head_input_control_part +: 16]),
                        .live_i(1'b1),
                        .known_way1_i(1'b0),
                        .late_way1_i(input_slot_w),
                        .data_o(head_input_control_q_w[16*head_input_control_part +: 16])
                    );
                end
                assign input_control_w = head_input_control_q_w[21:0];
                wire [31:0] head_source_control_a_w = {{10{1'b0}}, bank_control_w};
                wire [31:0] head_source_control_b_w = {{10{1'b0}}, input_control_w};
                wire [31:0] head_source_control_q_w;
                wire unused_head_source_control_w = ^(head_source_control_q_w >> 22);
                genvar head_source_control_part;
                for (head_source_control_part = 0; head_source_control_part < 2;
                    head_source_control_part =
                    head_source_control_part+1) begin : g_head_source_control
                    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(head_source_control_a_w[16*head_source_control_part +: 16]),
                        .data1_i(head_source_control_b_w[16*head_source_control_part +: 16]),
                        .live_i(1'b1),
                        .known_way1_i(1'b0),
                        .late_way1_i(from_input_w),
                        .data_o(head_source_control_q_w[16*head_source_control_part +: 16])
                    );
                end
                assign selected_control_w = head_source_control_q_w[21:0];
                wire [31:0] head_move_control_a_w = {{10{1'b0}}, selected_control_w};
                wire [31:0] head_move_control_b_w = {{10{1'b0}}, cached_w[1][126:105]};
                wire [31:0] head_move_control_q_w;
                wire unused_head_move_control_w = ^(head_move_control_q_w >> 22);
                genvar head_move_control_part;
                for (head_move_control_part = 0; head_move_control_part < 2;
                    head_move_control_part = head_move_control_part+1) begin : g_head_move_control
                    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(head_move_control_a_w[16*head_move_control_part +: 16]),
                        .data1_i(head_move_control_b_w[16*head_move_control_part +: 16]),
                        .live_i(1'b1),
                        .known_way1_i(1'b0),
                        .late_way1_i(bank == 0 && !from_input_w && ib_remove_count_i == 1),
                        .data_o(head_move_control_q_w[16*head_move_control_part +: 16])
                    );
                end
                assign head_control_w = head_move_control_q_w[21:0];
                wire [31:0] head_target_w;
                wire [31:0] bank_target_w;
                wire [31:0] input_target_w;
                wire [31:0] selected_target_w;
                wire [31:0] head_bank_target_a_w = {{0{1'b0}}, bank_data_w[0][38:7]};
                wire [31:0] head_bank_target_b_w = {{0{1'b0}}, bank_data_w[1][38:7]};
                wire [31:0] head_bank_target_q_w;
                wire unused_head_bank_target_w = ^(head_bank_target_q_w >> 32);
                genvar head_bank_target_part;
                for (head_bank_target_part = 0; head_bank_target_part < 2; head_bank_target_part =
                    head_bank_target_part+1) begin : g_head_bank_target
                    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(head_bank_target_a_w[16*head_bank_target_part +: 16]),
                        .data1_i(head_bank_target_b_w[16*head_bank_target_part +: 16]),
                        .live_i(1'b1),
                        .known_way1_i(1'b0),
                        .late_way1_i(position_w),
                        .data_o(head_bank_target_q_w[16*head_bank_target_part +: 16])
                    );
                end
                assign bank_target_w = head_bank_target_q_w[31:0];
                wire [31:0] head_input_target_a_w = {{0{1'b0}}, incoming_w[0][38:7]};
                wire [31:0] head_input_target_b_w = {{0{1'b0}}, incoming_w[1][38:7]};
                wire [31:0] head_input_target_q_w;
                wire unused_head_input_target_w = ^(head_input_target_q_w >> 32);
                genvar head_input_target_part;
                for (head_input_target_part = 0; head_input_target_part < 2;
                    head_input_target_part = head_input_target_part+1) begin : g_head_input_target
                    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(head_input_target_a_w[16*head_input_target_part +: 16]),
                        .data1_i(head_input_target_b_w[16*head_input_target_part +: 16]),
                        .live_i(1'b1),
                        .known_way1_i(1'b0),
                        .late_way1_i(input_slot_w),
                        .data_o(head_input_target_q_w[16*head_input_target_part +: 16])
                    );
                end
                assign input_target_w = head_input_target_q_w[31:0];
                wire [31:0] head_source_target_a_w = {{0{1'b0}}, bank_target_w};
                wire [31:0] head_source_target_b_w = {{0{1'b0}}, input_target_w};
                wire [31:0] head_source_target_q_w;
                wire unused_head_source_target_w = ^(head_source_target_q_w >> 32);
                genvar head_source_target_part;
                for (head_source_target_part = 0; head_source_target_part < 2;
                    head_source_target_part =
                    head_source_target_part+1) begin : g_head_source_target
                    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(head_source_target_a_w[16*head_source_target_part +: 16]),
                        .data1_i(head_source_target_b_w[16*head_source_target_part +: 16]),
                        .live_i(1'b1),
                        .known_way1_i(1'b0),
                        .late_way1_i(from_input_w),
                        .data_o(head_source_target_q_w[16*head_source_target_part +: 16])
                    );
                end
                assign selected_target_w = head_source_target_q_w[31:0];
                wire [31:0] head_move_target_a_w = {{0{1'b0}}, selected_target_w};
                wire [31:0] head_move_target_b_w = {{0{1'b0}}, cached_w[1][38:7]};
                wire [31:0] head_move_target_q_w;
                wire unused_head_move_target_w = ^(head_move_target_q_w >> 32);
                genvar head_move_target_part;
                for (head_move_target_part = 0; head_move_target_part < 2; head_move_target_part =
                    head_move_target_part+1) begin : g_head_move_target
                    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(head_move_target_a_w[16*head_move_target_part +: 16]),
                        .data1_i(head_move_target_b_w[16*head_move_target_part +: 16]),
                        .live_i(1'b1),
                        .known_way1_i(1'b0),
                        .late_way1_i(bank == 0 && !from_input_w && ib_remove_count_i == 1),
                        .data_o(head_move_target_q_w[16*head_move_target_part +: 16])
                    );
                end
                assign head_target_w = head_move_target_q_w[31:0];
                wire [0:0] head_taken_w;
                wire [0:0] bank_taken_w;
                wire [0:0] input_taken_w;
                wire [0:0] selected_taken_w;
                wire [15:0] head_bank_taken_a_w = {{15{1'b0}}, bank_data_w[0][39:39]};
                wire [15:0] head_bank_taken_b_w = {{15{1'b0}}, bank_data_w[1][39:39]};
                wire [15:0] head_bank_taken_q_w;
                wire unused_head_bank_taken_w = ^(head_bank_taken_q_w >> 1);
                genvar head_bank_taken_part;
                for (head_bank_taken_part = 0; head_bank_taken_part < 1; head_bank_taken_part =
                    head_bank_taken_part+1) begin : g_head_bank_taken
                    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(head_bank_taken_a_w[16*head_bank_taken_part +: 16]),
                        .data1_i(head_bank_taken_b_w[16*head_bank_taken_part +: 16]),
                        .live_i(1'b1),
                        .known_way1_i(1'b0),
                        .late_way1_i(position_w),
                        .data_o(head_bank_taken_q_w[16*head_bank_taken_part +: 16])
                    );
                end
                assign bank_taken_w = head_bank_taken_q_w[0:0];
                wire [15:0] head_input_taken_a_w = {{15{1'b0}}, incoming_w[0][39:39]};
                wire [15:0] head_input_taken_b_w = {{15{1'b0}}, incoming_w[1][39:39]};
                wire [15:0] head_input_taken_q_w;
                wire unused_head_input_taken_w = ^(head_input_taken_q_w >> 1);
                genvar head_input_taken_part;
                for (head_input_taken_part = 0; head_input_taken_part < 1; head_input_taken_part =
                    head_input_taken_part+1) begin : g_head_input_taken
                    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(head_input_taken_a_w[16*head_input_taken_part +: 16]),
                        .data1_i(head_input_taken_b_w[16*head_input_taken_part +: 16]),
                        .live_i(1'b1),
                        .known_way1_i(1'b0),
                        .late_way1_i(input_slot_w),
                        .data_o(head_input_taken_q_w[16*head_input_taken_part +: 16])
                    );
                end
                assign input_taken_w = head_input_taken_q_w[0:0];
                wire [15:0] head_source_taken_a_w = {{15{1'b0}}, bank_taken_w};
                wire [15:0] head_source_taken_b_w = {{15{1'b0}}, input_taken_w};
                wire [15:0] head_source_taken_q_w;
                wire unused_head_source_taken_w = ^(head_source_taken_q_w >> 1);
                genvar head_source_taken_part;
                for (head_source_taken_part = 0; head_source_taken_part < 1;
                    head_source_taken_part = head_source_taken_part+1) begin : g_head_source_taken
                    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(head_source_taken_a_w[16*head_source_taken_part +: 16]),
                        .data1_i(head_source_taken_b_w[16*head_source_taken_part +: 16]),
                        .live_i(1'b1),
                        .known_way1_i(1'b0),
                        .late_way1_i(from_input_w),
                        .data_o(head_source_taken_q_w[16*head_source_taken_part +: 16])
                    );
                end
                assign selected_taken_w = head_source_taken_q_w[0:0];
                wire [15:0] head_move_taken_a_w = {{15{1'b0}}, selected_taken_w};
                wire [15:0] head_move_taken_b_w = {{15{1'b0}}, cached_w[1][39:39]};
                wire [15:0] head_move_taken_q_w;
                wire unused_head_move_taken_w = ^(head_move_taken_q_w >> 1);
                genvar head_move_taken_part;
                for (head_move_taken_part = 0; head_move_taken_part < 1; head_move_taken_part =
                    head_move_taken_part+1) begin : g_head_move_taken
                    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(head_move_taken_a_w[16*head_move_taken_part +: 16]),
                        .data1_i(head_move_taken_b_w[16*head_move_taken_part +: 16]),
                        .live_i(1'b1),
                        .known_way1_i(1'b0),
                        .late_way1_i(bank == 0 && !from_input_w && ib_remove_count_i == 1),
                        .data_o(head_move_taken_q_w[16*head_move_taken_part +: 16])
                    );
                end
                assign head_taken_w = head_move_taken_q_w[0:0];
                wire [1:0] head_low_w;
                wire [1:0] bank_low_w;
                wire [1:0] input_low_w;
                wire [1:0] selected_low_w;
                wire [15:0] head_bank_low_a_w = {{14{1'b0}}, bank_data_w[0][1:0]};
                wire [15:0] head_bank_low_b_w = {{14{1'b0}}, bank_data_w[1][1:0]};
                wire [15:0] head_bank_low_q_w;
                wire unused_head_bank_low_w = ^(head_bank_low_q_w >> 2);
                genvar head_bank_low_part;
                for (head_bank_low_part = 0; head_bank_low_part < 1; head_bank_low_part =
                    head_bank_low_part+1) begin : g_head_bank_low
                    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(head_bank_low_a_w[16*head_bank_low_part +: 16]),
                        .data1_i(head_bank_low_b_w[16*head_bank_low_part +: 16]),
                        .live_i(1'b1),
                        .known_way1_i(1'b0),
                        .late_way1_i(position_w),
                        .data_o(head_bank_low_q_w[16*head_bank_low_part +: 16])
                    );
                end
                assign bank_low_w = head_bank_low_q_w[1:0];
                wire [15:0] head_input_low_a_w = {{14{1'b0}}, incoming_w[0][1:0]};
                wire [15:0] head_input_low_b_w = {{14{1'b0}}, incoming_w[1][1:0]};
                wire [15:0] head_input_low_q_w;
                wire unused_head_input_low_w = ^(head_input_low_q_w >> 2);
                genvar head_input_low_part;
                for (head_input_low_part = 0; head_input_low_part < 1; head_input_low_part =
                    head_input_low_part+1) begin : g_head_input_low
                    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(head_input_low_a_w[16*head_input_low_part +: 16]),
                        .data1_i(head_input_low_b_w[16*head_input_low_part +: 16]),
                        .live_i(1'b1),
                        .known_way1_i(1'b0),
                        .late_way1_i(input_slot_w),
                        .data_o(head_input_low_q_w[16*head_input_low_part +: 16])
                    );
                end
                assign input_low_w = head_input_low_q_w[1:0];
                wire [15:0] head_source_low_a_w = {{14{1'b0}}, bank_low_w};
                wire [15:0] head_source_low_b_w = {{14{1'b0}}, input_low_w};
                wire [15:0] head_source_low_q_w;
                wire unused_head_source_low_w = ^(head_source_low_q_w >> 2);
                genvar head_source_low_part;
                for (head_source_low_part = 0; head_source_low_part < 1; head_source_low_part =
                    head_source_low_part+1) begin : g_head_source_low
                    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(head_source_low_a_w[16*head_source_low_part +: 16]),
                        .data1_i(head_source_low_b_w[16*head_source_low_part +: 16]),
                        .live_i(1'b1),
                        .known_way1_i(1'b0),
                        .late_way1_i(from_input_w),
                        .data_o(head_source_low_q_w[16*head_source_low_part +: 16])
                    );
                end
                assign selected_low_w = head_source_low_q_w[1:0];
                wire [15:0] head_move_low_a_w = {{14{1'b0}}, selected_low_w};
                wire [15:0] head_move_low_b_w = {{14{1'b0}}, cached_w[1][1:0]};
                wire [15:0] head_move_low_q_w;
                wire unused_head_move_low_w = ^(head_move_low_q_w >> 2);
                genvar head_move_low_part;
                for (head_move_low_part = 0; head_move_low_part < 1; head_move_low_part =
                    head_move_low_part+1) begin : g_head_move_low
                    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(head_move_low_a_w[16*head_move_low_part +: 16]),
                        .data1_i(head_move_low_b_w[16*head_move_low_part +: 16]),
                        .live_i(1'b1),
                        .known_way1_i(1'b0),
                        .late_way1_i(bank == 0 && !from_input_w && ib_remove_count_i == 1),
                        .data_o(head_move_low_q_w[16*head_move_low_part +: 16])
                    );
                end
                assign head_low_w = head_move_low_q_w[1:0];
                always @(posedge clk_i) begin
                    // Capture vacant heads speculatively; count_r qualifies ID.
                    // The enable never depends on the current cache response.
                    if (from_input_w || ib_remove_count_i != 0)
                    payload_r <= {head_control_w, head_rest_w[37:6],
                    head_instr_w, head_rest_w[5], head_taken_w, head_target_w,
                    head_rest_w[4:0], head_low_w};
                    candidates_r <= next_candidates_w;
                end
                wire [4:0] candidates01_w;
                wire [4:0] next_candidates_w;
                wire [15:0] remove01_a_w = {{11{1'b0}}, candidates_by_offset_w[5*bank +: 5]};
                wire [15:0] remove01_b_w = {{11{1'b0}}, candidates_by_offset_w[5*(bank+1) +: 5]};
                wire [15:0] remove01_q_w;
                wire unused_remove01_w = ^(remove01_q_w >> 5);
                genvar remove01_part;
                for (remove01_part = 0; remove01_part < 1; remove01_part =
                    remove01_part+1) begin : g_remove01
                    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(remove01_a_w[16*remove01_part +: 16]),
                        .data1_i(remove01_b_w[16*remove01_part +: 16]),
                        .live_i(1'b1),
                        .known_way1_i(1'b0),
                        .late_way1_i(ib_remove_count_i == 1),
                        .data_o(remove01_q_w[16*remove01_part +: 16])
                    );
                end
                assign candidates01_w = remove01_q_w[4:0];
                wire [15:0] remove2_a_w = {{11{1'b0}}, candidates01_w};
                wire [15:0] remove2_b_w = {{11{1'b0}}, candidates_by_offset_w[5*(bank+2) +: 5]};
                wire [15:0] remove2_q_w;
                wire unused_remove2_w = ^(remove2_q_w >> 5);
                genvar remove2_part;
                for (remove2_part = 0; remove2_part < 1; remove2_part =
                    remove2_part+1) begin : g_remove2
                    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(remove2_a_w[16*remove2_part +: 16]),
                        .data1_i(remove2_b_w[16*remove2_part +: 16]),
                        .live_i(1'b1),
                        .known_way1_i(1'b0),
                        .late_way1_i(ib_remove_count_i == 2),
                        .data_o(remove2_q_w[16*remove2_part +: 16])
                    );
                end
                assign next_candidates_w = remove2_q_w[4:0];
                assign cached_w[bank] = payload_r;
                assign head_candidates_w[bank] = candidates_r;
            end
        end else begin : g_single_head
            reg [PAYLOAD-1:0] payload_r;
            wire from_bank_w = count_r > 4'd1;
            wire [1:0] source_w = {from_bank_w,head_next_w[0]};
            reg [PAYLOAD-1:0] next_payload_w;
            wire unused_next_payload_w = ^{next_payload_w[126:105], next_payload_w[72:41],
                next_payload_w[39:7], next_payload_w[1:0]};
            always @(*) begin
                next_payload_w = bank_write_w[0];
                case (source_w)
                    2'd0: next_payload_w = bank_write_w[0];
                    2'd1: next_payload_w = bank_write_w[1];
                    2'd2: next_payload_w = bank_data_w[0];
                    default: next_payload_w = bank_data_w[1];
                endcase
            end
            wire [31:0] head_instr_w;
            wire [31:0] input_instr_w;
            wire [31:0] bank_instr_w;
            wire [31:0] single_input_instr_a_w = {{0{1'b0}}, bank_write_w[0][72:41]};
            wire [31:0] single_input_instr_b_w = {{0{1'b0}}, bank_write_w[1][72:41]};
            wire [31:0] single_input_instr_q_w;
            wire unused_single_input_instr_w = ^(single_input_instr_q_w >> 32);
            genvar single_input_instr_part;
            for (single_input_instr_part = 0; single_input_instr_part < 2;
                single_input_instr_part = single_input_instr_part+1) begin : g_single_input_instr
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i(single_input_instr_a_w[16*single_input_instr_part +: 16]),
                    .data1_i(single_input_instr_b_w[16*single_input_instr_part +: 16]),
                    .live_i(1'b1),
                    .known_way1_i(1'b0),
                    .late_way1_i(head_next_w[0]),
                    .data_o(single_input_instr_q_w[16*single_input_instr_part +: 16])
                );
            end
            assign input_instr_w = single_input_instr_q_w[31:0];
            wire [31:0] single_bank_instr_a_w = {{0{1'b0}}, bank_data_w[0][72:41]};
            wire [31:0] single_bank_instr_b_w = {{0{1'b0}}, bank_data_w[1][72:41]};
            wire [31:0] single_bank_instr_q_w;
            wire unused_single_bank_instr_w = ^(single_bank_instr_q_w >> 32);
            genvar single_bank_instr_part;
            for (single_bank_instr_part = 0; single_bank_instr_part < 2; single_bank_instr_part =
                single_bank_instr_part+1) begin : g_single_bank_instr
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i(single_bank_instr_a_w[16*single_bank_instr_part +: 16]),
                    .data1_i(single_bank_instr_b_w[16*single_bank_instr_part +: 16]),
                    .live_i(1'b1),
                    .known_way1_i(1'b0),
                    .late_way1_i(head_next_w[0]),
                    .data_o(single_bank_instr_q_w[16*single_bank_instr_part +: 16])
                );
            end
            assign bank_instr_w = single_bank_instr_q_w[31:0];
            wire [31:0] single_source_instr_a_w = {{0{1'b0}}, input_instr_w};
            wire [31:0] single_source_instr_b_w = {{0{1'b0}}, bank_instr_w};
            wire [31:0] single_source_instr_q_w;
            wire unused_single_source_instr_w = ^(single_source_instr_q_w >> 32);
            genvar single_source_instr_part;
            for (single_source_instr_part = 0; single_source_instr_part < 2;
                single_source_instr_part = single_source_instr_part+1) begin : g_single_source_instr
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i(single_source_instr_a_w[16*single_source_instr_part +: 16]),
                    .data1_i(single_source_instr_b_w[16*single_source_instr_part +: 16]),
                    .live_i(1'b1),
                    .known_way1_i(1'b0),
                    .late_way1_i(from_bank_w),
                    .data_o(single_source_instr_q_w[16*single_source_instr_part +: 16])
                );
            end
            assign head_instr_w = single_source_instr_q_w[31:0];
            wire [21:0] head_control_w;
            wire [21:0] input_control_w;
            wire [21:0] bank_control_w;
            wire [31:0] single_input_control_a_w = {{10{1'b0}}, bank_write_w[0][126:105]};
            wire [31:0] single_input_control_b_w = {{10{1'b0}}, bank_write_w[1][126:105]};
            wire [31:0] single_input_control_q_w;
            wire unused_single_input_control_w = ^(single_input_control_q_w >> 22);
            genvar single_input_control_part;
            for (single_input_control_part = 0; single_input_control_part < 2;
                single_input_control_part =
                single_input_control_part+1) begin : g_single_input_control
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i(single_input_control_a_w[16*single_input_control_part +: 16]),
                    .data1_i(single_input_control_b_w[16*single_input_control_part +: 16]),
                    .live_i(1'b1),
                    .known_way1_i(1'b0),
                    .late_way1_i(head_next_w[0]),
                    .data_o(single_input_control_q_w[16*single_input_control_part +: 16])
                );
            end
            assign input_control_w = single_input_control_q_w[21:0];
            wire [31:0] single_bank_control_a_w = {{10{1'b0}}, bank_data_w[0][126:105]};
            wire [31:0] single_bank_control_b_w = {{10{1'b0}}, bank_data_w[1][126:105]};
            wire [31:0] single_bank_control_q_w;
            wire unused_single_bank_control_w = ^(single_bank_control_q_w >> 22);
            genvar single_bank_control_part;
            for (single_bank_control_part = 0; single_bank_control_part < 2;
                single_bank_control_part = single_bank_control_part+1) begin : g_single_bank_control
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i(single_bank_control_a_w[16*single_bank_control_part +: 16]),
                    .data1_i(single_bank_control_b_w[16*single_bank_control_part +: 16]),
                    .live_i(1'b1),
                    .known_way1_i(1'b0),
                    .late_way1_i(head_next_w[0]),
                    .data_o(single_bank_control_q_w[16*single_bank_control_part +: 16])
                );
            end
            assign bank_control_w = single_bank_control_q_w[21:0];
            wire [31:0] single_source_control_a_w = {{10{1'b0}}, input_control_w};
            wire [31:0] single_source_control_b_w = {{10{1'b0}}, bank_control_w};
            wire [31:0] single_source_control_q_w;
            wire unused_single_source_control_w = ^(single_source_control_q_w >> 22);
            genvar single_source_control_part;
            for (single_source_control_part = 0; single_source_control_part < 2;
                single_source_control_part =
                single_source_control_part+1) begin : g_single_source_control
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i(single_source_control_a_w[16*single_source_control_part +: 16]),
                    .data1_i(single_source_control_b_w[16*single_source_control_part +: 16]),
                    .live_i(1'b1),
                    .known_way1_i(1'b0),
                    .late_way1_i(from_bank_w),
                    .data_o(single_source_control_q_w[16*single_source_control_part +: 16])
                );
            end
            assign head_control_w = single_source_control_q_w[21:0];
            wire [31:0] head_target_w;
            wire [31:0] input_target_w;
            wire [31:0] bank_target_w;
            wire [31:0] single_input_target_a_w = {{0{1'b0}}, bank_write_w[0][38:7]};
            wire [31:0] single_input_target_b_w = {{0{1'b0}}, bank_write_w[1][38:7]};
            wire [31:0] single_input_target_q_w;
            wire unused_single_input_target_w = ^(single_input_target_q_w >> 32);
            genvar single_input_target_part;
            for (single_input_target_part = 0; single_input_target_part < 2;
                single_input_target_part = single_input_target_part+1) begin : g_single_input_target
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i(single_input_target_a_w[16*single_input_target_part +: 16]),
                    .data1_i(single_input_target_b_w[16*single_input_target_part +: 16]),
                    .live_i(1'b1),
                    .known_way1_i(1'b0),
                    .late_way1_i(head_next_w[0]),
                    .data_o(single_input_target_q_w[16*single_input_target_part +: 16])
                );
            end
            assign input_target_w = single_input_target_q_w[31:0];
            wire [31:0] single_bank_target_a_w = {{0{1'b0}}, bank_data_w[0][38:7]};
            wire [31:0] single_bank_target_b_w = {{0{1'b0}}, bank_data_w[1][38:7]};
            wire [31:0] single_bank_target_q_w;
            wire unused_single_bank_target_w = ^(single_bank_target_q_w >> 32);
            genvar single_bank_target_part;
            for (single_bank_target_part = 0; single_bank_target_part < 2;
                single_bank_target_part = single_bank_target_part+1) begin : g_single_bank_target
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i(single_bank_target_a_w[16*single_bank_target_part +: 16]),
                    .data1_i(single_bank_target_b_w[16*single_bank_target_part +: 16]),
                    .live_i(1'b1),
                    .known_way1_i(1'b0),
                    .late_way1_i(head_next_w[0]),
                    .data_o(single_bank_target_q_w[16*single_bank_target_part +: 16])
                );
            end
            assign bank_target_w = single_bank_target_q_w[31:0];
            wire [31:0] single_source_target_a_w = {{0{1'b0}}, input_target_w};
            wire [31:0] single_source_target_b_w = {{0{1'b0}}, bank_target_w};
            wire [31:0] single_source_target_q_w;
            wire unused_single_source_target_w = ^(single_source_target_q_w >> 32);
            genvar single_source_target_part;
            for (single_source_target_part = 0; single_source_target_part < 2;
                single_source_target_part =
                single_source_target_part+1) begin : g_single_source_target
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i(single_source_target_a_w[16*single_source_target_part +: 16]),
                    .data1_i(single_source_target_b_w[16*single_source_target_part +: 16]),
                    .live_i(1'b1),
                    .known_way1_i(1'b0),
                    .late_way1_i(from_bank_w),
                    .data_o(single_source_target_q_w[16*single_source_target_part +: 16])
                );
            end
            assign head_target_w = single_source_target_q_w[31:0];
            wire [0:0] head_taken_w;
            wire [0:0] input_taken_w;
            wire [0:0] bank_taken_w;
            wire [15:0] single_input_taken_a_w = {{15{1'b0}}, bank_write_w[0][39:39]};
            wire [15:0] single_input_taken_b_w = {{15{1'b0}}, bank_write_w[1][39:39]};
            wire [15:0] single_input_taken_q_w;
            wire unused_single_input_taken_w = ^(single_input_taken_q_w >> 1);
            genvar single_input_taken_part;
            for (single_input_taken_part = 0; single_input_taken_part < 1;
                single_input_taken_part = single_input_taken_part+1) begin : g_single_input_taken
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i(single_input_taken_a_w[16*single_input_taken_part +: 16]),
                    .data1_i(single_input_taken_b_w[16*single_input_taken_part +: 16]),
                    .live_i(1'b1),
                    .known_way1_i(1'b0),
                    .late_way1_i(head_next_w[0]),
                    .data_o(single_input_taken_q_w[16*single_input_taken_part +: 16])
                );
            end
            assign input_taken_w = single_input_taken_q_w[0:0];
            wire [15:0] single_bank_taken_a_w = {{15{1'b0}}, bank_data_w[0][39:39]};
            wire [15:0] single_bank_taken_b_w = {{15{1'b0}}, bank_data_w[1][39:39]};
            wire [15:0] single_bank_taken_q_w;
            wire unused_single_bank_taken_w = ^(single_bank_taken_q_w >> 1);
            genvar single_bank_taken_part;
            for (single_bank_taken_part = 0; single_bank_taken_part < 1; single_bank_taken_part =
                single_bank_taken_part+1) begin : g_single_bank_taken
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i(single_bank_taken_a_w[16*single_bank_taken_part +: 16]),
                    .data1_i(single_bank_taken_b_w[16*single_bank_taken_part +: 16]),
                    .live_i(1'b1),
                    .known_way1_i(1'b0),
                    .late_way1_i(head_next_w[0]),
                    .data_o(single_bank_taken_q_w[16*single_bank_taken_part +: 16])
                );
            end
            assign bank_taken_w = single_bank_taken_q_w[0:0];
            wire [15:0] single_source_taken_a_w = {{15{1'b0}}, input_taken_w};
            wire [15:0] single_source_taken_b_w = {{15{1'b0}}, bank_taken_w};
            wire [15:0] single_source_taken_q_w;
            wire unused_single_source_taken_w = ^(single_source_taken_q_w >> 1);
            genvar single_source_taken_part;
            for (single_source_taken_part = 0; single_source_taken_part < 1;
                single_source_taken_part = single_source_taken_part+1) begin : g_single_source_taken
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i(single_source_taken_a_w[16*single_source_taken_part +: 16]),
                    .data1_i(single_source_taken_b_w[16*single_source_taken_part +: 16]),
                    .live_i(1'b1),
                    .known_way1_i(1'b0),
                    .late_way1_i(from_bank_w),
                    .data_o(single_source_taken_q_w[16*single_source_taken_part +: 16])
                );
            end
            assign head_taken_w = single_source_taken_q_w[0:0];
            wire [1:0] head_low_w;
            wire [1:0] input_low_w;
            wire [1:0] bank_low_w;
            wire [15:0] single_input_low_a_w = {{14{1'b0}}, bank_write_w[0][1:0]};
            wire [15:0] single_input_low_b_w = {{14{1'b0}}, bank_write_w[1][1:0]};
            wire [15:0] single_input_low_q_w;
            wire unused_single_input_low_w = ^(single_input_low_q_w >> 2);
            genvar single_input_low_part;
            for (single_input_low_part = 0; single_input_low_part < 1; single_input_low_part =
                single_input_low_part+1) begin : g_single_input_low
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i(single_input_low_a_w[16*single_input_low_part +: 16]),
                    .data1_i(single_input_low_b_w[16*single_input_low_part +: 16]),
                    .live_i(1'b1),
                    .known_way1_i(1'b0),
                    .late_way1_i(head_next_w[0]),
                    .data_o(single_input_low_q_w[16*single_input_low_part +: 16])
                );
            end
            assign input_low_w = single_input_low_q_w[1:0];
            wire [15:0] single_bank_low_a_w = {{14{1'b0}}, bank_data_w[0][1:0]};
            wire [15:0] single_bank_low_b_w = {{14{1'b0}}, bank_data_w[1][1:0]};
            wire [15:0] single_bank_low_q_w;
            wire unused_single_bank_low_w = ^(single_bank_low_q_w >> 2);
            genvar single_bank_low_part;
            for (single_bank_low_part = 0; single_bank_low_part < 1; single_bank_low_part =
                single_bank_low_part+1) begin : g_single_bank_low
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i(single_bank_low_a_w[16*single_bank_low_part +: 16]),
                    .data1_i(single_bank_low_b_w[16*single_bank_low_part +: 16]),
                    .live_i(1'b1),
                    .known_way1_i(1'b0),
                    .late_way1_i(head_next_w[0]),
                    .data_o(single_bank_low_q_w[16*single_bank_low_part +: 16])
                );
            end
            assign bank_low_w = single_bank_low_q_w[1:0];
            wire [15:0] single_source_low_a_w = {{14{1'b0}}, input_low_w};
            wire [15:0] single_source_low_b_w = {{14{1'b0}}, bank_low_w};
            wire [15:0] single_source_low_q_w;
            wire unused_single_source_low_w = ^(single_source_low_q_w >> 2);
            genvar single_source_low_part;
            for (single_source_low_part = 0; single_source_low_part < 1; single_source_low_part =
                single_source_low_part+1) begin : g_single_source_low
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i(single_source_low_a_w[16*single_source_low_part +: 16]),
                    .data1_i(single_source_low_b_w[16*single_source_low_part +: 16]),
                    .live_i(1'b1),
                    .known_way1_i(1'b0),
                    .late_way1_i(from_bank_w),
                    .data_o(single_source_low_q_w[16*single_source_low_part +: 16])
                );
            end
            assign head_low_w = single_source_low_q_w[1:0];
            always @(posedge clk_i) begin
                if (empty_w || ib_remove_count_i != 2'd0)
                payload_r <= {head_control_w, next_payload_w[104:73],
                head_instr_w, next_payload_w[40], head_taken_w, head_target_w,
                next_payload_w[6:2], head_low_w};
            end
            assign cached_w[0] = payload_r;
            assign cached_w[1] = {PAYLOAD{1'b0}};
            assign head_candidates_w[0] = 5'd0;
            assign head_candidates_w[1] = 5'd0;
            assign ib_head0_candidates_o = 5'd0;
            assign ib_head1_candidates_o = 5'd0;
        end
    endgenerate
    assign {ib_head0_control_o, ib_head0_pc_o, ib_head0_instr_o,
        ib_head0_error_o, ib_head0_predict_taken_o,
        ib_head0_predict_target_o, ib_head0_sid_o, ib_head0_group_last_o} = cached_w[0];
    assign {ib_head1_control_o, ib_head1_pc_o, ib_head1_instr_o,
        ib_head1_error_o, ib_head1_predict_taken_o,
        ib_head1_predict_target_o, ib_head1_sid_o, ib_head1_group_last_o} = cached_w[1];
    assign unused_w = ^{count_next_w,tail_next_w,bank_candidates_w[0],bank_candidates_w[1],
        prefetch1_w[0],cached_w[1],
        head_candidates_w[0],head_candidates_w[1],
        corrected_w[0],wb0_valid_i,wb0_rd_i,wb1_valid_i,wb1_rd_i,
        wb0_valid_copy_i,wb0_rd_copy_i,wb1_valid_copy_i,wb1_rd_copy_i,
        fetch_push0_candidates_i,fetch_push1_candidates_i};
endmodule
