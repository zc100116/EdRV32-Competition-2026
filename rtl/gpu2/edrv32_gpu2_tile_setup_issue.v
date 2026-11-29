// File: edrv32_gpu2_tile_setup_issue.v
// Spec: gpu-v2-spec 2.6, four pools and ten contexts/four active attributes.
// Description: Source48 dependency scoreboards and independent arithmetic issue ranks.
//              One operation per slot per clock; bank write reservations prevent collisions.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_setup_issue (
    input wire clk_i,
    input wire rst_n_i,

    // Input rows activate one of the fixed forty physical attribute slots.
    input wire activate_valid_i,
    input wire [5:0] activate_slot_i,
    input wire [3:0] activate_attribute_i,
    input wire release_valid_i,
    input wire [5:0] release_slot_i,
    input wire [9:0] cancel_context_i,
    input wire [9:0] record_ready_i,
    input wire [9:0] inverse_ready_i,
    input wire [9:0] swapped_i,
    input wire [2:0] record_port_ready_i,
    input wire [3:0] head_context_i,

    // Geometry shares wide0/add0 and the fourth multiply pool.
    input wire geometry_wide_i,
    input wire geometry_mul_i,
    input wire geometry_add_i,

    // Bank writes complete operations; parity words are separate logical fields.
    input wire [79:0] complete_valid_i,
    input wire [199:0] complete_even_i,
    input wire [199:0] complete_odd_i,

    // Registered issue order: wide0..2, mul0..3, add0..2, narrow0..2.
    output wire [12:0] issue_valid_o,
    output wire [77:0] issue_slot_o,
    output wire [64:0] issue_operation_o,
    output wire [12:0] issue_bank_o,
    output wire [51:0] issue_row_o,
    output wire [159:0] read_even_o,
    output wire [159:0] read_odd_o,
    output wire [39:0] active_o,
    output wire [39:0] packed_o,
    output wire [159:0] attribute_o,
    input wire gpu_stop_i
);
    function [2:0] first_eight;
        input [7:0] mask_i;
        begin
            first_eight = mask_i[0] ? 3'd0 : mask_i[1] ? 3'd1 : mask_i[2] ? 3'd2 :
                mask_i[3] ? 3'd3 : mask_i[4] ? 3'd4 : mask_i[5] ? 3'd5 :
                mask_i[6] ? 3'd6 : mask_i[7] ? 3'd7 : 3'd0;
        end
    endfunction
    function [12:0] field_map;
        input [4:0] operation_i;
        begin
            field_map = 13'b0;
            case (operation_i)
                5'd0: field_map = {1'b0,4'd0,4'd0,4'd0}; // input0
                5'd1: field_map = {1'b1,4'd0,4'd0,4'd0}; // input1
                5'd2: field_map = {1'b1,4'd1,4'd0,4'd0}; // input2
                5'd3: field_map = {1'b0,4'd0,4'd0,4'd0}; // align0
                5'd4: field_map = {1'b0,4'd1,4'd0,4'd0}; // d0
                5'd5: field_map = {1'b1,4'd2,4'd0,4'd1}; // d1
                5'd6: field_map = {1'b0,4'd2,4'd1,4'd0}; // p0
                5'd7: field_map = {1'b1,4'd3,4'd0,4'd2}; // p1
                5'd8: field_map = {1'b1,4'd4,4'd1,4'd0}; // p2
                5'd9: field_map = {1'b0,4'd3,4'd0,4'd2}; // p3
                5'd10: field_map = {1'b0,4'd4,4'd2,4'd3}; // n0
                5'd11: field_map = {1'b1,4'd5,4'd3,4'd4}; // n1
                5'd12: field_map = {1'b0,4'd5,4'd4,4'd0}; // norm0
                5'd13: field_map = {1'b1,4'd6,4'd0,4'd5}; // norm1
                5'd14: field_map = {1'b0,4'd6,4'd5,4'd0}; // scale0
                5'd15: field_map = {1'b1,4'd7,4'd0,4'd6}; // scale1
                5'd16: field_map = {1'b0,4'd7,4'd6,4'd0}; // g0
                5'd17: field_map = {1'b1,4'd8,4'd0,4'd7}; // g1
                5'd18: field_map = {1'b0,4'd8,4'd7,4'd0}; // local0
                5'd19: field_map = {1'b1,4'd9,4'd0,4'd8}; // local1
                5'd20: field_map = {1'b0,4'd9,4'd8,4'd0}; // ln0
                5'd21: field_map = {1'b1,4'd10,4'd0,4'd9}; // ln1
                5'd22: field_map = {1'b0,4'd10,4'd9,4'd10}; // sum
                5'd23: field_map = {1'b1,4'd11,4'd10,4'd0}; // sum_norm
                5'd24: field_map = {1'b0,4'd11,4'd0,4'd11}; // start
                5'd25: field_map = {1'b0,4'd12,4'd11,4'd0}; // start_norm
                5'd26: field_map = {1'b0,4'd12,4'd12,4'd0}; // packS
                5'd27: field_map = {1'b0,4'd7,4'd7,4'd0}; // packGX
                5'd28: field_map = {1'b1,4'd8,4'd0,4'd8}; // packGY
                default: begin end
            endcase
        end
    endfunction
    function [4:0] operation_map;
        input [1:0] family_i;
        input [2:0] index_i;
        begin
            operation_map = 5'b0;
            case ({family_i,index_i})
                5'd0: operation_map = 5'd12;
                5'd1: operation_map = 5'd13;
                5'd2: operation_map = 5'd16;
                5'd3: operation_map = 5'd17;
                5'd4: operation_map = 5'd20;
                5'd5: operation_map = 5'd21;
                5'd6: operation_map = 5'd23;
                5'd7: operation_map = 5'd25;
                5'd8: operation_map = 5'd6;
                5'd9: operation_map = 5'd7;
                5'd10: operation_map = 5'd8;
                5'd11: operation_map = 5'd9;
                5'd12: operation_map = 5'd14;
                5'd13: operation_map = 5'd15;
                5'd14: operation_map = 5'd18;
                5'd15: operation_map = 5'd19;
                5'd16: operation_map = 5'd4;
                5'd17: operation_map = 5'd5;
                5'd18: operation_map = 5'd10;
                5'd19: operation_map = 5'd11;
                5'd20: operation_map = 5'd22;
                5'd21: operation_map = 5'd24;
                5'd24: operation_map = 5'd0;
                5'd25: operation_map = 5'd1;
                5'd26: operation_map = 5'd2;
                5'd27: operation_map = 5'd3;
                5'd28: operation_map = 5'd26;
                5'd29: operation_map = 5'd27;
                5'd30: operation_map = 5'd28;
                default: begin end
            endcase
        end
    endfunction
    // PDS: packed word selection keeps this combinational bus out of RAM inference.
    wire [5*(39+1)-1:0] operation_w;
    wire [12:0] mapping_w [0:39];
    wire [1:0] family_w [0:39];
    wire [1:0] physical_vertex_w [0:39];
    wire [39:0] wide_eligible_w;
    wire [39:0] mul_eligible_w;
    wire [39:0] add_eligible_w;
    wire [39:0] free_eligible_w;
    wire [39:0] input_eligible0_w;
    wire [39:0] input_eligible1_w;
    wire [39:0] input_eligible2_w;
    wire [3:0] wide_rank_valid_w;
    wire [3:0] add_rank_valid_w;
    wire [3:0] free_rank_valid_w;
    wire [23:0] wide_ranks_w;
    wire [23:0] add_ranks_w;
    wire [23:0] free_ranks_w;
    wire [6*(3+1)-1:0] wide_rank_w;
    wire [6*(3+1)-1:0] add_rank_w;
    wire [6*(3+1)-1:0] free_rank_w;
    wire [2:0] input_valid_w;
    wire [5:0] input_slot_w [0:2];
    wire [5:0] selected_slot_w [0:12];
    wire [12:0] selected_valid_w;
    reg prefer_free_r;
    reg [12:0] issue_valid_r;
    genvar slot;
    genvar port;
    genvar rank;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin prefer_free_r <= 1'b0; issue_valid_r <= 13'b0; end
        else if (gpu_stop_i) begin prefer_free_r <= 1'b0; issue_valid_r <= 13'b0; end
        else begin prefer_free_r <= !prefer_free_r; issue_valid_r <= selected_valid_w; end
    end
    assign issue_valid_o = issue_valid_r;
    edrv32_gpu2_tile_setup_pick u_wide_rank (
        .eligible_i(wide_eligible_w),
        .head_i(head_context_i),
        .valid_o(wide_rank_valid_w),
        .slot_o(wide_ranks_w)
    );
    edrv32_gpu2_tile_setup_pick u_add_rank (
        .eligible_i(add_eligible_w),
        .head_i(head_context_i),
        .valid_o(add_rank_valid_w),
        .slot_o(add_ranks_w)
    );
    edrv32_gpu2_tile_setup_pick u_free_rank (
        .eligible_i(free_eligible_w),
        .head_i(head_context_i),
        .valid_o(free_rank_valid_w),
        .slot_o(free_ranks_w)
    );
    wire [3:0] unused_input_valid0_w;
    wire [23:0] unused_input_ranks0_w;
    edrv32_gpu2_tile_setup_pick u_input0_rank (
        .eligible_i(input_eligible0_w),
        .head_i(head_context_i),
        .valid_o(unused_input_valid0_w),
        .slot_o(unused_input_ranks0_w)
    );
    assign input_valid_w[0] = unused_input_valid0_w[0];
    assign input_slot_w[0] = unused_input_ranks0_w[5:0];
    wire [3:0] unused_input_valid1_w;
    wire [23:0] unused_input_ranks1_w;
    edrv32_gpu2_tile_setup_pick u_input1_rank (
        .eligible_i(input_eligible1_w),
        .head_i(head_context_i),
        .valid_o(unused_input_valid1_w),
        .slot_o(unused_input_ranks1_w)
    );
    assign input_valid_w[1] = unused_input_valid1_w[0];
    assign input_slot_w[1] = unused_input_ranks1_w[5:0];
    wire [3:0] unused_input_valid2_w;
    wire [23:0] unused_input_ranks2_w;
    edrv32_gpu2_tile_setup_pick u_input2_rank (
        .eligible_i(input_eligible2_w),
        .head_i(head_context_i),
        .valid_o(unused_input_valid2_w),
        .slot_o(unused_input_ranks2_w)
    );
    assign input_valid_w[2] = unused_input_valid2_w[0];
    assign input_slot_w[2] = unused_input_ranks2_w[5:0];
    generate
        for (rank = 0; rank < 4; rank = rank+1) begin : g_rank
            assign wide_rank_w[(rank)*6 +: 6] = wide_ranks_w[rank*6 +: 6];
            assign add_rank_w[(rank)*6 +: 6] = add_ranks_w[rank*6 +: 6];
            assign free_rank_w[(rank)*6 +: 6] = free_ranks_w[rank*6 +: 6];
        end
        for (port = 0; port < 3; port = port+1) begin : g_wide
            localparam [1:0] PORT = port;
            wire available_w;
            wire [1:0] index_w;
            assign available_w = PORT != 2'd0 || !geometry_wide_i;
            assign index_w = PORT - {1'b0,geometry_wide_i};
            assign selected_valid_w[port+0] = available_w && wide_rank_valid_w[index_w];
            assign selected_slot_w[port+0] = wide_rank_w[(index_w)*6 +: 6];
        end
        for (port = 0; port < 3; port = port+1) begin : g_add
            localparam [1:0] PORT = port;
            wire available_w;
            wire [1:0] index_w;
            assign available_w = PORT != 2'd0 || !geometry_add_i;
            assign index_w = PORT - {1'b0,geometry_add_i};
            assign selected_valid_w[port+7] = available_w && add_rank_valid_w[index_w];
            assign selected_slot_w[port+7] = add_rank_w[(index_w)*6 +: 6];
        end
        for (port = 0; port < 4; port = port+1) begin : g_mul
            localparam [1:0] PORT = port;
            wire [39:0] eligible_w;
            wire [3:0] unused_valid_w;
            wire [23:0] unused_slots_w;
            for (slot = 0; slot < 40; slot = slot+1) begin : g_candidate
                localparam integer POOL = slot%4;
                assign eligible_w[slot] = POOL == port && mul_eligible_w[slot];
            end
            edrv32_gpu2_tile_setup_pick u_pick (
                .eligible_i(eligible_w),
                .head_i(head_context_i),
                .valid_o(unused_valid_w),
                .slot_o(unused_slots_w)
            );
            assign selected_valid_w[port+3] = unused_valid_w[0] &&
                (PORT != 2'd3 || !geometry_mul_i);
            assign selected_slot_w[port+3] = {unused_slots_w[5:2],PORT};
        end
        for (port = 0; port < 3; port = port+1) begin : g_narrow
            wire [1:0] free_index_w;
            if (port == 0) begin : g_first
                assign free_index_w = 2'd0;
            end else if (port == 1) begin : g_second
                assign free_index_w = {1'b0,!input_valid_w[0]};
            end else begin : g_third
                assign free_index_w = {1'b0,!input_valid_w[0]} + {1'b0,!input_valid_w[1]};
            end
            assign selected_valid_w[port+10] = prefer_free_r ?
                (free_rank_valid_w[port] || input_valid_w[port]) :
                (input_valid_w[port] || free_rank_valid_w[free_index_w]);
            assign selected_slot_w[port+10] = prefer_free_r ?
                (free_rank_valid_w[port] ? free_rank_w[(port)*6 +: 6] : input_slot_w[port]) :
                (input_valid_w[port] ? input_slot_w[port] : free_rank_w[(free_index_w)*6 +: 6]);
        end
        for (port = 0; port < 13; port = port+1) begin : g_issue
            reg [5:0] slot_r;
            reg [4:0] operation_r;
            reg [4:0] destination_r;
            wire [12:0] issue_mapping_w;
            wire unused_map_w;
            assign unused_map_w = ^issue_mapping_w[7:0];
            assign issue_mapping_w = field_map(operation_w[(selected_slot_w[port])*5 +: 5]);
            always @(posedge clk_i) begin
                slot_r <= selected_slot_w[port];
                operation_r <= operation_w[(selected_slot_w[port])*5 +: 5];
                destination_r <= issue_mapping_w[12:8];
            end
            assign issue_slot_o[port*6 +: 6] = slot_r;
            assign issue_operation_o[port*5 +: 5] = operation_r;
            assign issue_bank_o[port] = destination_r[4];
            assign issue_row_o[port*4 +: 4] = destination_r[3:0];
        end
        for (slot = 0; slot < 40; slot = slot+1) begin : g_slot
            localparam [5:0] SLOT = slot;
            localparam integer CONTEXT_VALUE = slot/4;
            localparam [3:0] CONTEXT = CONTEXT_VALUE[3:0];
            reg active_r;
            reg [28:0] issued_r;
            reg [28:0] done_r;
            reg [3:0] attribute_r;
            reg [4:0] read_operation_r;
            reg [6:3] even_calendar_r;
            reg [6:3] odd_calendar_r;
            wire activate_w;
            wire release_w;
            wire selected_w;
            wire [12:0] selected_ports_w;
            wire [28:0] ready_w;
            wire [7:0] wide_w;
            wire [7:0] mul_w;
            wire [7:0] add_w;
            wire [7:0] narrow_w;
            wire [7:0] candidate_w;
            wire [12:0] read_map_w;
            wire [4:0] complete_even_w;
            wire [4:0] complete_odd_w;
            wire [28:0] finished_w;
            wire [6:3] reservation_w;
            assign activate_w = activate_valid_i && activate_slot_i == SLOT;
            assign release_w = release_valid_i && release_slot_i == SLOT;
            assign active_o[slot] = active_r;
            assign attribute_o[slot*4 +: 4] = attribute_r;
            assign packed_o[slot] = active_r && (&done_r[28:26]);
            assign complete_even_w = complete_even_i[slot*5 +: 5];
            assign complete_odd_w = complete_odd_i[slot*5 +: 5];
            assign finished_w = (complete_valid_i[slot*2] ? 29'b1 << complete_even_w : 29'b0) |
                (complete_valid_i[slot*2+1] ? 29'b1 << complete_odd_w : 29'b0);
            for (port = 0; port < 13; port = port+1) begin : g_selected
                assign selected_ports_w[port] = selected_valid_w[port] &&
                    selected_slot_w[port] == SLOT;
            end
            assign selected_w = |selected_ports_w;
            // 0: input0
            assign ready_w[0] = active_r && record_ready_i[CONTEXT] &&
                !issued_r[0] && !even_calendar_r[5] && record_port_ready_i[0];
            // 1: input1
            assign ready_w[1] = active_r && record_ready_i[CONTEXT] &&
                !issued_r[1] && !odd_calendar_r[5] && (swapped_i[CONTEXT] ?
                    record_port_ready_i[2] : record_port_ready_i[1]);
            // 2: input2
            assign ready_w[2] = active_r && record_ready_i[CONTEXT] &&
                !issued_r[2] && !odd_calendar_r[5] && (swapped_i[CONTEXT] ?
                    record_port_ready_i[1] : record_port_ready_i[2]);
            // 3: align0
            assign ready_w[3] = active_r && record_ready_i[CONTEXT] &&
                !issued_r[3] && done_r[0] && done_r[1] && done_r[2] && !even_calendar_r[5];
            // 4: d0
            assign ready_w[4] = active_r && record_ready_i[CONTEXT] &&
                !issued_r[4] && done_r[3] && done_r[1] && !even_calendar_r[3];
            // 5: d1
            assign ready_w[5] = active_r && record_ready_i[CONTEXT] &&
                !issued_r[5] && done_r[3] && done_r[2] && !odd_calendar_r[3];
            // 6: p0
            assign ready_w[6] = active_r && record_ready_i[CONTEXT] &&
                !issued_r[6] && done_r[4];
            // 7: p1
            assign ready_w[7] = active_r && record_ready_i[CONTEXT] &&
                !issued_r[7] && done_r[5];
            // 8: p2
            assign ready_w[8] = active_r && record_ready_i[CONTEXT] &&
                !issued_r[8] && done_r[4];
            // 9: p3
            assign ready_w[9] = active_r && record_ready_i[CONTEXT] &&
                !issued_r[9] && done_r[5];
            // 10: n0
            assign ready_w[10] = active_r && record_ready_i[CONTEXT] &&
                !issued_r[10] && done_r[6] && done_r[7] && !even_calendar_r[3];
            // 11: n1
            assign ready_w[11] = active_r && record_ready_i[CONTEXT] &&
                !issued_r[11] && done_r[8] && done_r[9] && !odd_calendar_r[3];
            // 12: norm0
            assign ready_w[12] = active_r && record_ready_i[CONTEXT] &&
                !issued_r[12] && done_r[10] && !even_calendar_r[5];
            // 13: norm1
            assign ready_w[13] = active_r && record_ready_i[CONTEXT] &&
                !issued_r[13] && done_r[11] && !odd_calendar_r[5];
            // 14: scale0
            assign ready_w[14] = active_r && record_ready_i[CONTEXT] &&
                !issued_r[14] && done_r[12] && inverse_ready_i[CONTEXT];
            // 15: scale1
            assign ready_w[15] = active_r && record_ready_i[CONTEXT] &&
                !issued_r[15] && done_r[13] && inverse_ready_i[CONTEXT];
            // 16: g0
            assign ready_w[16] = active_r && record_ready_i[CONTEXT] &&
                !issued_r[16] && done_r[14] && !even_calendar_r[5];
            // 17: g1
            assign ready_w[17] = active_r && record_ready_i[CONTEXT] &&
                !issued_r[17] && done_r[15] && !odd_calendar_r[5];
            // 18: local0
            assign ready_w[18] = active_r && record_ready_i[CONTEXT] &&
                !issued_r[18] && done_r[16];
            // 19: local1
            assign ready_w[19] = active_r && record_ready_i[CONTEXT] &&
                !issued_r[19] && done_r[17];
            // 20: ln0
            assign ready_w[20] = active_r && record_ready_i[CONTEXT] &&
                !issued_r[20] && done_r[18] && !even_calendar_r[5];
            // 21: ln1
            assign ready_w[21] = active_r && record_ready_i[CONTEXT] &&
                !issued_r[21] && done_r[19] && !odd_calendar_r[5];
            // 22: sum
            assign ready_w[22] = active_r && record_ready_i[CONTEXT] &&
                !issued_r[22] && done_r[20] && done_r[21] && !even_calendar_r[3];
            // 23: sum_norm
            assign ready_w[23] = active_r && record_ready_i[CONTEXT] &&
                !issued_r[23] && done_r[22] && !odd_calendar_r[5];
            // 24: start
            assign ready_w[24] = active_r && record_ready_i[CONTEXT] &&
                !issued_r[24] && done_r[23] && done_r[3] && !even_calendar_r[3];
            // 25: start_norm
            assign ready_w[25] = active_r && record_ready_i[CONTEXT] &&
                !issued_r[25] && done_r[24] && !even_calendar_r[5];
            // 26: packS
            assign ready_w[26] = active_r && record_ready_i[CONTEXT] &&
                !issued_r[26] && done_r[25] && done_r[16] && done_r[17] && !even_calendar_r[5];
            // 27: packGX
            assign ready_w[27] = active_r && record_ready_i[CONTEXT] &&
                !issued_r[27] && done_r[25] && done_r[16] && done_r[17] && !even_calendar_r[5];
            // 28: packGY
            assign ready_w[28] = active_r && record_ready_i[CONTEXT] &&
                !issued_r[28] && done_r[25] && done_r[16] && done_r[17] && !odd_calendar_r[5];
            assign wide_w = {ready_w[25], ready_w[23], ready_w[21], ready_w[20], ready_w[17],
                ready_w[16], ready_w[13], ready_w[12]};
            assign mul_w = {ready_w[19], ready_w[18], ready_w[15], ready_w[14], ready_w[9],
                ready_w[8], ready_w[7], ready_w[6]};
            assign add_w = {1'b0, 1'b0, ready_w[24], ready_w[22], ready_w[11], ready_w[10],
                ready_w[5], ready_w[4]};
            assign narrow_w = {1'b0, ready_w[28], ready_w[27], ready_w[26], ready_w[3],
                ready_w[2], ready_w[1], ready_w[0]};
            assign family_w[slot] = (|wide_w) ? 2'd0 : (|mul_w) ? 2'd1 :
                (|add_w) ? 2'd2 : 2'd3;
            assign candidate_w = (|wide_w) ? wide_w : (|mul_w) ? mul_w :
                (|add_w) ? add_w : narrow_w;
            assign operation_w[(slot)*5 +: 5] = operation_map(family_w[slot],
                first_eight(candidate_w));
            assign mapping_w[slot] = field_map(operation_w[(slot)*5 +: 5]);
            assign physical_vertex_w[slot] = operation_w[(slot)*5 +: 5] == 5'd0 ? 2'd0 :
                operation_w[(slot)*5 +: 5] == 5'd1 ? (swapped_i[CONTEXT] ? 2'd2 : 2'd1) :
                (swapped_i[CONTEXT] ? 2'd1 : 2'd2);
            assign wide_eligible_w[slot] = (|candidate_w) && family_w[slot] == 2'd0;
            assign mul_eligible_w[slot] = (|candidate_w) && family_w[slot] == 2'd1;
            assign add_eligible_w[slot] = (|candidate_w) && family_w[slot] == 2'd2;
            assign free_eligible_w[slot] = (|candidate_w) && family_w[slot] == 2'd3 &&
                operation_w[(slot)*5 +: 5] >= 5'd3;
            assign input_eligible0_w[slot] = (|candidate_w) && family_w[slot] == 2'd3 &&
                operation_w[(slot)*5 +: 5] < 5'd3 && physical_vertex_w[slot] == 2'd0;
            assign input_eligible1_w[slot] = (|candidate_w) && family_w[slot] == 2'd3 &&
                operation_w[(slot)*5 +: 5] < 5'd3 && physical_vertex_w[slot] == 2'd1;
            assign input_eligible2_w[slot] = (|candidate_w) && family_w[slot] == 2'd3 &&
                operation_w[(slot)*5 +: 5] < 5'd3 && physical_vertex_w[slot] == 2'd2;
            assign reservation_w = family_w[slot] == 2'd1 ? 4'b1000 :
                family_w[slot] == 2'd2 ? 4'b0000 : 4'b0010;
            assign read_map_w = field_map(read_operation_r);
            assign read_even_o[slot*4 +: 4] = read_map_w[7:4];
            assign read_odd_o[slot*4 +: 4] = read_map_w[3:0];
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) begin active_r <= 1'b0; even_calendar_r <= 4'b0;
                    odd_calendar_r <= 4'b0; end
                else if (gpu_stop_i) begin active_r <= 1'b0; even_calendar_r <= 4'b0;
                    odd_calendar_r <= 4'b0; end
                else begin
                    if (cancel_context_i[CONTEXT] || release_w) active_r <= 1'b0;
                    else if (activate_w) active_r <= 1'b1;
                    even_calendar_r <= {1'b0,even_calendar_r[6:4]} |
                        (selected_w && !mapping_w[slot][12] ? reservation_w : 4'b0);
                    odd_calendar_r <= {1'b0,odd_calendar_r[6:4]} |
                        (selected_w && mapping_w[slot][12] ? reservation_w : 4'b0);
                end
            end
            always @(posedge clk_i) begin
                if (activate_w) begin
                    issued_r <= 29'b0; done_r <= 29'b0;
                    attribute_r <= activate_attribute_i;
                end else begin
                    issued_r <= issued_r | (selected_w ? 29'b1 << operation_w[(slot)*5 +: 5] :
                        29'b0);
                    done_r <= done_r | finished_w;
                end
                if (selected_w) read_operation_r <= operation_w[(slot)*5 +: 5];
            end
            wire unused_w;
            assign unused_w = ^read_map_w[12:8];
        end
    endgenerate
endmodule
