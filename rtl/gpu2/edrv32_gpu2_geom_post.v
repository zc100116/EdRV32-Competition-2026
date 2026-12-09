// File: edrv32_gpu2_geom_post.v
// Spec: gpu-v2-spec 2.5 (frustum and user-plane distances, projection, Q4 RNE, vertex
//       records, emit); design 2026-12-08-gpu2-geom-rewrite section 4.
// Description: Output cache (128 slots x 8 rows, 4 DRM) and the post stages around one
//              FMA lane and the SFU's post port.
//              VA, in miss order: distances, inside, RCP(W) request.
//              VB, in miss order: projection and record of inside vertices with W > 0,
//              slot info (row 7: record flag, address, sx, sy).
//              P, in primitive order: emit when every vertex has a record; points without
//              a record are dropped; other primitives go to the clipper.
// Clock domain: clk_gpu.
module edrv32_gpu2_geom_post (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Frame and draw state (stable during a draw).
    input wire frame_valid_i,
    input wire [31:0] frame_vertex_i,
    input wire [31:0] frame_clip_i,
    input wire draw_begin_i,
    input wire [1:0] draw_size_i,
    input wire planes7_i,
    input wire extended_i,
    input wire flat_i,
    input wire [6:0] out_mask_i,
    input wire [31:0] near_i,
    input wire [31:0] far_i,
    input wire [31:0] sx_scale_i,
    input wire [31:0] sx_offset_i,
    input wire [31:0] sy_scale_i,
    input wire [31:0] sy_offset_i,
    input wire cull_enable_i,
    input wire [1:0] cull_face_i,
    input wire front_cw_i,
    input wire point_smooth_i,
    input wire [11:0] width_i,
    input wire [11:0] height_i,
    input wire [4:0] columns_i,
    input wire scissor_enable_i,
    input wire [11:0] scissor_x_i,
    input wire [11:0] scissor_y_i,
    input wire [11:0] scissor_width_i,
    input wire [11:0] scissor_height_i,
    input wire [31:0] pixel_i,

    // Engine outputs and vertex completion.
    input wire store_valid_i,
    input wire [6:0] store_vslot_i,
    input wire [2:0] store_out_i,
    input wire [127:0] store_data_i,
    input wire vdone_valid_i,
    input wire [6:0] vdone_vslot_i,

    // Primitive queue head from the index lookup.
    input wire prim_valid_i,
    output wire prim_pop_o,
    input wire [20:0] prim_vslot_i,
    input wire [7:0] prim_miss_i,

    // SFU post port (RCP).
    output wire sfu_valid_o,
    input wire sfu_ready_i,
    output wire [1:0] sfu_op_o,
    output wire [31:0] sfu_data_o,
    output wire [3:0] sfu_tag_o,
    input wire sfu_res_valid_i,
    input wire [3:0] sfu_res_tag_i,
    input wire [31:0] sfu_res_data_i,

    // Bin appends.
    output wire bin_valid_o,
    input wire bin_ready_i,
    output wire [7:0] bin_tile_o,
    output wire [95:0] bin_item_o,
    output wire [31:0] bin_pixel_o,
    input wire bin_done_i,

    // Record staging and commit (edrv32_gpu2_geom_record).
    output wire rec_wr_valid_o,
    output wire rec_wr_buf_o,
    output wire [1:0] rec_wr_beat_o,
    output wire [7:0] rec_wr_mask_o,
    output wire [255:0] rec_wr_data_o,
    output wire rec_commit_o,
    output wire rec_commit_buf_o,
    output wire [31:0] rec_commit_addr_o,
    output wire rec_commit_three_o,
    input wire [1:0] rec_free_i,
    input wire rec_idle_i,

    // Events: emitted triangle with nonzero area.
    output wire tri_event_o,

    // Control and status.
    output wire const_ready_o,
    output wire idle_o
);
    localparam [31:0] ONE = 32'h3f800000;
    localparam [31:0] HALF = 32'h3f000000;
    localparam [2:0] R_POS = 3'd0;
    localparam [2:0] R_COLOR = 3'd1;
    localparam [2:0] R_BACK = 3'd2;
    localparam [2:0] R_TEX0 = 3'd3;
    localparam [2:0] R_TEX1 = 3'd4;
    localparam [2:0] R_FOG = 3'd5;
    localparam [2:0] R_CLIP = 3'd6;
    localparam [2:0] R_INFO = 3'd7;
    // Cache read clients.
    localparam [1:0] C_VA = 2'd0;
    localparam [1:0] C_VB = 2'd1;
    localparam [1:0] C_P = 2'd2;
    localparam [1:0] C_CLIP = 2'd3;

    integer k;

    // ------------------------------------------------------------------
    // Output cache: row {slot, output}; engine stores have the write port first.
    // ------------------------------------------------------------------
    reg info_pend_r;
    reg [6:0] info_slot_r;
    reg [91:0] info_data_r;
    wire info_write_w = info_pend_r && !store_valid_i;
    wire [9:0] cache_wr_addr_w = store_valid_i ? {store_vslot_i, store_out_i} :
        {info_slot_r, R_INFO};
    wire [127:0] cache_wr_data_w = store_valid_i ? store_data_i : {36'd0, info_data_r};
    reg [9:0] rd_addr_r;
    reg rd_pool_r;
    reg rd_pool1_r;
    reg [4:0] rd_tag_r;
    reg rd_valid_r;
    reg [4:0] rd_tag1_r;
    reg rd_valid1_r;
    reg [4:0] q_tag_r;
    reg q_valid_r;
    reg [127:0] q_data_r;
    wire [143:0] cache_q_w;
    genvar gb;
    generate
        for (gb = 0; gb < 4; gb = gb + 1) begin : g_cache
            edrv32_ram_gpu2_sdp36 u_cache (
                .clk_i(clk_i),
                .wr_en_i(store_valid_i || info_write_w),
                .wr_addr_i(cache_wr_addr_w),
                .wr_data_i({4'd0, cache_wr_data_w[gb*32 +: 32]}),
                .rd_en_i(1'b1),
                .rd_addr_i(rd_addr_r),
                .rd_data_o(cache_q_w[gb*36 +: 36])
            );
        end
    endgenerate
    wire unused_cache_w = ^{cache_q_w[143:140], cache_q_w[107:104], cache_q_w[71:68],
        cache_q_w[35:32]};

    // Clip vertex pool: 14 entries x 8 keys, row {entry, key}; word writes from the clipper.
    wire cl_wr_valid_w;
    wire [3:0] cl_wr_entry_w;
    wire [2:0] cl_wr_key_w;
    wire [1:0] cl_wr_comp_w;
    wire [31:0] cl_wr_data_w;
    wire [255:0] pool_q_w;
    genvar gp;
    generate
        for (gp = 0; gp < 8; gp = gp + 1) begin : g_pool
            // Column gp % 4, entries 8 * (gp / 4) and up.
            localparam [1:0] COL = gp[1:0];
            localparam HIGH = gp / 4;
            edrv32_ram_gpu2_tile_64x32 u_pool (
                .clk_i(clk_i),
                .wr_en_i(cl_wr_valid_w && (cl_wr_comp_w == COL) &&
                    (cl_wr_entry_w[3] == HIGH[0])),
                .wr_addr_i({cl_wr_entry_w[2:0], cl_wr_key_w}),
                .wr_data_i(cl_wr_data_w),
                .rd_en_i(1'b1),
                .rd_addr_i(rd_addr_r[5:0]),
                .rd_data_o(pool_q_w[gp*32 +: 32])
            );
        end
    endgenerate
    reg pool_hi1_r;

    // Vertex id to row source: ids 0-2 are the primitive's slots, 3-16 pool entries.
    function [10:0] vertex_row;
        input [4:0] id_i;
        input [2:0] key_i;
        input [20:0] slots_i;
        begin
            if (id_i == 5'd0) vertex_row = {1'b0, slots_i[6:0], key_i};
            else if (id_i == 5'd1) vertex_row = {1'b0, slots_i[13:7], key_i};
            else if (id_i == 5'd2) vertex_row = {1'b0, slots_i[20:14], key_i};
            else vertex_row = {4'b1000, id_i[3:0] - 4'd3, key_i};
        end
    endfunction

    // Read requests ({pool, row}): P, clipper, VB, VA.
    wire va_rq_w;
    wire [9:0] va_rq_addr_w;
    wire vb_rq_w;
    wire [10:0] vb_rq_addr_w;
    wire p_rq_w;
    wire [9:0] p_rq_addr_w;
    wire cl_rq_w;
    wire [10:0] cl_rq_addr_w;
    wire p_gnt_w = p_rq_w;
    wire cl_gnt_w = cl_rq_w && !p_rq_w;
    wire vb_gnt_w = vb_rq_w && !p_rq_w && !cl_rq_w;
    wire va_gnt_w = va_rq_w && !p_rq_w && !cl_rq_w && !vb_rq_w;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            rd_valid_r <= 1'b0;
            rd_valid1_r <= 1'b0;
            q_valid_r <= 1'b0;
        end else begin
            rd_valid_r <= p_gnt_w || cl_gnt_w || vb_gnt_w || va_gnt_w;
            rd_valid1_r <= rd_valid_r;
            q_valid_r <= rd_valid1_r;
        end
    end
    always @(posedge clk_i) begin
        if (p_gnt_w) begin
            {rd_pool_r, rd_addr_r} <= {1'b0, p_rq_addr_w};
            rd_tag_r <= {C_P, p_rq_addr_w[2:0]};
        end else if (cl_gnt_w) begin
            {rd_pool_r, rd_addr_r} <= cl_rq_addr_w;
            rd_tag_r <= {C_CLIP, cl_rq_addr_w[2:0]};
        end else if (vb_gnt_w) begin
            {rd_pool_r, rd_addr_r} <= vb_rq_addr_w;
            rd_tag_r <= {C_VB, vb_rq_addr_w[2:0]};
        end else begin
            {rd_pool_r, rd_addr_r} <= {1'b0, va_rq_addr_w};
            rd_tag_r <= {C_VA, va_rq_addr_w[2:0]};
        end
        rd_tag1_r <= rd_tag_r;
        rd_pool1_r <= rd_pool_r;
        pool_hi1_r <= rd_addr_r[6];
        q_tag_r <= rd_tag1_r;
        if (rd_pool1_r) begin
            q_data_r <= pool_hi1_r ? pool_q_w[255:128] : pool_q_w[127:0];
        end else begin
            q_data_r <= {cache_q_w[139:108], cache_q_w[103:72], cache_q_w[67:36],
                cache_q_w[31:0]};
        end
    end
    wire va_resp_w = q_valid_r && (q_tag_r[4:3] == C_VA);
    wire vb_resp_w = q_valid_r && (q_tag_r[4:3] == C_VB);
    wire p_resp_w = q_valid_r && (q_tag_r[4:3] == C_P);
    wire cl_resp_w = q_valid_r && (q_tag_r[4:3] == C_CLIP);

    // ------------------------------------------------------------------
    // FMA lane: VB (fixed schedule) and the depth constants first, then VA.
    // ADD = FMA(a, 1, b); MUL = FMA(a, b, +-0 with the product sign).
    // ------------------------------------------------------------------
    reg lane_valid_w;
    reg [31:0] lane_a_w;
    reg [31:0] lane_b_w;
    reg [31:0] lane_c_w;
    reg [7:0] lane_tag_w;
    wire lane_out_valid_w;
    wire [31:0] lane_out_w;
    reg [9*8-1:0] lane_tag_pipe_r;
    reg [8:0] lane_va_pipe_r;
    reg [8:0] lane_cl_pipe_r;
    wire cl_ln_valid_w;
    wire [31:0] cl_ln_a_w;
    wire [31:0] cl_ln_b_w;
    wire [31:0] cl_ln_c_w;
    wire [7:0] cl_ln_tag_w;
    edrv32_gpu2_geom_fma u_lane (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .in_valid_i(lane_valid_w),
        .in_a_i(lane_a_w),
        .in_b_i(lane_b_w),
        .in_c_i(lane_c_w),
        .out_valid_o(lane_out_valid_w),
        .out_data_o(lane_out_w)
    );
    wire unused_lane_w = lane_out_valid_w;

    // ------------------------------------------------------------------
    // Depth constants at draw start: (far - near) / 2 and (far + near) / 2.
    // ------------------------------------------------------------------
    reg [4:0] dc_t_r;
    reg dc_run_r;
    reg dc_ready_r;
    reg [31:0] depth_scale_r;
    reg [31:0] depth_offset_r;
    assign const_ready_o = dc_ready_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            dc_run_r <= 1'b0;
            dc_ready_r <= 1'b0;
            dc_t_r <= 5'd0;
        end else if (draw_begin_i) begin
            dc_run_r <= 1'b1;
            dc_ready_r <= 1'b0;
            dc_t_r <= 5'd0;
        end else if (dc_run_r) begin
            dc_t_r <= dc_t_r + 5'd1;
            if (dc_t_r == 5'd19) begin
                dc_run_r <= 1'b0;
                dc_ready_r <= 1'b1;
            end
        end
    end
    always @(posedge clk_i) begin
        if (dc_run_r && dc_t_r == 5'd18) depth_scale_r <= lane_out_w;
        if (dc_run_r && dc_t_r == 5'd19) depth_offset_r <= lane_out_w;
    end

    // ------------------------------------------------------------------
    // VA: distances and RCP request per slot, in miss order.
    // ------------------------------------------------------------------
    localparam [2:0] VA_IDLE = 3'd0;
    localparam [2:0] VA_READ = 3'd1;
    localparam [2:0] VA_WAIT = 3'd2;
    localparam [2:0] VA_ISSUE = 3'd3;
    localparam [2:0] VA_DRAIN = 3'd4;
    localparam [2:0] VA_PUSH = 3'd5;
    reg [2:0] va_state_r;
    reg [7:0] va_count_r;
    wire [6:0] va_slot_w = va_count_r[6:0];
    // Engine completion per slot as a generation bit: miss m done <=> vdone_r[m % 128] ==
    // !m[7]. Outstanding misses lie in [va_count, va_count + 62] (lookup window), so a
    // completing slot's generation follows from va_count; no clearing is needed.
    reg [127:0] vdone_r;
    wire va_vdone_w = vdone_r[va_slot_w] != va_count_r[7];
    wire vdone_gen_w = va_count_r[7] ^ (vdone_vslot_i < va_count_r[6:0]);
    reg va_rq_clip_r;
    reg va_rq_done_r;
    reg [1:0] va_got_r;
    reg [127:0] va_pos_r;
    reg va_clip_ok_r;
    reg [2:0] va_plane_r;
    reg [5:0] va_nonneg_r;
    reg va_sfu_sent_r;
    wire vq_space_w;
    assign va_rq_w = (va_state_r == VA_READ) && !va_rq_done_r;
    assign va_rq_addr_w = {va_slot_w, va_rq_clip_r ? R_CLIP : R_POS};
    wire va_lane_w;
    wire va_sfu_gnt_w;
    wire vb_jrcp_gnt_w;
    // Plane p: W + (p odd ? -c : c), c = position[p / 2] (model geometry.distance).
    reg [31:0] va_comp_w;
    always @(*) begin
        case (va_plane_r[2:1])
            2'd0: va_comp_w = va_pos_r[31:0];
            2'd1: va_comp_w = va_pos_r[63:32];
            default: va_comp_w = va_pos_r[95:64];
        endcase
    end
    wire [31:0] va_w_w = va_pos_r[127:96];
    wire va_w_positive_w = !va_w_w[31] && (va_w_w[30:0] != 31'd0);
    wire va_inside_w = (&va_nonneg_r) && va_clip_ok_r;
    wire va_sfu_w = (va_state_r == VA_ISSUE) && !va_sfu_sent_r;
    wire va_lane_res_w = lane_va_pipe_r[8];
    wire [2:0] va_res_plane_w = lane_tag_pipe_r[66:64];
    wire res_nonneg_w = !lane_out_w[31] || (lane_out_w[30:0] == 31'd0);

    // ------------------------------------------------------------------
    // VA -> VB queue: {slot, record flag}, four entries.
    // ------------------------------------------------------------------
    reg [31:0] vq_data_r;
    reg [2:0] vq_count_r;
    wire va_push_w = va_state_r == VA_PUSH;
    wire vb_pop_w;
    assign vq_space_w = vq_count_r != 3'd4;
    wire [7:0] vq_head_w = vq_data_r[7:0];
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            vq_count_r <= 3'd0;
        end else begin
            vq_count_r <= vq_count_r + {2'd0, va_push_w} - {2'd0, vb_pop_w};
        end
    end
    always @(posedge clk_i) begin
        // Shift out at the head; push at position count (after a pop: count - 1).
        for (k = 0; k < 4; k = k + 1) begin
            if (va_push_w && ((vb_pop_w ? vq_count_r - 3'd1 : vq_count_r) == k[2:0])) begin
                vq_data_r[k*8 +: 8] <= {va_slot_w, va_inside_w && va_w_positive_w};
            end else if (vb_pop_w) begin
                vq_data_r[k*8 +: 8] <= (k == 3) ? 8'd0 : vq_data_r[(k+1)*8 +: 8];
            end
        end
    end

    // SFU results are registered here first and the tag decoded into strobes (cross-unit
    // signal registered at the receiver): VA RCP by slot (tags 0-7), clipper (8), VB job (9).
    reg [7:0] sr_rcp_r;
    reg sr_clip_r;
    reg sr_job_r;
    reg [31:0] sr_data_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            sr_rcp_r <= 8'd0;
            sr_clip_r <= 1'b0;
            sr_job_r <= 1'b0;
        end else begin
            for (k = 0; k < 8; k = k + 1) begin
                sr_rcp_r[k] <= sfu_res_valid_i && (sfu_res_tag_i == k[3:0]);
            end
            sr_clip_r <= sfu_res_valid_i && (sfu_res_tag_i == 4'd8);
            sr_job_r <= sfu_res_valid_i && (sfu_res_tag_i == 4'd9);
        end
    end
    always @(posedge clk_i) begin
        sr_data_r <= sfu_res_data_i;
    end

    // RCP results by tag (slot[2:0]).
    reg [255:0] rcp_r;
    reg [7:0] rcp_valid_r;

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            va_state_r <= VA_IDLE;
            va_count_r <= 8'd0;
            vdone_r <= 128'd0;
            lane_va_pipe_r <= 9'd0;
        end else begin
            lane_va_pipe_r <= {lane_va_pipe_r[7:0], va_lane_w};
            for (k = 0; k < 128; k = k + 1) begin
                if (vdone_valid_i && vdone_vslot_i == k[6:0]) vdone_r[k] <= !vdone_gen_w;
            end
            case (va_state_r)
                VA_IDLE: begin
                    if (va_vdone_w && vq_space_w && dc_ready_r && !rcp_valid_r[va_slot_w[2:0]])
                        va_state_r <= VA_READ;
                end
                VA_READ: if (va_gnt_w && (va_rq_clip_r || !planes7_i)) va_state_r <= VA_WAIT;
                VA_WAIT: if (va_got_r == 2'd0) va_state_r <= VA_ISSUE;
                VA_ISSUE: begin
                    if (va_plane_r == 3'd6 && (va_sfu_sent_r || va_sfu_gnt_w))
                        va_state_r <= VA_DRAIN;
                end
                VA_DRAIN: if (lane_va_pipe_r == 9'd0) va_state_r <= VA_PUSH;
                default: begin
                    va_state_r <= VA_IDLE;
                    va_count_r <= va_count_r + 8'd1;
                end
            endcase
        end
    end
    always @(posedge clk_i) begin
        if (va_state_r == VA_IDLE) begin
            va_rq_clip_r <= 1'b0;
            va_rq_done_r <= 1'b0;
            va_got_r <= planes7_i ? 2'd2 : 2'd1;
            va_plane_r <= 3'd0;
            va_sfu_sent_r <= 1'b0;
            va_clip_ok_r <= 1'b1;
        end
        if (va_gnt_w) begin
            if (va_rq_clip_r || !planes7_i) va_rq_done_r <= 1'b1;
            va_rq_clip_r <= 1'b1;
        end
        if (va_resp_w) begin
            va_got_r <= va_got_r - 2'd1;
            if (q_tag_r[2:0] == R_POS) va_pos_r <= q_data_r;
            // Plane 6 distance is the user clip output x.
            else va_clip_ok_r <= !q_data_r[31] || (q_data_r[30:0] == 31'd0);
        end
        if (va_lane_w) va_plane_r <= va_plane_r + 3'd1;
        if (va_sfu_gnt_w) va_sfu_sent_r <= 1'b1;
        if (va_lane_res_w) begin
            for (k = 0; k < 6; k = k + 1) begin
                if (va_res_plane_w == k[2:0]) va_nonneg_r[k] <= res_nonneg_w;
            end
        end
    end
    wire unused_va_w = ^{out_mask_i[6], out_mask_i[0]};

    // ------------------------------------------------------------------
    // VB: projection and record, one vertex at a time.
    // ------------------------------------------------------------------
    localparam [2:0] VB_IDLE = 3'd0;
    localparam [2:0] VB_READ = 3'd1;
    localparam [2:0] VB_LANE = 3'd2;
    localparam [2:0] VB_FINAL = 3'd3;
    localparam [2:0] VB_INFO = 3'd4;
    localparam [2:0] VB_JPOS = 3'd5;
    localparam [2:0] VB_JRCP = 3'd6;
    localparam [2:0] VB_JDONE = 3'd7;
    reg [2:0] vb_state_r;
    // Clip job: record of a clipped-polygon vertex (id) at the clip address.
    wire job_valid_w;
    wire [4:0] job_id_w;
    wire [4:0] job_prov_w;
    reg vb_job_r;
    reg [4:0] vb_job_id_r;
    reg [4:0] vb_job_prov_r;
    reg vb_jsent_r;
    reg vb_jrcp_sent_r;
    reg [31:0] vb_w_r;
    reg [7:0] vb_count_r;
    reg [6:0] vb_slot_r;
    reg vb_rec_r;
    reg vb_buf_r;
    reg [2:0] vb_rq_row_r;
    reg vb_rq_done_r;
    reg [2:0] vb_got_r;
    reg [4:0] vb_t_r;
    reg [31:0] vb_r_r;
    reg [95:0] vb_pos_r;
    reg [95:0] vb_tex0_r;
    reg [95:0] vb_tex1_r;
    reg [31:0] vb_depth_r;
    reg [31:0] vb_sx_r;
    reg [31:0] vb_sy_r;
    reg [1:0] vb_q4_got_r;
    reg [31:0] vertex_addr_r;
    reg [26:0] vb_rec_addr_r;
    reg [31:0] clip_addr_r;
    wire [31:0] head_rcp_w = rcp_r[vq_head_w[3:1]*32 +: 32];
    wire vb_head_ok_w = (vq_count_r != 3'd0) && (vb_state_r == VB_IDLE);
    // Every VA entry has an RCP in flight; it is consumed here even without a record.
    wire vb_job_start_w = (vb_state_r == VB_IDLE) && job_valid_w && rec_free_i[vb_buf_r];
    wire vb_start_w = vb_head_ok_w && !job_valid_w && rcp_valid_r[vq_head_w[3:1]] &&
        (!vq_head_w[0] || rec_free_i[vb_buf_r]);
    wire vb_jrcp_ok_w = sr_job_r;
    // Rows read: position, color, fog, tex0, tex1, then back color when extended.
    wire [2:0] vb_last_row_w = extended_i ? R_BACK : R_FOG;
    assign vb_rq_w = ((vb_state_r == VB_READ) && !vb_rq_done_r) ||
        ((vb_state_r == VB_JPOS) && !vb_jsent_r);
    // Flat shading: clipped vertices take color and back color of the provoking original.
    wire vb_from_prov_w = flat_i && (vb_rq_row_r == R_COLOR || vb_rq_row_r == R_BACK);
    assign vb_rq_addr_w = vb_job_r ? vertex_row(vb_from_prov_w ? vb_job_prov_r : vb_job_id_r,
        vb_rq_row_r, prim_vslot_i) : {1'b0, vb_slot_r, vb_rq_row_r};
    reg [2:0] vb_next_row_w;
    always @(*) begin
        case (vb_rq_row_r)
            R_POS: vb_next_row_w = R_COLOR;
            R_COLOR: vb_next_row_w = R_TEX0;
            R_TEX0: vb_next_row_w = R_TEX1;
            R_TEX1: vb_next_row_w = R_FOG;
            default: vb_next_row_w = R_BACK;
        endcase
    end
    // Lane schedule (t = vb_t_r): 0-2 x/y/z * r; 3-8 texture * r; 9-11 sx, sy, depth FMAs.
    wire vb_tex0_on_w = out_mask_i[3];
    wire vb_tex1_on_w = out_mask_i[4];
    reg vb_lane_w;
    always @(*) begin
        vb_lane_w = 1'b0;
        if (vb_state_r == VB_LANE) begin
            if (vb_t_r <= 5'd2) vb_lane_w = 1'b1;
            else if (vb_t_r <= 5'd5) vb_lane_w = vb_tex0_on_w;
            else if (vb_t_r <= 5'd8) vb_lane_w = vb_tex1_on_w;
            else if (vb_t_r <= 5'd11) vb_lane_w = 1'b1;
        end
    end
    reg [31:0] vb_mul_w;
    always @(*) begin
        case (vb_t_r)
            5'd0: vb_mul_w = vb_pos_r[31:0];
            5'd1: vb_mul_w = vb_pos_r[63:32];
            5'd2: vb_mul_w = vb_pos_r[95:64];
            5'd3: vb_mul_w = vb_tex0_r[31:0];
            5'd4: vb_mul_w = vb_tex0_r[63:32];
            5'd5: vb_mul_w = vb_tex0_r[95:64];
            5'd6: vb_mul_w = vb_tex1_r[31:0];
            5'd7: vb_mul_w = vb_tex1_r[63:32];
            default: vb_mul_w = vb_tex1_r[95:64];
        endcase
    end

    // Lane input selection: depth constants, VB, clipper, VA.
    wire cl_ln_gnt_w = cl_ln_valid_w && !dc_run_r && !vb_lane_w;
    assign va_lane_w = (va_state_r == VA_ISSUE) && (va_plane_r != 3'd6) && !vb_lane_w &&
        !dc_run_r && !cl_ln_valid_w;
    always @(*) begin
        lane_valid_w = 1'b0;
        lane_a_w = 32'd0;
        lane_b_w = ONE;
        lane_c_w = 32'd0;
        lane_tag_w = 8'd0;
        if (dc_run_r) begin
            if (dc_t_r <= 5'd1) begin
                // ADD(far, -near), ADD(far, near).
                lane_valid_w = 1'b1;
                lane_a_w = far_i;
                lane_c_w = (dc_t_r == 5'd0) ? (near_i ^ 32'h80000000) : near_i;
            end else if (dc_t_r == 5'd9 || dc_t_r == 5'd10) begin
                lane_valid_w = 1'b1;
                lane_a_w = lane_out_w;
                lane_b_w = HALF;
                lane_c_w = {lane_out_w[31], 31'd0};
            end
        end else if (vb_lane_w) begin
            lane_valid_w = 1'b1;
            if (vb_t_r <= 5'd8) begin
                lane_a_w = vb_mul_w;
                lane_b_w = vb_r_r;
                lane_c_w = {vb_mul_w[31] ^ vb_r_r[31], 31'd0};
            end else begin
                lane_a_w = lane_out_w;
                case (vb_t_r)
                    5'd9: begin
                        lane_b_w = sx_scale_i;
                        lane_c_w = sx_offset_i;
                    end
                    5'd10: begin
                        lane_b_w = sy_scale_i;
                        lane_c_w = sy_offset_i;
                    end
                    default: begin
                        lane_b_w = depth_scale_r;
                        lane_c_w = depth_offset_r;
                    end
                endcase
            end
        end else if (cl_ln_gnt_w) begin
            lane_valid_w = 1'b1;
            lane_a_w = cl_ln_a_w;
            lane_b_w = cl_ln_b_w;
            lane_c_w = cl_ln_c_w;
            lane_tag_w = cl_ln_tag_w;
        end else if (va_lane_w) begin
            lane_valid_w = 1'b1;
            lane_a_w = va_w_w;
            lane_c_w = va_comp_w ^ {va_plane_r[0], 31'd0};
            lane_tag_w = {5'd0, va_plane_r};
        end
    end
    always @(posedge clk_i) begin
        lane_tag_pipe_r <= {lane_tag_pipe_r[63:0], lane_tag_w};
    end
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) lane_cl_pipe_r <= 9'd0;
        else lane_cl_pipe_r <= {lane_cl_pipe_r[7:0], cl_ln_gnt_w};
    end

    // q4 conversion of sx and sy (lane results at t = 18 and 19).
    wire q4_valid_w;
    wire [31:0] q4_data_w;
    edrv32_gpu2_geom_q4 u_q4 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .req_valid_i((vb_state_r == VB_LANE) && (vb_t_r == 5'd18 || vb_t_r == 5'd19)),
        .req_data_i(lane_out_w),
        .resp_valid_o(q4_valid_w),
        .resp_data_o(q4_data_w)
    );

    // Record staging writes.
    reg st_valid_w;
    reg [1:0] st_beat_w;
    reg [7:0] st_mask_w;
    reg [255:0] st_data_w;
    always @(*) begin
        st_valid_w = 1'b0;
        st_beat_w = 2'd0;
        st_mask_w = 8'd0;
        st_data_w = 256'd0;
        if (vb_resp_w) begin
            case (q_tag_r[2:0])
                R_COLOR: begin
                    st_valid_w = 1'b1;
                    st_beat_w = 2'd1;
                    st_mask_w = 8'b0011_1100;
                    st_data_w[191:64] = out_mask_i[1] ? q_data_r : 128'd0;
                end
                R_FOG: begin
                    st_valid_w = 1'b1;
                    st_beat_w = 2'd1;
                    st_mask_w = 8'b1100_0000;
                    st_data_w[223:192] = out_mask_i[5] ? q_data_r[31:0] : 32'd0;
                end
                R_BACK: begin
                    st_valid_w = 1'b1;
                    st_beat_w = 2'd2;
                    st_mask_w = 8'b1111_1111;
                    st_data_w[127:0] = out_mask_i[2] ? q_data_r : 128'd0;
                end
                default: st_valid_w = 1'b0;
            endcase
        end else if ((vb_state_r == VB_LANE) && vb_t_r >= 5'd12 && vb_t_r <= 5'd17) begin
            // Texture products, zero when the output is not written.
            st_valid_w = 1'b1;
            st_beat_w = (vb_t_r <= 5'd15) ? 2'd0 : 2'd1;
            st_mask_w = 8'd1 << ((vb_t_r <= 5'd15) ? vb_t_r - 5'd8 : vb_t_r - 5'd16);
            st_data_w = {8{((vb_t_r <= 5'd14) ? vb_tex0_on_w : vb_tex1_on_w) ?
                lane_out_w : 32'd0}};
        end else if (vb_state_r == VB_FINAL) begin
            st_valid_w = 1'b1;
            st_mask_w = 8'b0000_1111;
            st_data_w[127:0] = {vb_r_r, vb_depth_r, vb_sy_r, vb_sx_r};
        end
    end
    wire vb_commit_w = vb_state_r == VB_FINAL;
    wire [31:0] vb_rec_addr_w = vb_job_r ? clip_addr_r : vertex_addr_r;

    assign vb_pop_w = (vb_state_r == VB_INFO) && !info_pend_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            vb_state_r <= VB_IDLE;
            vb_count_r <= 8'd0;
            vb_buf_r <= 1'b0;
            info_pend_r <= 1'b0;
            rcp_valid_r <= 8'd0;
        end else begin
            rcp_valid_r <= rcp_valid_r | sr_rcp_r;
            if (info_write_w) info_pend_r <= 1'b0;
            case (vb_state_r)
                VB_IDLE: begin
                    if (vb_job_start_w) begin
                        vb_state_r <= VB_JPOS;
                    end else if (vb_start_w) begin
                        vb_state_r <= vq_head_w[0] ? VB_READ : VB_INFO;
                        info_pend_r <= !vq_head_w[0];
                        rcp_valid_r[vq_head_w[3:1]] <= 1'b0;
                    end
                end
                VB_READ: if (vb_got_r == 3'd0 && vb_rq_done_r) vb_state_r <= VB_LANE;
                VB_LANE: if (vb_q4_got_r == 2'd2 && vb_t_r > 5'd20) vb_state_r <= VB_FINAL;
                VB_FINAL: begin
                    vb_state_r <= vb_job_r ? VB_JDONE : VB_INFO;
                    info_pend_r <= !vb_job_r;
                    vb_buf_r <= !vb_buf_r;
                end
                VB_JPOS: if (vb_resp_w) vb_state_r <= VB_JRCP;
                VB_JRCP: if (vb_jrcp_ok_w) vb_state_r <= VB_READ;
                VB_JDONE: vb_state_r <= VB_IDLE;
                default: begin
                    if (!info_pend_r) begin
                        vb_state_r <= VB_IDLE;
                        vb_count_r <= vb_count_r + 8'd1;
                    end
                end
            endcase
        end
    end
    always @(posedge clk_i) begin
        if (frame_valid_i) begin
            vertex_addr_r <= frame_vertex_i;
            clip_addr_r <= frame_clip_i;
        end else if (draw_begin_i && extended_i) begin
            // Extended records start on 128 B (model geometry.draw).
            vertex_addr_r <= (vertex_addr_r + 32'd127) & 32'hffffff80;
            clip_addr_r <= (clip_addr_r + 32'd127) & 32'hffffff80;
        end else if (vb_commit_w && !vb_job_r) begin
            vertex_addr_r <= vertex_addr_r + (extended_i ? 32'd128 : 32'd64);
        end else if (vb_commit_w) begin
            clip_addr_r <= clip_addr_r + (extended_i ? 32'd128 : 32'd64);
        end
        for (k = 0; k < 8; k = k + 1) begin
            if (sr_rcp_r[k]) rcp_r[k*32 +: 32] <= sr_data_r;
        end
        if (vb_job_start_w) begin
            vb_job_r <= 1'b1;
            vb_job_id_r <= job_id_w;
            vb_job_prov_r <= job_prov_w;
            vb_jsent_r <= 1'b0;
            vb_jrcp_sent_r <= 1'b0;
            vb_rq_row_r <= R_POS;
        end
        if (vb_state_r == VB_JPOS && vb_gnt_w) vb_jsent_r <= 1'b1;
        if (vb_state_r == VB_JPOS && vb_resp_w) vb_w_r <= q_data_r[127:96];
        if (vb_state_r == VB_JRCP && vb_jrcp_ok_w) begin
            vb_r_r <= sr_data_r;
            vb_rq_row_r <= R_POS;
            vb_rq_done_r <= 1'b0;
            vb_got_r <= extended_i ? 3'd6 : 3'd5;
            vb_t_r <= 5'd0;
            vb_q4_got_r <= 2'd0;
        end
        if (vb_jrcp_gnt_w) vb_jrcp_sent_r <= 1'b1;
        if (vb_start_w) begin
            vb_job_r <= 1'b0;
            vb_slot_r <= vq_head_w[7:1];
            vb_rec_r <= vq_head_w[0];
            vb_r_r <= head_rcp_w;
            vb_rq_row_r <= R_POS;
            vb_rq_done_r <= 1'b0;
            vb_got_r <= extended_i ? 3'd6 : 3'd5;
            vb_t_r <= 5'd0;
            vb_q4_got_r <= 2'd0;
            if (!vq_head_w[0]) begin
                info_slot_r <= vq_head_w[7:1];
                info_data_r <= 92'd0;
            end
        end
        if (vb_gnt_w && vb_state_r == VB_READ) begin
            vb_rq_row_r <= vb_next_row_w;
            if (vb_rq_row_r == vb_last_row_w) vb_rq_done_r <= 1'b1;
        end
        if (vb_resp_w && vb_state_r == VB_READ) begin
            vb_got_r <= vb_got_r - 3'd1;
            case (q_tag_r[2:0])
                R_POS: vb_pos_r <= q_data_r[95:0];
                R_TEX0: vb_tex0_r <= {q_data_r[127:96], q_data_r[63:0]};
                R_TEX1: vb_tex1_r <= {q_data_r[127:96], q_data_r[63:0]};
                default: vb_pos_r <= vb_pos_r;
            endcase
        end
        if (vb_state_r == VB_LANE) vb_t_r <= (vb_t_r == 5'd31) ? vb_t_r : vb_t_r + 5'd1;
        if ((vb_state_r == VB_LANE) && vb_t_r == 5'd20) vb_depth_r <= lane_out_w;
        if (q4_valid_w) begin
            vb_q4_got_r <= vb_q4_got_r + 2'd1;
            if (vb_q4_got_r == 2'd0) vb_sx_r <= q4_data_w;
            else vb_sy_r <= q4_data_w;
        end
        if (vb_state_r == VB_FINAL) begin
            info_slot_r <= vb_slot_r;
            info_data_r <= {1'b1, vertex_addr_r[31:5], vb_sy_r, vb_sx_r};
            vb_rec_addr_r <= vb_rec_addr_w[31:5];
        end
    end
    wire unused_vb_w = vb_rec_r;

    // ------------------------------------------------------------------
    // SFU post port: VA's RCP(W), tag {0, slot[2:0]}.
    // ------------------------------------------------------------------
    // Clipper (tag 8), VB clip job (tag 9), then VA (tags 0-7).
    wire cl_sf_valid_w;
    wire [31:0] cl_sf_data_w;
    wire vb_jrcp_w = (vb_state_r == VB_JRCP) && !vb_jrcp_sent_r;
    assign vb_jrcp_gnt_w = vb_jrcp_w && !cl_sf_valid_w && sfu_ready_i;
    assign va_sfu_gnt_w = va_sfu_w && !cl_sf_valid_w && !vb_jrcp_w && sfu_ready_i;
    assign sfu_valid_o = cl_sf_valid_w || vb_jrcp_w || va_sfu_w;
    assign sfu_op_o = 2'd0;
    assign sfu_data_o = cl_sf_valid_w ? cl_sf_data_w : vb_jrcp_w ? vb_w_r : va_w_w;
    assign sfu_tag_o = cl_sf_valid_w ? 4'd8 : vb_jrcp_w ? 4'd9 : {1'b0, va_slot_w[2:0]};

    // ------------------------------------------------------------------
    // P: primitives in order once VB has passed their last miss.
    // ------------------------------------------------------------------
    localparam [3:0] P_IDLE = 4'd0;
    localparam [3:0] P_READ = 4'd1;
    localparam [3:0] P_WAIT = 4'd2;
    localparam [3:0] P_DECIDE = 4'd3;
    localparam [3:0] P_EMIT = 4'd4;
    localparam [3:0] P_POP = 4'd5;
    localparam [3:0] P_CLIP = 4'd6;
    localparam [3:0] P_CWAIT = 4'd7;
    localparam [3:0] P_CV = 4'd8;
    localparam [3:0] P_CJOB = 4'd9;
    localparam [3:0] P_CJWAIT = 4'd10;
    localparam [3:0] P_CADD = 4'd11;
    localparam [3:0] P_CEMIT = 4'd12;
    localparam [3:0] P_CORIG = 4'd13;
    localparam [3:0] P_CORESP = 4'd14;
    reg [3:0] p_state_r;
    reg [1:0] p_rq_r;
    reg [1:0] p_got_r;
    reg [1:0] p_resp_r;
    reg [95:0] p_x_r;
    reg [95:0] p_y_r;
    reg [80:0] p_addr_r;
    reg [2:0] p_rec_r;
    wire [7:0] p_ahead_w = vb_count_r - prim_miss_i;
    wire p_ready_w = prim_valid_i && !p_ahead_w[7];
    wire unused_p_w = ^{p_ahead_w[6:0]};
    reg [4:0] p_cid_w;
    reg [1:0] p_cid_r;
    assign p_rq_w = (p_state_r == P_READ) || (p_state_r == P_CORIG);
    wire [1:0] p_rq_sel_w = (p_state_r == P_CORIG) ? p_cid_r : p_rq_r;
    assign p_rq_addr_w = {(p_rq_sel_w == 2'd0) ? prim_vslot_i[6:0] :
        (p_rq_sel_w == 2'd1) ? prim_vslot_i[13:7] : prim_vslot_i[20:14], R_INFO};
    wire emit_ready_w;
    wire emit_idle_w;
    wire [2:0] p_need_w = (draw_size_i == 2'd3) ? 3'b111 :
        (draw_size_i == 2'd2) ? 3'b011 : 3'b001;
    wire p_all_w = (p_rec_r & p_need_w) == p_need_w;
    assign prim_pop_o = p_state_r == P_POP;

    // Clipped primitives (model geometry.draw): final vertices in order; originals keep
    // their records unless flat shading (info row read again), others get clip records
    // from VB; lines emit once, polygons as a fan (v0, v[i-1], v[i]) held in p_x/p_y/p_addr
    // slots 0-2. Vertex info {address / 32, sy, sx}.
    wire cl_ready_w;
    wire cl_done_w;
    wire [3:0] cl_count_w;
    wire [49:0] cl_list_w;
    reg [3:0] p_ci_r;
    reg [90:0] p_cinfo_r;
    reg p_clip_r;
    always @(*) begin
        p_cid_w = 5'd0;
        for (k = 0; k < 10; k = k + 1) begin
            if (p_ci_r == k[3:0]) p_cid_w = cl_list_w[k*5 +: 5];
        end
    end
    wire p_cuse_orig_w = (p_cid_w < 5'd3) && !flat_i;
    assign job_valid_w = p_state_r == P_CJOB;
    assign job_id_w = p_cid_w;
    assign job_prov_w = (draw_size_i == 2'd3) ? 5'd2 : 5'd1;
    wire p_cemit_w = (draw_size_i == 2'd2) ? (p_ci_r == 4'd1) : (p_ci_r >= 4'd2);
    wire p_clast_w = p_ci_r + 4'd1 == cl_count_w;

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            p_state_r <= P_IDLE;
        end else begin
            case (p_state_r)
                P_IDLE: if (p_ready_w) p_state_r <= P_READ;
                P_READ: if (p_rq_r + 2'd1 == draw_size_i) p_state_r <= P_WAIT;
                P_WAIT: if (p_got_r == 2'd0) p_state_r <= P_DECIDE;
                P_DECIDE: begin
                    if (p_all_w) p_state_r <= P_EMIT;
                    else if (draw_size_i == 2'd1) p_state_r <= P_POP;
                    else p_state_r <= P_CLIP;
                end
                P_EMIT: if (emit_ready_w) p_state_r <= P_POP;
                P_CLIP: if (cl_ready_w) p_state_r <= P_CWAIT;
                P_CWAIT: if (cl_done_w) p_state_r <= (cl_count_w == 4'd0) ? P_POP : P_CV;
                P_CV: p_state_r <= p_cuse_orig_w ? P_CORIG : P_CJOB;
                P_CORIG: p_state_r <= P_CORESP;
                P_CORESP: if (p_resp_w) p_state_r <= P_CADD;
                P_CJOB: if (vb_job_start_w) p_state_r <= P_CJWAIT;
                P_CJWAIT: if (vb_state_r == VB_JDONE) p_state_r <= P_CADD;
                P_CADD: begin
                    if (p_cemit_w) p_state_r <= P_CEMIT;
                    else p_state_r <= p_clast_w ? P_POP : P_CV;
                end
                P_CEMIT: if (emit_ready_w) p_state_r <= p_clast_w ? P_POP : P_CV;
                default: p_state_r <= P_IDLE;
            endcase
        end
    end
    always @(posedge clk_i) begin
        if (p_state_r == P_IDLE) begin
            p_rq_r <= 2'd0;
            p_got_r <= draw_size_i;
            p_resp_r <= 2'd0;
            p_x_r <= 96'd0;
            p_y_r <= 96'd0;
            p_addr_r <= 81'd0;
            p_rec_r <= 3'd0;
            p_clip_r <= 1'b0;
            p_ci_r <= 4'd0;
        end
        if (p_state_r == P_READ) p_rq_r <= p_rq_r + 2'd1;
        if (p_resp_w && !p_clip_r) begin
            p_got_r <= p_got_r - 2'd1;
            p_resp_r <= p_resp_r + 2'd1;
            for (k = 0; k < 3; k = k + 1) begin
                if (p_resp_r == k[1:0]) begin
                    p_x_r[k*32 +: 32] <= q_data_r[31:0];
                    p_y_r[k*32 +: 32] <= q_data_r[63:32];
                    p_addr_r[k*27 +: 27] <= q_data_r[90:64];
                    p_rec_r[k] <= q_data_r[91];
                end
            end
        end
        if (p_state_r == P_CLIP) p_clip_r <= 1'b1;
        if (p_state_r == P_CV) p_cid_r <= p_cid_w[1:0];
        if (p_state_r == P_CORESP && p_resp_w) p_cinfo_r <= q_data_r[90:0];
        if (p_state_r == P_CJWAIT) p_cinfo_r <= {vb_rec_addr_r, vb_sy_r, vb_sx_r};
        if (p_state_r == P_CADD) begin
            // Fan window: slot 0 = v0; lines put v1 in slot 1 (slot 2 stays zero);
            // triangles shift (slot 1 <= slot 2, slot 2 <= current).
            if (p_ci_r == 4'd0) begin
                p_x_r[31:0] <= p_cinfo_r[31:0];
                p_y_r[31:0] <= p_cinfo_r[63:32];
                p_addr_r[26:0] <= p_cinfo_r[90:64];
            end
            if (draw_size_i == 2'd3) begin
                p_x_r[95:32] <= {p_cinfo_r[31:0], p_x_r[95:64]};
                p_y_r[95:32] <= {p_cinfo_r[63:32], p_y_r[95:64]};
                p_addr_r[80:27] <= {p_cinfo_r[90:64], p_addr_r[80:54]};
            end else if (p_ci_r != 4'd0) begin
                p_x_r[63:32] <= p_cinfo_r[31:0];
                p_y_r[63:32] <= p_cinfo_r[63:32];
                p_addr_r[53:27] <= p_cinfo_r[90:64];
            end
            if (!p_cemit_w) p_ci_r <= p_ci_r + 4'd1;
        end
        if (p_state_r == P_CEMIT && emit_ready_w) p_ci_r <= p_ci_r + 4'd1;
    end

    edrv32_gpu2_geom_clip u_clip (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .start_valid_i(p_state_r == P_CLIP),
        .start_ready_o(cl_ready_w),
        .start_line_i(draw_size_i == 2'd2),
        .planes7_i(planes7_i),
        .out_mask_i(out_mask_i),
        .done_o(cl_done_w),
        .count_o(cl_count_w),
        .list_o(cl_list_w),
        .rd_valid_o(cl_rq_w),
        .rd_ready_i(cl_gnt_w),
        .rd_vertex_o(cl_rd_vertex_w),
        .rd_key_o(cl_rd_key_w),
        .rs_valid_i(cl_resp_w),
        .rs_data_i(q_data_r),
        .wr_valid_o(cl_wr_valid_w),
        .wr_entry_o(cl_wr_entry_w),
        .wr_key_o(cl_wr_key_w),
        .wr_comp_o(cl_wr_comp_w),
        .wr_data_o(cl_wr_data_w),
        .ln_valid_o(cl_ln_valid_w),
        .ln_gnt_i(cl_ln_gnt_w),
        .ln_a_o(cl_ln_a_w),
        .ln_b_o(cl_ln_b_w),
        .ln_c_o(cl_ln_c_w),
        .ln_tag_o(cl_ln_tag_w),
        .lr_valid_i(lane_cl_pipe_r[8]),
        .lr_tag_i(lane_tag_pipe_r[71:64]),
        .lr_data_i(lane_out_w),
        .sf_valid_o(cl_sf_valid_w),
        .sf_ready_i(sfu_ready_i),
        .sf_data_o(cl_sf_data_w),
        .sr_valid_i(sr_clip_r),
        .sr_data_i(sr_data_r)
    );
    wire [4:0] cl_rd_vertex_w;
    wire [2:0] cl_rd_key_w;
    assign cl_rq_addr_w = vertex_row(cl_rd_vertex_w, cl_rd_key_w, prim_vslot_i);


    edrv32_gpu2_geom_emit u_emit (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .req_valid_i(p_state_r == P_EMIT || p_state_r == P_CEMIT),
        .req_ready_o(emit_ready_w),
        .req_size_i(draw_size_i),
        .req_x_i(p_x_r),
        .req_y_i(p_y_r),
        .req_addr_i(p_addr_r),
        .cull_enable_i(cull_enable_i),
        .cull_face_i(cull_face_i),
        .front_cw_i(front_cw_i),
        .point_smooth_i(point_smooth_i),
        .width_i(width_i),
        .height_i(height_i),
        .columns_i(columns_i),
        .scissor_enable_i(scissor_enable_i),
        .scissor_x_i(scissor_x_i),
        .scissor_y_i(scissor_y_i),
        .scissor_width_i(scissor_width_i),
        .scissor_height_i(scissor_height_i),
        .pixel_i(pixel_i),
        .bin_valid_o(bin_valid_o),
        .bin_ready_i(bin_ready_i),
        .bin_tile_o(bin_tile_o),
        .bin_item_o(bin_item_o),
        .bin_pixel_o(bin_pixel_o),
        .bin_done_i(bin_done_i),
        .tri_event_o(tri_event_o),
        .idle_o(emit_idle_w)
    );

    assign rec_wr_valid_o = st_valid_w;
    assign rec_wr_buf_o = vb_buf_r;
    assign rec_wr_beat_o = st_beat_w;
    assign rec_wr_mask_o = st_mask_w;
    assign rec_wr_data_o = st_data_w;
    assign rec_commit_o = vb_commit_w;
    assign rec_commit_buf_o = vb_buf_r;
    assign rec_commit_addr_o = vb_rec_addr_w;
    assign rec_commit_three_o = extended_i;
    wire unused_clip_w = ^{clip_addr_r};

    assign idle_o = (va_state_r == VA_IDLE) && (vq_count_r == 3'd0) &&
        (vb_state_r == VB_IDLE) && (p_state_r == P_IDLE) && emit_idle_w && rec_idle_i &&
        !info_pend_r && !dc_run_r;
endmodule
