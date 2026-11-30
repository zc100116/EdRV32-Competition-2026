// File: edrv32_gpu2_geom_post.v
// Spec: gpu-v2-spec 2.3/2.5; approved A shared-arithmetic fourteen-context projection.
// Description: Independent projection, record packing and ordered write completion.
// Clock domain: clk_gpu. Stage write point is unconditionally consumed each asserted edge.
module edrv32_gpu2_geom_post (
    input wire clk_i,
    input wire rst_n_i,
    input wire start_i,
    output wire ready_o,
    input wire [4:0] count_i,
    input wire [5:0] first_slot_i,
    input wire slow_i,
    input wire extended_i,
    input wire user_plane_i,
    input wire [1:0] tex_enable_i,
    input wire [95:0] scale_i,
    input wire [95:0] offset_i,
    output reg done_o,
    output wire active_o,
    output wire source_clip_o,
    output wire stage_read_request_o,
    input wire stage_read_grant_i,
    output reg [8:0] stage_read_addr_o,
    input wire [127:0] stage_read_data_i,
    output wire stage_write_o,
    output wire [8:0] stage_write_addr_o,
    output wire [127:0] stage_write_data_o,
    output wire raw_request_o,
    input wire raw_grant_i,
    input wire raw_capture_i,
    output wire raw_return_ready_o,
    output wire [5:0] raw_slot_o,
    output wire [2:0] raw_field_o,
    input wire [127:0] raw_data_i,
    input wire [127:0] raw_cache_data_i,
    input wire [127:0] raw_clip_data_i,
    input wire [7:0] raw_cache_mask_i,
    input wire [7:0] raw_source_clip_i,
    output wire math_valid_o,
    input wire math_ready_i,
    output wire [4:0] math_op_o,
    output wire [127:0] math_a_o,
    output wire [127:0] math_b_o,
    output wire [127:0] math_c_o,
    output wire [13:0] math_tag_o,
    output wire rcp_request_valid_o,
    input wire rcp_request_ready_i,
    output wire [31:0] rcp_request_data_o,
    output wire [13:0] rcp_request_tag_o,
    input wire vec_valid_i,
    input wire [127:0] vec_data_i,
    input wire [13:0] vec_tag_i,
    input wire rcp_valid_i,
    input wire [31:0] rcp_data_i,
    input wire [13:0] rcp_tag_i,
    input wire [31:0] next_address_i,
    output wire record_valid_o,
    input wire record_ready_i,
    output wire [31:0] record_address_o,
    output wire [255:0] record_data_o,
    output wire record_last_o,
    input wire record_done_i,
    output wire metadata_valid_o,
    input wire metadata_ready_i,
    output wire [5:0] metadata_slot_o,
    output reg [127:0] metadata_data_o,
    output wire committed_o,
    output wire allocated_o
);
    localparam P_WAIT = 4'd0;
    localparam P_SCREEN = 4'd1;
    localparam P_TEX0 = 4'd2;
    localparam P_TEX1 = 4'd3;
    localparam P_READ_WAIT = 4'd4;
    localparam P_COLOR = 4'd5;
    localparam P_FOG = 4'd6;
    localparam P_BACK = 4'd7;
    localparam P_WRITE = 4'd8;
    localparam S_WAIT = 3'd0;
    localparam S_LOW = 3'd1;
    localparam S_HIGH = 3'd2;
    localparam S_READ_WAIT = 3'd3;
    localparam S_SEND = 3'd4;
    localparam S_B = 3'd5;
    localparam S_META = 3'd6;
    localparam R_MATH = 2'd1;
    localparam R_PACK = 2'd2;
    localparam R_STREAM = 2'd3;
    reg active_r;
    reg [4:0] count_r;
    reg [5:0] first_slot_r;
    reg [5:0] pack_slot_r;
    reg [5:0] stream_slot_r;
    reg slow_r;
    reg extended_r;
    reg [1:0] tex_enable_r;
    reg [3:0] selected_context_next_w;
    reg [3:0] selected_context_r;
    reg [3:0] selected_phase_r;
    // Same-edge phase classes: memory, user, coefficient, wait, tex1, tex0, divide.
    // Control uses these FF rather than decoding phase after descriptor muxes.
    (* keep = "true", syn_preserve = 1 *) reg [6:0] selected_actions_r;
    (* keep = "true", syn_preserve = 1 *) reg [5:0] raw_actions_r;
    wire [5:0] raw_actions_w;
    wire [3:0] prepare_actions_w;
    reg [5:0] selected_slot_r;
    reg selected_valid_r;
    reg selected_rcp_r;
    wire selection_done_w;
    wire [18:0] next_cursor_w;
    reg selected_valid_next_w;
    wire selected_rcp_next_w;
    wire [13:0] native_ready_w;
    wire [13:0] rcp_ready_w;
    wire [13:0] ready_contexts_w;
    wire [265:0] contexts_w;
    reg [18:0] packing_w;
    reg [18:0] streaming_w;
    reg operand_valid_r;
    reg [2:0] operand_phase_r;
    reg [3:0] operand_context_r;
    reg [127:0] operand_a_r;
    reg [127:0] operand_b_r;
    wire operand_space_w;
    reg rcp_operand_valid_r;
    reg [31:0] rcp_operand_data_r;
    reg [3:0] rcp_operand_context_r;
    wire rcp_space_w;
    wire candidate_w;
    wire candidate_memory_w;
    wire candidate_raw_w;
    wire candidate_user_w;
    wire raw_operand_w;
    wire raw_pack_w;
    wire raw_fire_w;
    reg raw_pending_r;
    reg [9:0] raw_descriptor_r;
    wire [9:0] raw_request_descriptor_w;
    wire [9:0] raw_current_descriptor_w;
    wire [9:0] raw_response_descriptor_w;
    wire raw_operand_request_w;
    wire raw_pack_request_w;
    wire raw_current_request_w;
    reg [3:0] raw_pack_state_w;
    wire [3:0] raw_context_w;
    wire [3:0] raw_phase_w;
    wire raw_rcp_w;
    wire raw_user_w;
    wire prepare_w;
    wire prepare_rcp_w;
    wire [3:0] prepare_context_w;
    (* keep = "true" *) wire operand_a_stage_w;
    wire operand_a_raw_w;
    (* keep = "true" *) wire [127:0] operand_a_input_w;
    reg memory_operand_r;
    wire [31:0] reciprocal_w;
    wire [31:0] pack_reciprocal_w;
    reg [31:0] pack_reciprocal_r;
    reg user_classify_valid_r;
    reg [31:0] user_distance_r;
    reg [3:0] user_context_r;
    reg [1:0] read_kind_w;
    reg [3:0] read_context_w;
    reg [2:0] read_field_w;
    wire read_fire_w;
    reg read_pending_r;
    reg [1:0] read_kind_r;
    reg [3:0] read_context_r;
    reg [2:0] read_field_r;
    wire commit_vector_w;
    wire [2:0] commit_phase_w;
    wire [3:0] commit_context_w;
    wire vector_write_w;
    wire [2:0] vector_field_w;
    wire [127:0] vector_result_w;
    wire [31:0] screen_x_w;
    wire [31:0] screen_y_w;
    wire screen_valid_w;
    reg screen_convert_valid_r;
    wire unused_q4_y_valid_w;
    reg [3:0] pack_state_r;
    reg [4:0] pack_context_r;
    reg [2:0] pack_row_r;
    reg [95:0] pack_screen_r;
    reg [95:0] pack_tex0_r;
    reg [95:0] pack_tex1_r;
    reg [127:0] pack_color_r;
    reg [31:0] pack_fog_r;
    reg [127:0] pack_back_r;
    reg [127:0] pack_data_w;
    wire pack_write_w;
    wire pack_finished_w;
    wire pack_stage_read_w;
    reg [2:0] stream_state_r;
    reg [4:0] stream_context_r;
    reg [2:0] stream_row_r;
    reg [31:0] record_address_r;
    reg [63:0] record_xy_r;
    reg [127:0] low_r;
    reg [255:0] beat_r;
    wire stream_read_w;
    wire meta_fire_w;
    wire [13:0] ready_prefix_w;
    wire [13:0] selected_onehot_w;
    genvar operand_region;
    assign operand_a_stage_w = read_pending_r && read_kind_r == R_MATH;
    assign operand_a_raw_w = prepare_w && !(read_fire_w && read_kind_w == R_MATH)
        && !operand_a_stage_w;
    generate
        for (operand_region = 0; operand_region < 8;
            operand_region = operand_region + 1) begin : g_operand_input
            (* keep = "true" *) wire [1:0] select_w;
            reg [15:0] data_w;
            assign select_w[1] = operand_a_stage_w || raw_source_clip_i[operand_region];
            assign select_w[0] = operand_a_stage_w
                || (!raw_source_clip_i[operand_region] && raw_cache_mask_i[operand_region]);
            // Select all three sources at the existing operand capture edge;
            // do not put a stage-read mux after the already-selected raw input.
            always @(*) begin
                data_w = 16'b0;
                case (select_w)
                    2'd0: data_w = 16'b0;
                    2'd1: data_w = raw_cache_data_i[operand_region*16 +: 16];
                    2'd2: data_w = raw_clip_data_i[operand_region*16 +: 16];
                    2'd3: data_w = stage_read_data_i[operand_region*16 +: 16];
                    default: data_w = 16'b0;
                endcase
            end
            assign operand_a_input_w[operand_region*16 +: 16] = data_w;
        end
    endgenerate
    assign ready_prefix_w = {ready_contexts_w[12:0], 1'b0};
    genvar context_select;
    genvar cursor_bit;
    generate
        for (context_select = 0; context_select < 14;
            context_select = context_select + 1) begin : g_selected
            assign selected_onehot_w[context_select] = ready_contexts_w[context_select]
                && !(|ready_prefix_w[context_select:0]);
        end
        for (cursor_bit = 0; cursor_bit < 19; cursor_bit = cursor_bit + 1) begin : g_cursor
            wire [13:0] choices_w;
            for (context_select = 0; context_select < 14;
                context_select = context_select + 1) begin : g_choice
                assign choices_w[context_select] = selected_onehot_w[context_select]
                    && contexts_w[context_select*19+cursor_bit];
            end
            assign next_cursor_w[cursor_bit] = |choices_w;
        end
    endgenerate
    always @(*) begin
        packing_w = contexts_w[0 +: 19];
        case (pack_context_r[3:0])
            4'd0: packing_w = contexts_w[0 +: 19];
            4'd1: packing_w = contexts_w[19 +: 19];
            4'd2: packing_w = contexts_w[38 +: 19];
            4'd3: packing_w = contexts_w[57 +: 19];
            4'd4: packing_w = contexts_w[76 +: 19];
            4'd5: packing_w = contexts_w[95 +: 19];
            4'd6: packing_w = contexts_w[114 +: 19];
            4'd7: packing_w = contexts_w[133 +: 19];
            4'd8: packing_w = contexts_w[152 +: 19];
            4'd9: packing_w = contexts_w[171 +: 19];
            4'd10: packing_w = contexts_w[190 +: 19];
            4'd11: packing_w = contexts_w[209 +: 19];
            4'd12: packing_w = contexts_w[228 +: 19];
            4'd13: packing_w = contexts_w[247 +: 19];
            default: packing_w = contexts_w[0 +: 19];
        endcase
    end
    always @(*) begin
        streaming_w = contexts_w[0 +: 19];
        case (stream_context_r[3:0])
            4'd0: streaming_w = contexts_w[0 +: 19];
            4'd1: streaming_w = contexts_w[19 +: 19];
            4'd2: streaming_w = contexts_w[38 +: 19];
            4'd3: streaming_w = contexts_w[57 +: 19];
            4'd4: streaming_w = contexts_w[76 +: 19];
            4'd5: streaming_w = contexts_w[95 +: 19];
            4'd6: streaming_w = contexts_w[114 +: 19];
            4'd7: streaming_w = contexts_w[133 +: 19];
            4'd8: streaming_w = contexts_w[152 +: 19];
            4'd9: streaming_w = contexts_w[171 +: 19];
            4'd10: streaming_w = contexts_w[190 +: 19];
            4'd11: streaming_w = contexts_w[209 +: 19];
            4'd12: streaming_w = contexts_w[228 +: 19];
            4'd13: streaming_w = contexts_w[247 +: 19];
            default: streaming_w = contexts_w[0 +: 19];
        endcase
    end
    assign ready_o = !active_r;
    assign active_o = active_r;
    assign source_clip_o = slow_r;
    assign operand_space_w = !operand_valid_r || math_ready_i;
    assign rcp_space_w = !rcp_operand_valid_r || rcp_request_ready_i;
    assign ready_contexts_w = |rcp_ready_w ? rcp_ready_w : native_ready_w;
    assign selected_rcp_next_w = |rcp_ready_w;
    wire [6:0] ready_pairs_w;
    assign ready_pairs_w[0] = |ready_contexts_w[0 +: 2];
    assign ready_pairs_w[1] = |ready_contexts_w[2 +: 2];
    assign ready_pairs_w[2] = |ready_contexts_w[4 +: 2];
    assign ready_pairs_w[3] = |ready_contexts_w[6 +: 2];
    assign ready_pairs_w[4] = |ready_contexts_w[8 +: 2];
    assign ready_pairs_w[5] = |ready_contexts_w[10 +: 2];
    assign ready_pairs_w[6] = |ready_contexts_w[12 +: 2];
    always @(*) begin
        selected_context_next_w = 4'd0;
        selected_valid_next_w = |ready_pairs_w;
        if (ready_pairs_w[0])
            selected_context_next_w = ready_contexts_w[0] ? 4'd0 : 4'd1;
        else if (ready_pairs_w[1])
            selected_context_next_w = ready_contexts_w[2] ? 4'd2 : 4'd3;
        else if (ready_pairs_w[2])
            selected_context_next_w = ready_contexts_w[4] ? 4'd4 : 4'd5;
        else if (ready_pairs_w[3])
            selected_context_next_w = ready_contexts_w[6] ? 4'd6 : 4'd7;
        else if (ready_pairs_w[4])
            selected_context_next_w = ready_contexts_w[8] ? 4'd8 : 4'd9;
        else if (ready_pairs_w[5])
            selected_context_next_w = ready_contexts_w[10] ? 4'd10 : 4'd11;
        else if (ready_pairs_w[6])
            selected_context_next_w = ready_contexts_w[12] ? 4'd12 : 4'd13;
    end
    // Readiness masks already contain every phase/queue/port condition.
    // Do not repeat that decode after the context mux on the operand path.
    assign candidate_w = selected_valid_r;
    assign selection_done_w = (raw_capture_i && raw_operand_request_w)
        || (!raw_pending_r && raw_fire_w && raw_operand_w)
        || (read_fire_w && read_kind_w == R_MATH);
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) selected_valid_r <= 1'b0;
        else if (start_i && ready_o) selected_valid_r <= 1'b0;
        else if (!selected_valid_r || selection_done_w)
            selected_valid_r <= selected_valid_next_w;
    end
    always @(posedge clk_i) begin
        if (!selected_valid_r || selection_done_w) begin
            selected_context_r <= selected_context_next_w;
            selected_phase_r <= next_cursor_w[3:0];
            selected_actions_r <= {next_cursor_w[3:0] == 4,
                next_cursor_w[3:0] == 9, next_cursor_w[3:0] >= 3,
                next_cursor_w[3:0] <= 1 || next_cursor_w[3:0] == 4,
                next_cursor_w[3:0] == 6, next_cursor_w[3:0] == 5,
                next_cursor_w[3:0] == 3};
            selected_slot_r <= first_slot_r + {2'b0, selected_context_next_w};
            selected_rcp_r <= selected_rcp_next_w;
        end
    end
    assign candidate_user_w = candidate_w && !selected_rcp_r && selected_actions_r[5];
    assign candidate_memory_w = candidate_w && !selected_rcp_r && selected_actions_r[6]
        && !operand_valid_r && !memory_operand_r
        && (!raw_pending_r || !raw_descriptor_r[9] || raw_descriptor_r[8]
            || raw_descriptor_r[7:4] == 9);
    assign candidate_raw_w = candidate_w && (selected_rcp_r || !selected_actions_r[6]);
    assign raw_operand_request_w = candidate_raw_w;
    assign raw_current_request_w = raw_operand_request_w || (active_r
        && (pack_state_r == P_COLOR || pack_state_r == P_FOG || pack_state_r == P_BACK));
    always @(*) begin
        raw_pack_state_w = pack_state_r;
        if (raw_pending_r && !raw_descriptor_r[9] && raw_fire_w) begin
            case (raw_descriptor_r[7:4])
                P_COLOR: raw_pack_state_w = P_FOG;
                P_FOG: raw_pack_state_w = extended_r ? P_BACK : P_WRITE;
                P_BACK: raw_pack_state_w = P_WRITE;
                default: raw_pack_state_w = pack_state_r;
            endcase
        end
    end
    assign raw_pack_request_w = active_r && !raw_operand_request_w
        && (raw_pack_state_w == P_COLOR || raw_pack_state_w == P_FOG || raw_pack_state_w == P_BACK)
        && !(raw_pending_r && !raw_descriptor_r[9] && !raw_fire_w);
    assign raw_request_o = raw_operand_request_w || raw_pack_request_w;
    assign raw_slot_o = raw_operand_request_w ? selected_slot_r : pack_slot_r;
    assign raw_field_o = raw_operand_request_w
        ? (selected_rcp_r ? 3'd0 : candidate_user_w ? 3'd6 : selected_actions_r[1] ? 3'd3
            : selected_actions_r[2] ? 3'd4 : 3'd0)
        : raw_pack_state_w == P_COLOR ? 3'd1 : raw_pack_state_w == P_FOG ? 3'd5 : 3'd2;
    assign raw_request_descriptor_w = raw_operand_request_w
        ? {1'b1, selected_rcp_r, selected_phase_r, selected_context_r}
        : {2'b0, raw_pack_state_w, pack_context_r[3:0]};
    assign raw_current_descriptor_w = raw_operand_request_w
        ? {1'b1, selected_rcp_r, selected_phase_r, selected_context_r}
        : {2'b0, pack_state_r, pack_context_r[3:0]};
    assign raw_response_descriptor_w = raw_pending_r ? raw_descriptor_r : raw_current_descriptor_w;
    assign raw_operand_w = raw_response_descriptor_w[9];
    assign raw_pack_w = !raw_operand_w;
    assign raw_context_w = raw_response_descriptor_w[3:0];
    assign raw_phase_w = raw_response_descriptor_w[7:4];
    assign raw_rcp_w = raw_response_descriptor_w[8];
    assign raw_actions_w = raw_pending_r ? raw_actions_r : selected_actions_r[5:0];
    assign raw_user_w = raw_operand_w && !raw_rcp_w && raw_actions_w[5];
    assign raw_return_ready_o = (raw_pending_r || (slow_r && raw_current_request_w))
        && (!raw_operand_w || raw_user_w || (raw_rcp_w ? rcp_space_w
            : operand_space_w && !memory_operand_r));
    assign raw_fire_w = raw_grant_i && raw_return_ready_o;
    // The signed-zero classification follows RAM capture, rather than extending
    // the cache/clip RAM exit through a 31-bit reduction into fourteen contexts.
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) user_classify_valid_r <= 1'b0;
        else if (start_i && ready_o) user_classify_valid_r <= 1'b0;
        else user_classify_valid_r <= raw_fire_w && raw_user_w;
    end
    always @(posedge clk_i) begin
        if (raw_fire_w && raw_user_w) begin
            user_distance_r <= raw_data_i[31:0];
            user_context_r <= raw_context_w;
        end
    end
    // One accepted read descriptor accompanies the native RAM output. Consume
    // its old payload and accept its successor on the same edge.
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) raw_pending_r <= 1'b0;
        else begin
            if (raw_fire_w) raw_pending_r <= 1'b0;
            if (raw_capture_i) raw_pending_r <= 1'b1;
        end
    end
    always @(posedge clk_i) begin
        if (raw_capture_i) begin
            raw_descriptor_r <= raw_request_descriptor_w;
            raw_actions_r <= selected_actions_r[5:0];
        end
    end
    assign read_fire_w = stage_read_request_o && stage_read_grant_i;
    assign prepare_rcp_w = raw_fire_w && raw_operand_w && raw_rcp_w;
    assign prepare_w = (raw_fire_w && raw_operand_w && !raw_user_w && !raw_rcp_w)
        || (read_fire_w && read_kind_w == R_MATH);
    assign prepare_context_w = read_fire_w && read_kind_w == R_MATH
        ? selected_context_r : raw_context_w;
    // A stage read always prepares projection phase4, independently of raw work.
    assign prepare_actions_w = read_fire_w && read_kind_w == R_MATH
        ? 4'b1000 : raw_actions_w[3:0];
    assign math_valid_o = operand_valid_r;
    assign math_op_o = operand_phase_r <= 3'd1 ? 5'd2 : operand_phase_r == 3'd2 ? 5'd10
        : operand_phase_r == 3'd4 ? 5'd4 : 5'd3;
    assign math_a_o = operand_phase_r <= 3'd1 ? {4{operand_a_r[127:96]}} : operand_a_r;
    reg [127:0] operand_b_w;
    always @(*) begin
        operand_b_w = operand_b_r;
        case (operand_phase_r)
            3'd0: operand_b_w = {operand_a_r[63:32] ^ 32'h80000000,
                operand_a_r[63:32], operand_a_r[31:0] ^ 32'h80000000, operand_a_r[31:0]};
            3'd1: operand_b_w = {64'b0, operand_a_r[95:64] ^ 32'h80000000,
                operand_a_r[95:64]};
            3'd2: operand_b_w = {4{operand_a_r[127:96]}};
            default: operand_b_w = operand_b_r;
        endcase
    end
    assign math_b_o = operand_b_w;
    assign math_c_o = operand_phase_r == 3'd4 ? {32'b0, offset_i} : 128'b0;
    assign math_tag_o = {7'b0, operand_phase_r, operand_context_r};
    assign rcp_request_valid_o = rcp_operand_valid_r;
    assign rcp_request_data_o = rcp_operand_data_r;
    assign rcp_request_tag_o = {7'b0, 3'd2, rcp_operand_context_r};
    genvar half;
    // Packing already spans stage/attribute reads after selecting its context;
    // capture this coefficient there, before the shared stage-write muxes.
    always @(posedge clk_i) begin
        pack_reciprocal_r <= pack_reciprocal_w;
    end
    generate
        for (half = 0; half < 2; half = half + 1) begin : g_reciprocal
            // Separate native/pack readers remove the return-ready/address mux.
            // Each preserved address copy terminates at eight physical LUTRAMs.
            (* keep = "true", syn_preserve = 1 *) reg [3:0] operand_address_r;
            (* keep = "true", syn_preserve = 1 *) reg [3:0] pack_address_r;
            always @(posedge clk_i) begin
                if (start_i && ready_o) begin
                    operand_address_r <= 4'd0;
                    pack_address_r <= 4'd0;
                end else begin
                    if (raw_capture_i) operand_address_r <= raw_request_descriptor_w[3:0];
                    if (pack_finished_w) pack_address_r <= pack_context_r[3:0] + 4'd1;
                end
            end
            edrv32_ram_gpu2_sfu_word16 u_word (
                .clk_i(clk_i),
                .wr_en_i(rcp_valid_i),
                .wr_addr_i({1'b0, rcp_tag_i[3:0]}),
                .wr_data_i(rcp_data_i[half*16 +: 16]),
                .rd_addr_i({1'b0, operand_address_r}),
                .rd_data_o(reciprocal_w[half*16 +: 16])
            );
            edrv32_ram_gpu2_sfu_word16 u_pack_word (
                .clk_i(clk_i),
                .wr_en_i(rcp_valid_i),
                .wr_addr_i({1'b0, rcp_tag_i[3:0]}),
                .wr_data_i(rcp_data_i[half*16 +: 16]),
                .rd_addr_i({1'b0, pack_address_r}),
                .rd_data_o(pack_reciprocal_w[half*16 +: 16])
            );
        end
    endgenerate
    assign commit_vector_w = vec_valid_i;
    assign commit_context_w = vec_tag_i[3:0];
    assign commit_phase_w = vec_tag_i[6:4];
    assign vector_write_w = commit_vector_w && commit_phase_w >= 3'd3;
    assign vector_field_w = commit_phase_w - 3'd3;
    assign vector_result_w = vec_data_i;
    edrv32_gpu2_geom_q4 u_screen_x (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .req_valid_i(screen_convert_valid_r),
        .req_data_i(pack_screen_r[31:0]),
        .resp_valid_o(screen_valid_w),
        .resp_data_o(screen_x_w)
    );
    edrv32_gpu2_geom_q4 u_screen_y (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .req_valid_i(screen_convert_valid_r),
        .req_data_i(pack_screen_r[63:32]),
        .resp_valid_o(unused_q4_y_valid_w),
        .resp_data_o(screen_y_w)
    );
    assign pack_stage_read_w = pack_state_r == P_SCREEN || pack_state_r == P_TEX0
        || pack_state_r == P_TEX1;
    assign stream_read_w = stream_state_r == S_LOW || stream_state_r == S_HIGH;
    assign stage_read_request_o = active_r && (stream_read_w || candidate_memory_w
        || pack_stage_read_w);
    always @(*) begin
        read_kind_w = R_MATH;
        read_context_w = selected_context_r;
        read_field_w = 3'd0;
        stage_read_addr_o = 9'h190 + {2'b0, selected_context_r, 3'b0};
        if (pack_stage_read_w) begin
            read_kind_w = R_PACK;
            read_context_w = pack_context_r[3:0];
            read_field_w = pack_state_r == P_SCREEN ? 3'd1
                : pack_state_r == P_TEX0 ? 3'd2 : 3'd3;
            stage_read_addr_o = 9'h190 + {2'b0, pack_context_r[3:0], read_field_w};
        end
        if (stream_read_w) begin
            read_kind_w = R_STREAM;
            read_context_w = stream_context_r[3:0];
            read_field_w = stream_row_r + {2'b0, stream_state_r == S_HIGH};
            stage_read_addr_o = 9'h190 + {2'b0, stream_context_r[3:0], read_field_w};
        end
        if (candidate_memory_w) begin
            read_kind_w = R_MATH;
            read_context_w = selected_context_r;
            read_field_w = 3'd0;
            stage_read_addr_o = 9'h190 + {2'b0, selected_context_r, 3'b0};
        end
    end
    assign pack_write_w = active_r && pack_state_r == P_WRITE && !vector_write_w;
    assign pack_finished_w = active_r && pack_context_r < count_r
        && ((pack_state_r == P_WAIT && packing_w[3:0] == 4'd7 && !packing_w[5]
                && !packing_w[6])
            || (pack_write_w && pack_row_r == (extended_r ? 3'd5 : 3'd3)));
    always @(*) begin
        pack_data_w = 128'b0;
        case (pack_row_r)
            3'd0: pack_data_w = {pack_reciprocal_r, pack_screen_r};
            3'd1: pack_data_w = {pack_tex1_r[31:0], pack_tex0_r};
            3'd2: pack_data_w = {pack_color_r[63:0], pack_tex1_r[95:32]};
            3'd3: pack_data_w = {32'b0, pack_fog_r, pack_color_r[127:64]};
            3'd4: pack_data_w = pack_back_r;
            default: pack_data_w = 128'b0;
        endcase
    end
    assign stage_write_o = vector_write_w || pack_write_w;
    assign stage_write_addr_o = vector_write_w
        ? 9'h190 + {2'b0, commit_context_w, vector_field_w}
        : 9'h190 + {2'b0, pack_context_r[3:0], pack_row_r};
    assign stage_write_data_o = vector_write_w ? vector_result_w : pack_data_w;
    assign record_valid_o = active_r && stream_state_r == S_SEND;
    assign record_address_o = record_address_r;
    assign record_data_o = beat_r;
    assign record_last_o = stream_row_r == (extended_r ? 3'd4 : 3'd2);
    assign metadata_valid_o = active_r && stream_state_r == S_META;
    assign metadata_slot_o = stream_slot_r;
    assign meta_fire_w = metadata_valid_o && metadata_ready_i;
    assign committed_o = meta_fire_w;
    assign allocated_o = meta_fire_w && streaming_w[6];
    always @(*) begin
        metadata_data_o = 128'b0;
        metadata_data_o[31:0] = streaming_w[6] ? record_address_r : 32'b0;
        metadata_data_o[95:32] = streaming_w[6] ? record_xy_r : 64'b0;
        metadata_data_o[96] = streaming_w[6];
        metadata_data_o[102:97] = streaming_w[18:13];
        metadata_data_o[104] = 1'b1;
    end
    genvar context_idx;
    generate
        for (context_idx = 0; context_idx < 14; context_idx = context_idx + 1) begin : g_context
            localparam [3:0] INDEX = context_idx;
            reg [3:0] phase_r;
            reg waiting_r;
            reg packed_r;
            reg needed_r;
            reg [3:0] outcode_r;
            reg positive_w_r;
            reg user_good_r;
            reg rcp_done_r;
            reg div_ready_r;
            wire reciprocal_return_w;
            wire inside_w;
            wire z_inside_w;
            assign z_inside_w = (!vec_data_i[31] || vec_data_i[30:0] == 0)
                && (!vec_data_i[63] || vec_data_i[62:32] == 0);
            assign inside_w = outcode_r[3:0] == 0 && z_inside_w && positive_w_r && user_good_r;
            assign reciprocal_return_w = rcp_valid_i && rcp_tag_i[3:0] == INDEX;
            assign contexts_w[context_idx*19 +: 19] = {
                2'b0, outcode_r, 6'b0, needed_r, packed_r, waiting_r, phase_r};
            reg native_eligible_r;
            reg rcp_eligible_r;
            assign rcp_ready_w[context_idx] = active_r && rcp_eligible_r && !rcp_operand_valid_r
                && !(selected_valid_r && selected_context_r == INDEX)
                && !(raw_pending_r && raw_descriptor_r[9] && raw_descriptor_r[3:0] == INDEX);
            assign native_ready_w[context_idx] = active_r && native_eligible_r
                && !(selected_valid_r && selected_context_r == INDEX)
                && !(raw_pending_r && raw_descriptor_r[9] && raw_descriptor_r[3:0] == INDEX);
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) begin
                    native_eligible_r <= 1'b0;
                    rcp_eligible_r <= 1'b0;
                end else if (start_i && ready_o) begin
                    native_eligible_r <= !slow_i && {1'b0, INDEX} < count_i;
                    rcp_eligible_r <= {1'b0, INDEX} < count_i;
                end else begin
                    if (raw_capture_i && raw_operand_request_w && selected_context_r == INDEX) begin
                        if (selected_rcp_r) rcp_eligible_r <= 1'b0;
                        else native_eligible_r <= 1'b0;
                    end
                    if (prepare_rcp_w && raw_context_w == INDEX)
                        rcp_eligible_r <= 1'b0;
                    if (user_classify_valid_r && user_context_r == INDEX)
                        native_eligible_r <= 1'b1;
                    if (prepare_w && prepare_context_w == INDEX) begin
                        native_eligible_r <= (prepare_actions_w[0]
                                && (|tex_enable_r || div_ready_r))
                            || (prepare_actions_w[1] && (tex_enable_r[1] || div_ready_r))
                            || (prepare_actions_w[2] && div_ready_r);
                    end
                    if (reciprocal_return_w && phase_r == 2)
                        native_eligible_r <= needed_r;
                    if (commit_vector_w && commit_context_w == INDEX) begin
                        if (commit_phase_w == 0) native_eligible_r <= 1'b1;
                        if (commit_phase_w == 1)
                            native_eligible_r <= inside_w && (rcp_done_r || reciprocal_return_w);
                        if (commit_phase_w == 3 && (phase_r == 4
                            || (prepare_w && prepare_context_w == INDEX
                                && (prepare_actions_w[2]
                                    || (prepare_actions_w[1] && !tex_enable_r[1])
                                    || (prepare_actions_w[0] && tex_enable_r == 0)))))
                            native_eligible_r <= 1'b1;
                        if (commit_phase_w == 4) native_eligible_r <= 1'b0;
                    end
                end
            end
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) begin
                    phase_r <= 4'd8;
                    waiting_r <= 1'b0;
                    packed_r <= 1'b0;
                    rcp_done_r <= 1'b0;
                    div_ready_r <= 1'b0;
                end else begin
                    if (start_i && ready_o) begin
                        phase_r <= {1'b0, INDEX} >= count_i ? 4'd8
                            : slow_i ? 4'd2 : user_plane_i ? 4'd9 : 4'd0;
                        waiting_r <= 1'b0;
                        packed_r <= 1'b0;
                        rcp_done_r <= 1'b0;
                        div_ready_r <= 1'b0;
                    end else begin
                        if (raw_fire_w && raw_user_w && raw_context_w == INDEX)
                            phase_r <= 4'd0;
                        if (prepare_w && prepare_context_w == INDEX) begin
                            waiting_r <= prepare_actions_w[3];
                            if (prepare_actions_w[0]) phase_r <= tex_enable_r[0] ? 4'd5
                                : tex_enable_r[1] ? 4'd6 : 4'd4;
                            if (prepare_actions_w[1]) phase_r <= tex_enable_r[1] ? 4'd6 : 4'd4;
                            if (prepare_actions_w[2]) phase_r <= 4'd4;
                        end
                        if (reciprocal_return_w) begin
                            rcp_done_r <= 1'b1;
                            if (phase_r == 2) begin
                                phase_r <= needed_r ? 4'd3 : 4'd7;
                                waiting_r <= 1'b0;
                            end
                        end
                        if (commit_vector_w && commit_context_w == INDEX) begin
                            if (commit_phase_w <= 1 || commit_phase_w == 4) waiting_r <= 1'b0;
                            if (commit_phase_w == 3) div_ready_r <= 1'b1;
                            if (commit_phase_w == 0) phase_r <= 4'd1;
                            else if (commit_phase_w == 1)
                                phase_r <= rcp_done_r || reciprocal_return_w
                                    ? (inside_w ? 4'd3 : 4'd7) : 4'd2;
                            else if (commit_phase_w == 4) phase_r <= 4'd7;
                        end
                        if (pack_finished_w && pack_context_r[3:0] == INDEX) packed_r <= 1'b1;
                    end
                end
            end
            always @(posedge clk_i) begin
                if (start_i && ready_o && slow_i && INDEX == 0) begin
                    outcode_r <= 4'b0;
                    needed_r <= 1'b1;
                end
                if (start_i && ready_o) begin
                    outcode_r <= 4'b0;
                    user_good_r <= !user_plane_i;
                end
                if (user_classify_valid_r && user_context_r == INDEX)
                    user_good_r <= !user_distance_r[31] || user_distance_r[30:0] == 0;
                if (operand_valid_r && math_ready_i && operand_phase_r == 0
                    && operand_context_r == INDEX)
                    positive_w_r <= !operand_a_r[127] && operand_a_r[126:96] != 0;
                if (commit_vector_w && commit_context_w == INDEX) begin
                    if (commit_phase_w == 0) outcode_r[3:0] <= {
                        vec_data_i[127] && vec_data_i[126:96] != 0,
                        vec_data_i[95] && vec_data_i[94:64] != 0,
                        vec_data_i[63] && vec_data_i[62:32] != 0,
                        vec_data_i[31] && vec_data_i[30:0] != 0};
                    if (commit_phase_w == 1) begin
                        // Z is consumed directly here; its outcode was only
                        // copied to unused metadata[102:101], never to DDR.
                        needed_r <= outcode_r[3:0] == 0 && z_inside_w
                            && positive_w_r && user_good_r;
                    end
                end
            end
        end
    endgenerate
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            active_r <= 1'b0;
            operand_valid_r <= 1'b0;
            rcp_operand_valid_r <= 1'b0;
            memory_operand_r <= 1'b0;
            read_pending_r <= 1'b0;
            screen_convert_valid_r <= 1'b0;
            done_o <= 1'b0;
            pack_context_r <= 5'd0;
            stream_context_r <= 5'd0;
            pack_state_r <= P_WAIT;
            stream_state_r <= S_WAIT;
        end else begin
            screen_convert_valid_r <= read_pending_r && read_kind_r == R_PACK
                && read_field_r == 3'd1;
            if (operand_valid_r && math_ready_i) operand_valid_r <= 1'b0;
            if (rcp_operand_valid_r && rcp_request_ready_i) rcp_operand_valid_r <= 1'b0;
            if (raw_fire_w && raw_operand_w && !raw_user_w) begin
                if (raw_rcp_w) rcp_operand_valid_r <= 1'b1;
                else operand_valid_r <= 1'b1;
            end
            if (read_fire_w && read_kind_w == R_MATH) memory_operand_r <= 1'b1;
            if (read_pending_r && read_kind_r == R_MATH) begin
                operand_valid_r <= 1'b1;
                memory_operand_r <= 1'b0;
            end
            if (start_i && ready_o) begin
                active_r <= count_i != 0;
                count_r <= count_i;
                first_slot_r <= first_slot_i;
                pack_slot_r <= first_slot_i;
                stream_slot_r <= first_slot_i;
                slow_r <= slow_i;
                extended_r <= extended_i;
                tex_enable_r <= tex_enable_i;
                pack_context_r <= 5'd0;
                stream_context_r <= 5'd0;
                pack_state_r <= P_WAIT;
                stream_state_r <= S_WAIT;
            end
            if (meta_fire_w) stream_slot_r <= stream_slot_r + 6'd1;
            if (pack_finished_w) begin
                pack_slot_r <= pack_slot_r + 6'd1;
                pack_context_r <= pack_context_r + 5'd1;
                pack_state_r <= P_WAIT;
            end
            case (pack_state_r)
                P_WAIT: if (active_r && pack_context_r < count_r
                    && packing_w[3:0] == 7 && !packing_w[5] && packing_w[6])
                    pack_state_r <= P_SCREEN;
                P_SCREEN: if (read_fire_w && read_kind_w == R_PACK) pack_state_r <= P_TEX0;
                P_TEX0: if (read_fire_w && read_kind_w == R_PACK) pack_state_r <= P_TEX1;
                P_TEX1: if (read_fire_w && read_kind_w == R_PACK) pack_state_r <= P_READ_WAIT;
                P_READ_WAIT: if (read_pending_r && read_kind_r == R_PACK && read_field_r == 3)
                    pack_state_r <= P_COLOR;
                P_COLOR: if (raw_fire_w && raw_pack_w) pack_state_r <= P_FOG;
                P_FOG: if (raw_fire_w && raw_pack_w) begin
                    pack_row_r <= 3'd0;
                    pack_state_r <= extended_r ? P_BACK : P_WRITE;
                end
                P_BACK: if (raw_fire_w && raw_pack_w) pack_state_r <= P_WRITE;
                P_WRITE: if (pack_write_w) pack_row_r <= pack_row_r + 3'd1;
                default: pack_state_r <= P_WAIT;
            endcase
            read_pending_r <= read_fire_w;
            case (stream_state_r)
                S_WAIT: if (active_r && stream_context_r < count_r && streaming_w[5]) begin
                    stream_row_r <= 3'd0;
                    stream_state_r <= streaming_w[6] ? S_LOW : S_META;
                end
                S_LOW: if (read_fire_w && read_kind_w == R_STREAM) stream_state_r <= S_HIGH;
                S_HIGH: if (read_fire_w && read_kind_w == R_STREAM) stream_state_r <= S_READ_WAIT;
                S_READ_WAIT: if (read_pending_r && read_kind_r == R_STREAM)
                    stream_state_r <= read_field_r[0] ? S_SEND : S_HIGH;
                S_SEND: if (record_ready_i) begin
                    stream_row_r <= stream_row_r + 3'd2;
                    stream_state_r <= record_last_o ? S_B : S_LOW;
                end
                S_B: if (record_done_i) stream_state_r <= S_META;
                S_META: if (metadata_ready_i) begin
                    stream_context_r <= stream_context_r + 5'd1;
                    stream_state_r <= S_WAIT;
                    if (stream_context_r + 5'd1 == count_r) begin
                        active_r <= 1'b0;
                    end
                end
                default: stream_state_r <= S_WAIT;
            endcase
            done_o <= (start_i && ready_o && count_i == 0)
                || (meta_fire_w && stream_context_r + 5'd1 == count_r);
        end
    end
    always @(posedge clk_i) begin
        if (operand_a_stage_w || operand_a_raw_w) operand_a_r <= operand_a_input_w;
        if (read_fire_w) begin
            read_kind_r <= read_kind_w;
            read_context_r <= read_context_w;
            read_field_r <= read_field_w;
        end
        if (prepare_rcp_w) begin
            rcp_operand_data_r <= raw_data_i[127:96];
            rcp_operand_context_r <= raw_context_w;
        end
        if (prepare_w && !(read_fire_w && read_kind_w == R_MATH)) begin
            operand_context_r <= raw_context_w;
            operand_phase_r <= raw_phase_w[2:0];
            if (raw_actions_w[4]) operand_b_r <= {4{reciprocal_w}};
        end
        if (read_pending_r && read_kind_r == R_MATH) begin
            operand_context_r <= read_context_r;
            operand_phase_r <= 3'd4;
            operand_b_r <= {32'b0, scale_i};
        end
        if (read_pending_r && read_kind_r == R_PACK) begin
            if (read_field_r == 1) pack_screen_r <= stage_read_data_i[95:0];
            if (read_field_r == 2) pack_tex0_r <= tex_enable_r[0]
                ? {stage_read_data_i[127:96], stage_read_data_i[63:0]} : 96'b0;
            if (read_field_r == 3) pack_tex1_r <= tex_enable_r[1]
                ? {stage_read_data_i[127:96], stage_read_data_i[63:0]} : 96'b0;
        end
        if (screen_valid_w) pack_screen_r[63:0] <= {screen_y_w, screen_x_w};
        if (raw_fire_w && raw_pack_w) begin
            if (raw_phase_w == P_COLOR) pack_color_r <= raw_data_i;
            if (raw_phase_w == P_FOG) pack_fog_r <= raw_data_i[31:0];
            if (raw_phase_w == P_BACK) pack_back_r <= raw_data_i;
        end
        if (active_r && stream_state_r == S_WAIT && stream_context_r < count_r
            && streaming_w[5] && streaming_w[6]) record_address_r <= next_address_i;
        if (read_pending_r && read_kind_r == R_STREAM) begin
            if (!read_field_r[0]) low_r <= stage_read_data_i;
            else beat_r <= {stage_read_data_i, low_r};
            if (read_field_r == 0) record_xy_r <= stage_read_data_i[63:0];
        end
    end
    wire unused_bits_w;
    assign unused_bits_w = ^{vec_tag_i[13:7], rcp_tag_i[13:4],
        next_cursor_w[18:7], next_cursor_w[12:4],
        packing_w[18:7], streaming_w[12:7], packing_w[4], streaming_w[4:0]};
endmodule
