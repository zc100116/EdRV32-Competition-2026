// File: edrv32_cpu2_completion.v
// Spec: cpu-v2-spec 3.2, 3.4, 3.5; backend microarchitecture 7 (R1).
// Description: Four independent result memories and in-order allocation controls.
// One oldest-exception record; device preparation does not make source data ready.
// Clock domain: clk_sys.
module edrv32_cpu2_completion #(
    parameter ISSUE_WIDTH = 2,
    parameter [31:0] FPU_FORMAT = "NONE"
) (
    input wire [1:0] memory_match_i,
    input wire clk_i,
    input wire rst_n_i,
    input wire lsu_async_complete_valid_i,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] lsu_async_complete_tag_i,
    input wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] lsu_async_complete_data_i,
    output wire lsu_async_complete_ready_o,
    input wire div_complete_valid_i,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] div_complete_tag_i,
    input wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] div_complete_data_i,
    output wire div_complete_ready_o,
    input wire fp_resp_valid_i,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] fp_resp_tag_i,
    input wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] fp_resp_data_i,
    output wire fp_resp_ready_o,
    input wire lsu_async_complete_exception_i,
    input wire [4-1:0] lsu_async_complete_cause_i,
    input wire [32-1:0] lsu_async_complete_tval_i,
    input wire lsu_async_complete_device_i,
    input wire [4:0] fp_resp_flags_i,
    output reg async_forward_valid_o,
    output reg [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] async_forward_tag_o,
    output reg [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] async_forward_data_o,
    input wire allocate_valid_i,
    input wire [2-1:0] allocate_count_i,
    output wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)+1-1:0] allocate_credit_o,
    input wire [2-1:0] retire_count_i,
    input wire commit_cancel_valid_i,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] commit_cancel_tag_i,
    input wire branch_redirect_valid_i,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] branch_redirect_tag_i,
    input wire [6-1:0] branch_redirect_sid_i,
    output wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] age_head_o,
    output wire cancel_valid_o,
    output wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] cancel_tag_o,
    output wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3):0] cancel_stale_count_o,
    output wire [2-1:0] snapshot_retire_group_count_o,
    output wire snapshot_cancel_valid_o,
    output wire snapshot_cancel_all_o,
    output wire [6-1-1:0] snapshot_cancel_gid_o,
    output wire snapshot_cancel_keep_group_o,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] allocate0_tag_i,
    input wire [32-1:0] allocate0_pc_i,
    input wire [32-1:0] allocate0_instr_i,
    input wire [5-1:0] allocate0_rd_i,
    input wire [2-1:0] allocate0_dest_i,
    input wire allocate0_store_i,
    input wire allocate0_divide_i,
    input wire allocate0_double_beat_i,
    input wire [6-1:0] allocate0_sid_i,
    input wire allocate0_group_last_i,
    output wire head0_valid_o,
    output wire head0_done_o,
    output wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] head0_tag_o,
    output wire [32-1:0] head0_pc_o,
    output wire [32-1:0] head0_trace_instr_o,
    output wire [4-1:0] head0_kind_o,
    output wire [5-1:0] head0_rd_o,
    output wire [2-1:0] head0_dest_o,
    output wire head0_store_o,
    output wire head0_divide_o,
    output wire head0_double_beat_o,
    output wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] head0_data_o,
    output wire [5-1:0] head0_flags_o,
    output wire head0_exception_o,
    output wire [4-1:0] head0_cause_o,
    output wire [32-1:0] head0_tval_o,
    output wire head0_device_o,
    output wire [32-1:0] head0_mem_addr_o,
    output wire [64-1:0] head0_mem_data_o,
    output wire [8-1:0] head0_mem_mask_o,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] allocate1_tag_i,
    input wire [32-1:0] allocate1_pc_i,
    input wire [32-1:0] allocate1_instr_i,
    input wire [5-1:0] allocate1_rd_i,
    input wire [2-1:0] allocate1_dest_i,
    input wire allocate1_store_i,
    input wire allocate1_divide_i,
    input wire allocate1_double_beat_i,
    input wire [6-1:0] allocate1_sid_i,
    input wire allocate1_group_last_i,
    output wire head1_valid_o,
    output wire head1_done_o,
    output wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] head1_tag_o,
    output wire [32-1:0] head1_pc_o,
    output wire [32-1:0] head1_trace_instr_o,
    output wire [4-1:0] head1_kind_o,
    output wire [5-1:0] head1_rd_o,
    output wire [2-1:0] head1_dest_o,
    output wire head1_store_o,
    output wire head1_divide_o,
    output wire head1_double_beat_o,
    output wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] head1_data_o,
    output wire [5-1:0] head1_flags_o,
    output wire head1_exception_o,
    output wire [4-1:0] head1_cause_o,
    output wire [32-1:0] head1_tval_o,
    output wire head1_device_o,
    output wire [32-1:0] head1_mem_addr_o,
    output wire [64-1:0] head1_mem_data_o,
    output wire [8-1:0] head1_mem_mask_o,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] source0_tag_i,
    input wire source0_valid_i,
    output wire source0_ready_o,
    output wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] source0_data_o,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] source1_tag_i,
    input wire source1_valid_i,
    output wire source1_ready_o,
    output wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] source1_data_o,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] source2_tag_i,
    input wire source2_valid_i,
    output wire source2_ready_o,
    output wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] source2_data_o,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] source3_tag_i,
    input wire source3_valid_i,
    output wire source3_ready_o,
    output wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] source3_data_o,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] source4_tag_i,
    input wire source4_valid_i,
    output wire source4_ready_o,
    output wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] source4_data_o,
    input wire [1:0] pipeline0_complete_context_i,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] pipeline0_complete_tag_i,
    input wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] pipeline0_complete_data_i,
    input wire pipeline0_complete_exception_i,
    input wire [4-1:0] pipeline0_complete_cause_i,
    input wire [32-1:0] pipeline0_complete_tval_i,
    input wire [1:0] pipeline1_complete_context_i,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] pipeline1_complete_tag_i,
    input wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] pipeline1_complete_data_i,
    input wire pipeline1_complete_exception_i,
    input wire [4-1:0] pipeline1_complete_cause_i,
    input wire [32-1:0] pipeline1_complete_tval_i,
    input wire mul_complete_valid_i,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] mul_complete_tag_i,
    input wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] mul_complete_data_i,
    input wire lsu_trace_valid_i,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] lsu_trace_tag_i,
    input wire [32-1:0] lsu_trace_addr_i
);
    localparam T = ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3;
    localparam N = 1 << T;
    localparam B = FPU_FORMAT == "FD" ? 64 : 32;
    localparam SID = 6;
    localparam S = FPU_FORMAT == "F" ? (ISSUE_WIDTH == 2 ? 5 : 3) : 2*ISSUE_WIDTH;
    localparam READS = S+ISSUE_WIDTH;
    localparam [T:0] DEPTH = {1'b1, {T{1'b0}}};
    localparam [3:0] C_REGULAR = 4'd0;
    localparam [3:0] C_FENCE = 4'd1;
    localparam [3:0] C_FENCE_I = 4'd2;
    localparam [3:0] C_SYSTEM = 4'd3;
    localparam [3:0] C_MRET = 4'd4;
    localparam [3:0] C_WFI = 4'd5;
    localparam [3:0] C_CSR = 4'd6;
    localparam [3:0] C_CONTROL = 4'd7;
    localparam [3:0] C_FP = 4'd8;
    reg [T-1:0] head_r;
    reg [T:0] credit_r;
    wire [T:0] count_w = DEPTH-credit_r;
    wire [T-1:0] cancel_distance_w = cancel_tag_o-head_r;
    // allocate0_tag is the registered issue tail, including cycles without allocation.
    // Suppress an empty interval even when a full ring makes tail equal head.
    wire branch_cancel_w = branch_redirect_valid_i &&
        allocate0_tag_i != branch_redirect_tag_i+1'b1;
    // ID guarantees credit and suppresses allocation on registered cancellation.
    wire allocate_w = allocate_valid_i;
    wire [1:0] add_count_w = allocate_w ? allocate_count_i : 2'd0;
    // Registered credit arithmetic precedes the late ID allocation count.
    wire [T:0] credit_base_w = credit_r + {{(T-1){1'b0}},retire_count_i};
    wire [T:0] credit_minus1_w = credit_base_w - {{T{1'b0}},1'b1};
    wire [T:0] credit_minus2_w = credit_base_w - {{(T-1){1'b0}},2'd2};
    wire [T:0] credit_minus3_w = credit_base_w - {{(T-1){1'b0}},2'd3};
    wire [9:0] credit_pair_w;
    wire [4:0] credit_allocated_w;
    wire [4:0] credit_selected_w;
    wire unused_credit_extended_w = ^(credit_selected_w >> (T+1));
    generate
        wire [9:0] credit_pair_a_w = {{{(4-T){1'b0}},credit_minus1_w},{{(4-T){1'b0}},
            credit_base_w}};
        wire [9:0] credit_pair_b_w = {{{(4-T){1'b0}},credit_minus3_w},{{(4-T){1'b0}},
            credit_minus2_w}};
        wire [3:0] credit_pair_select_w;
        assign credit_pair_select_w[1] = allocate_count_i[1];
        wire [7:0] credit_pair_copy1_q_w;
        wire unused_credit_pair_copy1_w = ^(credit_pair_copy1_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_credit_pair_copy1 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{credit_pair_select_w[1]}}}),
            .data1_i({{6{1'b0}}, {2{credit_pair_select_w[1]}}}),
            .select_i(1'b0),
            .data_o(credit_pair_copy1_q_w)
        );
        assign credit_pair_select_w[2 +: 2] = credit_pair_copy1_q_w[1:0];
        wire [7:0] credit_pair0_q_w;
        wire unused_credit_pair0_w = ^(credit_pair0_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_credit_pair0 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, credit_pair_a_w[7:0]}),
            .data1_i({{0{1'b0}}, credit_pair_b_w[7:0]}),
            .select_i(credit_pair_select_w[2]),
            .data_o(credit_pair0_q_w)
        );
        assign credit_pair_w[7:0] = credit_pair0_q_w[7:0];
        wire [7:0] credit_pair8_q_w;
        wire unused_credit_pair8_w = ^(credit_pair8_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_credit_pair8 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, credit_pair_a_w[9:8]}),
            .data1_i({{6{1'b0}}, credit_pair_b_w[9:8]}),
            .select_i(credit_pair_select_w[2]),
            .data_o(credit_pair8_q_w)
        );
        assign credit_pair_w[9:8] = credit_pair8_q_w[1:0];
        wire unused_credit_pair_select_w = ^credit_pair_select_w;
        assign credit_pair_select_w[0] = 1'b0;
        wire [7:0] credit_allocated_q_w;
        wire unused_credit_allocated_w = ^(credit_allocated_q_w >> 5);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_credit_allocated (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{3{1'b0}}, credit_pair_w[4:0]}),
            .data1_i({{3{1'b0}}, credit_pair_w[9:5]}),
            .select_i(allocate_count_i[0]),
            .data_o(credit_allocated_q_w)
        );
        assign credit_allocated_w = credit_allocated_q_w[4:0];
        wire [7:0] credit_selected_q_w;
        wire unused_credit_selected_w = ^(credit_selected_q_w >> 5);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_credit_selected (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{3{1'b0}}, {{(4-T){1'b0}},credit_base_w}}),
            .data1_i({{3{1'b0}}, credit_allocated_w}),
            .select_i(allocate_w),
            .data_o(credit_selected_q_w)
        );
        assign credit_selected_w = credit_selected_q_w[4:0];
    endgenerate
    assign allocate_credit_o = credit_r;
    assign age_head_o = head_r;
    assign cancel_valid_o = commit_cancel_valid_i || branch_cancel_w;
    assign cancel_tag_o = commit_cancel_valid_i ? commit_cancel_tag_i :
        branch_redirect_tag_i+1'b1;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            head_r <= {T{1'b0}};
            credit_r <= DEPTH;
        end else begin
            head_r <= head_r+{{(T-2){1'b0}}, retire_count_i};
            if (cancel_valid_o)
                credit_r <= DEPTH-{1'b0, cancel_distance_w}+
                    {{(T-1){1'b0}}, retire_count_i};
            else
            credit_r <= credit_selected_w[T:0];
        end
    end
    wire [T-1:0] head_tag_w [0:1];
    assign head_tag_w[0] = head_r;
    assign head_tag_w[1] = head_r+1'b1;
    wire [2:0] async_valid_w = {
        (FPU_FORMAT != "NONE") && fp_resp_valid_i, div_complete_valid_i,
        lsu_async_complete_valid_i};
    wire [T-1:0] async_tag_w [0:2];
    wire [T-1:0] async_age_w [0:2];
    assign async_tag_w[0] = lsu_async_complete_tag_i;
    assign async_tag_w[1] = div_complete_tag_i;
    assign async_tag_w[2] = fp_resp_tag_i;
    assign async_age_w[0] = async_tag_w[0]-head_r;
    assign async_age_w[1] = async_tag_w[1]-head_r;
    assign async_age_w[2] = async_tag_w[2]-head_r;
    wire async_first_w = async_valid_w[0] &&
        (!async_valid_w[1] || async_age_w[0] <= async_age_w[1]);
    wire [T-1:0] async_pair_age_w = async_first_w ? async_age_w[0] : async_age_w[1];
    wire async_pair_valid_w = |async_valid_w[1:0];
    wire async_select_pair_w = async_pair_valid_w &&
        (!async_valid_w[2] || async_pair_age_w <= async_age_w[2]);
    wire [1:0] async_select_w = async_select_pair_w ?
        (async_first_w ? 2'd0 : 2'd1) : 2'd2;
    wire async_write_valid_w = |async_valid_w;
    wire [T-1:0] async_write_tag_w = FPU_FORMAT == "NONE" ?
        (async_first_w ? async_tag_w[0] : async_tag_w[1]) : async_tag_w[async_select_w];
    wire [T-1:0] async_write_age_w = FPU_FORMAT == "NONE" ? async_pair_age_w :
        async_select_pair_w ? async_pair_age_w : async_age_w[2];
    wire [B-1:0] async_write_data_w = FPU_FORMAT == "NONE" ?
        (async_first_w ? lsu_async_complete_data_i : div_complete_data_i) :
        async_select_w == 0 ? lsu_async_complete_data_i :
        async_select_w == 1 ? div_complete_data_i : fp_resp_data_i;
    wire [4:0] async_write_flags_w = FPU_FORMAT == "NONE" ? 5'd0 :
        async_select_w == 2 ? fp_resp_flags_i : 5'd0;
    wire async_write_exception_w = async_select_w == 0 && lsu_async_complete_exception_i;
    wire [3:0] async_write_cause_w = lsu_async_complete_cause_i;
    wire [31:0] async_write_tval_w = lsu_async_complete_tval_i;
    wire async_write_device_w = async_select_w == 0 && lsu_async_complete_device_i;
    assign lsu_async_complete_ready_o = async_write_valid_w && async_select_w == 0;
    assign div_complete_ready_o = async_write_valid_w && async_select_w == 1;
    assign fp_resp_ready_o = async_write_valid_w && async_select_w == 2;
    wire [1:0] write_context_w [0:3];
    wire [3:0] write_known_w;
    wire [3:0] write_lookup_w;
    assign write_context_w[0] = pipeline0_complete_context_i;
    assign write_context_w[1] = pipeline1_complete_context_i;
    assign write_context_w[2] = {1'b0, mul_complete_valid_i};
    assign write_context_w[3] = {1'b0, async_write_valid_w};
    wire [T-1:0] write_tag_w [0:3];
    wire [B-1:0] write_data_w [0:3];
    wire [4:0] write_flags_w [0:3];
    wire [3:0] write_exception_w;
    wire [3:0] write_cause_w [0:3];
    wire [31:0] write_tval_w [0:3];
    wire [3:0] write_device_w;
    wire [T-1:0] write_age_w [0:3];
    wire [3:0] write_accept_w;
    assign write_tag_w[0] = pipeline0_complete_tag_i;
    assign write_data_w[0] = pipeline0_complete_data_i;
    assign write_flags_w[0] = 5'd0;
    assign write_exception_w[0] = pipeline0_complete_exception_i;
    assign write_cause_w[0] = pipeline0_complete_cause_i;
    assign write_tval_w[0] = pipeline0_complete_tval_i;
    assign write_device_w[0] = 1'b0;
    assign write_tag_w[1] = pipeline1_complete_tag_i;
    assign write_data_w[1] = pipeline1_complete_data_i;
    assign write_flags_w[1] = 5'd0;
    assign write_exception_w[1] = pipeline1_complete_exception_i;
    assign write_cause_w[1] = pipeline1_complete_cause_i;
    assign write_tval_w[1] = pipeline1_complete_tval_i;
    assign write_device_w[1] = 1'b0;
    assign write_tag_w[2] = mul_complete_tag_i;
    assign write_data_w[2] = mul_complete_data_i;
    assign write_flags_w[2] = 5'd0;
    assign write_exception_w[2] = 1'd0;
    assign write_cause_w[2] = 4'd0;
    assign write_tval_w[2] = 32'd0;
    assign write_device_w[2] = 1'b0;
    assign write_tag_w[3] = async_write_tag_w;
    assign write_data_w[3] = async_write_data_w;
    assign write_flags_w[3] = async_write_flags_w;
    assign write_exception_w[3] = async_write_exception_w;
    assign write_cause_w[3] = async_write_cause_w;
    assign write_tval_w[3] = async_write_tval_w;
    assign write_device_w[3] = async_write_device_w;
    genvar writer;
    generate
        for (writer = 0; writer < 4; writer = writer+1) begin : g_write_control
            localparam ASYNC = writer == 3;
            if (ASYNC) begin : g_async_age
                assign write_age_w[writer] = async_write_age_w;
            end else begin : g_pipeline_age
                assign write_age_w[writer] = write_tag_w[writer]-head_r;
            end
            wire permitted_w = !(cancel_valid_o &&
                write_age_w[writer] >= cancel_distance_w);
            assign write_known_w[writer] = write_context_w[writer][0] && permitted_w;
            assign write_lookup_w[writer] = write_context_w[writer][1] && permitted_w;
            assign write_accept_w[writer] = write_known_w[writer] ||
                (write_lookup_w[writer] && |memory_match_i);
        end
    endgenerate
    wire [31:0] allocate_instr_w [0:1];
    wire [3:0] allocate_kind_w [0:1];
    assign allocate_instr_w[0] = allocate0_instr_i;
    assign allocate_instr_w[1] = allocate1_instr_i;
    // Capture the accepted asynchronous write once; only stalled operands read this register.
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            async_forward_valid_o <= 1'b0;
        else
            async_forward_valid_o <= write_accept_w[3] && !write_device_w[3];
    end
    always @(posedge clk_i) begin
        async_forward_tag_o <= async_write_tag_w;
        async_forward_data_o <= async_write_data_w;
    end
    genvar slot;
    generate
        for (slot = 0; slot < 2; slot = slot+1) begin : g_allocate_kind
            wire [31:0] unused_instr_w = allocate_instr_w[slot];
            reg [3:0] kind_w;
            always @(*) begin
                kind_w = C_REGULAR;
                case (unused_instr_w[6:0])
                    7'h0f: kind_w = unused_instr_w[14:12] == 3'd1 ? C_FENCE_I : C_FENCE;
                    7'h73: begin
                        if (unused_instr_w[14:12] != 0)
                            kind_w = C_CSR;
                        else if (unused_instr_w[31:20] == 12'h302)
                            kind_w = C_MRET;
                        else if (unused_instr_w[31:20] == 12'h105)
                            kind_w = C_WFI;
                        else
                            kind_w = C_SYSTEM;
                    end
                    7'h63, 7'h6f, 7'h67: kind_w = C_CONTROL;
                    7'h53: kind_w = FPU_FORMAT != "NONE" ? C_FP : C_REGULAR;
                    default: kind_w = C_REGULAR;
                endcase
            end
            assign allocate_kind_w[slot] = kind_w;
        end
    endgenerate
    wire [N-1:0] done_w;
    wire [N-1:0] exception_w;
    wire [N-1:0] device_w;
    wire [1:0] owner_w [0:N-1];
    wire [4:0] rd_w [0:N-1];
    wire [1:0] dest_w [0:N-1];
    wire [3:0] kind_w [0:N-1];
    wire [N-1:0] store_w;
    wire [N-1:0] divide_w;
    wire [N-1:0] double_beat_w;
    wire [SID-1:0] sid_w [0:N-1];
    wire [N-1:0] group_last_w;
    wire [4:0] flags_w [0:N-1];
    genvar entry;
    generate
        for (entry = 0; entry < N; entry = entry+1) begin : g_entry
            localparam [T-1:0] TAG = entry;
            wire slot1_w = ISSUE_WIDTH == 2 && allocate1_tag_i == TAG;
            wire allocate0_w = allocate_w && allocate0_tag_i == TAG;
            wire allocate1_w = ISSUE_WIDTH == 2 && allocate_w && allocate_count_i[1] && slot1_w;
            wire allocated_w = allocate0_w || allocate1_w;
            wire [3:0] accept_w;
            wire [3:0] known_accept_w;
            wire [3:0] lookup_accept_w;
            for (writer = 0; writer < 4; writer = writer+1) begin : g_accept
                assign known_accept_w[writer] = write_known_w[writer] &&
                    write_tag_w[writer] == TAG;
                assign lookup_accept_w[writer] = write_lookup_w[writer] &&
                    write_tag_w[writer] == TAG;
                assign accept_w[writer] = known_accept_w[writer] ||
                    (lookup_accept_w[writer] && |memory_match_i);
            end
            wire [1:0] write_owner_w = {accept_w[2] || accept_w[3],
                accept_w[1] || accept_w[3]};
            reg done_r;
            reg exception_r;
            reg device_r;
            reg [1:0] owner_r;
            reg [4:0] rd_r;
            reg [1:0] dest_r;
            reg [3:0] kind_r;
            reg store_r;
            reg divide_r;
            reg double_beat_r;
            reg [SID-1:0] sid_r;
            reg group_last_r;
            assign done_w[entry] = done_r;
            assign exception_w[entry] = exception_r;
            assign device_w[entry] = device_r;
            assign owner_w[entry] = owner_r;
            assign rd_w[entry] = rd_r;
            assign dest_w[entry] = dest_r;
            assign kind_w[entry] = kind_r;
            assign store_w[entry] = store_r;
            assign divide_w[entry] = divide_r;
            assign double_beat_w[entry] = double_beat_r;
            assign sid_w[entry] = sid_r;
            assign group_last_w[entry] = group_last_r;
            wire known_prepare_w = (known_accept_w[0] && write_device_w[0]) ||
                (known_accept_w[3] && write_device_w[3]);
            // The late context denotes a cache hit, with neither a device
            // preparation nor a synchronous exception. All faults are known events.
            wire done_known_w = !allocated_w && !known_prepare_w &&
                ((|known_accept_w) || done_r);
            wire done_lookup_w = !allocated_w && !known_prepare_w &&
                (|lookup_accept_w);
            wire exception_known_w = !allocated_w && ((|known_accept_w) ?
                |(known_accept_w & write_exception_w) : exception_r);
            wire device_known_w = !allocated_w && (device_r || known_prepare_w);
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) begin
                    done_r <= 1'b0;
                    exception_r <= 1'b0;
                    device_r <= 1'b0;
                end else begin
                    done_r <= done_known_w || (done_lookup_w && |memory_match_i);
                    exception_r <= exception_known_w;
                    device_r <= device_known_w;
                end
            end
            always @(posedge clk_i) begin
                if (allocated_w) begin
                    rd_r <= slot1_w ? allocate1_rd_i : allocate0_rd_i;
                    dest_r <= FPU_FORMAT == "NONE" ?
                        {1'b0, slot1_w ? allocate1_dest_i[0] : allocate0_dest_i[0]} :
                        slot1_w ? allocate1_dest_i : allocate0_dest_i;
                    kind_r <= slot1_w ? allocate_kind_w[1] : allocate_kind_w[0];
                    store_r <= slot1_w ? allocate1_store_i : allocate0_store_i;
                    divide_r <= slot1_w ? allocate1_divide_i : allocate0_divide_i;
                    double_beat_r <= FPU_FORMAT == "FD" &&
                        (slot1_w ? allocate1_double_beat_i : allocate0_double_beat_i);
                    sid_r <= slot1_w ? allocate1_sid_i : allocate0_sid_i;
                end
                if (|accept_w)
                    owner_r <= write_owner_w;
            end
            wire close_group_w = branch_redirect_valid_i && branch_redirect_tag_i == TAG;
            always @(posedge clk_i) begin
                if (allocated_w || close_group_w)
                    group_last_r <= close_group_w || (slot1_w ?
                        allocate1_group_last_i : allocate0_group_last_i);
            end
            if (FPU_FORMAT != "NONE") begin : g_flags
                reg [4:0] flags_r;
                always @(posedge clk_i) begin
                    if (|accept_w)
                        flags_r <= ({5{accept_w[0]}} & write_flags_w[0]) |
                            ({5{accept_w[1]}} & write_flags_w[1]) |
                            ({5{accept_w[3]}} & write_flags_w[3]);
                end
                assign flags_w[entry] = flags_r;
            end else begin : g_no_flags
                assign flags_w[entry] = 5'd0;
            end
        end
    endgenerate
    reg exception_valid_r;
    reg [T-1:0] exception_tag_r;
    reg [3:0] exception_cause_r;
    reg [31:0] exception_tval_r;
    wire [2:0] exception_input_w = {
        write_known_w[3] && write_exception_w[3],
        write_known_w[1] && write_exception_w[1],
        write_known_w[0] && write_exception_w[0]};
    wire [T-1:0] exception_age_w = exception_tag_r-head_r;
    wire exception_cancel_w = cancel_valid_o && exception_valid_r &&
        exception_age_w >= cancel_distance_w;
    wire exception_available_w = !exception_valid_r || exception_cancel_w;
    // Microarchitecture 7.2: W2 has six age comparisons, W1 has three.
    // Late exception flags only gate the final one-hot selection.
    wire exception_order01_w;
    wire exception_order03_w = write_age_w[0] <= async_write_age_w;
    wire exception_order13_w;
    wire exception_older0_w;
    wire exception_older3_w;
    wire [2:0] exception_select_w;
    assign exception_older0_w = write_age_w[0] < exception_age_w;
    assign exception_older3_w = async_write_age_w < exception_age_w;
    generate
        if (ISSUE_WIDTH == 2) begin : g_exception_dual
            assign exception_order01_w = write_age_w[0] <= write_age_w[1];
            assign exception_order13_w = write_age_w[1] <= async_write_age_w;
            wire exception_older1_w = write_age_w[1] < exception_age_w;
            assign exception_select_w[1] = exception_input_w[1] &&
                (!exception_input_w[0] || !exception_order01_w) &&
                (!exception_input_w[2] || exception_order13_w) &&
                (exception_available_w || exception_older1_w);
        end else begin : g_exception_single
            assign exception_order01_w = 1'b0;
            assign exception_order13_w = 1'b0;
            assign exception_select_w[1] = 1'b0;
        end
    endgenerate
    assign exception_select_w[0] = exception_input_w[0] &&
        (!exception_input_w[1] || exception_order01_w) &&
        (!exception_input_w[2] || exception_order03_w) &&
        (exception_available_w || exception_older0_w);
    assign exception_select_w[2] = exception_input_w[2] &&
        (!exception_input_w[0] || !exception_order03_w) &&
        (!exception_input_w[1] || !exception_order13_w) &&
        (exception_available_w || exception_older3_w);
    wire exception_replace_w = |exception_select_w;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            exception_valid_r <= 1'b0;
        else if (exception_replace_w)
            exception_valid_r <= 1'b1;
        else if (exception_cancel_w)
            exception_valid_r <= 1'b0;
    end
    always @(posedge clk_i) begin
        if (exception_replace_w) begin
            exception_tag_r <=
                ({T{exception_select_w[0]}} & write_tag_w[0]) |
                ({T{exception_select_w[1]}} & write_tag_w[1]) |
                ({T{exception_select_w[2]}} & async_write_tag_w);
            exception_cause_r <=
                ({4{exception_select_w[0]}} & write_cause_w[0]) |
                ({4{exception_select_w[1]}} & write_cause_w[1]) |
                ({4{exception_select_w[2]}} & async_write_cause_w);
            exception_tval_r <=
                ({32{exception_select_w[0]}} & write_tval_w[0]) |
                ({32{exception_select_w[1]}} & write_tval_w[1]) |
                ({32{exception_select_w[2]}} & async_write_tval_w);
        end
    end
    wire [T-1:0] read_tag_w [0:READS-1];
    wire [B-1:0] result_read_w [0:4*READS-1];
    wire [B-1:0] selected_read_w [0:READS-1];
    wire [T-1:0] source_tag_w [0:4];
    wire [4:0] source_valid_w;
    assign source_tag_w[0] = source0_tag_i;
    assign source_valid_w[0] = source0_valid_i;
    assign source_tag_w[1] = source1_tag_i;
    assign source_valid_w[1] = source1_valid_i;
    assign source_tag_w[2] = source2_tag_i;
    assign source_valid_w[2] = source2_valid_i;
    assign source_tag_w[3] = source3_tag_i;
    assign source_valid_w[3] = source3_valid_i;
    assign source_tag_w[4] = source4_tag_i;
    assign source_valid_w[4] = source4_valid_i;
    genvar read_port;
    genvar word;
    generate
        for (read_port = 0; read_port < READS; read_port = read_port+1) begin : g_read
            localparam SOURCE = read_port < S;
            if (SOURCE) begin : g_source
                assign read_tag_w[read_port] = source_tag_w[read_port];
            end else begin : g_head
                assign read_tag_w[read_port] = head_tag_w[read_port-S];
            end
            reg [B-1:0] selected_w;
            always @(*) begin
                selected_w = {B{1'b0}};
                case (owner_w[read_tag_w[read_port]])
                    2'd0: selected_w = result_read_w[0*READS+read_port];
                    2'd1: selected_w = result_read_w[1*READS+read_port];
                    2'd2: selected_w = result_read_w[2*READS+read_port];
                    2'd3: selected_w = result_read_w[3*READS+read_port];
                    default: selected_w = {B{1'b0}};
                endcase
            end
            assign selected_read_w[read_port] = selected_w;
        end
        for (writer = 0; writer < 4; writer = writer+1) begin : g_writer
            localparam ACTIVE = writer != 1 || ISSUE_WIDTH == 2;
            if (ACTIVE) begin : g_active
                wire [4:0] write_addr_w = {{(5-T){1'b0}}, write_tag_w[writer]};
                wire data_known_w = write_known_w[writer] && !write_device_w[writer];
                wire data_lookup_w = write_lookup_w[writer] && !write_device_w[writer];
                wire write_data_valid_w = data_known_w ||
                    (data_lookup_w && |memory_match_i);
                for (read_port = 0; read_port < READS;
                    read_port = read_port+1) begin : g_copy
                    wire [4:0] read_addr_w = {{(5-T){1'b0}}, read_tag_w[read_port]};
                    wire [B-1:0] data_w;
                    for (word = 0; word < B/32; word = word+1) begin : g_word
                        wire [31:0] word_w;
                        edrv32_ram_cpu2_rf u_data (
                            .clk_i(clk_i),
                            .wr_en_i(write_data_valid_w),
                            .wr_addr_i(write_addr_w),
                            .wr_data_i(write_data_w[writer][32*word +: 32]),
                            .rd_addr_i(read_addr_w),
                            .rd_data_o(word_w)
                        );
                        assign data_w[32*word +: 32] = word_w;
                    end
                    assign result_read_w[writer*READS+read_port] = data_w;
                end
            end else begin : g_inactive
                localparam COPIES = READS;
                for (read_port = 0; read_port < COPIES;
                    read_port = read_port+1) begin : g_copy
                    assign result_read_w[writer*READS+read_port] = {B{1'b0}};
                end
            end
        end
    endgenerate
    generate
        if (0 < S) begin : g_source0
            // The existing done-bit read has the same tag address and depth.
            wire [2*N-1:0] source_done_tree_w;
            assign source_done_tree_w[N +: N] = done_w;
            assign source_done_tree_w[0] = 1'b0;
            wire unused_source_done_tree_w = source_done_tree_w[0];
            genvar source_node;
            for (source_node=1; source_node<N; source_node=source_node+1) begin : g_done_read
                localparam SELECT_BIT = T-$clog2(source_node+1);
                wire [7:0] done_node_q_w;
                wire unused_done_node_w = ^(done_node_q_w >> 1);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_done_node (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{7{1'b0}}, source_done_tree_w[2*source_node]}),
                    .data1_i({{7{1'b0}}, source_done_tree_w[2*source_node+1]}),
                    .select_i(source_tag_w[0][SELECT_BIT]),
                    .data_o(done_node_q_w)
                );
                assign source_done_tree_w[source_node] = done_node_q_w[0:0];
            end
            wire [7:0] done_qualify_q_w;
            wire unused_done_qualify_w = ^(done_qualify_q_w >> 1);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_done_qualify (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{7{1'b0}}, 1'b0}),
                .data1_i({{7{1'b0}}, source_valid_w[0]}),
                .select_i(source_done_tree_w[1]),
                .data_o(done_qualify_q_w)
            );
            assign source0_ready_o = done_qualify_q_w[0:0];

            assign source0_data_o = selected_read_w[0];
        end else begin : g_no_source0
            assign source0_ready_o = 1'b0;
            assign source0_data_o = {B{1'b0}};
        end
    endgenerate
    generate
        if (1 < S) begin : g_source1
            // The existing done-bit read has the same tag address and depth.
            wire [2*N-1:0] source_done_tree_w;
            assign source_done_tree_w[N +: N] = done_w;
            assign source_done_tree_w[0] = 1'b0;
            wire unused_source_done_tree_w = source_done_tree_w[0];
            genvar source_node;
            for (source_node=1; source_node<N; source_node=source_node+1) begin : g_done_read
                localparam SELECT_BIT = T-$clog2(source_node+1);
                wire [7:0] done_node_q_w;
                wire unused_done_node_w = ^(done_node_q_w >> 1);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_done_node (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{7{1'b0}}, source_done_tree_w[2*source_node]}),
                    .data1_i({{7{1'b0}}, source_done_tree_w[2*source_node+1]}),
                    .select_i(source_tag_w[1][SELECT_BIT]),
                    .data_o(done_node_q_w)
                );
                assign source_done_tree_w[source_node] = done_node_q_w[0:0];
            end
            wire [7:0] done_qualify_q_w;
            wire unused_done_qualify_w = ^(done_qualify_q_w >> 1);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_done_qualify (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{7{1'b0}}, 1'b0}),
                .data1_i({{7{1'b0}}, source_valid_w[1]}),
                .select_i(source_done_tree_w[1]),
                .data_o(done_qualify_q_w)
            );
            assign source1_ready_o = done_qualify_q_w[0:0];

            assign source1_data_o = selected_read_w[1];
        end else begin : g_no_source1
            assign source1_ready_o = 1'b0;
            assign source1_data_o = {B{1'b0}};
        end
    endgenerate
    generate
        if (2 < S) begin : g_source2
            // The existing done-bit read has the same tag address and depth.
            wire [2*N-1:0] source_done_tree_w;
            assign source_done_tree_w[N +: N] = done_w;
            assign source_done_tree_w[0] = 1'b0;
            wire unused_source_done_tree_w = source_done_tree_w[0];
            genvar source_node;
            for (source_node=1; source_node<N; source_node=source_node+1) begin : g_done_read
                localparam SELECT_BIT = T-$clog2(source_node+1);
                wire [7:0] done_node_q_w;
                wire unused_done_node_w = ^(done_node_q_w >> 1);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_done_node (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{7{1'b0}}, source_done_tree_w[2*source_node]}),
                    .data1_i({{7{1'b0}}, source_done_tree_w[2*source_node+1]}),
                    .select_i(source_tag_w[2][SELECT_BIT]),
                    .data_o(done_node_q_w)
                );
                assign source_done_tree_w[source_node] = done_node_q_w[0:0];
            end
            wire [7:0] done_qualify_q_w;
            wire unused_done_qualify_w = ^(done_qualify_q_w >> 1);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_done_qualify (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{7{1'b0}}, 1'b0}),
                .data1_i({{7{1'b0}}, source_valid_w[2]}),
                .select_i(source_done_tree_w[1]),
                .data_o(done_qualify_q_w)
            );
            assign source2_ready_o = done_qualify_q_w[0:0];

            assign source2_data_o = selected_read_w[2];
        end else begin : g_no_source2
            assign source2_ready_o = 1'b0;
            assign source2_data_o = {B{1'b0}};
        end
    endgenerate
    generate
        if (3 < S) begin : g_source3
            // The existing done-bit read has the same tag address and depth.
            wire [2*N-1:0] source_done_tree_w;
            assign source_done_tree_w[N +: N] = done_w;
            assign source_done_tree_w[0] = 1'b0;
            wire unused_source_done_tree_w = source_done_tree_w[0];
            genvar source_node;
            for (source_node=1; source_node<N; source_node=source_node+1) begin : g_done_read
                localparam SELECT_BIT = T-$clog2(source_node+1);
                wire [7:0] done_node_q_w;
                wire unused_done_node_w = ^(done_node_q_w >> 1);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_done_node (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{7{1'b0}}, source_done_tree_w[2*source_node]}),
                    .data1_i({{7{1'b0}}, source_done_tree_w[2*source_node+1]}),
                    .select_i(source_tag_w[3][SELECT_BIT]),
                    .data_o(done_node_q_w)
                );
                assign source_done_tree_w[source_node] = done_node_q_w[0:0];
            end
            wire [7:0] done_qualify_q_w;
            wire unused_done_qualify_w = ^(done_qualify_q_w >> 1);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_done_qualify (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{7{1'b0}}, 1'b0}),
                .data1_i({{7{1'b0}}, source_valid_w[3]}),
                .select_i(source_done_tree_w[1]),
                .data_o(done_qualify_q_w)
            );
            assign source3_ready_o = done_qualify_q_w[0:0];

            assign source3_data_o = selected_read_w[3];
        end else begin : g_no_source3
            assign source3_ready_o = 1'b0;
            assign source3_data_o = {B{1'b0}};
        end
    endgenerate
    generate
        if (4 < S) begin : g_source4
            // The existing done-bit read has the same tag address and depth.
            wire [2*N-1:0] source_done_tree_w;
            assign source_done_tree_w[N +: N] = done_w;
            assign source_done_tree_w[0] = 1'b0;
            wire unused_source_done_tree_w = source_done_tree_w[0];
            genvar source_node;
            for (source_node=1; source_node<N; source_node=source_node+1) begin : g_done_read
                localparam SELECT_BIT = T-$clog2(source_node+1);
                wire [7:0] done_node_q_w;
                wire unused_done_node_w = ^(done_node_q_w >> 1);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_done_node (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{7{1'b0}}, source_done_tree_w[2*source_node]}),
                    .data1_i({{7{1'b0}}, source_done_tree_w[2*source_node+1]}),
                    .select_i(source_tag_w[4][SELECT_BIT]),
                    .data_o(done_node_q_w)
                );
                assign source_done_tree_w[source_node] = done_node_q_w[0:0];
            end
            wire [7:0] done_qualify_q_w;
            wire unused_done_qualify_w = ^(done_qualify_q_w >> 1);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_done_qualify (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{7{1'b0}}, 1'b0}),
                .data1_i({{7{1'b0}}, source_valid_w[4]}),
                .select_i(source_done_tree_w[1]),
                .data_o(done_qualify_q_w)
            );
            assign source4_ready_o = done_qualify_q_w[0:0];

            assign source4_data_o = selected_read_w[4];
        end else begin : g_no_source4
            assign source4_ready_o = 1'b0;
            assign source4_data_o = {B{1'b0}};
        end
    endgenerate
    wire [31:0] bank_pc_w [0:2*ISSUE_WIDTH-1];
    wire [31:0] bank_instr_w [0:2*ISSUE_WIDTH-1];
    wire [31:0] head_addr_w [0:ISSUE_WIDTH-1];
    wire [T-1:0] trace_age_w = lsu_trace_tag_i-head_r;
    wire trace_write_w = lsu_trace_valid_i &&
        !(cancel_valid_o && trace_age_w >= cancel_distance_w);
    genvar bank;
    generate
        for (bank = 0; bank < 2; bank = bank+1) begin : g_metadata_bank
            wire second_w = ISSUE_WIDTH == 2 && allocate_count_i == 2 &&
                allocate1_tag_i[0] == (bank == 1);
            wire write_w = allocate_w && allocate_count_i != 0 &&
                (allocate0_tag_i[0] == (bank == 1) || second_w);
            wire [T-1:0] unused_write_tag_w = second_w ? allocate1_tag_i : allocate0_tag_i;
            wire [2:0] write_addr_w = {{(4-T){1'b0}}, unused_write_tag_w[T-1:1]};
            wire [31:0] pc_w = second_w ? allocate1_pc_i : allocate0_pc_i;
            wire [31:0] instr_w = second_w ? allocate1_instr_i : allocate0_instr_i;
            for (slot = 0; slot < ISSUE_WIDTH; slot = slot+1) begin : g_head_read
                wire [2:0] read_addr_w = {{(4-T){1'b0}}, head_tag_w[slot][T-1:1]};
                edrv32_ram_cpu2_completion u_pc (
                    .clk_i(clk_i),
                    .wr_en_i(write_w),
                    .wr_addr_i(write_addr_w),
                    .wr_data_i(pc_w),
                    .rd_addr_i(read_addr_w),
                    .rd_data_o(bank_pc_w[bank*ISSUE_WIDTH+slot])
                );
                edrv32_ram_cpu2_completion u_instr (
                    .clk_i(clk_i),
                    .wr_en_i(write_w),
                    .wr_addr_i(write_addr_w),
                    .wr_data_i(instr_w),
                    .rd_addr_i(read_addr_w),
                    .rd_data_o(bank_instr_w[bank*ISSUE_WIDTH+slot])
                );
            end
        end
        for (slot = 0; slot < ISSUE_WIDTH; slot = slot+1) begin : g_trace_address
            edrv32_ram_cpu2_rf u_address (
                .clk_i(clk_i),
                .wr_en_i(trace_write_w),
                .wr_addr_i({{(5-T){1'b0}}, lsu_trace_tag_i}),
                .wr_data_i(lsu_trace_addr_i),
                .rd_addr_i({{(5-T){1'b0}}, head_tag_w[slot]}),
                .rd_data_o(head_addr_w[slot])
            );
        end
    endgenerate
    generate
        if (0 < ISSUE_WIDTH) begin : g_head0
            wire [T-1:0] tag_w = head_tag_w[0];
            wire [1:0] size_w = head0_trace_instr_o[13:12];
            wire [63:0] data_w = {{(64-B){1'b0}}, head0_data_o};
            wire [63:0] mask_w;
            for (word = 0; word < 8; word = word+1) begin : g_byte_mask
                assign mask_w[8*word +: 8] = {8{head0_mem_mask_o[word]}};
            end
            assign head0_valid_o = credit_r != DEPTH;
            assign head0_done_o = done_w[tag_w];
            assign head0_tag_o = tag_w;
            assign head0_pc_o = tag_w[0] ? bank_pc_w[ISSUE_WIDTH+0] : bank_pc_w[0];
            assign head0_trace_instr_o = tag_w[0] ? bank_instr_w[ISSUE_WIDTH+0] : bank_instr_w[0];
            assign head0_kind_o = kind_w[tag_w];
            assign head0_rd_o = rd_w[tag_w];
            assign head0_dest_o = dest_w[tag_w];
            assign head0_store_o = store_w[tag_w];
            assign head0_divide_o = divide_w[tag_w];
            assign head0_double_beat_o = double_beat_w[tag_w];
            assign head0_data_o = selected_read_w[S+0];
            assign head0_flags_o = flags_w[tag_w];
            assign head0_exception_o = exception_w[tag_w];
            assign head0_cause_o = exception_cause_r;
            assign head0_tval_o = exception_tval_r;
            assign head0_device_o = device_w[tag_w];
            assign head0_mem_addr_o = head_addr_w[0];
            assign head0_mem_data_o = data_w & mask_w;
            assign head0_mem_mask_o = size_w == 0 ? 8'h01 : size_w == 1 ? 8'h03 :
                size_w == 2 ? 8'h0f : 8'hff;
        end else begin : g_no_head0
            assign head0_valid_o = 1'b0;
            assign head0_done_o = 1'b0;
            assign head0_tag_o = {T{1'b0}};
            assign head0_pc_o = {32{1'b0}};
            assign head0_trace_instr_o = {32{1'b0}};
            assign head0_kind_o = {4{1'b0}};
            assign head0_rd_o = {5{1'b0}};
            assign head0_dest_o = {2{1'b0}};
            assign head0_store_o = 1'b0;
            assign head0_divide_o = 1'b0;
            assign head0_double_beat_o = 1'b0;
            assign head0_data_o = {B{1'b0}};
            assign head0_flags_o = {5{1'b0}};
            assign head0_exception_o = 1'b0;
            assign head0_cause_o = {4{1'b0}};
            assign head0_tval_o = {32{1'b0}};
            assign head0_device_o = 1'b0;
            assign head0_mem_addr_o = {32{1'b0}};
            assign head0_mem_data_o = {64{1'b0}};
            assign head0_mem_mask_o = {8{1'b0}};
        end
    endgenerate
    generate
        if (1 < ISSUE_WIDTH) begin : g_head1
            wire [T-1:0] tag_w = head_tag_w[1];
            wire [1:0] size_w = head1_trace_instr_o[13:12];
            wire [63:0] data_w = {{(64-B){1'b0}}, head1_data_o};
            wire [63:0] mask_w;
            for (word = 0; word < 8; word = word+1) begin : g_byte_mask
                assign mask_w[8*word +: 8] = {8{head1_mem_mask_o[word]}};
            end
            assign head1_valid_o = credit_r < DEPTH-1'b1;
            assign head1_done_o = done_w[tag_w];
            assign head1_tag_o = tag_w;
            assign head1_pc_o = tag_w[0] ? bank_pc_w[ISSUE_WIDTH+1] : bank_pc_w[1];
            assign head1_trace_instr_o = tag_w[0] ? bank_instr_w[ISSUE_WIDTH+1] : bank_instr_w[1];
            assign head1_kind_o = kind_w[tag_w];
            assign head1_rd_o = rd_w[tag_w];
            assign head1_dest_o = dest_w[tag_w];
            assign head1_store_o = store_w[tag_w];
            assign head1_divide_o = divide_w[tag_w];
            assign head1_double_beat_o = double_beat_w[tag_w];
            assign head1_data_o = selected_read_w[S+1];
            assign head1_flags_o = flags_w[tag_w];
            assign head1_exception_o = exception_w[tag_w];
            assign head1_cause_o = exception_cause_r;
            assign head1_tval_o = exception_tval_r;
            assign head1_device_o = device_w[tag_w];
            assign head1_mem_addr_o = head_addr_w[1];
            assign head1_mem_data_o = data_w & mask_w;
            assign head1_mem_mask_o = size_w == 0 ? 8'h01 : size_w == 1 ? 8'h03 :
                size_w == 2 ? 8'h0f : 8'hff;
        end else begin : g_no_head1
            assign head1_valid_o = 1'b0;
            assign head1_done_o = 1'b0;
            assign head1_tag_o = {T{1'b0}};
            assign head1_pc_o = {32{1'b0}};
            assign head1_trace_instr_o = {32{1'b0}};
            assign head1_kind_o = {4{1'b0}};
            assign head1_rd_o = {5{1'b0}};
            assign head1_dest_o = {2{1'b0}};
            assign head1_store_o = 1'b0;
            assign head1_divide_o = 1'b0;
            assign head1_double_beat_o = 1'b0;
            assign head1_data_o = {B{1'b0}};
            assign head1_flags_o = {5{1'b0}};
            assign head1_exception_o = 1'b0;
            assign head1_cause_o = {4{1'b0}};
            assign head1_tval_o = {32{1'b0}};
            assign head1_device_o = 1'b0;
            assign head1_mem_addr_o = {32{1'b0}};
            assign head1_mem_data_o = {64{1'b0}};
            assign head1_mem_mask_o = {8{1'b0}};
        end
    endgenerate
    // A non-writing redirect itself cannot delay recovery of an older RF value.
    assign cancel_stale_count_o = {1'b0, cancel_distance_w}-
        {{T{1'b0}}, !commit_cancel_valid_i && dest_w[branch_redirect_tag_i] == 0};
    wire [SID-1:0] unused_cancel_sid_w = sid_w[commit_cancel_tag_i];
    wire [SID-1:0] unused_serial_sid_w = sid_w[head_r];
    wire [T-1:0] commit_cancel_distance_w = commit_cancel_tag_i-head_r;
    wire commit_cancel_record_w = {1'b0, commit_cancel_distance_w} < count_w;
    wire [SID-2:0] after_serial_gid_w = unused_serial_sid_w[SID-1:1]+
        {{(SID-2){1'b0}}, group_last_w[head_r]};
    assign snapshot_retire_group_count_o =
        {1'b0, (retire_count_i != 0) && (group_last_w[head_tag_w[0]] ||
            (branch_redirect_valid_i && branch_redirect_tag_i == head_tag_w[0]))} +
        {1'b0, (retire_count_i == 2) && (group_last_w[head_tag_w[1]] ||
            (branch_redirect_valid_i && branch_redirect_tag_i == head_tag_w[1]))};
    assign snapshot_cancel_valid_o = commit_cancel_valid_i || branch_redirect_valid_i;
    assign snapshot_cancel_all_o = commit_cancel_valid_i && count_w == 0;
    assign snapshot_cancel_gid_o = commit_cancel_valid_i ?
        (commit_cancel_record_w ? unused_cancel_sid_w[SID-1:1] : after_serial_gid_w) :
        branch_redirect_sid_i[SID-1:1];
    assign snapshot_cancel_keep_group_o = !commit_cancel_valid_i && branch_redirect_valid_i;
    wire unused_configuration_w = ^{add_count_w,allocate1_tag_i, allocate1_pc_i, allocate1_instr_i,
        allocate1_rd_i, allocate1_dest_i, allocate1_store_i, allocate1_divide_i,
        allocate1_double_beat_i, allocate1_sid_i, allocate1_group_last_i,
        allocate_kind_w[1],write_accept_w[2:0], source_valid_w,
        source_tag_w[0], source_tag_w[1], source_tag_w[2], source_tag_w[3], source_tag_w[4],
        write_flags_w[0], write_flags_w[1], write_flags_w[2], write_flags_w[3], write_device_w,
        branch_redirect_sid_i[0]};
endmodule
