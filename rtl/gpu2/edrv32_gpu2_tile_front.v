// File: edrv32_gpu2_tile_front.v
// Spec: gpu-v2-spec 2.3 (vertex record fields), 2.6 (setup inputs, flat and two-sided color
//       selection, PolygonOffset), 2.2 (pixel state and texture unit words), 2.11
//       (texture extension words); model tile.py primitive().
// Description: Takes fetch tokens in order. Triangles: positions from the vertex RAM to the
//              geometry unit; its result writes a setup context bank and a job entry, then
//              the attributes are issued two clocks apart (Z, RGBA, fog, texture s/t/q per
//              enabled unit) with the vertex words in positive order. Other tokens become
//              job entries once no primitive is pending. A job becomes visible to the shade
//              stage COMMIT clocks after its last attribute, when its planes are written.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_front (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,
    // Stop: drop all work (unit interfaces 4.4).
    input wire flush_i,

    // Tokens from the list fetch.
    input wire tok_valid_i,
    output wire tok_ready_o,
    input wire [2:0] tok_type_i,
    input wire [1:0] tok_kind_i,
    input wire [1:0] tok_provoking_i,
    input wire [1:0] tok_slot_i,
    input wire tok_ext_i,
    input wire [31:0] tok_addr_i,
    input wire [31:0] tok_flags_i,
    input wire [23:0] tok_scissor_xy_i,
    input wire [23:0] tok_scissor_wh_i,
    input wire [31:0] tok_factor_i,
    input wire [31:0] tok_units_i,
    input wire [31:0] tok_tex0_cfg_i,
    input wire [31:0] tok_tex0_base_i,
    input wire [31:0] tok_tex1_cfg_i,
    input wire [31:0] tok_tex1_base_i,
    input wire [3:0] tok_tex0_ext_i,
    input wire [3:0] tok_tex1_ext_i,
    input wire [19:0] tok_tex0_size_i,
    input wire [19:0] tok_tex1_size_i,
    input wire [15:0] tok_tex0_pitch_i,
    input wire [15:0] tok_tex1_pitch_i,
    input wire [4:0] tok_tile_x_i,
    input wire [4:0] tok_tile_y_i,
    input wire [11:0] tok_target_w_i,
    input wire [11:0] tok_target_h_i,
    input wire tok_depth24_i,

    // Vertex RAM read (data one edge later) and slot release in allocation order.
    output wire [1:0] vram_rd_slot_o,
    output wire [1:0] vram_rd_beat_o,
    input wire [767:0] vram_rd_data_i,
    output wire vram_free_o,

    // Geometry unit.
    output wire geom_valid_o,
    input wire geom_ready_i,
    // 0 triangle, 1 line, 2 point.
    output wire [1:0] geom_kind_o,
    output wire geom_smooth_o,
    output wire [31:0] geom_ax_o,
    output wire [31:0] geom_ay_o,
    output wire [31:0] geom_bx_o,
    output wire [31:0] geom_by_o,
    output wire [31:0] geom_cx_o,
    output wire [31:0] geom_cy_o,
    output wire [11:0] geom_tile_x_o,
    output wire [11:0] geom_tile_y_o,
    output wire [11:0] geom_target_w_o,
    output wire [11:0] geom_target_h_o,
    output wire geom_scissor_en_o,
    output wire [11:0] geom_scissor_x_o,
    output wire [11:0] geom_scissor_y_o,
    output wire [11:0] geom_scissor_w_o,
    output wire [11:0] geom_scissor_h_o,
    input wire geom_out_valid_i,
    output wire geom_out_ready_o,
    input wire geom_out_empty_i,
    input wire geom_out_swap_i,
    input wire geom_out_line_i,
    input wire geom_out_smooth_i,
    input wire [4:0] geom_out_qx0_i,
    input wire [4:0] geom_out_qy0_i,
    input wire [4:0] geom_out_qx1_i,
    input wire [4:0] geom_out_qy1_i,
    input wire [5:0] geom_out_clip_x0_i,
    input wire [5:0] geom_out_clip_y0_i,
    input wire [5:0] geom_out_clip_x1_i,
    input wire [5:0] geom_out_clip_y1_i,
    input wire [110:0] geom_out_edge_i,
    input wire [65:0] geom_out_step_x_i,
    input wire [65:0] geom_out_step_y_i,

    // Setup: context write (the geometry fields go straight to setup), attribute issue.
    output wire ctx_we_o,
    output wire ctx_bank_o,
    output wire [3:0] ctx_slot_o,
    output wire ctx_offset_en_o,
    output wire [31:0] ctx_factor_o,
    output wire [31:0] ctx_units_o,
    input wire [1:0] setup_busy_i,
    input wire attr_ready_i,
    output wire attr_valid_o,
    output wire attr_bank_o,
    output wire [2:0] attr_kind_o,
    output wire [3:0] attr_tag_o,
    output wire [31:0] attr_f0_o,
    output wire [31:0] attr_f1_o,
    output wire [31:0] attr_f2_o,

    // Job queue: entry index = setup plane slot; commit after the planes are written.
    // Types: 0 triangle, 1 state, 2 clear, 3 tile begin, 4 tile end, 5 invalidate,
    // 6 rectangle header and unit 0, 7 rectangle unit 1.
    output wire job_we_o,
    output wire [3:0] job_wr_idx_o,
    output wire [319:0] job_wr_data_o,
    output wire job_commit_o,
    input wire job_release_i
);
    // One more than the setup depth to the plane write: the attribute output register.
    // Issue to last plane write: 44 clocks plus the setup input register.
    localparam COMMIT = 6'd45;
    localparam K_TEX = 3'd0;
    localparam K_RGBA = 3'd1;
    localparam K_FOG = 3'd2;

    // ---------------------------------------------------------------- current state
    reg [31:0] flags_r;
    reg [23:0] scissor_xy_r;
    reg [23:0] scissor_wh_r;
    reg [31:0] factor_r;
    reg [31:0] units_r;
    reg [1:0] tex_en_r;
    reg [4:0] tile_x_r;
    reg [4:0] tile_y_r;
    reg [11:0] target_w_r;
    reg [11:0] target_h_r;
    reg depth24_r;

    // Job queue occupancy and write index.
    reg [4:0] job_count_r;
    reg [3:0] job_idx_r;
    wire job_space_w;
    assign job_space_w = job_count_r != 5'd16;

    // ---------------------------------------------------------------- stage A: positions
    // A primitive token is read from the vertex RAM on a clock before an issue clock
    // (!attr_ready_i; stage B reads on issue clocks); the idle geometry unit takes the RAM
    // output on the next clock, before stage B's next read replaces it.
    reg a_pending_r;
    reg [1:0] g_slot_r;
    reg [1:0] g_kind_r;
    reg [1:0] g_prov_r;
    reg g_ext_r;
    reg g_busy_r;
    reg b_busy_r;
    // Rectangles (PRIM kind 3) go to the rectangle unit; everything after them waits until
    // it is done, so job entries stay in list order.
    wire rect_busy_w;
    wire tok_rect_w;
    assign tok_rect_w = tok_type_i == 3'd0 && tok_kind_i == 2'd3;
    wire tok_prim_w;
    assign tok_prim_w = tok_type_i == 3'd0 && !tok_rect_w;
    wire a_read_w;
    assign a_read_w = tok_valid_i && tok_prim_w && !a_pending_r && !g_busy_r && !attr_ready_i &&
        !rect_busy_w && !flush_i;
    // Other tokens wait until no primitive is pending anywhere in front.
    wire front_idle_w;
    assign front_idle_w = !a_pending_r && !g_busy_r && !b_busy_r && !rect_busy_w && !flush_i;
    wire other_w;
    assign other_w = tok_valid_i && tok_type_i != 3'd0 && front_idle_w && job_space_w;
    // A rectangle writes up to two entries.
    wire rect_start_w;
    assign rect_start_w = tok_valid_i && tok_rect_w && front_idle_w && job_count_r < 5'd15;
    assign tok_ready_o = a_read_w || other_w || rect_start_w;

    // ---------------------------------------------------------------- stage B: issue
    wire accept_w;
    reg b_bank_r;
    reg [3:0] b_slot_r;
    reg [1:0] b_vslot_r;
    reg b_swap_r;
    reg b_back_r;
    reg [1:0] b_kind_r;
    reg [1:0] b_prov_r;
    reg [11:0] b_todo_r;
    reg b_read_r;
    wire b_bank_free_w;
    assign b_bank_free_w = !setup_busy_i[b_bank_r];
    assign accept_w = geom_out_valid_i && !b_busy_r && !flush_i &&
        (geom_out_empty_i || (b_bank_free_w && job_space_w));
    wire accept_prim_w;
    assign accept_prim_w = accept_w && !geom_out_empty_i;
    assign geom_out_ready_o = accept_w;

    // Attribute tags in issue order: 0 Z, 1-4 RGBA, 5 fog, 6-8 unit 0 s/t/q, 9-11 unit 1.
    wire [11:0] todo_w;
    assign todo_w = {{3{tex_en_r[1]}}, {3{tex_en_r[0]}}, flags_r[10], 5'b11111};
    // Lowest remaining tag.
    reg [3:0] next_tag_w;
    integer k;
    always @(*) begin
        next_tag_w = 4'd0;
        for (k = 11; k >= 0; k = k - 1) begin
            if (b_todo_r[k]) next_tag_w = k[3:0];
        end
    end
    // Vertex word of a tag (gpu-v2-spec 2.3): beat and lane; back colors in the extension.
    reg [1:0] tag_beat_w;
    reg [2:0] tag_lane_w;
    always @(*) begin
        case (next_tag_w)
            4'd0: begin tag_beat_w = 2'd0; tag_lane_w = 3'd2; end
            4'd1, 4'd2, 4'd3, 4'd4: begin
                tag_beat_w = b_back_r ? 2'd2 : 2'd1;
                tag_lane_w = b_back_r ? next_tag_w[2:0] - 3'd1 : next_tag_w[2:0] + 3'd1;
            end
            4'd5: begin tag_beat_w = 2'd1; tag_lane_w = 3'd6; end
            4'd6: begin tag_beat_w = 2'd0; tag_lane_w = 3'd4; end
            4'd7: begin tag_beat_w = 2'd0; tag_lane_w = 3'd5; end
            4'd8: begin tag_beat_w = 2'd0; tag_lane_w = 3'd6; end
            4'd9: begin tag_beat_w = 2'd0; tag_lane_w = 3'd7; end
            4'd10: begin tag_beat_w = 2'd1; tag_lane_w = 3'd0; end
            default: begin tag_beat_w = 2'd1; tag_lane_w = 3'd1; end
        endcase
    end
    wire b_read_w;
    // Timing rule A5: B reads on an issue clock, selects and registers the words on the next
    // clock, and the setup takes the register on the following issue clock (one attribute
    // per two clocks as before).
    assign b_read_w = b_busy_r && b_todo_r != 12'd0 && attr_ready_i && !flush_i;
    // spec 2.3 flat: every vertex takes the provoking vertex color (list order).
    wire next_flat_w;
    assign next_flat_w = next_tag_w >= 4'd1 && next_tag_w <= 4'd4 && flags_r[7];
    // Word selects {vertex, lane} of the three attribute outputs (24:1 read mux into the
    // output registers). Each select is held in four copies; copy q drives byte q of its
    // output register only (one copy drove all 192 mux inputs).
    wire [4:0] sel0_w;
    wire [4:0] sel1_w;
    wire [4:0] sel2_w;
    assign sel0_w = {next_flat_w ? b_prov_r : 2'd0, tag_lane_w};
    // Lines take v0 as the third value, points v0 for all three (5.6).
    assign sel1_w = {next_flat_w ? b_prov_r : b_kind_r == 2'd2 ? 2'd0 :
        (b_swap_r ? 2'd2 : 2'd1), tag_lane_w};
    assign sel2_w = {next_flat_w ? b_prov_r : b_kind_r != 2'd0 ? 2'd0 :
        (b_swap_r ? 2'd1 : 2'd2), tag_lane_w};
    (* keep = "true", syn_preserve = 1 *) reg [19:0] sel0_copy_r;
    (* keep = "true", syn_preserve = 1 *) reg [19:0] sel1_copy_r;
    (* keep = "true", syn_preserve = 1 *) reg [19:0] sel2_copy_r;
    reg [3:0] issue_tag_r;
    reg last_r;
    always @(posedge clk_i) begin
        if (b_read_w) begin
            sel0_copy_r <= {4{sel0_w}};
            sel1_copy_r <= {4{sel1_w}};
            sel2_copy_r <= {4{sel2_w}};
            issue_tag_r <= next_tag_w;
            last_r <= (b_todo_r & ~(12'd1 << next_tag_w)) == 12'd0;
        end
    end
    wire issue_w;
    assign issue_w = b_read_r && !flush_i;

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            a_pending_r <= 1'b0;
            g_busy_r <= 1'b0;
            b_busy_r <= 1'b0;
            b_bank_r <= 1'b0;
            b_todo_r <= 12'd0;
            b_read_r <= 1'b0;
        end else if (flush_i) begin
            a_pending_r <= 1'b0;
            g_busy_r <= 1'b0;
            b_busy_r <= 1'b0;
            b_bank_r <= 1'b0;
            b_todo_r <= 12'd0;
            b_read_r <= 1'b0;
        end else begin
            a_pending_r <= a_read_w;
            if (a_pending_r) g_busy_r <= 1'b1;
            if (accept_w) g_busy_r <= 1'b0;
            b_read_r <= b_read_w;
            if (accept_prim_w) begin
                b_busy_r <= 1'b1;
                b_todo_r <= todo_w;
            end
            if (b_read_w) b_todo_r <= b_todo_r & ~(12'd1 << next_tag_w);
            if (issue_w && last_r) begin
                b_busy_r <= 1'b0;
                b_bank_r <= !b_bank_r;
            end
        end
    end
    always @(posedge clk_i) begin
        if (a_read_w) begin
            g_slot_r <= tok_slot_i;
            g_kind_r <= tok_kind_i;
            g_prov_r <= tok_provoking_i;
            g_ext_r <= tok_ext_i;
        end
        if (accept_prim_w) begin
            b_slot_r <= job_idx_r;
            b_vslot_r <= g_slot_r;
            b_swap_r <= geom_out_swap_i;
            // spec 2.3/model: back face when the positive-order area sign and the CW flag
            // disagree; back colors only with the extension record.
            // Lines and points have no back face.
            b_back_r <= g_ext_r && g_kind_r == 2'd0 && (geom_out_swap_i == flags_r[9]);
            b_kind_r <= g_kind_r;
            b_prov_r <= g_prov_r;
        end
    end

    // Vertex RAM port (read every clock): stage A reads positions (beat 0) while the setup
    // is not taking an attribute (A reads only then), stage B attribute beats otherwise.
    // The rectangle unit owns the port while busy (no triangle is in front then). The row
    // select uses registered terms only (attr_ready_i is the setup's phase register).
    wire [1:0] rect_rd_slot_w;
    wire [1:0] rect_rd_beat_w;
    assign vram_rd_slot_o = rect_busy_w ? rect_rd_slot_w : !attr_ready_i ? tok_slot_i : b_vslot_r;
    assign vram_rd_beat_o = rect_busy_w ? rect_rd_beat_w : !attr_ready_i ? 2'd0 : tag_beat_w;
    assign geom_valid_o = a_pending_r;
    assign geom_kind_o = g_kind_r;
    // State flags: [1] smooth points (2.7).
    assign geom_smooth_o = flags_r[1];
    assign geom_ax_o = vram_rd_data_i[31:0];
    assign geom_ay_o = vram_rd_data_i[63:32];
    assign geom_bx_o = vram_rd_data_i[287:256];
    assign geom_by_o = vram_rd_data_i[319:288];
    assign geom_cx_o = vram_rd_data_i[543:512];
    assign geom_cy_o = vram_rd_data_i[575:544];
    assign geom_tile_x_o = {1'b0, tile_x_r, 6'b0};
    assign geom_tile_y_o = {1'b0, tile_y_r, 6'b0};
    assign geom_target_w_o = target_w_r;
    assign geom_target_h_o = target_h_r;
    assign geom_scissor_en_o = flags_r[0];
    assign geom_scissor_x_o = scissor_xy_r[11:0];
    assign geom_scissor_y_o = scissor_xy_r[23:12];
    assign geom_scissor_w_o = scissor_wh_r[11:0];
    assign geom_scissor_h_o = scissor_wh_r[23:12];
    // The vertex slot is free once its last read is done (empty: at acceptance).
    wire rect_done_w;
    assign vram_free_o = (accept_w && geom_out_empty_i) || (issue_w && last_r) || rect_done_w;

    // Setup context and attributes.
    assign ctx_we_o = accept_prim_w;
    assign ctx_bank_o = b_bank_r;
    assign ctx_slot_o = job_idx_r;
    // spec 2.6.11: PolygonOffset applies to triangles only (g_kind_r is the accepted one).
    assign ctx_offset_en_o = flags_r[6] && g_kind_r == 2'd0;
    assign ctx_factor_o = factor_r;
    assign ctx_units_o = units_r;
    wire color_w;
    assign color_w = issue_tag_r >= 4'd1 && issue_tag_r <= 4'd4;
    // Attribute output register (setup takes it on the next clock, an issue clock).
    reg attr_valid_r;
    reg attr_bank_r;
    reg [2:0] attr_kind_r;
    reg [3:0] attr_tag_r;
    reg [31:0] attr_f0_r;
    reg [31:0] attr_f1_r;
    reg [31:0] attr_f2_r;
    integer q;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            attr_valid_r <= 1'b0;
        end else begin
            attr_valid_r <= issue_w;
        end
    end
    always @(posedge clk_i) begin
        if (issue_w) begin
            attr_bank_r <= b_bank_r;
            attr_kind_r <= issue_tag_r == 4'd0 ? (depth24_r ? 3'd4 : 3'd3) :
                color_w ? K_RGBA : issue_tag_r == 4'd5 ? K_FOG : K_TEX;
            attr_tag_r <= issue_tag_r;
            for (q = 0; q < 4; q = q + 1) begin
                attr_f0_r[q*8 +: 8] <= vram_rd_data_i[{sel0_copy_r[q*5 +: 5], q[1:0], 3'd0} +: 8];
                attr_f1_r[q*8 +: 8] <= vram_rd_data_i[{sel1_copy_r[q*5 +: 5], q[1:0], 3'd0} +: 8];
                attr_f2_r[q*8 +: 8] <= vram_rd_data_i[{sel2_copy_r[q*5 +: 5], q[1:0], 3'd0} +: 8];
            end
        end
    end
    assign attr_valid_o = attr_valid_r && !flush_i;
    assign attr_bank_o = attr_bank_r;
    assign attr_kind_o = attr_kind_r;
    assign attr_tag_o = attr_tag_r;
    assign attr_f0_o = attr_f0_r;
    assign attr_f1_o = attr_f1_r;
    assign attr_f2_o = attr_f2_r;

    // ---------------------------------------------------------------- job entries
    // spec 2.2/2.11 texture unit word for the texture unit's state load (see tex_addr).
    function [97:0] tex_state;
        input [24:1] cfg_i;
        input [31:0] base_i;
        input [3:0] ext_i;
        input [19:0] size_i;
        input [15:0] pitch_i;
        reg [1:0] bytes_code;
        begin
            case (cfg_i[3:1])
                3'd0, 3'd1: bytes_code = 2'd2;
                3'd3, 3'd4: bytes_code = 2'd0;
                default: bytes_code = 2'd1;
            endcase
            tex_state = {cfg_i[6:4], ext_i[1], cfg_i[3:1], cfg_i[18:15], cfg_i[22],
                cfg_i[21:19], ext_i[3] ? 2'd2 : {1'b0, cfg_i[24]},
                ext_i[2] ? 2'd2 : {1'b0, cfg_i[23]}, pitch_i, size_i[19:10], size_i[9:0],
                cfg_i[14:11], cfg_i[10:7], ext_i[0], bytes_code, base_i};
        end
    endfunction
    // Triangle: [2:0] type, [7:3] qx0, [12:8] qy0, [17:13] qx1, [22:18] qy1,
    // [46:23] clip x0/y0/x1/y1, [157:47] edges, [223:158] step x, [289:224] step y.
    // State: [34:3] address, [132:35] unit 0 word, [230:133] unit 1 word, [232:231] enables,
    // [233] fog. Clear: [34:3] address. Tile begin: [3] depth24.
    reg [319:0] other_data_w;
    always @(*) begin
        other_data_w = 320'd0;
        other_data_w[2:0] = tok_type_i;
        case (tok_type_i)
            3'd1: begin
                other_data_w[34:3] = tok_addr_i;
                other_data_w[132:35] = tex_state(tok_tex0_cfg_i[24:1], tok_tex0_base_i,
                    tok_tex0_ext_i, tok_tex0_size_i, tok_tex0_pitch_i);
                other_data_w[230:133] = tex_state(tok_tex1_cfg_i[24:1], tok_tex1_base_i,
                    tok_tex1_ext_i, tok_tex1_size_i, tok_tex1_pitch_i);
                other_data_w[232:231] = {tok_tex1_cfg_i[0], tok_tex0_cfg_i[0]};
                other_data_w[233] = tok_flags_i[10];
            end
            3'd2: other_data_w[34:3] = tok_addr_i;
            3'd3: other_data_w[3] = tok_depth24_i;
            default: other_data_w[3] = 1'b0;
        endcase
    end
    wire [319:0] prim_data_w;
    assign prim_data_w = {28'b0, geom_out_smooth_i, geom_out_line_i, geom_out_step_y_i,
        geom_out_step_x_i,
        geom_out_edge_i,
        geom_out_clip_y1_i, geom_out_clip_x1_i, geom_out_clip_y0_i, geom_out_clip_x0_i,
        geom_out_qy1_i, geom_out_qx1_i, geom_out_qy0_i, geom_out_qx0_i, 3'd0};
    // ---------------------------------------------------------------- rectangles
    wire rect_job_we_w;
    wire [319:0] rect_job_data_w;
    edrv32_gpu2_tile_rect u_rect (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .flush_i(flush_i),
        .start_i(rect_start_w),
        .start_slot_i(tok_slot_i),
        .tile_x_i(tile_x_r),
        .tile_y_i(tile_y_r),
        .target_w_i(target_w_r),
        .target_h_i(target_h_r),
        .scissor_en_i(flags_r[0]),
        .scissor_x_i(scissor_xy_r[11:0]),
        .scissor_y_i(scissor_xy_r[23:12]),
        .scissor_w_i(scissor_wh_r[11:0]),
        .scissor_h_i(scissor_wh_r[23:12]),
        .depth24_i(depth24_r),
        .tex1_en_i(tex_en_r[1]),
        .vram_rd_slot_o(rect_rd_slot_w),
        .vram_rd_beat_o(rect_rd_beat_w),
        .vram_rd_data_i(vram_rd_data_i[255:0]),
        .job_we_o(rect_job_we_w),
        .job_data_o(rect_job_data_w),
        .done_o(rect_done_w),
        .busy_o(rect_busy_w)
    );

    wire job_we_w;
    assign job_we_w = accept_prim_w || other_w || rect_job_we_w;
    assign job_we_o = job_we_w;
    assign job_wr_idx_o = job_idx_r;
    assign job_wr_data_o = rect_job_we_w ? rect_job_data_w : other_w ? other_data_w : prim_data_w;

    // Commit delay: a token at once, a triangle after its last attribute.
    reg [COMMIT:1] commit_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            commit_r <= {COMMIT{1'b0}};
            job_count_r <= 5'd0;
            job_idx_r <= 4'd0;
        end else if (flush_i) begin
            commit_r <= {COMMIT{1'b0}};
            job_count_r <= 5'd0;
            job_idx_r <= 4'd0;
        end else begin
            commit_r <= {commit_r[COMMIT-1:1], other_w || (issue_w && last_r) || rect_job_we_w};
            job_count_r <= job_count_r + {4'b0, job_we_w} - {4'b0, job_release_i};
            job_idx_r <= job_idx_r + {3'b0, job_we_w};
        end
    end
    assign job_commit_o = commit_r[COMMIT];

    // State updates (tokens are taken only when nothing older is pending).
    always @(posedge clk_i) begin
        if (other_w && tok_type_i == 3'd1) begin
            flags_r <= tok_flags_i;
            scissor_xy_r <= tok_scissor_xy_i;
            scissor_wh_r <= tok_scissor_wh_i;
            factor_r <= tok_factor_i;
            units_r <= tok_units_i;
            tex_en_r <= {tok_tex1_cfg_i[0], tok_tex0_cfg_i[0]};
        end
        if (other_w && tok_type_i == 3'd3) begin
            tile_x_r <= tok_tile_x_i;
            tile_y_r <= tok_tile_y_i;
            target_w_r <= tok_target_w_i;
            target_h_r <= tok_target_h_i;
            depth24_r <= tok_depth24_i;
        end
    end
    wire [44:0] unused_w;
    assign unused_w = {geom_ready_i, b_slot_r, flags_r[31:11], flags_r[8], flags_r[5:2],
        tok_tex0_cfg_i[31:25], tok_tex1_cfg_i[31:25]};
endmodule
