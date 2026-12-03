// File: edrv32_gpu2_tile_fetch.v
// Spec: gpu-v2-spec 2.3 (64 B list blocks, 12 B entries, vertex records), 2.2 (pixel state
//       packet); unit interfaces 4.2 (tile jobs), 4.4 (stop/quiet), 4.5 (T list read port).
// Description: Walks the bin list of each tile job, reads pixel state packets and vertex
//              records and emits ordered tokens. Every read and token has a record in a
//              16-entry LUTRAM ring with three pointers: write, route (R beats to the block
//              buffers, vertex RAM or state capture) and emit. A read is issued together
//              with its record and only into allocated space, so R beats are never refused.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_fetch (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Tile jobs (unit interfaces 4.2).
    input wire tjob_valid_i,
    output wire tjob_ready_o,
    input wire tjob_kind_i,
    input wire [4:0] tjob_tile_x_i,
    input wire [4:0] tjob_tile_y_i,
    input wire [31:0] tjob_bin_base_i,
    input wire [11:0] tjob_target_w_i,
    input wire [11:0] tjob_target_h_i,
    input wire tjob_depth24_i,

    // T list read port.
    output wire tlist_arvalid_o,
    input wire tlist_arready_i,
    output wire [31:0] tlist_araddr_o,
    output wire [3:0] tlist_arlen_o,
    input wire tlist_rvalid_i,
    output wire tlist_rready_o,
    input wire [255:0] tlist_rdata_i,

    // Vertex RAM writes; the consumer frees slots in allocation order.
    output wire vram_wr_en_o,
    output wire [1:0] vram_wr_pos_o,
    output wire [1:0] vram_wr_slot_o,
    output wire [1:0] vram_wr_beat_o,
    output wire [255:0] vram_wr_data_o,
    input wire vram_free_i,

    // Tokens: type 0 PRIM, 1 STATE, 2 CLEAR, 3 TILE_BEGIN, 4 TILE_END, 5 INVALIDATE.
    // PRIM: kind (0 triangle, 1 line, 2 point, 3 rectangle), provoking, slot, extension
    // record present (rectangles: always, 96 B record).
    // STATE/CLEAR: record address; STATE carries the captured pixel-state words.
    // TILE_BEGIN: tile coordinates, target size and depth format.
    output wire tok_valid_o,
    input wire tok_ready_i,
    output wire [2:0] tok_type_o,
    output wire [1:0] tok_kind_o,
    output wire [1:0] tok_provoking_o,
    output wire [1:0] tok_slot_o,
    output wire tok_ext_o,
    output wire [31:0] tok_addr_o,
    output wire [31:0] tok_flags_o,
    output wire [23:0] tok_scissor_xy_o,
    output wire [23:0] tok_scissor_wh_o,
    output wire [31:0] tok_factor_o,
    output wire [31:0] tok_units_o,
    output wire [31:0] tok_tex0_cfg_o,
    output wire [31:0] tok_tex0_base_o,
    output wire [31:0] tok_tex1_cfg_o,
    output wire [31:0] tok_tex1_base_o,
    output wire [3:0] tok_tex0_ext_o,
    output wire [3:0] tok_tex1_ext_o,
    output wire [19:0] tok_tex0_size_o,
    output wire [19:0] tok_tex1_size_o,
    output wire [15:0] tok_tex0_pitch_o,
    output wire [15:0] tok_tex1_pitch_o,
    output wire [4:0] tok_tile_x_o,
    output wire [4:0] tok_tile_y_o,
    output wire [11:0] tok_target_w_o,
    output wire [11:0] tok_target_h_o,
    output wire tok_depth24_o,

    // Control (unit interfaces 4.4).
    input wire gpu_stop_i,
    output wire quiet_o
);
    localparam T_PRIM = 3'd0;
    localparam T_STATE = 3'd1;
    localparam T_CLEAR = 3'd2;
    localparam T_BEGIN = 3'd3;
    localparam T_END = 3'd4;
    localparam T_INVALIDATE = 3'd5;
    // Records that are reads only: list block, vertex record.
    localparam R_BLOCK = 3'd6;
    localparam R_VERTEX = 3'd7;

    // ---------------------------------------------------------------- record ring
    // Record word: [2:0] type, [4:3] beats-1, [5] block buffer / extension, [7:6] slot,
    // [9:8] vertex position or provoking, [11:10] primitive kind, [21:12] tile y/x.
    // Address word: STATE/CLEAR record address; TILE_BEGIN {depth24, target h, target w}.
    reg [4:0] wp_r;
    reg [4:0] wp_vis_r;
    reg [4:0] rp_route_r;
    reg [4:0] rp_emit_r;
    wire [4:0] rp_route_next_w;
    wire [4:0] rp_emit_next_w;
    reg rec_we_r;
    reg [31:0] rec_r;
    reg [31:0] rec_addr_r;
    wire [31:0] route_rec_w;
    wire [31:0] emit_rec_w;
    wire [31:0] emit_addr_w;
    edrv32_ram_gpu2_tile_16x32 u_rec_route (
        .clk_i(clk_i),
        .wr_en_i(rec_we_r),
        .wr_addr_i(wp_r[3:0]),
        .wr_data_i(rec_r),
        .rd_en_i(1'b1),
        .rd_addr_i(rp_route_next_w[3:0]),
        .rd_data_o(route_rec_w)
    );
    edrv32_ram_gpu2_tile_16x32 u_rec_emit (
        .clk_i(clk_i),
        .wr_en_i(rec_we_r),
        .wr_addr_i(wp_r[3:0]),
        .wr_data_i(rec_r),
        .rd_en_i(1'b1),
        .rd_addr_i(rp_emit_next_w[3:0]),
        .rd_data_o(emit_rec_w)
    );
    edrv32_ram_gpu2_tile_16x32 u_rec_addr (
        .clk_i(clk_i),
        .wr_en_i(rec_we_r),
        .wr_addr_i(wp_r[3:0]),
        .wr_data_i(rec_addr_r),
        .rd_en_i(1'b1),
        .rd_addr_i(rp_emit_next_w[3:0]),
        .rd_data_o(emit_addr_w)
    );
    // A record written at edge t is read at edge t+1, so route sees it through wp_vis_r.
    reg ar_valid_r;
    wire [4:0] ring_used_w;
    assign ring_used_w = wp_r - rp_emit_r + {4'b0, rec_we_r};
    wire can_write_w;
    assign can_write_w = ring_used_w != 5'd16;
    wire ar_free_w;
    assign ar_free_w = !ar_valid_r || tlist_arready_i;
    wire can_read_w;
    assign can_read_w = can_write_w && ar_free_w && !gpu_stop_i;

    // ---------------------------------------------------------------- parser
    localparam P_IDLE = 3'd0;
    localparam P_FIRST = 3'd1;
    localparam P_ENTRY = 3'd2;
    localparam P_VERTEX = 3'd3;
    localparam P_TOKEN = 3'd4;
    localparam P_NEXT = 3'd5;
    localparam P_END = 3'd6;
    localparam P_ADDR = 3'd7;
    reg [2:0] pstate_r;
    reg [31:0] ar_addr_r;
    reg [3:0] ar_len_r;

    // Block buffers: cur_buf_r is parsed; the other one may hold a prefetched block.
    reg [1:0] buf_full_r;
    reg [1:0] ready_pipe_r;
    reg cur_buf_r;
    reg prefetched_r;
    reg [2:0] entry_r;
    reg [2:0] count_r;
    reg [25:0] next_r;
    wire [95:0] entry_w;
    wire [2:0] entry_kind_w;
    wire rect_w;
    assign rect_w = entry_kind_w == 3'd5;
    wire [1:0] entry_prov_w;
    wire [26:0] entry_a0_w;
    wire [26:0] entry_a1_w;
    wire [26:0] entry_a2_w;

    // Primitive being read and vertex RAM slots in use.
    reg [2:0] slots_used_r;
    reg [1:0] slot_alloc_r;
    reg [1:0] vertex_r;
    reg [1:0] vertex_last_r;
    reg [1:0] prim_kind_r;
    reg [1:0] prim_prov_r;
    reg prim_ext_r;
    reg [26:0] vaddr_r [0:2];

    // State capture: the parser waits for the flags, and the next packet waits for the
    // STATE token, so one capture register set is enough.
    reg state_wait_r;
    reg state_token_r;
    reg [31:0] st_flags_r;
    wire state_capture_done_w;
    wire tok_fire_w;

    // Tiles per row and the tile's first block (bin base + 64 * tile index), from the job
    // fields registered while idle: P_ADDR forms the tile index, P_FIRST the address.
    reg [31:0] job_base_r;
    reg [4:0] job_tile_x_r;
    reg [4:0] job_tile_y_r;
    reg [11:0] job_target_w_r;
    reg [11:0] tile_index_r;
    wire [6:0] tiles_per_row_w;
    assign tiles_per_row_w = {1'b0, job_target_w_r[11:6]} +
        {6'b0, job_target_w_r[5:0] != 6'd0};

    // The block at cur_buf_r is readable two edges after it is full (RAM read, count_r).
    wire block_ok_w;
    assign block_ok_w = ready_pipe_r[1] && !state_wait_r;
    wire vertex_issue_w;
    assign vertex_issue_w = pstate_r == P_VERTEX && can_read_w;

    assign tjob_ready_o = pstate_r == P_IDLE && can_write_w && !gpu_stop_i;

    // Stop (unit interfaces 4.4): the parser drops its work and a read not yet accepted is
    // withdrawn; R beats of accepted reads still route, then the ring restarts empty.
    reg [4:0] reads_r;
    wire ar_fire_w;
    assign ar_fire_w = ar_valid_r && tlist_arready_i && !gpu_stop_i;
    wire last_read_beat_w;
    wire flush_done_w;
    assign flush_done_w = gpu_stop_i && reads_r == 5'd0;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            reads_r <= 5'd0;
        end else begin
            reads_r <= reads_r + {4'b0, ar_fire_w} - {4'b0, last_read_beat_w};
        end
    end
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            pstate_r <= P_IDLE;
            rec_we_r <= 1'b0;
            ar_valid_r <= 1'b0;
            wp_r <= 5'd0;
            wp_vis_r <= 5'd0;
            cur_buf_r <= 1'b0;
            entry_r <= 3'd0;
            prefetched_r <= 1'b0;
            slots_used_r <= 3'd0;
            slot_alloc_r <= 2'd0;
            state_wait_r <= 1'b0;
            vertex_r <= 2'd0;
        end else if (gpu_stop_i) begin
            pstate_r <= P_IDLE;
            rec_we_r <= 1'b0;
            ar_valid_r <= 1'b0;
            wp_r <= flush_done_w ? 5'd0 : wp_r + {4'b0, rec_we_r};
            wp_vis_r <= flush_done_w ? 5'd0 : wp_r;
            prefetched_r <= 1'b0;
            slots_used_r <= 3'd0;
            slot_alloc_r <= 2'd0;
            state_wait_r <= 1'b0;
        end else begin
            rec_we_r <= 1'b0;
            wp_r <= wp_r + {4'b0, rec_we_r};
            wp_vis_r <= wp_r;
            if (ar_fire_w) ar_valid_r <= 1'b0;
            slots_used_r <= slots_used_r + {2'b0, vertex_issue_w && vertex_r == 2'd0} -
                {2'b0, vram_free_i};
            if (state_capture_done_w) state_wait_r <= 1'b0;
            case (pstate_r)
                P_IDLE: begin
                    if (tjob_valid_i && can_write_w && !gpu_stop_i) begin
                        rec_we_r <= 1'b1;
                        if (tjob_kind_i) begin
                            rec_r <= {29'b0, T_INVALIDATE};
                        end else begin
                            rec_r <= {10'b0, tjob_tile_y_i, tjob_tile_x_i, 9'b0, T_BEGIN};
                            rec_addr_r <= {7'b0, tjob_depth24_i, tjob_target_h_i,
                                tjob_target_w_i};
                            pstate_r <= P_ADDR;
                            entry_r <= 3'd0;
                            cur_buf_r <= 1'b0;
                            prefetched_r <= 1'b0;
                        end
                    end
                end
                P_ADDR: pstate_r <= P_FIRST;
                P_FIRST: begin
                    if (can_read_w) begin
                        ar_valid_r <= 1'b1;
                        ar_addr_r <= job_base_r + {14'b0, tile_index_r, 6'b0};
                        ar_len_r <= 4'd1;
                        rec_we_r <= 1'b1;
                        rec_r <= {26'b0, 1'b0, 2'd1, R_BLOCK};
                        pstate_r <= P_ENTRY;
                    end
                end
                P_ENTRY: begin
                    if (block_ok_w) begin
                        if (!prefetched_r && next_r != 26'd0) begin
                            // Prefetch the next block into the other buffer.
                            if (can_read_w) begin
                                prefetched_r <= 1'b1;
                                ar_valid_r <= 1'b1;
                                ar_addr_r <= {next_r, 6'b0};
                                ar_len_r <= 4'd1;
                                rec_we_r <= 1'b1;
                                rec_r <= {26'b0, !cur_buf_r, 2'd1, R_BLOCK};
                            end
                        end else if (entry_r == count_r) begin
                            pstate_r <= P_NEXT;
                        end else if (entry_kind_w == 3'd3) begin
                            // Pixel state packet, 128 B; parsing waits for its flags.
                            if (can_read_w && !state_token_r) begin
                                ar_valid_r <= 1'b1;
                                ar_addr_r <= {entry_a0_w, 5'b0};
                                ar_len_r <= 4'd3;
                                rec_we_r <= 1'b1;
                                rec_r <= {27'b0, 2'd3, T_STATE};
                                rec_addr_r <= {entry_a0_w, 5'b0};
                                state_wait_r <= 1'b1;
                                entry_r <= entry_r + 3'd1;
                            end
                        end else if (entry_kind_w == 3'd4) begin
                            if (can_write_w) begin
                                rec_we_r <= 1'b1;
                                rec_r <= {29'b0, T_CLEAR};
                                rec_addr_r <= {entry_a0_w, 5'b0};
                                entry_r <= entry_r + 3'd1;
                            end
                        end else if (slots_used_r != 3'd4) begin
                            // Triangle, line or point: 3, 2 or 1 vertex records; rectangle
                            // (entry kind 5, token kind 3): one 96 B record at position 0.
                            prim_kind_r <= rect_w ? 2'd3 : entry_kind_w[1:0];
                            // Lines take their last vertex, points their only one (model
                            // render_frame: provoking 2 - kind).
                            prim_prov_r <= entry_kind_w == 3'd0 ? entry_prov_w :
                                {1'b0, entry_kind_w == 3'd1};
                            prim_ext_r <= (entry_kind_w == 3'd0 && st_flags_r[8]) || rect_w;
                            vertex_last_r <= rect_w ? 2'd0 : 2'd2 - entry_kind_w[1:0];
                            vaddr_r[0] <= entry_a0_w;
                            vaddr_r[1] <= entry_a1_w;
                            vaddr_r[2] <= entry_a2_w;
                            vertex_r <= 2'd0;
                            pstate_r <= P_VERTEX;
                            entry_r <= entry_r + 3'd1;
                        end
                    end
                end
                P_VERTEX: begin
                    // Main record (64 B), or main plus extension (96 B) for two-sided.
                    if (can_read_w) begin
                        ar_valid_r <= 1'b1;
                        ar_addr_r <= {vaddr_r[vertex_r], 5'b0};
                        ar_len_r <= prim_ext_r ? 4'd2 : 4'd1;
                        rec_we_r <= 1'b1;
                        rec_r <= {22'b0, vertex_r, slot_alloc_r, prim_ext_r,
                            prim_ext_r ? 2'd2 : 2'd1, R_VERTEX};
                        vertex_r <= vertex_r + 2'd1;
                        if (vertex_r == vertex_last_r) pstate_r <= P_TOKEN;
                    end
                end
                P_TOKEN: begin
                    if (can_write_w) begin
                        rec_we_r <= 1'b1;
                        rec_r <= {20'b0, prim_kind_r, prim_prov_r, slot_alloc_r, prim_ext_r,
                            2'd0, T_PRIM};
                        slot_alloc_r <= slot_alloc_r + 2'd1;
                        pstate_r <= P_ENTRY;
                    end
                end
                P_NEXT: begin
                    // Block done: continue with the prefetched block or read the next one.
                    if (next_r == 26'd0) begin
                        pstate_r <= P_END;
                    end else if (prefetched_r) begin
                        cur_buf_r <= !cur_buf_r;
                        prefetched_r <= 1'b0;
                        entry_r <= 3'd0;
                        pstate_r <= P_ENTRY;
                    end else if (can_read_w) begin
                        cur_buf_r <= !cur_buf_r;
                        entry_r <= 3'd0;
                        ar_valid_r <= 1'b1;
                        ar_addr_r <= {next_r, 6'b0};
                        ar_len_r <= 4'd1;
                        rec_we_r <= 1'b1;
                        rec_r <= {26'b0, !cur_buf_r, 2'd1, R_BLOCK};
                        pstate_r <= P_ENTRY;
                    end
                end
                default: begin
                    if (can_write_w) begin
                        rec_we_r <= 1'b1;
                        rec_r <= {29'b0, T_END};
                        pstate_r <= P_IDLE;
                    end
                end
            endcase
        end
    end
    always @(posedge clk_i) begin
        if (pstate_r == P_IDLE) begin
            job_base_r <= tjob_bin_base_i;
            job_tile_x_r <= tjob_tile_x_i;
            job_tile_y_r <= tjob_tile_y_i;
            job_target_w_r <= tjob_target_w_i;
        end
        if (pstate_r == P_ADDR) begin
            tile_index_r <= job_tile_y_r * tiles_per_row_w + {7'b0, job_tile_x_r};
        end
    end
    assign tlist_arvalid_o = ar_valid_r && !gpu_stop_i;
    assign tlist_araddr_o = ar_addr_r;
    assign tlist_arlen_o = ar_len_r;

    // ---------------------------------------------------------------- route R beats
    reg [1:0] beat_r;
    wire route_valid_w;
    assign route_valid_w = rp_route_r != wp_vis_r;
    wire [2:0] route_type_w;
    wire [1:0] route_last_w;
    assign route_type_w = route_rec_w[2:0];
    assign route_last_w = route_rec_w[4:3];
    // Token records without data pass the route pointer at once.
    wire route_data_w;
    assign route_data_w = route_type_w == R_BLOCK || route_type_w == R_VERTEX ||
        route_type_w == T_STATE;
    wire beat_w;
    assign beat_w = route_valid_w && route_data_w && tlist_rvalid_i;
    wire last_beat_w;
    assign last_beat_w = beat_w && beat_r == route_last_w;
    wire route_done_w;
    assign route_done_w = route_valid_w && (!route_data_w || last_beat_w);
    assign rp_route_next_w = rp_route_r + {4'b0, route_done_w};
    assign tlist_rready_o = route_valid_w && route_data_w;
    assign state_capture_done_w = last_beat_w && route_type_w == T_STATE;
    assign last_read_beat_w = last_beat_w;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            rp_route_r <= 5'd0;
            beat_r <= 2'd0;
            buf_full_r <= 2'b0;
            ready_pipe_r <= 2'b0;
        end else if (gpu_stop_i) begin
            rp_route_r <= flush_done_w ? 5'd0 : rp_route_next_w;
            if (beat_w) beat_r <= last_beat_w ? 2'd0 : beat_r + 2'd1;
            buf_full_r <= 2'b0;
            ready_pipe_r <= 2'b0;
        end else begin
            rp_route_r <= rp_route_next_w;
            if (beat_w) beat_r <= last_beat_w ? 2'd0 : beat_r + 2'd1;
            if (last_beat_w && route_type_w == R_BLOCK) buf_full_r[route_rec_w[5]] <= 1'b1;
            if (pstate_r == P_NEXT) buf_full_r[cur_buf_r] <= 1'b0;
            if (pstate_r == P_NEXT) begin
                ready_pipe_r <= 2'b0;
            end else begin
                ready_pipe_r <= {ready_pipe_r[0], buf_full_r[cur_buf_r]};
            end
        end
    end

    // Block buffers: lane l holds word l (beat 0) and word 8+l (beat 1) at row buffer.
    wire block_we_w;
    assign block_we_w = beat_w && route_type_w == R_BLOCK;
    wire [511:0] words_w;
    genvar l;
    generate
        for (l = 0; l < 8; l = l + 1) begin : g_block
            edrv32_ram_gpu2_tile_16x32 u_lo (
                .clk_i(clk_i),
                .wr_en_i(block_we_w && beat_r == 2'd0),
                .wr_addr_i({3'b0, route_rec_w[5]}),
                .wr_data_i(tlist_rdata_i[l*32 +: 32]),
                .rd_en_i(1'b1),
                .rd_addr_i({3'b0, cur_buf_r}),
                .rd_data_o(words_w[l*32 +: 32])
            );
            edrv32_ram_gpu2_tile_16x32 u_hi (
                .clk_i(clk_i),
                .wr_en_i(block_we_w && beat_r == 2'd1),
                .wr_addr_i({3'b0, route_rec_w[5]}),
                .wr_data_i(tlist_rdata_i[l*32 +: 32]),
                .rd_en_i(1'b1),
                .rd_addr_i({3'b0, cur_buf_r}),
                .rd_data_o(words_w[256 + l*32 +: 32])
            );
        end
    endgenerate
    // spec 2.3: entries at words 3e..3e+2; word15 [25:0] next/64, [28:26] count.
    assign entry_w = words_w[entry_r*96 +: 96];
    assign entry_kind_w = entry_w[29:27];
    assign entry_prov_w = entry_w[31:30];
    assign entry_a0_w = entry_w[26:0];
    assign entry_a1_w = entry_w[58:32];
    assign entry_a2_w = entry_w[90:64];
    always @(posedge clk_i) begin
        count_r <= words_w[508:506];
        next_r <= words_w[505:480];
    end
    wire [12:0] unused_words_w;
    assign unused_words_w = {words_w[511:509], entry_w[63:59], entry_w[95:91]};

    // Vertex RAM writes.
    assign vram_wr_en_o = beat_w && route_type_w == R_VERTEX;
    assign vram_wr_pos_o = route_rec_w[9:8];
    assign vram_wr_slot_o = route_rec_w[7:6];
    assign vram_wr_beat_o = beat_r;
    assign vram_wr_data_o = tlist_rdata_i;

    // spec 2.2 pixel state: w0 flags, w1-w2 scissor, w3-w4 offset, w8-w9 / w12-w13 texture;
    // spec 2.11: w16-w17 texture extension bits, w18-w19 linear size, w20-w21 pitch.
    reg [23:0] st_sxy_r;
    reg [23:0] st_swh_r;
    reg [31:0] st_factor_r;
    reg [31:0] st_units_r;
    reg [31:0] st_cfg0_r;
    reg [31:0] st_base0_r;
    reg [31:0] st_cfg1_r;
    reg [31:0] st_base1_r;
    reg [3:0] st_ext0_r;
    reg [3:0] st_ext1_r;
    reg [19:0] st_size0_r;
    reg [19:0] st_size1_r;
    reg [15:0] st_pitch0_r;
    reg [15:0] st_pitch1_r;
    wire state_beat_w;
    assign state_beat_w = beat_w && route_type_w == T_STATE;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            state_token_r <= 1'b0;
        end else if (gpu_stop_i) begin
            state_token_r <= 1'b0;
        end else begin
            if (state_capture_done_w) state_token_r <= 1'b1;
            if (tok_fire_w && emit_rec_w[2:0] == T_STATE) state_token_r <= 1'b0;
        end
    end
    always @(posedge clk_i) begin
        if (state_beat_w && beat_r == 2'd0) begin
            st_flags_r <= tlist_rdata_i[31:0];
            st_sxy_r <= tlist_rdata_i[55:32];
            st_swh_r <= tlist_rdata_i[87:64];
            st_factor_r <= tlist_rdata_i[127:96];
            st_units_r <= tlist_rdata_i[159:128];
        end
        if (state_beat_w && beat_r == 2'd1) begin
            st_cfg0_r <= tlist_rdata_i[31:0];
            st_base0_r <= tlist_rdata_i[63:32];
            st_cfg1_r <= tlist_rdata_i[159:128];
            st_base1_r <= tlist_rdata_i[191:160];
        end
        if (state_beat_w && beat_r == 2'd2) begin
            st_ext0_r <= tlist_rdata_i[3:0];
            st_ext1_r <= tlist_rdata_i[35:32];
            st_size0_r <= tlist_rdata_i[83:64];
            st_size1_r <= tlist_rdata_i[115:96];
            st_pitch0_r <= tlist_rdata_i[143:128];
            st_pitch1_r <= tlist_rdata_i[175:160];
        end
    end

    // ---------------------------------------------------------------- emit tokens
    wire emit_valid_w;
    assign emit_valid_w = rp_emit_r != rp_route_r;
    wire emit_token_w;
    assign emit_token_w = emit_rec_w[2:1] != 2'b11;
    assign tok_fire_w = emit_valid_w && emit_token_w && tok_ready_i;
    assign rp_emit_next_w = rp_emit_r + {4'b0, emit_valid_w && (!emit_token_w || tok_ready_i)};
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            rp_emit_r <= 5'd0;
        end else if (gpu_stop_i) begin
            rp_emit_r <= flush_done_w ? 5'd0 : rp_route_r;
        end else begin
            rp_emit_r <= rp_emit_next_w;
        end
    end
    assign tok_valid_o = emit_valid_w && emit_token_w && !gpu_stop_i;
    assign tok_type_o = emit_rec_w[2:0];
    assign tok_kind_o = emit_rec_w[11:10];
    assign tok_provoking_o = emit_rec_w[9:8];
    assign tok_slot_o = emit_rec_w[7:6];
    assign tok_ext_o = emit_rec_w[5];
    assign tok_tile_x_o = emit_rec_w[16:12];
    assign tok_tile_y_o = emit_rec_w[21:17];
    assign tok_addr_o = emit_addr_w;
    assign tok_target_w_o = emit_addr_w[11:0];
    assign tok_target_h_o = emit_addr_w[23:12];
    assign tok_depth24_o = emit_addr_w[24];
    assign tok_flags_o = st_flags_r;
    assign tok_scissor_xy_o = st_sxy_r;
    assign tok_scissor_wh_o = st_swh_r;
    assign tok_factor_o = st_factor_r;
    assign tok_units_o = st_units_r;
    assign tok_tex0_cfg_o = st_cfg0_r;
    assign tok_tex0_base_o = st_base0_r;
    assign tok_tex1_cfg_o = st_cfg1_r;
    assign tok_tex1_base_o = st_base1_r;
    assign tok_tex0_ext_o = st_ext0_r;
    assign tok_tex1_ext_o = st_ext1_r;
    assign tok_tex0_size_o = st_size0_r;
    assign tok_tex1_size_o = st_size1_r;
    assign tok_tex0_pitch_o = st_pitch0_r;
    assign tok_tex1_pitch_o = st_pitch1_r;
    wire [33:0] unused_rec_w;
    assign unused_rec_w = {emit_rec_w[31:22], emit_rec_w[4:3], route_rec_w[31:10]};

    // No bus read in flight (registered by the package top).
    assign quiet_o = reads_r == 5'd0 && !ar_valid_r;
endmodule
