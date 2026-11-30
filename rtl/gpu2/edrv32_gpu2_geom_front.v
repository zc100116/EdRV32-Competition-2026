// File: edrv32_gpu2_geom_front.v
// Spec: gpu-v2-spec 2.2/2.4/2.5; approved A independent attribute/primitive producer.
// Description: Ordered FIFO reservations, three batch references, coalesced attribute reads.
// Clock domain: clk_gpu. Accepted DDR reads drain through gpu_stop; compute state is discarded.
module edrv32_gpu2_geom_front (
    input wire clk_i,
    input wire rst_n_i,
    input wire gpu_stop_i,
    input wire start_i,
    input wire [2:0] kind_i,
    input wire indexed_i,
    input wire [31:0] first_i,
    input wire [31:0] count_i,
    input wire [31:0] index_base_i,
    input wire [191:0] attribute_base_i,
    input wire [47:0] attribute_stride_i,
    input wire [17:0] attribute_components_i,
    input wire [5:0] used_attributes_i,
    output wire allocate_ready_o,
    input wire allocate_valid_i,
    input wire [1:0] allocate_batch_i,
    input wire allocate_bank_i,
    output wire seal_valid_o,
    input wire seal_ready_i,
    output wire [1:0] seal_batch_o,
    output wire [4:0] seal_vertices_o,
    output wire [5:0] seal_primitives_o,
    output wire [5:0] seal_first_slot_o,
    output wire seal_bank_o,
    output wire early_seal_o,
    input wire [2:0] release_i,
    input wire saved_consumed_i,
    output wire finished_o,
    output wire quiet_o,
    output reg miss_o,
    output wire stage_write_valid_o,
    input wire stage_write_ready_i,
    output reg [8:0] stage_write_addr_o,
    output reg [127:0] stage_write_data_o,
    output wire stage_read_request_o,
    input wire stage_read_grant_i,
    output wire [8:0] stage_read_addr_o,
    input wire [127:0] stage_read_data_i,
    output wire map_write_o,
    output wire [4:0] map_address_o,
    output wire [5:0] map_slot_o,
    output wire save_read_valid_o,
    input wire save_read_ready_i,
    output wire [5:0] save_read_slot_o,
    output wire [2:0] save_field_o,
    input wire [127:0] save_read_data_i,
    output wire save_write_valid_o,
    input wire save_write_ready_i,
    output wire save_vertex_o,
    output wire [127:0] save_write_data_o,
    output wire grd_arvalid_o,
    input wire grd_arready_i,
    output wire [31:0] grd_araddr_o,
    output wire [3:0] grd_arlen_o,
    input wire grd_rvalid_i,
    output wire grd_rready_o,
    input wire [255:0] grd_rdata_i,
    input wire grd_rlast_i
);
    localparam S_IDLE = 5'd0;
    localparam S_ALLOCATE = 5'd1;
    localparam S_PRIMITIVE = 5'd2;
    localparam S_INDEX = 5'd3;
    localparam S_INDEX_AR = 5'd4;
    localparam S_INDEX_R = 5'd5;
    localparam S_LOOKUP = 5'd6;
    localparam S_LOOKUP_WAIT = 5'd7;
    localparam S_VICTIM = 5'd8;
    localparam S_DESCRIPTOR = 5'd9;
    localparam S_INSERT = 5'd11;
    localparam S_NEXT = 5'd12;
    localparam S_QUEUE = 5'd13;
    localparam S_ATTR_NEXT = 5'd14;
    localparam S_DESC_READ = 5'd15;
    localparam S_DESC_WAIT = 5'd16;
    localparam S_ADDRESS = 5'd17;
    localparam S_ATTR_AR = 5'd18;
    localparam S_ATTR_STREAM = 5'd19;
    localparam S_ATTR_DRAIN = 5'd20;
    localparam S_SEAL = 5'd21;
    localparam S_SAVE_READ = 5'd22;
    localparam S_SAVE_WRITE = 5'd23;
    localparam S_FINISHED = 5'd24;
    reg [4:0] state_r;
    reg [4:0] resume_r;
    reg indexed_r;
    reg [31:0] first_r;
    reg [31:0] index_base_r;
    reg [1:0] batch_r;
    reg bank_r;
    reg [4:0] vertices_r;
    reg [5:0] primitives_r;
    reg finish_after_seal_r;
    reg saved_wait_r;
    reg [1:0] vertex_r;
    reg [1:0] primitive_size_r;
    reg [1:0] provoking_r;
    reg [31:0] input_location_r;
    reg [31:0] position1_r;
    reg [31:0] position2_r;
    reg [5:0] slot0_r;
    reg [5:0] slot1_r;
    reg [5:0] slot2_r;
    reg [2:0] saved_r;
    reg [31:0] input_index_r;
    reg [5:0] miss_slot_r;
    reg [31:0] first_index_r;
    reg [5:0] first_slot_r;
    reg [31:0] last_index_r;
    reg contiguous_r;
    reg [2:0] attribute_r;
    reg [4:0] fetch_context_r;
    reg [2:0] components_r;
    reg [7:0] stride_r;
    reg [31:0] address_r;
    reg [31:0] multiply_index_r;
    reg [2:0] address_step_r;
    reg burst_r;
    reg [4:0] offset_r;
    reg [255:0] buffer_r;
    reg buffer_valid_r;
    reg index_buffer_valid_r;
    reg [26:0] index_buffer_address_r;
    reg read_pending_r;
    reg save_vertex_r;
    reg [2:0] save_field_r;
    reg [127:0] saved_data_r;
    wire unit_rst_n_w;
    wire unused_assembler_ready_w;
    wire assembler_valid_w;
    wire assembler_idle_w;
    wire [1:0] assembler_size_w;
    wire [1:0] assembler_provoking_w;
    wire [31:0] assembler_position0_w;
    wire [31:0] assembler_position1_w;
    wire [31:0] assembler_position2_w;
    wire [31:0] next_position_w;
    wire [31:0] next_input_location_w;
    wire [31:0] element_address_w;
    wire index_line_w;
    wire index_ready_w;
    wire index_valid_w;
    wire index_hit_w;
    wire [5:0] index_slot_w;
    wire [5:0] insert_slot_w;
    wire [2:0] victim_batches_w;
    wire current_victim_w;
    wire partial_victim_w;
    wire stage_write_fire_w;
    wire attribute_write_w;
    wire receive_w;
    wire [5:0] vector_bytes_w;
    wire [5:0] next_offset_w;
    wire [8:0] read_span_w;
    wire [31:0] window_words_w [0:15];
    wire [127:0] attribute_data_w;
    reg [31:0] selected_base_w;
    reg [7:0] selected_stride_w;
    reg [2:0] selected_components_w;
    wire eligible_burst_w;
    wire [24:0] primitive_word_w;
    assign unit_rst_n_w = rst_n_i && !gpu_stop_i;
    // Reuse the former first-position FF for the resolved current index/address.
    // PRIMITIVE supplies vertex0 directly; NEXT prepares vertex1/2 before INDEX.
    assign next_position_w = state_r == S_PRIMITIVE ? assembler_position0_w
        : vertex_r == 0 ? position1_r : position2_r;
    assign next_input_location_w = indexed_r ? index_base_r + (next_position_w << 1)
        : first_r + next_position_w;
    assign element_address_w = input_location_r;
    assign index_line_w = index_buffer_valid_r
        && index_buffer_address_r == element_address_w[31:5];
    assign allocate_ready_o = state_r == S_ALLOCATE && !saved_wait_r && !gpu_stop_i;
    assign seal_valid_o = state_r == S_SEAL && !gpu_stop_i;
    assign seal_batch_o = batch_r;
    assign seal_vertices_o = vertices_r;
    assign seal_primitives_o = primitives_r;
    assign seal_first_slot_o = first_slot_r;
    assign seal_bank_o = bank_r;
    assign early_seal_o = seal_valid_o && seal_ready_i && vertices_r < 14
        && !finish_after_seal_r;
    assign finished_o = state_r == S_FINISHED;
    assign quiet_o = !read_pending_r;
    assign current_victim_w = victim_batches_w[batch_r];
    assign partial_victim_w = (vertex_r != 0 && !saved_r[0] && slot0_r == miss_slot_r)
        || (vertex_r == 2 && !saved_r[1] && slot1_r == miss_slot_r);
    assign primitive_word_w = {saved_r, provoking_r, primitive_size_r, slot2_r, slot1_r, slot0_r};
    assign stage_write_valid_o = !gpu_stop_i && (state_r == S_DESCRIPTOR
        || state_r == S_QUEUE || attribute_write_w);
    assign stage_write_fire_w = stage_write_valid_o && stage_write_ready_i;
    always @(*) begin
        selected_base_w = 32'b0;
        selected_stride_w = 8'b0;
        selected_components_w = 3'b0;
        case (attribute_r)
            3'd0: begin
                selected_base_w = attribute_base_i[0 +: 32];
                selected_stride_w = attribute_stride_i[0 +: 8];
                selected_components_w = attribute_components_i[0 +: 3];
            end
            3'd1: begin
                selected_base_w = attribute_base_i[32 +: 32];
                selected_stride_w = attribute_stride_i[8 +: 8];
                selected_components_w = attribute_components_i[3 +: 3];
            end
            3'd2: begin
                selected_base_w = attribute_base_i[64 +: 32];
                selected_stride_w = attribute_stride_i[16 +: 8];
                selected_components_w = attribute_components_i[6 +: 3];
            end
            3'd3: begin
                selected_base_w = attribute_base_i[96 +: 32];
                selected_stride_w = attribute_stride_i[24 +: 8];
                selected_components_w = attribute_components_i[9 +: 3];
            end
            3'd4: begin
                selected_base_w = attribute_base_i[128 +: 32];
                selected_stride_w = attribute_stride_i[32 +: 8];
                selected_components_w = attribute_components_i[12 +: 3];
            end
            3'd5: begin
                selected_base_w = attribute_base_i[160 +: 32];
                selected_stride_w = attribute_stride_i[40 +: 8];
                selected_components_w = attribute_components_i[15 +: 3];
            end
            default: begin end
        endcase
    end
    assign eligible_burst_w = contiguous_r && selected_stride_w == 16
        && selected_components_w == 4;
    assign stage_read_request_o = state_r == S_DESC_READ && !gpu_stop_i;
    assign stage_read_addr_o = 9'h100 + {3'b0, batch_r, fetch_context_r[3:0]};
    assign map_write_o = state_r == S_INSERT && !gpu_stop_i;
    assign map_address_o = {bank_r, vertices_r[3:0]};
    assign map_slot_o = miss_slot_r;
    assign save_read_valid_o = state_r == S_SAVE_READ && !gpu_stop_i;
    assign save_read_slot_o = save_vertex_r ? slot1_r : slot0_r;
    assign save_field_o = save_field_r;
    assign save_write_valid_o = state_r == S_SAVE_WRITE && !gpu_stop_i;
    assign save_vertex_o = save_vertex_r;
    assign save_write_data_o = saved_data_r;
    // Burst admission already requires four components; no second size mux.
    assign vector_bytes_w = {1'b0, components_r, 2'b0};
    assign next_offset_w = {1'b0, offset_r} + vector_bytes_w;
    assign read_span_w = {4'b0, address_r[4:0]}
        + (burst_r ? {vertices_r, 4'b0} : {3'b0, vector_bytes_w}) - 9'd1;
    genvar window_word;
    genvar component;
    generate
        for (window_word = 0; window_word < 8; window_word = window_word + 1) begin : g_window
            assign window_words_w[window_word] = buffer_r[window_word*32 +: 32];
            assign window_words_w[window_word+8] = grd_rdata_i[window_word*32 +: 32];
        end
        for (component = 0; component < 4; component = component + 1) begin : g_component
            localparam [3:0] COMPONENT = component;
            wire [3:0] address_w;
            assign address_w = {1'b0, offset_r[4:2]} + COMPONENT;
            assign attribute_data_w[component*32 +: 32] = COMPONENT < {1'b0, components_r}
                ? window_words_w[address_w] : component == 3 ? 32'h3f800000 : 32'b0;
        end
    endgenerate
    assign attribute_write_w = state_r == S_ATTR_STREAM && buffer_valid_r
        && (next_offset_w <= 32 || grd_rvalid_i);
    assign grd_arvalid_o = (state_r == S_INDEX_AR || state_r == S_ATTR_AR) && !gpu_stop_i;
    assign grd_araddr_o = state_r == S_INDEX_AR
        ? {element_address_w[31:5], 5'b0} : {address_r[31:5], 5'b0};
    assign grd_arlen_o = state_r == S_INDEX_AR ? 4'b0 : read_span_w[8:5];
    assign grd_rready_o = gpu_stop_i ? read_pending_r : state_r == S_INDEX_R
        || (state_r == S_ATTR_STREAM && (!buffer_valid_r
            || (stage_write_ready_i && next_offset_w >= 32)));
    assign receive_w = grd_rvalid_i && grd_rready_o;
    always @(*) begin
        stage_write_addr_o = {1'b0, bank_r, fetch_context_r[3:0], attribute_r};
        stage_write_data_o = attribute_data_w;
        if (state_r == S_DESCRIPTOR) begin
            stage_write_addr_o = 9'h100 + {3'b0, batch_r, vertices_r[3:0]};
            stage_write_data_o = {90'b0, miss_slot_r, input_index_r};
        end
        if (state_r == S_QUEUE) begin
            stage_write_addr_o = 9'h130 + {2'b0, batch_r, primitives_r[4:0]};
            stage_write_data_o = {103'b0, primitive_word_w};
        end
    end
    edrv32_gpu2_geom_assemble u_assemble (
        .clk_i(clk_i),
        .rst_n_i(unit_rst_n_w),
        .draw_valid_i(start_i),
        .draw_ready_o(unused_assembler_ready_w),
        .draw_kind_i(kind_i),
        .draw_count_i(count_i),
        .prim_valid_o(assembler_valid_w),
        .prim_ready_i(state_r == S_PRIMITIVE),
        .prim_size_o(assembler_size_w),
        .prim_provoking_o(assembler_provoking_w),
        .prim_pos0_o(assembler_position0_w),
        .prim_pos1_o(assembler_position1_w),
        .prim_pos2_o(assembler_position2_w),
        .idle_o(assembler_idle_w)
    );
    edrv32_gpu2_geom_index u_index (
        .clk_i(clk_i),
        .rst_n_i(unit_rst_n_w),
        .clear_i(start_i),
        .lookup_valid_i(state_r == S_LOOKUP),
        .lookup_ready_o(index_ready_w),
        .lookup_index_i(input_index_r),
        .result_valid_o(index_valid_w),
        .result_ready_i(state_r == S_LOOKUP_WAIT),
        .result_hit_o(index_hit_w),
        .result_slot_o(index_slot_w),
        .insert_i(state_r == S_INSERT),
        .insert_index_i(input_index_r),
        .insert_slot_o(insert_slot_w)
    );
    edrv32_gpu2_geom_references u_references (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .clear_i(start_i),
        .release_i(release_i),
        .write_i(state_r == S_QUEUE && stage_write_fire_w),
        .write_batch_i(batch_r),
        .slot0_i(slot0_r),
        .slot1_i(slot1_r),
        .slot2_i(slot2_r),
        .size_i(primitive_size_r),
        .saved_i(saved_r),
        .victim_i(insert_slot_w),
        .victim_batches_o(victim_batches_w)
    );
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            state_r <= S_IDLE;
            read_pending_r <= 1'b0;
            index_buffer_valid_r <= 1'b0;
            buffer_valid_r <= 1'b0;
            saved_wait_r <= 1'b0;
            miss_o <= 1'b0;
        end else begin
            miss_o <= 1'b0;
            if (grd_arvalid_o && grd_arready_i) read_pending_r <= 1'b1;
            if (receive_w && grd_rlast_i) read_pending_r <= 1'b0;
            if (saved_consumed_i) saved_wait_r <= 1'b0;
            if (start_i) begin
                state_r <= S_ALLOCATE;
                resume_r <= S_PRIMITIVE;
                indexed_r <= indexed_i;
                first_r <= first_i;
                index_base_r <= index_base_i;
                finish_after_seal_r <= 1'b0;
                saved_wait_r <= 1'b0;
                saved_r <= 3'b0;
                index_buffer_valid_r <= 1'b0;
            end else if (!gpu_stop_i) begin
                case (state_r)
                    S_ALLOCATE: if (allocate_valid_i && !saved_wait_r) begin
                        batch_r <= allocate_batch_i;
                        bank_r <= allocate_bank_i;
                        vertices_r <= 5'd0;
                        primitives_r <= 6'd0;
                        contiguous_r <= 1'b1;
                        state_r <= resume_r;
                    end
                    S_PRIMITIVE: begin
                        if (assembler_valid_w) begin
                            vertex_r <= 2'd0;
                            saved_r <= 3'b0;
                            primitive_size_r <= assembler_size_w;
                            provoking_r <= assembler_provoking_w;
                            position1_r <= assembler_position1_w;
                            position2_r <= assembler_position2_w;
                            state_r <= S_INDEX;
                        end else if (assembler_idle_w) begin
                            finish_after_seal_r <= 1'b1;
                            attribute_r <= 3'd0;
                            state_r <= S_ATTR_NEXT;
                        end
                    end
                    S_INDEX: begin
                        if (!indexed_r || index_line_w) begin
                            input_index_r <= indexed_r ? {16'b0,
                                buffer_r[{element_address_w[4:1], 4'b0} +: 16]}
                                : input_location_r;
                            state_r <= S_LOOKUP;
                        end else state_r <= S_INDEX_AR;
                    end
                    S_INDEX_AR: if (grd_arready_i) state_r <= S_INDEX_R;
                    S_INDEX_R: if (receive_w) begin
                        input_index_r <= {16'b0,
                            grd_rdata_i[{element_address_w[4:1], 4'b0} +: 16]};
                        index_buffer_address_r <= element_address_w[31:5];
                        index_buffer_valid_r <= 1'b1;
                        state_r <= S_LOOKUP;
                    end
                    S_LOOKUP: if (index_ready_w) state_r <= S_LOOKUP_WAIT;
                    S_LOOKUP_WAIT: if (index_valid_w) begin
                        if (index_hit_w) begin
                            if (vertex_r == 0) slot0_r <= index_slot_w;
                            if (vertex_r == 1) slot1_r <= index_slot_w;
                            if (vertex_r == 2) slot2_r <= index_slot_w;
                            state_r <= S_NEXT;
                        end else begin
                            miss_slot_r <= insert_slot_w;
                            miss_o <= 1'b1;
                            state_r <= S_VICTIM;
                        end
                    end
                    S_VICTIM: begin
                        if (partial_victim_w) begin
                            save_vertex_r <= !saved_r[0] && slot0_r == miss_slot_r ? 1'b0 : 1'b1;
                            save_field_r <= 3'd0;
                            state_r <= S_SAVE_READ;
                        end else if (current_victim_w) begin
                            resume_r <= S_VICTIM;
                            attribute_r <= 3'd0;
                            state_r <= S_ATTR_NEXT;
                        end else if (victim_batches_w == 0) state_r <= S_DESCRIPTOR;
                    end
                    S_DESCRIPTOR: if (stage_write_fire_w) state_r <= S_INSERT;
                    S_INSERT: begin
                        if (vertices_r == 0) begin
                            first_index_r <= input_index_r;
                            first_slot_r <= miss_slot_r;
                        end
                        else if (input_index_r != last_index_r + 32'd1) contiguous_r <= 1'b0;
                        last_index_r <= input_index_r;
                        vertices_r <= vertices_r + 5'd1;
                        if (vertex_r == 0) slot0_r <= miss_slot_r;
                        if (vertex_r == 1) slot1_r <= miss_slot_r;
                        if (vertex_r == 2) slot2_r <= miss_slot_r;
                        state_r <= S_NEXT;
                    end
                    S_NEXT: begin
                        vertex_r <= vertex_r + 2'd1;
                        if (vertex_r + 2'd1 == primitive_size_r) state_r <= S_QUEUE;
                        else if (vertices_r == 14) begin
                            resume_r <= S_INDEX;
                            attribute_r <= 3'd0;
                            state_r <= S_ATTR_NEXT;
                        end else state_r <= S_INDEX;
                    end
                    S_QUEUE: if (stage_write_fire_w) begin
                        primitives_r <= primitives_r + 6'd1;
                        if (saved_r != 0) saved_wait_r <= 1'b1;
                        if (vertices_r == 14 || primitives_r == 31 || saved_r != 0) begin
                            resume_r <= S_PRIMITIVE;
                            attribute_r <= 3'd0;
                            state_r <= S_ATTR_NEXT;
                        end else state_r <= S_PRIMITIVE;
                    end
                    S_ATTR_NEXT: begin
                        fetch_context_r <= 5'd0;
                        if (vertices_r == 0 || attribute_r == 6) state_r <= S_SEAL;
                        else if (!used_attributes_i[attribute_r]) attribute_r <= attribute_r + 3'd1;
                        else begin
                            stride_r <= selected_stride_w;
                            components_r <= selected_components_w;
                            burst_r <= eligible_burst_w;
                            if (eligible_burst_w) begin
                                address_r <= selected_base_w;
                                multiply_index_r <= first_index_r;
                                address_step_r <= 3'd0;
                                state_r <= S_ADDRESS;
                            end else state_r <= S_DESC_READ;
                        end
                    end
                    S_DESC_READ: if (stage_read_grant_i) state_r <= S_DESC_WAIT;
                    S_DESC_WAIT: begin
                        address_r <= selected_base_w;
                        multiply_index_r <= stage_read_data_i[31:0];
                        address_step_r <= 3'd0;
                        state_r <= S_ADDRESS;
                    end
                    S_ADDRESS: begin
                        if (stride_r[address_step_r])
                            address_r <= address_r + (multiply_index_r << address_step_r);
                        address_step_r <= address_step_r + 3'd1;
                        if (address_step_r == 7) state_r <= S_ATTR_AR;
                    end
                    S_ATTR_AR: if (grd_arready_i) begin
                        offset_r <= address_r[4:0];
                        buffer_valid_r <= 1'b0;
                        index_buffer_valid_r <= 1'b0;
                        state_r <= S_ATTR_STREAM;
                    end
                    S_ATTR_STREAM: begin
                        if (receive_w) buffer_valid_r <= 1'b1;
                        if (stage_write_fire_w) begin
                            if (!burst_r || fetch_context_r + 5'd1 == vertices_r) begin
                                buffer_valid_r <= 1'b0;
                                state_r <= S_ATTR_DRAIN;
                            end else begin
                                fetch_context_r <= fetch_context_r + 5'd1;
                                offset_r <= next_offset_w[4:0];
                                if (next_offset_w >= 32 && !receive_w) buffer_valid_r <= 1'b0;
                            end
                        end
                    end
                    S_ATTR_DRAIN: if (!read_pending_r) begin
                        if (burst_r || fetch_context_r + 5'd1 == vertices_r) begin
                            attribute_r <= attribute_r + 3'd1;
                            state_r <= S_ATTR_NEXT;
                        end else begin
                            fetch_context_r <= fetch_context_r + 5'd1;
                            state_r <= S_DESC_READ;
                        end
                    end
                    S_SEAL: if (seal_ready_i)
                        state_r <= finish_after_seal_r ? S_FINISHED : S_ALLOCATE;
                    S_SAVE_READ: if (save_read_ready_i) state_r <= S_SAVE_WRITE;
                    S_SAVE_WRITE: if (save_write_ready_i) begin
                        save_field_r <= save_field_r + 3'd1;
                        if (save_field_r == 7) begin
                            saved_r[{1'b0, save_vertex_r}] <= 1'b1;
                            state_r <= S_VICTIM;
                        end else state_r <= S_SAVE_READ;
                    end
                    default: state_r <= state_r;
                endcase
            end else if (!read_pending_r) state_r <= S_IDLE;
        end
    end
    always @(posedge clk_i) begin
        if ((state_r == S_PRIMITIVE && assembler_valid_w) || state_r == S_NEXT)
            input_location_r <= next_input_location_w;
        if (receive_w) buffer_r <= grd_rdata_i;
        if (save_read_valid_o && save_read_ready_i) saved_data_r <= save_read_data_i;
    end
    wire unused_bits_w;
    assign unused_bits_w = ^{stage_read_data_i[127:32], element_address_w[0], read_span_w[4:0]};
endmodule
