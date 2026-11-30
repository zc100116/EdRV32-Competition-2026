// File: edrv32_cpu2_lsu.v
// Spec: cpu-v2-spec 3.7, 5.2, 5.6, 6; fpu-spec 5.5.
// Description: Pipelined preparation with four cached-store beats marked at retirement.
// Device authorization stays local; hit returns fall through and blocked results retain data.
// Clock domain: clk_sys.
module edrv32_cpu2_lsu #(
    parameter ISSUE_WIDTH = 2,
    parameter [31:0] FPU_FORMAT = "NONE"
) (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    output wire hpm_load0_valid_o,
    output wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] hpm_load0_tag_o,
    output wire hpm_load1_valid_o,
    output wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] hpm_load1_tag_o,
    output wire hpm_load2_valid_o,
    output wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] hpm_load2_tag_o,
    // ID consumes a registered local entry and store-beat credit.
    input wire lsu_id_valid_i,
    input wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] lsu_id_tag_i,
    input wire [31:0] lsu_id_instr_i,
    input wire lsu_id_early_i,
    output wire lsu_id_credit_o,
    // EX delivers the shared ALU operands/address for that reservation.
    input wire lsu_ex_valid_i,
    input wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] lsu_ex_tag_i,
    input wire [31:0] lsu_ex_addr_i,
    input wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] lsu_ex_store_data_i,
    // The fixed result is permitted only in the matching pipeline0 MEM slot.
    input wire mem0_valid_i,
    input wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] mem0_tag_i,
    output wire lsu_mem_valid_o,
    output wire [1:0] lsu_mem_context_o,
    output wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] lsu_mem_load0_o,
    output wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] lsu_mem_load1_o,
    output wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] lsu_mem_store_data_o,
    output wire lsu_mem_store_o,
    output wire lsu_mem_load_o,
    output wire [1:0] lsu_mem_select_o,
    output wire lsu_mem_exception_o,
    output wire [3:0] lsu_mem_cause_o,
    output wire [31:0] lsu_mem_tval_o,
    input wire early_req_valid_i,
    input wire [31:0] early_req_addr_i,
    input wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] early_req_tag_i,
    output wire early_resp_valid_o,
    output wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] early_resp_tag_o,
    output wire early_resp_hit_o,
    output wire [31:0] early_resp_data_o,

    // Completion and architectural memory trace.

    output wire lsu_async_complete_valid_o,
    input wire lsu_async_complete_ready_i,
    output wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] lsu_async_complete_tag_o,
    output wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] lsu_async_complete_data_o,
    output wire lsu_async_complete_exception_o,
    output wire [3:0] lsu_async_complete_cause_o,
    output wire [31:0] lsu_async_complete_tval_o,
    output wire lsu_async_complete_device_o,
    output wire lsu_trace_valid_o,
    output wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] lsu_trace_tag_o,
    output wire [31:0] lsu_trace_addr_o,

    // Head authorization and final instruction completion.
    input wire [1:0] commit_store_count_i,
    output wire lsu_store_drained_o,
    input wire commit_lsu_valid_i,
    output wire commit_lsu_ready_o,
    input wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] commit_lsu_tag_i,
    output wire commit_lsu_done_valid_o,
    input wire commit_lsu_done_ready_i,
    output wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] commit_lsu_done_tag_o,

    // Dcache preparation and beat completion.
    // Project ordinary reads from registered reservations, before cache arbitration.
    output wire dc_req_valid_o,
    input wire dc_req_ready_i,
    output wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] dc_req_tag_o,
    output wire dc_req_beat_o,
    output wire [31:0] dc_req_addr_o,
    output wire dc_req_store_o,
    output wire [1:0] dc_req_size_o,
    output wire [31:0] dc_req_data_o,
    output wire [3:0] dc_req_mask_o,
    output wire dc_req_early_o,
    input wire [1:0] dc_resp_context_i,
    input wire [1:0] dc_resp_match_i,
    input wire dc_resp_known_way1_i,
    output wire dc_resp_ready_o,
    input wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] dc_resp_tag_i,
    input wire dc_resp_beat_i,
    input wire [1:0] dc_resp_way_hit_i,
    input wire [31:0] dc_resp_way0_data_i,
    input wire [31:0] dc_resp_way1_data_i,
    input wire dc_resp_error_i,
    input wire dc_resp_device_i,
    output wire dc_commit_valid_o,
    input wire dc_commit_ready_i,
    output wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] dc_commit_tag_o,
    output wire dc_commit_beat_o,
    output wire [31:0] dc_commit_data_o,
    output wire [3:0] dc_commit_mask_o,
    input wire dc_done_valid_i,
    output wire dc_done_ready_o,
    input wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] dc_done_tag_i,
    input wire dc_done_beat_i,
    input wire dc_done_error_i,
    input wire [31:0] dc_done_data_i,

    // Dcache early query.
    output wire dc_early_valid_o,
    output wire [31:0] dc_early_addr_o,
    output wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] dc_early_tag_o,
    input wire dc_early_resp_valid_i,
    input wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] dc_early_resp_tag_i,
    input wire [1:0] dc_early_known_hit_i,
    input wire dc_early_lookup_i,
    input wire [1:0] dc_early_match_i,
    input wire dc_early_data_live_i,
    input wire [31:0] dc_early_way0_data_i,
    input wire [31:0] dc_early_way1_data_i,

    // Age cancellation.
    input wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] age_head_i,
    input wire cancel_valid_i,
    input wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] cancel_tag_i,
    output wire dc_cancel_valid_o,
    output wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] dc_cancel_tag_o,
    output wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] dc_age_head_o
);
    wire dc_resp_valid_i = dc_resp_context_i[0] ||
        (dc_resp_context_i[1] && |dc_resp_match_i);
    localparam T = ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3;
    localparam B = FPU_FORMAT == "FD" ? 64 : 32;
    reg entry_valid_r;
    reg entry_data_valid_r;
    reg [T-1:0] entry_tag_r;
    reg [2:0] entry_funct3_r;
    reg entry_store_r;
    reg entry_fp_r;
    reg entry_early_r;
    reg [31:0] entry_addr_r;
    reg [B-1:0] entry_data_r;
    wire entry_cancel_w;
    wire entry_ex_w;
    wire entry_double_w;
    wire lsu_req_ready_o;
    wire lsu_req_valid_i;
    wire [T-1:0] lsu_req_tag_i;
    wire [31:0] lsu_req_instr_i;
    wire [31:0] lsu_req_addr_i;
    wire [B-1:0] lsu_req_store_data_i;
    wire lsu_req_early_i;
    wire entry_transfer_w;
    wire [B-1:0] held_complete_data_w;
    wire [31:0] held_extended_w;
    wire lsu_complete_exception_o;
    wire [3:0] lsu_complete_cause_o;
    wire [31:0] lsu_complete_tval_o;
    wire lsu_complete_device_o;
    wire lsu_complete_ready_i;
    localparam [3:0] S_IDLE = 4'd0;
    localparam [3:0] S_REQUEST = 4'd1;
    localparam [3:0] S_RESPONSE = 4'd2;
    localparam [3:0] S_COMPLETE = 4'd3;
    localparam [3:0] S_AUTHORIZE = 4'd4;
    localparam [3:0] S_COMMIT = 4'd5;
    localparam [3:0] S_BEAT_DONE = 4'd6;
    localparam [3:0] S_DONE = 4'd7;
    localparam [3:0] S_NOTIFY = 4'd8;
    reg [3:0] state_r;
    reg early_blocked_r;
    reg [T-1:0] early_blocked_tag_r;
    reg [T-1:0] tag_r;
    reg [31:0] addr_r;
    reg [B-1:0] store_data_r;
    reg [2:0] funct3_r;
    reg store_r;
    reg fp_r;
    reg double_r;
    reg early_r;
    reg beat_r;
    reg device_r;
    reg exception_r;
    reg done_error_r;
    reg [31:0] low_r;
    reg [31:0] high_r;
    reg early_valid_r;
    reg [T-1:0] early_tag_r;
    reg early_hit_r;
    reg [31:0] early_data_r;
    reg queue_valid_r;
    reg queue_sent_r;
    reg queue_started_r;
    reg queue_misaligned_r;
    reg [T-1:0] queue_tag_r;
    reg [31:0] queue_addr_r;
    reg [B-1:0] queue_data_r;
    reg [2:0] queue_funct3_r;
    reg queue_store_r;
    reg queue_fp_r;
    reg queue_double_r;
    reg queue_early_r;
    wire overlap_w;
    wire input_fire_w;
    wire queue_cancel_w;
    wire active_end_w;
    wire queue_promote_w;
    wire input_active_w;
    wire input_queued_w;
    wire queue_request_w;
    wire front_request_w;
    wire front_misaligned_w;
    wire front_double_w;
    wire front_fp_w;
    wire [1:0] front_size_w;
    wire front_accept_w;
    wire final_w;
    wire fixed_w;
    localparam SQ_DEPTH = 4;
    reg [3:0] sq_valid_r;
    reg [3:0] sq_committed_r;
    reg [1:0] sq_head_r;
    reg [1:0] sq_tail_r;
    reg [2:0] sq_count_r;
    reg [2:0] sq_reserved_r;
    reg [2:0] sq_committed_count_r;
    wire [T-1:0] sq_tag_w [0:SQ_DEPTH-1];
    wire sq_beat_w [0:SQ_DEPTH-1];
    wire sq_last_w [0:SQ_DEPTH-1];
    wire [31:0] sq_addr_w [0:SQ_DEPTH-1];
    wire [31:0] sq_data_w [0:SQ_DEPTH-1];
    wire [3:0] sq_mask_w [0:SQ_DEPTH-1];
    localparam SQ_PAYLOAD = T+70;
    wire [SQ_PAYLOAD-1:0] sq_payload_w [0:SQ_DEPTH-1];
    wire [SQ_PAYLOAD-1:0] sq_payload_next_w;
    reg [1:0] active_store_left_r;
    reg [1:0] queue_store_left_r;
    wire [3:0] sq_cancel_w;
    wire [3:0] sq_mark_w;
    wire [3:0] sq_load_conflict_w;
    wire [3:0] sq_early_conflict_w;
    wire [3:0] sq_index_conflict_w;
    wire [T-1:0] sq_age_w [0:SQ_DEPTH-1];
    wire [2:0] sq_cancel_count_w;
    wire [2:0] sq_mark_count_w;
    wire [2:0] sq_keep_count_w;
    wire sq_enqueue_w;
    wire sq_drain_w;
    wire sq_output_w;
    wire store_input_w;
    wire prepared_store_w;
    wire [1:0] prepared_release_w;
    wire [1:0] active_release_w;
    wire [1:0] queued_release_w;
    wire front_conflict_w;
    wire early_conflict_w;
    wire serial_store_w;
    wire [T-1:0] front_age_w;
    wire [T-1:0] age_w;
    wire [T-1:0] cancel_age_w;
    wire cancel_w;
    wire req_store_w;
    wire response_complete_w;
    wire replace_response_w;
    wire prepared_response_w;
    wire prepared_response_store_w;
    wire [1:0] prepared_response_left_w;
    wire complete_device_w;
    wire complete_exception_w;
    wire complete_access_w;
    wire [3:0] req_mask_w;
    wire early_block_w;
    wire early_associate_w;
    wire ordinary_valid_w;
    wire [T-1:0] early_result_tag_w;
    wire [2:0] early_funct3_w;
    wire req_fp_w;
    wire req_double_w;
    wire misaligned_w;
    wire [31:0] beat_addr_w;
    wire [31:0] response_data_w;
    wire [31:0] selected_store_w;
    wire [3:0] mask_w;
    wire unused_w;
    genvar sq;
    genvar sq_other;
    genvar sq_chunk;
    integer sq_i;
    assign entry_cancel_w = cancel_valid_i && entry_valid_r &&
        (entry_tag_r-age_head_i) >= (cancel_tag_i-age_head_i);
    wire [7:0] entry_ex_q_w;
    wire unused_entry_ex_w = ^(entry_ex_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_entry_ex (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, 1'b0}),
        .data1_i({{7{1'b0}}, entry_tag_r == lsu_ex_tag_i}),
        .select_i(lsu_ex_valid_i),
        .data_o(entry_ex_q_w)
    );
    assign entry_ex_w = entry_ex_q_w[0:0];

    assign entry_double_w = FPU_FORMAT == "FD" && entry_fp_r && entry_funct3_r == 3;
    wire entry_available_w;
    wire [2:0] entry_available_flags_w = {1'b0,(entry_data_valid_r),(entry_ex_w)} + {1'b0,
        {2{1'b1}}};
    wire unused_entry_available_w = ^entry_available_flags_w[1:0];
    assign entry_available_w = entry_available_flags_w[2];
    wire [3:0] entry_request_flags_w = {1'b0,!(entry_valid_r),!(!entry_cancel_w),!(
        entry_available_w)} + {1'b0,{3{1'b1}}};
    wire unused_entry_request_w = ^entry_request_flags_w[2:0];
    assign lsu_req_valid_i = !entry_request_flags_w[3];

    assign lsu_req_tag_i = entry_tag_r;
    assign lsu_req_instr_i = {17'd0, entry_funct3_r, 5'd0,
        1'b0, entry_store_r, 2'b00, entry_fp_r, 2'b11};
    // An eligible ID load already has its final address from the existing AGU.
    // Admission still waits for the original EX tag/valid handshake.
    wire entry_address_ready_w = entry_early_r || entry_data_valid_r;
    wire entry_id_address_w = lsu_id_valid_i && lsu_id_early_i;
    wire [1:0] entry_id_address_regions_w;
    wire [7:0] entry_id_address_regions_q_w;
    wire unused_entry_id_address_regions_w = ^(entry_id_address_regions_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_entry_id_address_regions (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{entry_id_address_w}}}),
        .data1_i({{6{1'b0}}, {2{entry_id_address_w}}}),
        .select_i(1'b0),
        .data_o(entry_id_address_regions_q_w)
    );
    assign entry_id_address_regions_w = entry_id_address_regions_q_w[1:0];
    wire [31:0] entry_address_a_w = lsu_ex_addr_i;
    wire [31:0] entry_address_b_w = entry_addr_r;
    wire [3:0] entry_address_select_w;
    assign entry_address_select_w[1] = entry_address_ready_w;
    wire [7:0] entry_address_copy1_q_w;
    wire unused_entry_address_copy1_w = ^(entry_address_copy1_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_entry_address_copy1 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{entry_address_select_w[1]}}}),
        .data1_i({{6{1'b0}}, {2{entry_address_select_w[1]}}}),
        .select_i(1'b0),
        .data_o(entry_address_copy1_q_w)
    );
    assign entry_address_select_w[2 +: 2] = entry_address_copy1_q_w[1:0];
    wire [7:0] entry_address0_q_w;
    wire unused_entry_address0_w = ^(entry_address0_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_entry_address0 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, entry_address_a_w[7:0]}),
        .data1_i({{0{1'b0}}, entry_address_b_w[7:0]}),
        .select_i(entry_address_select_w[2]),
        .data_o(entry_address0_q_w)
    );
    assign lsu_req_addr_i[7:0] = entry_address0_q_w[7:0];
    wire [7:0] entry_address8_q_w;
    wire unused_entry_address8_w = ^(entry_address8_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_entry_address8 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, entry_address_a_w[15:8]}),
        .data1_i({{0{1'b0}}, entry_address_b_w[15:8]}),
        .select_i(entry_address_select_w[2]),
        .data_o(entry_address8_q_w)
    );
    assign lsu_req_addr_i[15:8] = entry_address8_q_w[7:0];
    wire [7:0] entry_address16_q_w;
    wire unused_entry_address16_w = ^(entry_address16_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_entry_address16 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, entry_address_a_w[23:16]}),
        .data1_i({{0{1'b0}}, entry_address_b_w[23:16]}),
        .select_i(entry_address_select_w[3]),
        .data_o(entry_address16_q_w)
    );
    assign lsu_req_addr_i[23:16] = entry_address16_q_w[7:0];
    wire [7:0] entry_address24_q_w;
    wire unused_entry_address24_w = ^(entry_address24_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_entry_address24 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, entry_address_a_w[31:24]}),
        .data1_i({{0{1'b0}}, entry_address_b_w[31:24]}),
        .select_i(entry_address_select_w[3]),
        .data_o(entry_address24_q_w)
    );
    assign lsu_req_addr_i[31:24] = entry_address24_q_w[7:0];
    wire unused_entry_address_select_w = ^entry_address_select_w;
    assign entry_address_select_w[0] = 1'b0;

    assign lsu_req_store_data_i = entry_data_valid_r ? entry_data_r : lsu_ex_store_data_i;
    assign lsu_req_early_i = entry_early_r;
    assign entry_transfer_w = lsu_req_valid_i && lsu_req_ready_o;
    // A ready core slot accepts the current EX reservation on this edge. If it
    // cannot, the empty third entry still accepts one ID reservation.
    assign lsu_id_credit_o = !entry_valid_r || lsu_req_ready_o;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            entry_valid_r <= 1'b0;
            entry_data_valid_r <= 1'b0;
        end else begin
            if (entry_ex_w) entry_data_valid_r <= 1'b1;
            if (entry_transfer_w || entry_cancel_w) begin
                entry_valid_r <= 1'b0;
                entry_data_valid_r <= 1'b0;
            end
            if (lsu_id_valid_i) begin
                entry_valid_r <= 1'b1;
                entry_data_valid_r <= 1'b0;
            end
        end
    end
    always @(posedge clk_i) begin
        if (lsu_id_valid_i) begin
            entry_tag_r <= lsu_id_tag_i;
            entry_funct3_r <= lsu_id_instr_i[14:12];
            entry_store_r <= lsu_id_instr_i[5];
            entry_fp_r <= FPU_FORMAT != "NONE" && lsu_id_instr_i[2];
            entry_early_r <= lsu_id_early_i;
        end
        if (entry_ex_w) begin
            entry_addr_r <= lsu_ex_addr_i;
            entry_data_r <= lsu_ex_store_data_i;
        end
        // A replacement ID reservation owns the same-edge address after old EX.
        if (entry_id_address_regions_w[0])
        entry_addr_r[15:0] <= early_req_addr_i[15:0];
        if (entry_id_address_regions_w[1])
        entry_addr_r[31:16] <= early_req_addr_i[31:16];
    end
    // One registered lookahead entry absorbs a response/miss or completion stall.
    // Ready depends only on these local capacity/state registers.
    assign final_w = state_r == S_DONE;
    wire fixed_context_w = state_r == S_RESPONSE &&
        (dc_resp_error_i || !double_r || beat_r) && mem0_valid_i &&
        mem0_tag_i == tag_r && !complete_device_w;
    assign lsu_mem_context_o = dc_resp_context_i & {2{fixed_context_w}};
    assign fixed_w = lsu_mem_context_o[0] ||
        (lsu_mem_context_o[1] && |dc_resp_match_i);
    assign lsu_mem_valid_o = fixed_w;
    assign lsu_mem_store_data_o = store_data_r;
    assign lsu_mem_store_o = store_r && state_r == S_RESPONSE;
    assign lsu_mem_load_o = !store_r && state_r == S_RESPONSE;
    assign lsu_mem_select_o = {dc_resp_context_i[1], dc_resp_known_way1_i};
    assign lsu_mem_exception_o = lsu_complete_exception_o;
    assign lsu_mem_cause_o = lsu_complete_cause_o;
    assign lsu_mem_tval_o = lsu_complete_tval_o;
    // Late results use the existing S_COMPLETE payload hold before age arbitration.
    assign lsu_async_complete_valid_o = final_w || state_r == S_COMPLETE;
    assign lsu_async_complete_tag_o = tag_r;
    assign lsu_async_complete_data_o = held_complete_data_w;
    assign lsu_async_complete_exception_o = final_w ? done_error_r : lsu_complete_exception_o;
    assign lsu_async_complete_cause_o = final_w ?
        (store_r ? 4'd7 : 4'd5) : lsu_complete_cause_o;
    assign lsu_async_complete_tval_o = beat_addr_w;
    assign lsu_async_complete_device_o = !final_w && lsu_complete_device_o &&
        !lsu_complete_exception_o;
    assign lsu_complete_ready_i = fixed_w || lsu_async_complete_ready_i;
    assign lsu_trace_valid_o = input_fire_w;
    assign lsu_trace_tag_o = lsu_req_tag_i;
    assign lsu_trace_addr_o = lsu_req_addr_i;
    // Four beat records separate cache preparation from irrevocable draining.
    wire [3:0] queue_mask_w = queue_fp_r || queue_funct3_r[1] ? 4'hf :
        queue_funct3_r[0] ? 4'h3 : 4'h1;
    wire [31:0] queue_data_low_w = queue_data_r[31:0];
    assign sq_payload_next_w = replace_response_w ?
        {queue_tag_r,1'b0,1'b1,queue_addr_r,queue_data_low_w,queue_mask_w} :
        {tag_r,beat_r,(!double_r || beat_r),beat_addr_w,selected_store_w,mask_w};

    assign age_w = tag_r - age_head_i;
    assign cancel_age_w = cancel_tag_i - age_head_i;
    assign cancel_w = cancel_valid_i && (age_w >= cancel_age_w);
    assign req_store_w = lsu_req_instr_i[5];
    assign req_fp_w = FPU_FORMAT != "NONE" && lsu_req_instr_i[2];
    assign req_double_w = FPU_FORMAT == "FD" && req_fp_w &&
        lsu_req_instr_i[14:12] == 3'd3;
    assign misaligned_w = req_double_w ? |lsu_req_addr_i[2:0] :
        (req_fp_w || lsu_req_instr_i[13]) ? |lsu_req_addr_i[1:0] :
        lsu_req_instr_i[12] && lsu_req_addr_i[0];
    assign beat_addr_w = addr_r + (beat_r ? 32'd4 : 32'd0);
    assign response_data_w = dc_resp_way_hit_i[1] ? dc_resp_way1_data_i :
        dc_resp_way0_data_i;
    assign mask_w = (double_r || fp_r || funct3_r[1]) ? 4'hf :
        funct3_r[0] ? 4'h3 : 4'h1;
    wire [31:0] fixed_word_w [0:1];
    wire [31:0] fixed_integer_w [0:1];
    assign fixed_word_w[0] = dc_resp_way0_data_i;
    assign fixed_word_w[1] = dc_resp_way1_data_i;
    wire integer_case_w = !store_r && !fp_r;
    wire byte_w = !funct3_r[1] && !funct3_r[0];
    wire byte_sign_w = byte_w && !funct3_r[2];
    wire half_sign_w = !funct3_r[1] && funct3_r[0] && !funct3_r[2];
    genvar fixed_way;
    generate
        for (fixed_way = 0; fixed_way < 2; fixed_way = fixed_way+1) begin : g_fixed_format
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_load_format u_format (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .word_i(fixed_word_w[fixed_way]),
                .integer_i(integer_case_w),
                .byte_i(byte_w),
                .word_select_i(funct3_r[1]),
                .byte_sign_i(byte_sign_w),
                .half_sign_i(half_sign_w),
                .data_o(fixed_integer_w[fixed_way])
            );
        end
        if (FPU_FORMAT == "FD") begin : g_double
            assign selected_store_w = beat_r ? store_data_r[63:32] : store_data_r[31:0];
            assign lsu_mem_load0_o = fp_r ? (double_r ?
                {dc_resp_way0_data_i, low_r} : {32'hffff_ffff, dc_resp_way0_data_i}) :
                {32'd0, fixed_integer_w[0]};
            assign lsu_mem_load1_o = fp_r ? (double_r ?
                {dc_resp_way1_data_i, low_r} : {32'hffff_ffff, dc_resp_way1_data_i}) :
                {32'd0, fixed_integer_w[1]};
        end else begin : g_single
            assign selected_store_w = store_data_r;
            assign lsu_mem_load0_o = fp_r ? dc_resp_way0_data_i : fixed_integer_w[0];
            assign lsu_mem_load1_o = fp_r ? dc_resp_way1_data_i : fixed_integer_w[1];
        end
    endgenerate
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_load_format u_held_format (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .word_i(low_r),
        .integer_i(integer_case_w),
        .byte_i(byte_w),
        .word_select_i(funct3_r[1]),
        .byte_sign_i(byte_sign_w),
        .half_sign_i(half_sign_w),
        .data_o(held_extended_w)
    );
    wire [B-1:0] held_load_data_w;
    generate
        if (FPU_FORMAT == "FD") begin : g_held_double
            assign held_load_data_w = fp_r ? (double_r ? {high_r, low_r} :
                {32'hffff_ffff, low_r}) : {32'd0, held_extended_w};
        end else begin : g_held_single
            wire unused_high_w = ^high_r;
            assign held_load_data_w = fp_r ? low_r : held_extended_w;
        end
    endgenerate
    genvar held_part;
    generate
        for (held_part = 0; held_part < B/16; held_part = held_part+1) begin : g_held_payload
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_store (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i(held_load_data_w[16*held_part +: 16]),
                .data1_i(store_data_r[16*held_part +: 16]),
                .live_i(lsu_async_complete_valid_o),
                .known_way1_i(1'b0),
                .late_way1_i(store_r),
                .data_o(held_complete_data_w[16*held_part +: 16])
            );
        end
    endgenerate
    wire early_delivery_w;
    wire [2:0] early_delivery_flags_w = {1'b0,!(!early_blocked_r),!(early_associate_w)} + {1'b0,
        {2{1'b1}}};
    wire unused_early_delivery_w = ^early_delivery_flags_w[1:0];
    assign early_delivery_w = !early_delivery_flags_w[2];

    wire [31:0] early_words_w [0:1];
    wire [31:0] early_formatted_w [0:1];
    wire [31:0] early_capture_w;
    assign early_words_w[0] = dc_early_way0_data_i;
    assign early_words_w[1] = dc_early_way1_data_i;
    wire early_byte_w = !early_funct3_w[1] && !early_funct3_w[0];
    wire early_byte_sign_w = early_byte_w && !early_funct3_w[2];
    wire early_half_sign_w = !early_funct3_w[1] && early_funct3_w[0] && !early_funct3_w[2];
    genvar early_way;
    genvar early_part;
    generate
        for (early_way = 0; early_way < 2; early_way = early_way+1) begin : g_early_format
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_load_format u_format (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .word_i(early_words_w[early_way]),
                .integer_i(early_delivery_w),
                .byte_i(early_byte_w),
                .word_select_i(early_funct3_w[1]),
                .byte_sign_i(early_byte_sign_w),
                .half_sign_i(early_half_sign_w),
                .data_o(early_formatted_w[early_way])
            );
        end
        for (early_part = 0; early_part < 2; early_part = early_part+1) begin : g_early_capture
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_way (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i(early_formatted_w[0][16*early_part +: 16]),
                .data1_i(early_formatted_w[1][16*early_part +: 16]),
                .live_i(dc_early_data_live_i),
                .known_way1_i(1'b0),
                .late_way1_i(dc_early_match_i[1]),
                .data_o(early_capture_w[16*early_part +: 16])
            );
        end
    endgenerate
    wire [7:0] early_hit_next_w;
    wire early_known_hit_w = early_delivery_w && |dc_early_known_hit_i;
    wire early_lookup_hit_w = early_delivery_w && dc_early_lookup_i;
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_early_hit (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({7'd0, early_known_hit_w}),
        .data1_i({7'd0, early_known_hit_w || early_lookup_hit_w}),
        .select_i(|dc_early_match_i),
        .data_o(early_hit_next_w)
    );
    wire unused_early_hit_w = ^early_hit_next_w[7:1];
    assign response_complete_w = state_r == S_RESPONSE && dc_resp_valid_i &&
        (dc_resp_error_i || !double_r || beat_r);
    // Response validity controls acceptance, not the payload source mux.
    // S_RESPONSE selects the current cache payload; held completions use
    // the existing local registers. Device beat acknowledgments update those
    // registers before S_DONE exposes the asynchronous result.
    assign complete_device_w = device_r || (state_r == S_RESPONSE && dc_resp_device_i);
    assign complete_exception_w = state_r == S_RESPONSE ? dc_resp_error_i : exception_r;
    assign complete_access_w = state_r == S_RESPONSE ? dc_resp_error_i : done_error_r;
    assign req_mask_w = req_double_w || req_fp_w || lsu_req_instr_i[13] ? 4'hf :
        lsu_req_instr_i[12] ? 4'h3 : 4'h1;
    assign overlap_w = (state_r == S_RESPONSE || state_r == S_COMPLETE) &&
        !double_r && !device_r && !exception_r;
    // The accepted async payload leaves its existing hold on this edge. An already
    // queried single-beat lookahead response can replace it in that same hold.
    assign replace_response_w = state_r == S_COMPLETE && lsu_async_complete_ready_i &&
        !device_r && !exception_r && queue_valid_r && queue_sent_r &&
        !queue_double_r && !queue_misaligned_r && dc_resp_valid_i &&
        !cancel_w && !queue_cancel_w;
    assign prepared_response_w = (state_r == S_RESPONSE && dc_resp_valid_i) || replace_response_w;
    assign prepared_response_store_w = replace_response_w ? queue_store_r : store_r;
    assign prepared_response_left_w = replace_response_w ? queue_store_left_r : active_store_left_r;
    // The existing ID/EX entry may hold a store until its registered beat credit is free.
    wire store_space_w = !entry_store_r || sq_reserved_r <= (entry_double_w ? 3'd2 : 3'd3);
    assign lsu_req_ready_o = store_space_w &&
        (state_r == S_IDLE || (overlap_w && !queue_valid_r));
    wire [2:0] input_fire_flags_w = {1'b0,!(lsu_req_valid_i),!(lsu_req_ready_o)} + {1'b0,{2{1'b1}}};
    wire unused_input_fire_w = ^input_fire_flags_w[1:0];
    assign input_fire_w = !input_fire_flags_w[2];

    assign queue_cancel_w = cancel_valid_i &&
        ((queue_tag_r - age_head_i) >= cancel_age_w);
    assign active_end_w =
        (response_complete_w && lsu_complete_ready_i &&
        (dc_resp_error_i || !complete_device_w)) ||
        (state_r == S_COMPLETE && lsu_complete_ready_i &&
        (exception_r || !device_r)) ||
        (state_r == S_NOTIFY && commit_lsu_done_ready_i);
    assign queue_promote_w = active_end_w && queue_valid_r && !queue_cancel_w && !cancel_w;
    // entry_cancel_w already qualifies every input transfer at the same tag.
    assign input_active_w = input_fire_w &&
        (state_r == S_IDLE || (active_end_w && !cancel_w));
    assign input_queued_w = input_fire_w && state_r != S_IDLE &&
        !active_end_w && !cancel_w;
    assign queue_request_w = queue_valid_r && !queue_sent_r &&
        (overlap_w || queue_started_r);
    wire [2:0] front_request_flags_w = {1'b0,(queue_request_w),(input_fire_w)} + {1'b0,{2{1'b1}}};
    wire unused_front_request_w = ^front_request_flags_w[1:0];
    assign front_request_w = front_request_flags_w[2];

    assign front_misaligned_w = queue_request_w ? queue_misaligned_r : misaligned_w;
    assign front_double_w = queue_request_w ? queue_double_r : req_double_w;
    assign front_fp_w = queue_request_w ? queue_fp_r : req_fp_w;
    assign front_size_w = queue_request_w ? queue_funct3_r[1:0] : lsu_req_instr_i[13:12];
    assign front_accept_w = state_r != S_REQUEST && dc_req_valid_o && dc_req_ready_i;
    // A successful registered early result uses no new RAM read (freeze I05b).
    assign early_block_w = early_conflict_w;
    wire ordinary_front_w;
    wire [2:0] ordinary_front_flags_w = {1'b0,!(front_request_w),!(!front_misaligned_w)} + {1'b0,
        {2{1'b1}}};
    wire unused_ordinary_front_w = ^ordinary_front_flags_w[1:0];
    assign ordinary_front_w = !ordinary_front_flags_w[2];
    wire [2:0] ordinary_valid_flags_w = {1'b0,(state_r == S_REQUEST),(ordinary_front_w)} + {1'b0,
        {2{1'b1}}};
    wire unused_ordinary_valid_w = ^ordinary_valid_flags_w[1:0];
    assign ordinary_valid_w = ordinary_valid_flags_w[2];

    // Only the current EX delivery may drive its following MEM forwarding pulse.
    // A held query consumed later by the active/lookahead path still serves Dcache,
    // but its data cannot stand in for an unrelated instruction now entering MEM.
    wire [8:0] early_associate_flags_w = {1'b0,!(input_fire_w),!(entry_ex_w),!(!queue_request_w),!(
        dc_req_valid_o),!(dc_req_ready_i),!(dc_req_early_o),!(dc_early_resp_valid_i),!(
        dc_req_tag_o == dc_early_resp_tag_i)} + {1'b0,{8{1'b1}}};
    wire unused_early_associate_w = ^early_associate_flags_w[7:0];
    assign early_associate_w = !early_associate_flags_w[8];

    assign early_result_tag_w = early_blocked_r ? early_blocked_tag_r : dc_early_resp_tag_i;
    assign early_funct3_w = entry_valid_r && entry_tag_r == dc_early_resp_tag_i ?
        lsu_req_instr_i[14:12] :
        queue_valid_r && queue_tag_r == dc_early_resp_tag_i ? queue_funct3_r : funct3_r;
    assign lsu_complete_exception_o = complete_exception_w;
    assign lsu_complete_cause_o = store_r ?
        (complete_access_w ? 4'd7 : 4'd6) : (complete_access_w ? 4'd5 : 4'd4);
    assign lsu_complete_tval_o = beat_addr_w;
    assign lsu_complete_device_o = complete_device_w;
    assign commit_lsu_ready_o = state_r == S_AUTHORIZE && lsu_store_drained_o;
    assign commit_lsu_done_valid_o = state_r == S_NOTIFY;
    assign commit_lsu_done_tag_o = tag_r;
    wire [2:0] request_valid_flags_w = {1'b0,!(ordinary_valid_w),!(!front_conflict_w)} + {1'b0,
        {2{1'b1}}};
    wire unused_request_valid_w = ^request_valid_flags_w[1:0];
    assign dc_req_valid_o = !request_valid_flags_w[2];

    assign dc_req_tag_o = state_r == S_REQUEST ? tag_r :
        queue_request_w ? queue_tag_r : lsu_req_tag_i;
    assign dc_req_beat_o = state_r == S_REQUEST ? beat_r : 1'b0;
    wire [31:0] queue_or_entry_addr_w;
    wire [31:0] queue_or_entry_addr_a_w = lsu_req_addr_i;
    wire [31:0] queue_or_entry_addr_b_w = queue_addr_r;
    wire [3:0] queue_or_entry_addr_select_w;
    assign queue_or_entry_addr_select_w[1] = queue_request_w;
    wire [7:0] queue_or_entry_addr_copy1_q_w;
    wire unused_queue_or_entry_addr_copy1_w = ^(queue_or_entry_addr_copy1_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_queue_or_entry_addr_copy1 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{queue_or_entry_addr_select_w[1]}}}),
        .data1_i({{6{1'b0}}, {2{queue_or_entry_addr_select_w[1]}}}),
        .select_i(1'b0),
        .data_o(queue_or_entry_addr_copy1_q_w)
    );
    assign queue_or_entry_addr_select_w[2 +: 2] = queue_or_entry_addr_copy1_q_w[1:0];
    wire [7:0] queue_or_entry_addr0_q_w;
    wire unused_queue_or_entry_addr0_w = ^(queue_or_entry_addr0_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_queue_or_entry_addr0 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, queue_or_entry_addr_a_w[7:0]}),
        .data1_i({{0{1'b0}}, queue_or_entry_addr_b_w[7:0]}),
        .select_i(queue_or_entry_addr_select_w[2]),
        .data_o(queue_or_entry_addr0_q_w)
    );
    assign queue_or_entry_addr_w[7:0] = queue_or_entry_addr0_q_w[7:0];
    wire [7:0] queue_or_entry_addr8_q_w;
    wire unused_queue_or_entry_addr8_w = ^(queue_or_entry_addr8_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_queue_or_entry_addr8 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, queue_or_entry_addr_a_w[15:8]}),
        .data1_i({{0{1'b0}}, queue_or_entry_addr_b_w[15:8]}),
        .select_i(queue_or_entry_addr_select_w[2]),
        .data_o(queue_or_entry_addr8_q_w)
    );
    assign queue_or_entry_addr_w[15:8] = queue_or_entry_addr8_q_w[7:0];
    wire [7:0] queue_or_entry_addr16_q_w;
    wire unused_queue_or_entry_addr16_w = ^(queue_or_entry_addr16_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_queue_or_entry_addr16 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, queue_or_entry_addr_a_w[23:16]}),
        .data1_i({{0{1'b0}}, queue_or_entry_addr_b_w[23:16]}),
        .select_i(queue_or_entry_addr_select_w[3]),
        .data_o(queue_or_entry_addr16_q_w)
    );
    assign queue_or_entry_addr_w[23:16] = queue_or_entry_addr16_q_w[7:0];
    wire [7:0] queue_or_entry_addr24_q_w;
    wire unused_queue_or_entry_addr24_w = ^(queue_or_entry_addr24_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_queue_or_entry_addr24 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, queue_or_entry_addr_a_w[31:24]}),
        .data1_i({{0{1'b0}}, queue_or_entry_addr_b_w[31:24]}),
        .select_i(queue_or_entry_addr_select_w[3]),
        .data_o(queue_or_entry_addr24_q_w)
    );
    assign queue_or_entry_addr_w[31:24] = queue_or_entry_addr24_q_w[7:0];
    wire unused_queue_or_entry_addr_select_w = ^queue_or_entry_addr_select_w;
    assign queue_or_entry_addr_select_w[0] = 1'b0;
    wire [31:0] request_addr_a_w = queue_or_entry_addr_w;
    wire [31:0] request_addr_b_w = beat_addr_w;
    wire [3:0] request_addr_select_w;
    assign request_addr_select_w[1] = state_r == S_REQUEST;
    wire [7:0] request_addr_copy1_q_w;
    wire unused_request_addr_copy1_w = ^(request_addr_copy1_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_request_addr_copy1 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{request_addr_select_w[1]}}}),
        .data1_i({{6{1'b0}}, {2{request_addr_select_w[1]}}}),
        .select_i(1'b0),
        .data_o(request_addr_copy1_q_w)
    );
    assign request_addr_select_w[2 +: 2] = request_addr_copy1_q_w[1:0];
    wire [7:0] request_addr0_q_w;
    wire unused_request_addr0_w = ^(request_addr0_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_request_addr0 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, request_addr_a_w[7:0]}),
        .data1_i({{0{1'b0}}, request_addr_b_w[7:0]}),
        .select_i(request_addr_select_w[2]),
        .data_o(request_addr0_q_w)
    );
    assign dc_req_addr_o[7:0] = request_addr0_q_w[7:0];
    wire [7:0] request_addr8_q_w;
    wire unused_request_addr8_w = ^(request_addr8_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_request_addr8 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, request_addr_a_w[15:8]}),
        .data1_i({{0{1'b0}}, request_addr_b_w[15:8]}),
        .select_i(request_addr_select_w[2]),
        .data_o(request_addr8_q_w)
    );
    assign dc_req_addr_o[15:8] = request_addr8_q_w[7:0];
    wire [7:0] request_addr16_q_w;
    wire unused_request_addr16_w = ^(request_addr16_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_request_addr16 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, request_addr_a_w[23:16]}),
        .data1_i({{0{1'b0}}, request_addr_b_w[23:16]}),
        .select_i(request_addr_select_w[3]),
        .data_o(request_addr16_q_w)
    );
    assign dc_req_addr_o[23:16] = request_addr16_q_w[7:0];
    wire [7:0] request_addr24_q_w;
    wire unused_request_addr24_w = ^(request_addr24_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_request_addr24 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, request_addr_a_w[31:24]}),
        .data1_i({{0{1'b0}}, request_addr_b_w[31:24]}),
        .select_i(request_addr_select_w[3]),
        .data_o(request_addr24_q_w)
    );
    assign dc_req_addr_o[31:24] = request_addr24_q_w[7:0];
    wire unused_request_addr_select_w = ^request_addr_select_w;
    assign request_addr_select_w[0] = 1'b0;

    assign dc_req_store_o = state_r == S_REQUEST ? store_r :
        queue_request_w ? queue_store_r : req_store_w;
    assign dc_req_size_o = state_r == S_REQUEST ?
        (double_r || fp_r ? 2'd2 : funct3_r[1:0]) :
        (front_double_w || front_fp_w ? 2'd2 : front_size_w);
    assign dc_req_data_o = state_r == S_REQUEST ? selected_store_w :
        queue_request_w ? queue_data_r[31:0] : lsu_req_store_data_i[31:0];
    assign dc_req_mask_o = state_r == S_REQUEST ? mask_w :
        queue_request_w ? (queue_double_r || queue_fp_r || queue_funct3_r[1] ? 4'hf :
        queue_funct3_r[0] ? 4'h3 : 4'h1) : req_mask_w;
    assign dc_req_early_o = state_r == S_REQUEST ? early_r && !beat_r :
        queue_request_w ? queue_early_r : lsu_req_early_i;
    assign dc_resp_ready_o = state_r == S_RESPONSE || replace_response_w;
    // I06P: the registered authorization state can forward its granted first beat.
    assign serial_store_w = state_r == S_COMMIT ||
        (state_r == S_AUTHORIZE && commit_lsu_valid_i && commit_lsu_ready_o &&
        (store_r || device_r));
    assign sq_output_w = sq_valid_r[sq_head_r] && sq_committed_r[sq_head_r];
    assign dc_commit_valid_o = sq_output_w || serial_store_w;
    assign dc_commit_tag_o = sq_output_w ? sq_tag_w[sq_head_r] : tag_r;
    assign dc_commit_beat_o = sq_output_w ? sq_beat_w[sq_head_r] :
        state_r == S_AUTHORIZE ? 1'b0 : beat_r;
    assign dc_commit_data_o = sq_output_w ? sq_data_w[sq_head_r] :
        state_r == S_AUTHORIZE ? store_data_r[31:0] : selected_store_w;
    assign dc_commit_mask_o = sq_output_w ? sq_mask_w[sq_head_r] : mask_w;
    assign dc_done_ready_o = state_r == S_BEAT_DONE;
    assign dc_cancel_valid_o = cancel_valid_i;
    assign dc_cancel_tag_o = cancel_tag_i;
    assign dc_age_head_o = age_head_i;
    wire [7:0] early_port_valid_q_w;
    wire unused_early_port_valid_w = ^(early_port_valid_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_early_port_valid (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, early_req_valid_i}),
        .data1_i({{7{1'b0}}, 1'b0}),
        .select_i(early_block_w),
        .data_o(early_port_valid_q_w)
    );
    assign dc_early_valid_o = early_port_valid_q_w[0:0];

    wire early_blocked_next_w;
    wire early_blocked_eligible_w = early_req_valid_i &&
    !(cancel_valid_i && ((early_req_tag_i - age_head_i) >= cancel_age_w));
    wire [7:0] early_blocked_next_q_w;
    wire unused_early_blocked_next_w = ^(early_blocked_next_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_early_blocked_next (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, 1'b0}),
        .data1_i({{7{1'b0}}, early_blocked_eligible_w}),
        .select_i(early_block_w),
        .data_o(early_blocked_next_q_w)
    );
    assign early_blocked_next_w = early_blocked_next_q_w[0:0];
    assign dc_early_addr_o = early_req_addr_i;
    assign dc_early_tag_o = early_req_tag_i;
    assign early_resp_valid_o = early_valid_r;
    assign early_resp_tag_o = early_tag_r;
    assign early_resp_hit_o = early_hit_r;
    assign early_resp_data_o = early_data_r;
    // Tags/beat on returned channels follow the accepted single-instruction contract.
    assign unused_w = ^{lsu_id_instr_i[31:15], lsu_id_instr_i[11:6],
        lsu_id_instr_i[4:3], lsu_id_instr_i[1:0], dc_resp_way_hit_i[0],
        dc_resp_tag_i, dc_resp_beat_i,
        dc_done_tag_i, dc_done_beat_i,
        commit_lsu_tag_i, lsu_req_instr_i[31:15], lsu_req_instr_i[11:6],
        lsu_req_instr_i[4:3], lsu_req_instr_i[1:0]};

    assign lsu_store_drained_o = sq_committed_count_r == 0;
    assign front_age_w = dc_req_tag_o - age_head_i;
    assign store_input_w = input_fire_w && req_store_w && !misaligned_w;
    assign prepared_store_w = prepared_response_w && prepared_response_store_w && !cancel_w;
    assign sq_enqueue_w = prepared_store_w && !dc_resp_device_i && !dc_resp_error_i;
    assign prepared_release_w = !prepared_store_w ? 2'd0 :
        dc_resp_error_i ? prepared_response_left_w : dc_resp_device_i ? 2'd1 : 2'd0;
    assign active_release_w = cancel_w && state_r != S_IDLE ? active_store_left_r : 2'd0;
    assign queued_release_w = queue_valid_r && queue_cancel_w ? queue_store_left_r : 2'd0;
    assign sq_drain_w = sq_output_w && dc_commit_ready_i;
    assign sq_cancel_count_w = {2'd0,sq_cancel_w[0]} + {2'd0,sq_cancel_w[1]} +
        {2'd0,sq_cancel_w[2]} + {2'd0,sq_cancel_w[3]};
    assign sq_mark_count_w = {2'd0,sq_mark_w[0]} + {2'd0,sq_mark_w[1]} +
        {2'd0,sq_mark_w[2]} + {2'd0,sq_mark_w[3]};
    assign sq_keep_count_w = sq_count_r - sq_cancel_count_w;
    wire [9:0] active_word_equal_w;
    genvar active_part;
    generate
        for (active_part=0;active_part<10;active_part=active_part+1) begin : g_active_word
            assign active_word_equal_w[active_part] = addr_r[3*active_part+2 +: 3] ==
            dc_req_addr_o[3*active_part+2 +: 3];
        end
    endgenerate
    wire active_word_conflict_w;
    wire load_word_conflict_w;
    wire load_front_conflict_w;
    wire [13:0] active_word_conflict_flags_w = {1'b0,!(state_r != S_IDLE),!(store_r),!(
        dc_req_tag_o != tag_r),!(active_word_equal_w[0]),!(active_word_equal_w[1]),!(
        active_word_equal_w[2]),!(active_word_equal_w[3]),!(active_word_equal_w[4]),!(
        active_word_equal_w[5]),!(active_word_equal_w[6]),!(active_word_equal_w[7]),!(
        active_word_equal_w[8]),!(active_word_equal_w[9])} + {1'b0,{13{1'b1}}};
    wire unused_active_word_conflict_w = ^active_word_conflict_flags_w[12:0];
    assign active_word_conflict_w = !active_word_conflict_flags_w[13];
    wire [5:0] load_word_conflict_flags_w = {1'b0,(active_word_conflict_w),(sq_load_conflict_w[0]),(
        sq_load_conflict_w[1]),(sq_load_conflict_w[2]),(sq_load_conflict_w[3])} + {1'b0,{5{1'b1}}};
    wire unused_load_word_conflict_w = ^load_word_conflict_flags_w[4:0];
    assign load_word_conflict_w = load_word_conflict_flags_w[5];
    wire [7:0] load_front_conflict_q_w;
    wire unused_load_front_conflict_w = ^(load_front_conflict_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_load_front_conflict (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, load_word_conflict_w}),
        .data1_i({{7{1'b0}}, 1'b0}),
        .select_i(dc_req_store_o),
        .data_o(load_front_conflict_q_w)
    );
    assign load_front_conflict_w = load_front_conflict_q_w[0:0];
    wire [5:0] front_conflict_flags_w = {1'b0,(load_front_conflict_w),(sq_index_conflict_w[0]),(
        sq_index_conflict_w[1]),(sq_index_conflict_w[2]),(sq_index_conflict_w[3])} + {1'b0,
        {5{1'b1}}};
    wire unused_front_conflict_w = ^front_conflict_flags_w[4:0];
    assign front_conflict_w = front_conflict_flags_w[5];

    // CPU 3.7: an early query belongs to the new in-order ID load. Every
    // resident store is older; tag selection must not precede word comparison.
    // The same thirty-bit word equality has ten independent LUT6 leaves.
    // The carry reduction adds no LUT after a leaf; no new word is compared.
    wire [9:0] early_active_equal_w;
    genvar early_active_part;
    generate
        for (early_active_part = 0; early_active_part < 10;
            early_active_part = early_active_part+1) begin : g_early_active_word
            assign early_active_equal_w[early_active_part] =
            addr_r[3*early_active_part+2 +: 3] ==
            early_req_addr_i[3*early_active_part+2 +: 3];
        end
    endgenerate
    wire [11:0] early_active_unequal_w =
    {1'b0, !(state_r != S_IDLE && store_r), ~early_active_equal_w} + 12'h7ff;
    wire unused_early_active_w = ^early_active_unequal_w[10:0];
    wire [5:0] early_any_w =
    {1'b0,sq_early_conflict_w,!early_active_unequal_w[11]} + 6'h1f;
    wire unused_early_any_w = ^early_any_w[4:0];
    assign early_conflict_w = early_any_w[5];
    generate
        for (sq = 0; sq < SQ_DEPTH; sq = sq + 1) begin : g_store_queue
            localparam [1:0] SQ_INDEX = sq;
            wire next_valid_w = sq_enqueue_w && sq_tail_r == SQ_INDEX ? 1'b1 :
                (sq_drain_w && sq_head_r == SQ_INDEX) || sq_cancel_w[sq] ? 1'b0 : sq_valid_r[sq];
            assign {sq_tag_w[sq],sq_beat_w[sq],sq_last_w[sq],sq_addr_w[sq],
                sq_data_w[sq],sq_mask_w[sq]} = sq_payload_w[sq];
            // Invalid slots sample existing LSU registers; valid slots retain their records.
            // Five registered leaves per entry, each driving at most sixteen data FFs.
            for (sq_chunk = 0; sq_chunk < (SQ_PAYLOAD+15)/16; sq_chunk = sq_chunk+1) begin : g_data
                localparam CHUNK_WIDTH = SQ_PAYLOAD-sq_chunk*16 < 16 ?
                    SQ_PAYLOAD-sq_chunk*16 : 16;
                (* keep = "true", syn_preserve = 1, syn_keep = 1 *) reg enable_r;
                reg [CHUNK_WIDTH-1:0] data_r;
                (* keep = "true" *) always @(posedge clk_i or negedge rst_n_i) begin
                    if (!rst_n_i) enable_r <= 1'b1;
                    else enable_r <= !next_valid_w;
                end
                always @(posedge clk_i) begin
                    if (enable_r) data_r <= sq_payload_next_w[sq_chunk*16 +: CHUNK_WIDTH];
                end
                assign sq_payload_w[sq][sq_chunk*16 +: CHUNK_WIDTH] = data_r;
            end
            wire [1:0] position_w = SQ_INDEX - sq_head_r;
            wire [3:0] older_last_w;
            wire [2:0] older_count_w;
            assign sq_age_w[sq] = sq_tag_w[sq] - age_head_i;
            assign sq_cancel_w[sq] = sq_valid_r[sq] && !sq_committed_r[sq] &&
                cancel_valid_i && sq_age_w[sq] >= cancel_age_w;
            wire [29:0] ordinary_word_addr_w = sq_addr_w[sq][31:2];
            wire [9:0] ordinary_equal_w;
            genvar ordinary_part;
            for (ordinary_part=0;ordinary_part<10;
                ordinary_part=ordinary_part+1) begin : g_ordinary_word
                assign ordinary_equal_w[ordinary_part] =
                    ordinary_word_addr_w[3*ordinary_part +: 3] ==
                dc_req_addr_o[3*ordinary_part+2 +: 3];
            end
            wire [12:0] ordinary_conflict_flags_w = {1'b0,!(sq_valid_r[sq]),!(sq_committed_r[sq] ||
                sq_age_w[sq] < front_age_w),!(ordinary_equal_w[0]),!(ordinary_equal_w[1]),!(
                ordinary_equal_w[2]),!(ordinary_equal_w[3]),!(ordinary_equal_w[4]),!(
                ordinary_equal_w[5]),!(ordinary_equal_w[6]),!(ordinary_equal_w[7]),!(
                ordinary_equal_w[8]),!(ordinary_equal_w[9])} + {1'b0,{12{1'b1}}};
            wire unused_ordinary_conflict_w = ^ordinary_conflict_flags_w[11:0];
            assign sq_load_conflict_w[sq] = !ordinary_conflict_flags_w[12];

            wire [29:0] early_word_addr_w = sq_addr_w[sq][31:2];
            wire [9:0] early_equal_w;
            genvar early_word_part;
            for (early_word_part = 0; early_word_part < 10;
                early_word_part = early_word_part+1) begin : g_early_word
                assign early_equal_w[early_word_part] =
                early_word_addr_w[3*early_word_part +: 3] ==
                early_req_addr_i[3*early_word_part+2 +: 3];
            end
            wire [11:0] early_unequal_w =
            {1'b0, !sq_valid_r[sq], ~early_equal_w} + 12'h7ff;
            wire unused_early_w = ^early_unequal_w[10:0];
            assign sq_early_conflict_w[sq] = !early_unequal_w[11];
            assign sq_index_conflict_w[sq] = sq_valid_r[sq] &&
                sq_tag_w[sq] == dc_req_tag_o && sq_beat_w[sq] == dc_req_beat_o;
            for (sq_other = 0; sq_other < SQ_DEPTH; sq_other = sq_other + 1) begin : g_older
                localparam [1:0] OTHER_INDEX = sq_other;
                wire [1:0] other_position_w = OTHER_INDEX - sq_head_r;
                assign older_last_w[sq_other] = sq_valid_r[sq_other] &&
                    !sq_committed_r[sq_other] && sq_last_w[sq_other] &&
                    other_position_w < position_w;
            end
            assign older_count_w = {2'd0,older_last_w[0]} + {2'd0,older_last_w[1]} +
                {2'd0,older_last_w[2]} + {2'd0,older_last_w[3]};
            assign sq_mark_w[sq] = sq_valid_r[sq] && !sq_committed_r[sq] &&
                older_count_w < {1'b0,commit_store_count_i};
        end
    endgenerate
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            sq_valid_r <= 4'd0;
            sq_committed_r <= 4'd0;
            sq_head_r <= 2'd0;
            sq_tail_r <= 2'd0;
            sq_count_r <= 3'd0;
            sq_reserved_r <= 3'd0;
            sq_committed_count_r <= 3'd0;
        end else begin
            sq_count_r <= sq_keep_count_w + {2'd0,sq_enqueue_w} - {2'd0,sq_drain_w};
            sq_reserved_r <= sq_reserved_r + (store_input_w ?
                (req_double_w ? 3'd2 : 3'd1) : 3'd0) - {2'd0,sq_drain_w} -
                sq_cancel_count_w - {1'b0,prepared_release_w} -
                {1'b0,active_release_w} - {1'b0,queued_release_w};
            sq_committed_count_r <= sq_committed_count_r + sq_mark_count_w - {2'd0,sq_drain_w};
            for (sq_i = 0; sq_i < SQ_DEPTH; sq_i = sq_i + 1) begin
                if (sq_cancel_w[sq_i]) sq_valid_r[sq_i] <= 1'b0;
                if (sq_mark_w[sq_i]) sq_committed_r[sq_i] <= 1'b1;
            end
            if (sq_drain_w) begin
                sq_valid_r[sq_head_r] <= 1'b0;
                sq_committed_r[sq_head_r] <= 1'b0;
                sq_head_r <= sq_head_r + 1'b1;
            end
            if (sq_enqueue_w) begin
                sq_valid_r[sq_tail_r] <= 1'b1;
                sq_committed_r[sq_tail_r] <= 1'b0;
            end
            if (sq_enqueue_w || |sq_cancel_w)
                sq_tail_r <= sq_head_r + sq_keep_count_w[1:0] + {1'b0,sq_enqueue_w};
        end
    end
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            state_r <= S_IDLE;
            queue_valid_r <= 1'b0;
            queue_sent_r <= 1'b0;
            queue_started_r <= 1'b0;
            active_store_left_r <= 2'd0;
            queue_store_left_r <= 2'd0;
            early_blocked_r <= 1'b0;
            beat_r <= 1'b0;
            device_r <= 1'b0;
            exception_r <= 1'b0;
            done_error_r <= 1'b0;
            early_valid_r <= 1'b0;
        end else begin
            if (queue_cancel_w) begin
                queue_valid_r <= 1'b0;
                queue_store_left_r <= 2'd0;
            end
            if (prepared_store_w)
                active_store_left_r <= dc_resp_error_i ? 2'd0 : active_store_left_r-1'b1;
            if (queue_request_w && dc_req_valid_o) begin
                queue_started_r <= !dc_req_ready_i;
                if (dc_req_ready_i) queue_sent_r <= 1'b1;
            end
            if (input_queued_w) begin
                queue_valid_r <= 1'b1;
                queue_sent_r <= front_accept_w;
                queue_started_r <= dc_req_valid_o && !dc_req_ready_i;
                queue_store_left_r <= req_store_w && !misaligned_w ?
                    (req_double_w ? 2'd2 : 2'd1) : 2'd0;
            end
            if (queue_promote_w) queue_valid_r <= 1'b0;
            early_valid_r <= dc_early_resp_valid_i || early_blocked_r;
            early_blocked_r <= early_blocked_next_w;
            if (cancel_valid_i &&
                ((early_result_tag_w - age_head_i) >= cancel_age_w))
                early_valid_r <= 1'b0;
            if (cancel_w && state_r != S_IDLE) begin
                state_r <= S_IDLE;
                queue_valid_r <= 1'b0;
                active_store_left_r <= 2'd0;
                queue_store_left_r <= 2'd0;
            end else begin
                case (state_r)
                    S_IDLE: begin end
                    S_REQUEST: begin
                        if (dc_req_valid_o) begin
                            if (dc_req_ready_i) state_r <= S_RESPONSE;
                        end
                    end
                    S_RESPONSE: begin
                        if (dc_resp_valid_i) begin
                            device_r <= device_r || dc_resp_device_i;
                            if (dc_resp_error_i) begin
                                exception_r <= 1'b1;
                                done_error_r <= 1'b1;
                            end
                            if (!dc_resp_error_i && double_r && !beat_r) begin
                                beat_r <= 1'b1;
                                state_r <= S_REQUEST;
                            end else if (lsu_complete_ready_i) begin
                                state_r <= !dc_resp_error_i &&
                                    complete_device_w ?
                                    S_AUTHORIZE : S_IDLE;
                            end else begin
                                state_r <= S_COMPLETE;
                            end
                        end
                    end
                    S_COMPLETE: begin
                        if (lsu_complete_ready_i) begin
                            if (!exception_r && device_r)
                                state_r <= S_AUTHORIZE;
                            else
                                state_r <= S_IDLE;
                        end
                    end
                    S_AUTHORIZE: begin
                        if (commit_lsu_valid_i && commit_lsu_ready_o) begin
                            beat_r <= 1'b0;
                            state_r <= store_r || device_r ?
                                (dc_commit_ready_i ? S_BEAT_DONE : S_COMMIT) : S_DONE;
                        end
                    end
                    S_COMMIT: if (dc_commit_ready_i) state_r <= S_BEAT_DONE;
                    S_BEAT_DONE: begin
                        if (dc_done_valid_i) begin
                            done_error_r <= dc_done_error_i;
                            if (!dc_done_error_i && double_r && !beat_r) begin
                                beat_r <= 1'b1;
                                state_r <= S_COMMIT;
                            end else begin
                                state_r <= S_DONE;
                            end
                        end
                    end
                    S_DONE: if (lsu_async_complete_ready_i) state_r <= S_NOTIFY;
                    S_NOTIFY: if (commit_lsu_done_ready_i) state_r <= S_IDLE;
                    default: begin end
                endcase
                // Replace an outgoing response on its capture edge; no ready feedback.
                begin
                    if (queue_promote_w || input_active_w) begin
                        active_store_left_r <= queue_promote_w ?
                            (replace_response_w && queue_store_r ?
                            2'd0 : queue_store_left_r) :
                            req_store_w && !misaligned_w ? (req_double_w ? 2'd2 : 2'd1) : 2'd0;
                        beat_r <= 1'b0;
                        device_r <= replace_response_w && dc_resp_device_i;
                        exception_r <= replace_response_w ? dc_resp_error_i :
                            queue_promote_w ? queue_misaligned_r : misaligned_w;
                        done_error_r <= replace_response_w && dc_resp_error_i;
                        if (queue_promote_w)
                            state_r <= queue_misaligned_r || replace_response_w ? S_COMPLETE :
                                queue_sent_r || front_accept_w ? S_RESPONSE : S_REQUEST;
                        else
                            state_r <= misaligned_w ? S_COMPLETE :
                                front_accept_w ? S_RESPONSE : S_REQUEST;
                    end
                end
            end
        end
    end
    always @(posedge clk_i) begin
        if (input_queued_w) begin
            queue_tag_r <= lsu_req_tag_i;
            queue_addr_r <= lsu_req_addr_i;
            queue_data_r <= lsu_req_store_data_i;
            queue_funct3_r <= lsu_req_instr_i[14:12];
            queue_store_r <= req_store_w;
            queue_fp_r <= req_fp_w;
            queue_double_r <= req_double_w;
            queue_early_r <= lsu_req_early_i;
            queue_misaligned_r <= misaligned_w;
        end
        if (queue_promote_w) begin
            tag_r <= queue_tag_r;
            addr_r <= queue_addr_r;
            store_data_r <= queue_data_r;
            funct3_r <= queue_funct3_r;
            store_r <= queue_store_r;
            fp_r <= queue_fp_r;
            double_r <= queue_double_r;
            early_r <= queue_early_r;
        end else if (input_active_w) begin
            tag_r <= lsu_req_tag_i;
            addr_r <= lsu_req_addr_i;
            store_data_r <= lsu_req_store_data_i;
            funct3_r <= lsu_req_instr_i[14:12];
            store_r <= req_store_w;
            fp_r <= req_fp_w;
            double_r <= req_double_w;
            early_r <= lsu_req_early_i;
        end
        if (prepared_response_w) begin
            if (beat_r && !replace_response_w)
                high_r <= response_data_w;
            else
                low_r <= response_data_w;
        end
        if (state_r == S_BEAT_DONE && dc_done_valid_i) begin
            if (beat_r)
                high_r <= dc_done_data_i;
            else
                low_r <= dc_done_data_i;
        end
        early_blocked_tag_r <= early_req_tag_i;
        early_tag_r <= early_result_tag_w;
        early_hit_r <= early_hit_next_w[0];
        early_data_r <= early_capture_w;
    end
    assign hpm_load0_valid_o = state_r != S_IDLE && !store_r;
    assign hpm_load0_tag_o = tag_r;
    assign hpm_load1_valid_o = queue_valid_r && !queue_store_r;
    assign hpm_load1_tag_o = queue_tag_r;
    assign hpm_load2_valid_o = entry_valid_r && !entry_store_r;
    assign hpm_load2_tag_o = entry_tag_r;
endmodule
