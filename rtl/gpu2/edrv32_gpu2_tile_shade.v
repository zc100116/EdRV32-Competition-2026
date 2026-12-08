// File: edrv32_gpu2_tile_shade.v
// Spec: gpu-v2-spec 2.6.9-11 (plane evaluation, perspective, LOD, Q16 fixed outputs), 2.7
//       (quads), 2.8 (sample requests); unit interfaces 4.3 (fragment order), 4.4 (stop).
// Description: Executes job entries in order. Triangles: raster quads, per-plane incremental
//              evaluation in pixel order p00, p10, p01, p11 (one pixel per clock; with two
//              texture units the second unit's planes run a second 4-clock pass), Z/RGBA/fog
//              outputs into the payload, perspective and LOD per texture pass, then one
//              sample request per covered pixel. Tokens run once the pipeline is drained.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_shade (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,
    input wire flush_i,

    // Job queue writes from the front; commit makes the oldest written job visible.
    input wire job_we_i,
    input wire [3:0] job_wr_idx_i,
    input wire [319:0] job_wr_data_i,
    input wire job_commit_i,
    output wire job_release_o,

    // Plane writes from setup (slot = job index, tag = attribute).
    input wire grad_valid_i,
    input wire [3:0] grad_tag_i,
    input wire [3:0] grad_slot_i,
    input wire [47:0] grad_x_i,
    input wire [47:0] grad_y_i,
    input wire [9:0] grad_exp_i,
    input wire tex_start_valid_i,
    input wire [3:0] tex_start_tag_i,
    input wire [3:0] tex_start_slot_i,
    input wire [61:0] tex_start_i,
    input wire fix_grad_valid_i,
    input wire [3:0] fix_grad_tag_i,
    input wire [3:0] fix_grad_slot_i,
    input wire [41:0] fix_grad_x_i,
    input wire [41:0] fix_grad_y_i,
    input wire fix_start_valid_i,
    input wire [3:0] fix_start_tag_i,
    input wire [3:0] fix_start_slot_i,
    input wire [41:0] fix_start_i,

    // Texture requests: kind 0 sample (one normalized lane), 1 state load, 2 invalidate.
    output wire req_valid_o,
    input wire req_ready_i,
    output wire [1:0] req_kind_o,
    output wire req_unit_o,
    output wire req_pair_o,
    output wire [32:0] req_s_o,
    output wire [32:0] req_t_o,
    output wire [32:0] req_s1_o,
    output wire [32:0] req_t1_o,
    output wire [10:0] req_amount_s_o,
    output wire [10:0] req_amount_t_o,
    output wire req_normalized_o,
    output wire [12:0] req_lod_o,
    output wire [97:0] req_state0_o,
    output wire [97:0] req_state1_o,

    // Payload entries to the output stage; one pop returns one credit.
    output wire pay_we_o,
    // [351:320]: coverage per pixel (8 bits, pixel p at 320+8p).
    output wire [351:0] pay_data_o,
    input wire pay_pop_i,

    // Raster busy (PERF10).
    output wire raster_busy_o
);

    // Inputs from the front and the setup are registered here first (they cross the tile).
    // Job writes, job commit and plane writes all take the same extra clock, so a job still
    // becomes visible after its planes are written.
    reg job_we_r;
    reg [3:0] job_wr_idx_r;
    reg [319:0] job_wr_data_r;
    reg job_commit_r;
    reg grad_valid_r;
    reg [3:0] grad_tag_r;
    reg [3:0] grad_slot_r;
    reg [47:0] grad_x_r;
    reg [47:0] grad_y_r;
    reg [9:0] grad_exp_r;
    reg tex_start_valid_r;
    reg [3:0] tex_start_tag_r;
    reg [3:0] tex_start_slot_r;
    reg [61:0] tex_start_r;
    reg fix_grad_valid_r;
    reg [3:0] fix_grad_tag_r;
    reg [3:0] fix_grad_slot_r;
    reg [41:0] fix_grad_x_r;
    reg [41:0] fix_grad_y_r;
    reg fix_start_valid_r;
    reg [3:0] fix_start_tag_r;
    reg [3:0] fix_start_slot_r;
    reg [41:0] fix_start_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            job_we_r <= 1'b0;
            job_commit_r <= 1'b0;
            grad_valid_r <= 1'b0;
            tex_start_valid_r <= 1'b0;
            fix_grad_valid_r <= 1'b0;
            fix_start_valid_r <= 1'b0;
        end else begin
            job_we_r <= job_we_i && !flush_i;
            job_commit_r <= job_commit_i && !flush_i;
            grad_valid_r <= grad_valid_i && !flush_i;
            tex_start_valid_r <= tex_start_valid_i && !flush_i;
            fix_grad_valid_r <= fix_grad_valid_i && !flush_i;
            fix_start_valid_r <= fix_start_valid_i && !flush_i;
        end
    end
    always @(posedge clk_i) begin
        job_wr_idx_r <= job_wr_idx_i;
        job_wr_data_r <= job_wr_data_i;
        grad_tag_r <= grad_tag_i;
        grad_slot_r <= grad_slot_i;
        grad_x_r <= grad_x_i;
        grad_y_r <= grad_y_i;
        grad_exp_r <= grad_exp_i;
        tex_start_tag_r <= tex_start_tag_i;
        tex_start_slot_r <= tex_start_slot_i;
        tex_start_r <= tex_start_i;
        fix_grad_tag_r <= fix_grad_tag_i;
        fix_grad_slot_r <= fix_grad_slot_i;
        fix_grad_x_r <= fix_grad_x_i;
        fix_grad_y_r <= fix_grad_y_i;
        fix_start_tag_r <= fix_start_tag_i;
        fix_start_slot_r <= fix_start_slot_i;
        fix_start_r <= fix_start_i;
    end
    // ---------------------------------------------------------------- job queue
    reg [3:0] head_r;
    reg [4:0] committed_r;
    wire job_pop_w;
    // Two copies of each job RAM: copy A reads the head, copy B the head+1, both from
    // registered addresses; the registered pop picks B after a pop (same entry as reading
    // head+1 when popping). The pop drives no RAM address pin.
    reg [3:0] head_inc_r;
    wire [3:0] head_next_w;
    assign head_next_w = job_pop_w ? head_inc_r : head_r;
    (* keep = "true", syn_preserve = 1 *) reg [11:0] head_copy_r;
    (* keep = "true", syn_preserve = 1 *) reg [11:0] head_inc_copy_r;
    (* keep = "true", syn_preserve = 1 *) reg [9:0] popped_copy_r;
    wire [319:0] job_w;
    genvar j;
    generate
        for (j = 0; j < 10; j = j + 1) begin : g_job
            wire [31:0] cur_w;
            wire [31:0] next_w;
            edrv32_ram_gpu2_tile_16x32 u_job (
                .clk_i(clk_i),
                .wr_en_i(job_we_r),
                .wr_addr_i(job_wr_idx_r),
                .wr_data_i(job_wr_data_r[j*32 +: 32]),
                .rd_en_i(1'b1),
                .rd_addr_i(head_copy_r[(j/4)*4 +: 4]),
                .rd_data_o(cur_w)
            );
            edrv32_ram_gpu2_tile_16x32 u_job_next (
                .clk_i(clk_i),
                .wr_en_i(job_we_r),
                .wr_addr_i(job_wr_idx_r),
                .wr_data_i(job_wr_data_r[j*32 +: 32]),
                .rd_en_i(1'b1),
                .rd_addr_i(head_inc_copy_r[(j/4)*4 +: 4]),
                .rd_data_o(next_w)
            );
            assign job_w[j*32 +: 32] = popped_copy_r[j] ? next_w : cur_w;
        end
    endgenerate
    wire job_valid_w;
    assign job_valid_w = committed_r != 5'd0;
    wire [2:0] job_type_w;
    assign job_type_w = job_w[2:0];

    // Current state (state and tile-begin jobs run with the pipeline drained).
    reg [1:0] tex_en_r;
    reg fog_en_r;
    reg depth24_r;
    reg [3:0] lw_r [0:1];
    reg [3:0] lh_r [0:1];
    // Unit 0 level-0 size for the rectangle discard test.
    reg [10:0] disc_w_r;
    reg [10:0] disc_h_r;

    // Payload credits.
    reg [5:0] pay_count_r;
    wire pay_ok_w;
    assign pay_ok_w = pay_count_r != 6'd32;

    // ---------------------------------------------------------------- dispatch
    // Slot FIFO: job indices of triangles taken by raster, in order, for the interpolator.
    reg [3:0] sq_r [0:3];
    reg [2:0] sq_wp_r;
    reg [2:0] sq_rp_r;
    wire sq_space_w;
    assign sq_space_w = (sq_wp_r - sq_rp_r) != 3'd4;
    wire sq_any_w;
    assign sq_any_w = sq_wp_r != sq_rp_r;
    reg [4:0] prims_r;
    reg [4:0] banks_used_r;
    reg px1_valid_r;
    reg px2_valid_r;
    wire drained_w;
    reg p_valid_r;
    assign drained_w = prims_r == 5'd0 && banks_used_r == 5'd0 && !p_valid_r &&
        !px1_valid_r && !px2_valid_r;

    wire raster_ready_w;
    wire prim_go_w;
    assign prim_go_w = job_valid_w && job_type_w == 3'd0 && sq_space_w && !rect_busy_w &&
        !flush_i;
    wire prim_take_w;
    assign prim_take_w = prim_go_w && raster_ready_w;
    // Tokens: 1 state (texture state load + payload), 2 clear and 4 tile end (payload),
    // 3 tile begin, 5 invalidate (texture); 6 and 7 are rectangles (rect generator).
    wire rect_busy_w;
    wire [3:0] rect_sel_w;
    wire rect_pop_w;
    wire rect_job_w;
    assign rect_job_w = job_type_w[2:1] == 2'b11;
    wire tok_w;
    assign tok_w = job_valid_w && job_type_w != 3'd0 && !rect_job_w && drained_w &&
        !rect_busy_w && !flush_i;
    wire tok_req_w;
    assign tok_req_w = tok_w && (job_type_w == 3'd5 || (job_type_w == 3'd1 && pay_ok_w));
    wire tok_pay_w;
    assign tok_pay_w = tok_w && (job_type_w == 3'd2 || job_type_w == 3'd4) && pay_ok_w;
    wire tok_done_w;
    assign tok_done_w = (tok_req_w && req_ready_i) || tok_pay_w ||
        (tok_w && job_type_w == 3'd3);
    assign job_pop_w = prim_take_w || tok_done_w || rect_pop_w;
    wire tok_state_pay_w;
    assign tok_state_pay_w = tok_req_w && req_ready_i && job_type_w == 3'd1;

    always @(posedge clk_i) begin
        if (tok_done_w && job_type_w == 3'd1) begin
            tex_en_r <= job_w[232:231];
            fog_en_r <= job_w[233];
            // Texture unit word: [38:35] log2 width, [42:39] log2 height.
            lw_r[0] <= job_w[73:70];
            lh_r[0] <= job_w[77:74];
            lw_r[1] <= job_w[171:168];
            lh_r[1] <= job_w[175:172];
            disc_w_r <= 11'd1 << job_w[73:70];
            disc_h_r <= 11'd1 << job_w[77:74];
        end
        if (tok_done_w && job_type_w == 3'd3) depth24_r <= job_w[3];
        if (prim_take_w) sq_r[sq_wp_r[1:0]] <= head_r;
    end

    // ---------------------------------------------------------------- raster
    wire quad_valid_w;
    wire quad_ready_w;
    wire [4:0] quad_x_w;
    wire [4:0] quad_y_w;
    wire [31:0] quad_cov_w;
    wire [3:0] quad_mask_w;
    wire quad_row_w;
    wire quad_last_w;
    edrv32_gpu2_tile_raster u_raster (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .flush_i(flush_i),
        .prim_valid_i(prim_go_w),
        .prim_ready_o(raster_ready_w),
        .prim_line_i(job_w[290]),
        .prim_smooth_i(job_w[291]),
        .prim_qx0_i(job_w[7:3]),
        .prim_qy0_i(job_w[12:8]),
        .prim_qx1_i(job_w[17:13]),
        .prim_qy1_i(job_w[22:18]),
        .prim_clip_x0_i(job_w[28:23]),
        .prim_clip_y0_i(job_w[34:29]),
        .prim_clip_x1_i(job_w[40:35]),
        .prim_clip_y1_i(job_w[46:41]),
        .prim_edge_i(job_w[157:47]),
        .prim_step_x_i(job_w[223:158]),
        .prim_step_y_i(job_w[289:224]),
        .quad_valid_o(quad_valid_w),
        .quad_ready_i(quad_ready_w),
        .quad_x_o(quad_x_w),
        .quad_y_o(quad_y_w),
        .quad_mask_o(quad_mask_w),
        .quad_cov_o(quad_cov_w),
        .quad_row_o(quad_row_w),
        .quad_last_o(quad_last_w)
    );
    assign raster_busy_o = quad_valid_w;

    // ---------------------------------------------------------------- quad control
    reg q_valid_r;
    reg [4:0] q_x_r;
    reg [4:0] q_y_r;
    reg [3:0] q_mask_r;
    reg [31:0] q_cov_r;
    reg q_row_r;
    reg q_last_r;
    reg q_first_r;
    reg [2:0] s_r;
    reg first_next_r;
    reg [3:0] ab_r;
    reg [3:0] cur_bank_r;
    wire q_empty_w;
    assign q_empty_w = q_mask_r == 4'd0;
    wire dual_w;
    assign dual_w = tex_en_r == 2'b11;
    // Pass 0 is textured when any unit is on (unit 1 alone runs in pass 0); pass 1 only
    // exists with both units on.
    wire pass_unit_w;
    assign pass_unit_w = s_r[2] || tex_en_r == 2'b10;
    wire pass_tex_w;
    assign pass_tex_w = tex_en_r != 2'b00;
    wire bank_free_w;
    wire pass_start_w;
    assign pass_start_w = s_r[1:0] == 2'd0;
    wire proceed_w;
    assign proceed_w = q_valid_r && !flush_i && (q_empty_w || !pass_start_w ||
        ((s_r[2] || pay_ok_w) && (!pass_tex_w || bank_free_w)));
    wire q_done_w;
    // Equal to proceed && (empty || last step): an empty quad and a non-start step proceed
    // unconditionally, so the credit and bank terms do not reach the take and the plane
    // read address.
    assign q_done_w = q_valid_r && !flush_i && (q_empty_w || s_r == {dual_w, 2'b11});
    assign quad_ready_w = (!q_valid_r || q_done_w) && !flush_i &&
        (!first_next_r || sq_any_w);
    wire q_take_w;
    assign q_take_w = quad_valid_w && quad_ready_w;
    wire prim_done_w;
    assign prim_done_w = q_done_w && q_last_r;
    wire alloc_w;
    assign alloc_w = proceed_w && !q_empty_w && pass_start_w && pass_tex_w;
    // Plane store read address: the triangle's slot, loaded as its first quad is taken;
    // the read lands in plane stage P one clock after the q stage. One registered copy
    // per plane group keeps each address net local (no logic at the RAM address pins).
    wire take_first_w;
    assign take_first_w = q_take_w && first_next_r;
    wire [3:0] next_slot_w;
    assign next_slot_w = sq_r[sq_rp_r[1:0]];
    (* keep = "true", syn_preserve = 1 *) reg [47:0] cur_slot_copy_r;
    always @(posedge clk_i) begin
        if (take_first_w) cur_slot_copy_r <= {12{next_slot_w}};
    end

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            head_r <= 4'd0;
            head_inc_r <= 4'd1;
            head_copy_r <= 12'd0;
            head_inc_copy_r <= {3{4'd1}};
            popped_copy_r <= 10'd0;
            committed_r <= 5'd0;
            sq_wp_r <= 3'd0;
            sq_rp_r <= 3'd0;
            prims_r <= 5'd0;
            q_valid_r <= 1'b0;
            first_next_r <= 1'b1;
            s_r <= 3'd0;
            pay_count_r <= 6'd0;
        end else if (flush_i) begin
            head_r <= 4'd0;
            head_inc_r <= 4'd1;
            head_copy_r <= 12'd0;
            head_inc_copy_r <= {3{4'd1}};
            popped_copy_r <= 10'd0;
            committed_r <= 5'd0;
            sq_wp_r <= 3'd0;
            sq_rp_r <= 3'd0;
            prims_r <= 5'd0;
            q_valid_r <= 1'b0;
            first_next_r <= 1'b1;
            s_r <= 3'd0;
            pay_count_r <= 6'd0;
        end else begin
            head_r <= head_next_w;
            head_inc_r <= head_next_w + 4'd1;
            head_copy_r <= {3{head_next_w}};
            head_inc_copy_r <= {3{head_next_w + 4'd1}};
            popped_copy_r <= {10{job_pop_w}};
            committed_r <= committed_r + {4'b0, job_commit_r} - {4'b0, job_pop_w};
            sq_wp_r <= sq_wp_r + {2'b0, prim_take_w};
            sq_rp_r <= sq_rp_r + {2'b0, q_take_w && first_next_r};
            prims_r <= prims_r + {4'b0, prim_take_w} - {4'b0, prim_done_w};
            pay_count_r <= pay_count_r + {5'b0, proceed_w && !q_empty_w && s_r == 3'd0} +
                {5'b0, tok_pay_w || tok_state_pay_w || rect_pay_we_w} - {5'b0, pay_pop_i};
            if (q_take_w) begin
                q_valid_r <= 1'b1;
                first_next_r <= quad_last_w;
                s_r <= 3'd0;
            end else if (q_done_w) begin
                q_valid_r <= 1'b0;
            end else if (proceed_w) begin
                s_r <= s_r + 3'd1;
            end
        end
    end
    always @(posedge clk_i) begin
        if (q_take_w) begin
            q_x_r <= quad_x_w;
            q_y_r <= quad_y_w;
            q_mask_r <= quad_mask_w;
            q_cov_r <= quad_cov_w;
            q_row_r <= quad_row_w;
            q_last_r <= quad_last_w;
            q_first_r <= first_next_r;
        end
        if (alloc_w) cur_bank_r <= ab_r;
    end
    assign job_release_o = prim_done_w || (tok_done_w && !flush_i) || rect_pop_w;

    // ---------------------------------------------------------------- rectangles
    // Starts after the triangle work ahead of it has issued all requests (list order).
    wire rect_req_valid_w;
    wire rect_req_unit_w;
    wire [32:0] rect_s0_w;
    wire [32:0] rect_t0_w;
    wire [12:0] rect_lod_w;
    wire rect_pay_we_w;
    wire [319:0] rect_pay_data_w;
    edrv32_gpu2_tile_rect_gen u_rect_gen (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .flush_i(flush_i),
        .start_i(job_valid_w && job_type_w == 3'd6 && drained_w),
        .job_valid_i(job_valid_w),
        .job_type_i(job_type_w),
        .job_i(job_w[303:0]),
        .job_pop_o(rect_pop_w),
        .tex_en_i(tex_en_r),
        .fog_en_i(fog_en_r),
        .disc_w_i(disc_w_r),
        .disc_h_i(disc_h_r),
        .req_valid_o(rect_req_valid_w),
        .req_ready_i(req_ready_i),
        .req_unit_o(rect_req_unit_w),
        .req_s0_o(rect_s0_w),
        .req_t0_o(rect_t0_w),
        .req_s1_o(req_s1_o),
        .req_t1_o(req_t1_o),
        .req_lod_o(rect_lod_w),
        .pay_ok_i(pay_ok_w),
        .pay_we_o(rect_pay_we_w),
        .pay_data_o(rect_pay_data_w),
        .busy_o(rect_busy_w),
        .sel_o(rect_sel_w)
    );

    // ---------------------------------------------------------------- planes
    // Base update for every plane on the first clock of a quad: the first quad takes the
    // start value, a later row R+2gy, otherwise B+2gx. Pixel ops of a pass:
    // 0 out=base (pass 0) or B (pass 1), 1 out+=gx, 2 out=B+gy, 3 out+=gx.
    // The q-stage decisions below are registered into plane stage P; every plane keeps
    // its own control copies, split low/high half, so no shared net enables or selects
    // the wide plane registers (timing record 2026-12-07).
    wire upd_w;
    assign upd_w = proceed_w && s_r == 3'd0;
    wire [1:0] op_w;
    assign op_w = s_r[1:0];
    wire out0_w;
    assign out0_w = proceed_w && !q_empty_w && !s_r[2];
    wire out1_w;
    assign out1_w = proceed_w && !q_empty_w && s_r[2];

    // Fixed planes: tag 0 Z (42 bits), 1-4 RGBA (26), 5 fog (31), arithmetic modulo 2^W.
    wire [41:0] z_out_w;
    wire [103:0] c_out_w;
    wire [30:0] f_out_w;
    genvar t;
    generate
        for (t = 0; t < 6; t = t + 1) begin : g_fix
            localparam W = (t == 0) ? 42 : (t == 5) ? 31 : 26;
            localparam N = (W + 31) / 32;
            wire [N*32-1:0] start_w;
            wire [N*32-1:0] gx_w;
            wire [N*32-1:0] gy_w;
            wire [3:0] addr_w;
            assign addr_w = cur_slot_copy_r[t*4 +: 4];
            wire [N*32-1:0] start_in_w;
            wire [N*32-1:0] gx_in_w;
            wire [N*32-1:0] gy_in_w;
            assign start_in_w = {{(N*32-W){1'b0}}, fix_start_r[W-1:0]};
            assign gx_in_w = {{(N*32-W){1'b0}}, fix_grad_x_r[W-1:0]};
            assign gy_in_w = {{(N*32-W){1'b0}}, fix_grad_y_r[W-1:0]};
            genvar b;
            for (b = 0; b < N; b = b + 1) begin : g_brick
                edrv32_ram_gpu2_tile_16x32 u_start (
                    .clk_i(clk_i),
                    .wr_en_i(fix_start_valid_r && fix_start_tag_r == t),
                    .wr_addr_i(fix_start_slot_r),
                    .wr_data_i(start_in_w[b*32 +: 32]),
                    .rd_en_i(1'b1),
                    .rd_addr_i(addr_w),
                    .rd_data_o(start_w[b*32 +: 32])
                );
                edrv32_ram_gpu2_tile_16x32 u_gx (
                    .clk_i(clk_i),
                    .wr_en_i(fix_grad_valid_r && fix_grad_tag_r == t),
                    .wr_addr_i(fix_grad_slot_r),
                    .wr_data_i(gx_in_w[b*32 +: 32]),
                    .rd_en_i(1'b1),
                    .rd_addr_i(addr_w),
                    .rd_data_o(gx_w[b*32 +: 32])
                );
                edrv32_ram_gpu2_tile_16x32 u_gy (
                    .clk_i(clk_i),
                    .wr_en_i(fix_grad_valid_r && fix_grad_tag_r == t),
                    .wr_addr_i(fix_grad_slot_r),
                    .wr_data_i(gy_in_w[b*32 +: 32]),
                    .rd_en_i(1'b1),
                    .rd_addr_i(addr_w),
                    .rd_data_o(gy_w[b*32 +: 32])
                );
            end
            reg [W-1:0] b_r;
            reg [W-1:0] r_r;
            reg [W-1:0] out_r;
            wire [W-1:0] gx_v_w;
            wire [W-1:0] gy_v_w;
            assign gx_v_w = gx_w[W-1:0];
            assign gy_v_w = gy_w[W-1:0];
            localparam H = W / 2;
            (* keep = "true", syn_preserve = 1 *) reg [1:0] c_upd_r;
            (* keep = "true", syn_preserve = 1 *) reg [1:0] c_rupd_r;
            (* keep = "true", syn_preserve = 1 *) reg [1:0] c_out_r;
            (* keep = "true", syn_preserve = 1 *) reg [1:0] c_first_r;
            (* keep = "true", syn_preserve = 1 *) reg [1:0] c_row_r;
            (* keep = "true", syn_preserve = 1 *) reg [1:0] c_op2_r;
            (* keep = "true", syn_preserve = 1 *) reg [1:0] c_op0_r;
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) begin
                    c_upd_r <= 2'b00;
                    c_rupd_r <= 2'b00;
                    c_out_r <= 2'b00;
                end else begin
                    c_upd_r <= {2{upd_w}};
                    c_rupd_r <= {2{upd_w && (q_first_r || q_row_r)}};
                    c_out_r <= {2{out0_w}};
                end
            end
            always @(posedge clk_i) begin
                c_first_r <= {2{q_first_r}};
                c_row_r <= {2{q_row_r}};
                c_op2_r <= {2{op_w == 2'd2}};
                c_op0_r <= {2{op_w == 2'd0}};
            end
            wire [W-1:0] first_m_w;
            wire [W-1:0] row_m_w;
            wire [W-1:0] op2_m_w;
            wire [W-1:0] op0_m_w;
            assign first_m_w = {{(W-H){c_first_r[1]}}, {H{c_first_r[0]}}};
            assign row_m_w = {{(W-H){c_row_r[1]}}, {H{c_row_r[0]}}};
            assign op2_m_w = {{(W-H){c_op2_r[1]}}, {H{c_op2_r[0]}}};
            assign op0_m_w = {{(W-H){c_op0_r[1]}}, {H{c_op0_r[0]}}};
            wire [W-1:0] acc_w;
            wire [W-2:0] inc_w;
            wire [W-1:0] sum_w;
            assign acc_w = (row_m_w & r_r) | (~row_m_w & b_r);
            assign inc_w = (row_m_w[W-2:0] & gy_v_w[W-2:0]) | (~row_m_w[W-2:0] & gx_v_w[W-2:0]);
            assign sum_w = acc_w + {inc_w, 1'b0};
            wire [W-1:0] base_w;
            assign base_w = (first_m_w & start_w[W-1:0]) | (~first_m_w & sum_w);
            wire [W-1:0] step_w;
            assign step_w = ((op2_m_w & b_r) | (~op2_m_w & out_r)) +
                ((op2_m_w & gy_v_w) | (~op2_m_w & gx_v_w));
            wire [W-1:0] out_next_w;
            assign out_next_w = (op0_m_w & base_w) | (~op0_m_w & step_w);
            always @(posedge clk_i) begin
                if (c_upd_r[0]) b_r[H-1:0] <= base_w[H-1:0];
                if (c_upd_r[1]) b_r[W-1:H] <= base_w[W-1:H];
                if (c_rupd_r[0]) r_r[H-1:0] <= base_w[H-1:0];
                if (c_rupd_r[1]) r_r[W-1:H] <= base_w[W-1:H];
                if (c_out_r[0]) out_r[H-1:0] <= out_next_w[H-1:0];
                if (c_out_r[1]) out_r[W-1:H] <= out_next_w[W-1:H];
            end
            if (t == 0) begin : g_z
                assign z_out_w = out_r;
            end else if (t == 5) begin : g_f
                assign f_out_w = out_r;
            end else begin : g_c
                assign c_out_w[(t-1)*26 +: 26] = out_r;
            end
            if (N * 32 > W) begin : g_unused
                wire [3*(N*32-W)-1:0] unused_w;
                assign unused_w = {start_w[N*32-1:W], gx_w[N*32-1:W], gy_w[N*32-1:W]};
            end
        end
    endgenerate

    // Texture planes: tags 6-8 unit 0 s/t/q, 9-11 unit 1; 62-bit sums of signed48 steps.
    wire [61:0] tex_out_w [0:5];
    wire [9:0] tex_exp_w [0:5];
    generate
        for (t = 0; t < 6; t = t + 1) begin : g_tex
            wire [3:0] addr_w;
            assign addr_w = cur_slot_copy_r[(t+6)*4 +: 4];
            wire [63:0] start_w;
            wire [127:0] grad_w;
            wire [127:0] grad_in_w;
            assign grad_in_w = {22'b0, grad_exp_r, grad_y_r, grad_x_r};
            wire [63:0] start_in_w;
            assign start_in_w = {2'b0, tex_start_r};
            genvar b;
            for (b = 0; b < 2; b = b + 1) begin : g_start
                edrv32_ram_gpu2_tile_16x32 u_start (
                    .clk_i(clk_i),
                    .wr_en_i(tex_start_valid_r && tex_start_tag_r == t + 6),
                    .wr_addr_i(tex_start_slot_r),
                    .wr_data_i(start_in_w[b*32 +: 32]),
                    .rd_en_i(1'b1),
                    .rd_addr_i(addr_w),
                    .rd_data_o(start_w[b*32 +: 32])
                );
            end
            for (b = 0; b < 4; b = b + 1) begin : g_grad
                edrv32_ram_gpu2_tile_16x32 u_grad (
                    .clk_i(clk_i),
                    .wr_en_i(grad_valid_r && grad_tag_r == t + 6),
                    .wr_addr_i(grad_slot_r),
                    .wr_data_i(grad_in_w[b*32 +: 32]),
                    .rd_en_i(1'b1),
                    .rd_addr_i(addr_w),
                    .rd_data_o(grad_w[b*32 +: 32])
                );
            end
            wire [61:0] gx_v_w;
            wire [61:0] gy_v_w;
            assign gx_v_w = {{14{grad_w[47]}}, grad_w[47:0]};
            assign gy_v_w = {{14{grad_w[95]}}, grad_w[95:48]};
            // Unit 1 runs in pass 1 when both units are on.
            localparam W = 62;
            wire upd_out_w;
            assign upd_out_w = (t >= 3 && dual_w) ? out1_w : out0_w;
            reg [61:0] b_r;
            reg [61:0] r_r;
            reg [61:0] out_r;
            reg [9:0] exp_r;
            localparam H = W / 2;
            (* keep = "true", syn_preserve = 1 *) reg [1:0] c_upd_r;
            (* keep = "true", syn_preserve = 1 *) reg [1:0] c_rupd_r;
            (* keep = "true", syn_preserve = 1 *) reg [1:0] c_out_r;
            (* keep = "true", syn_preserve = 1 *) reg [1:0] c_first_r;
            (* keep = "true", syn_preserve = 1 *) reg [1:0] c_row_r;
            (* keep = "true", syn_preserve = 1 *) reg [1:0] c_op2_r;
            (* keep = "true", syn_preserve = 1 *) reg [1:0] c_op0_r;
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) begin
                    c_upd_r <= 2'b00;
                    c_rupd_r <= 2'b00;
                    c_out_r <= 2'b00;
                end else begin
                    c_upd_r <= {2{upd_w}};
                    c_rupd_r <= {2{upd_w && (q_first_r || q_row_r)}};
                    c_out_r <= {2{upd_out_w}};
                end
            end
            always @(posedge clk_i) begin
                c_first_r <= {2{q_first_r}};
                c_row_r <= {2{q_row_r}};
                c_op2_r <= {2{op_w == 2'd2}};
                c_op0_r <= {2{op_w == 2'd0}};
            end
            wire [W-1:0] first_m_w;
            wire [W-1:0] row_m_w;
            wire [W-1:0] op2_m_w;
            wire [W-1:0] op0_m_w;
            assign first_m_w = {{(W-H){c_first_r[1]}}, {H{c_first_r[0]}}};
            assign row_m_w = {{(W-H){c_row_r[1]}}, {H{c_row_r[0]}}};
            assign op2_m_w = {{(W-H){c_op2_r[1]}}, {H{c_op2_r[0]}}};
            assign op0_m_w = {{(W-H){c_op0_r[1]}}, {H{c_op0_r[0]}}};
            wire [W-1:0] acc_w;
            wire [W-2:0] inc_w;
            wire [W-1:0] sum_w;
            assign acc_w = (row_m_w & r_r) | (~row_m_w & b_r);
            assign inc_w = (row_m_w[W-2:0] & gy_v_w[W-2:0]) | (~row_m_w[W-2:0] & gx_v_w[W-2:0]);
            assign sum_w = acc_w + {inc_w, 1'b0};
            wire [W-1:0] base_w;
            assign base_w = (first_m_w & start_w[61:0]) | (~first_m_w & sum_w);
            wire [W-1:0] step_w;
            assign step_w = ((op2_m_w & b_r) | (~op2_m_w & out_r)) +
                ((op2_m_w & gy_v_w) | (~op2_m_w & gx_v_w));
            (* keep = "true", syn_preserve = 1 *) reg [1:0] c_hi_r;
            always @(posedge clk_i) begin
                c_hi_r <= {2{s_r[2]}};
            end
            wire [W-1:0] hi_m_w;
            assign hi_m_w = {{(W-H){c_hi_r[1]}}, {H{c_hi_r[0]}}};
            // op 0: pass 0 takes the base, pass 1 the quad's B.
            wire [W-1:0] start_val_w;
            assign start_val_w = (hi_m_w & b_r) | (~hi_m_w & base_w);
            wire [W-1:0] out_next_w;
            assign out_next_w = (op0_m_w & start_val_w) | (~op0_m_w & step_w);
            always @(posedge clk_i) begin
                if (c_upd_r[0]) b_r[H-1:0] <= base_w[H-1:0];
                if (c_upd_r[1]) b_r[W-1:H] <= base_w[W-1:H];
                if (c_rupd_r[0]) r_r[H-1:0] <= base_w[H-1:0];
                if (c_rupd_r[1]) r_r[W-1:H] <= base_w[W-1:H];
                if (c_out_r[0]) out_r[H-1:0] <= out_next_w[H-1:0];
                if (c_out_r[1]) begin
                    out_r[W-1:H] <= out_next_w[W-1:H];
                    exp_r <= grad_w[105:96];
                end
            end
            assign tex_out_w[t] = out_r;
            assign tex_exp_w[t] = exp_r;
            wire [23:0] unused_w;
            assign unused_w = {start_w[63:62], grad_w[127:106]};
        end
    endgenerate

    // ---------------------------------------------------------------- plane stage P
    // The q-stage step registered: its plane values are computed in this clock.
    reg [1:0] p_idx_r;
    reg p_pass0_r;
    reg p_tex_r;
    reg p_unit_r;
    reg [3:0] p_bank_r;
    reg [4:0] p_x_r;
    reg [4:0] p_y_r;
    reg [3:0] p_mask_r;
    reg [7:0] p_cov_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            p_valid_r <= 1'b0;
        end else begin
            p_valid_r <= proceed_w && !q_empty_w;
        end
    end
    always @(posedge clk_i) begin
        p_idx_r <= s_r[1:0];
        p_pass0_r <= !s_r[2];
        p_tex_r <= pass_tex_w;
        p_unit_r <= pass_unit_w;
        p_bank_r <= alloc_w ? ab_r : cur_bank_r;
        p_x_r <= q_x_r;
        p_y_r <= q_y_r;
        p_mask_r <= q_mask_r;
        p_cov_r <= q_cov_r[{s_r[1:0], 3'b0} +: 8];
    end

    // ---------------------------------------------------------------- pixel stage 1
    // The pixel of the previous clock: fixed outputs, perspective input.
    reg [1:0] px1_idx_r;
    reg px1_pass0_r;
    reg px1_tex_r;
    reg px1_unit_r;
    reg [3:0] px1_bank_r;
    reg [4:0] px1_x_r;
    reg [4:0] px1_y_r;
    reg [3:0] px1_mask_r;
    reg [7:0] px1_cov_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            px1_valid_r <= 1'b0;
        end else begin
            px1_valid_r <= p_valid_r && !flush_i;
        end
    end
    always @(posedge clk_i) begin
        px1_idx_r <= p_idx_r;
        px1_pass0_r <= p_pass0_r;
        px1_tex_r <= p_tex_r;
        px1_unit_r <= p_unit_r;
        px1_bank_r <= p_bank_r;
        px1_x_r <= p_x_r;
        px1_y_r <= p_y_r;
        px1_mask_r <= p_mask_r;
        px1_cov_r <= p_cov_r;
    end

    // spec 2.6.11: Q16 value as signed W bits, R to an integer ((t+2^15)>>16), clamped.
    wire [41:0] z_round_w;
    assign z_round_w = z_out_w + 42'h8000;
    wire [25:0] z_int_w;
    assign z_int_w = z_round_w[41:16];
    wire [23:0] z_max_w;
    assign z_max_w = depth24_r ? 24'hffffff : 24'h00ffff;
    wire [23:0] z_q_w;
    assign z_q_w = z_int_w[25] ? 24'd0 : (z_int_w > {2'b0, z_max_w}) ? z_max_w : z_int_w[23:0];
    wire [30:0] f_round_w;
    assign f_round_w = f_out_w + 31'h8000;
    wire [14:0] f_int_w;
    assign f_int_w = f_round_w[30:16];
    wire [12:0] f_q_w;
    assign f_q_w = !fog_en_r || f_int_w[14] ? 13'd0 :
        (f_int_w > 15'd4096) ? 13'd4096 : f_int_w[12:0];
    reg [31:0] c_q_w;
    reg [25:0] c_round_w;
    integer c;
    always @(*) begin
        for (c = 0; c < 4; c = c + 1) begin
            c_round_w = c_out_w[c*26 +: 26] + 26'h8000;
            c_q_w[c*8 +: 8] = c_round_w[25] ? 8'd0 :
                (c_round_w[24:16] > 9'd255) ? 8'hff : c_round_w[23:16];
        end
    end
    wire [15:0] unused_round_w;
    assign unused_round_w = z_round_w[15:0] | f_round_w[15:0] | c_round_w[15:0];

    // ---------------------------------------------------------------- pixel stage 2: payload
    // Payload quad entry: [1:0] type 0, [6:2] x, [11:7] y, [15:12] mask, [17:16] units,
    // pixel p at [18+69p +: 69] = {fog13, primary32, depth24}. Tokens: [1:0] 1 state,
    // 2 clear, 3 tile end, [33:2] address.
    reg [68:0] px2_pix_r;
    reg [1:0] px2_idx_r;
    reg [4:0] px2_x_r;
    reg [4:0] px2_y_r;
    reg [3:0] px2_mask_r;
    reg [68:0] hold_r [0:2];
    reg [7:0] px2_cov_r;
    reg [7:0] hold_cov_r [0:2];
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            px2_valid_r <= 1'b0;
        end else begin
            px2_valid_r <= px1_valid_r && px1_pass0_r && !flush_i;
        end
    end
    always @(posedge clk_i) begin
        px2_pix_r <= {f_q_w, c_q_w, z_q_w};
        px2_idx_r <= px1_idx_r;
        px2_x_r <= px1_x_r;
        px2_y_r <= px1_y_r;
        px2_mask_r <= px1_mask_r;
        px2_cov_r <= px1_cov_r;
        if (px2_valid_r && px2_idx_r != 2'd3) begin
            hold_r[px2_idx_r] <= px2_pix_r;
            hold_cov_r[px2_idx_r] <= px2_cov_r;
        end
    end
    wire quad_pay_w;
    assign quad_pay_w = px2_valid_r && px2_idx_r == 2'd3;
    assign pay_we_o = (quad_pay_w && !flush_i) || tok_pay_w || tok_state_pay_w ||
        rect_pay_we_w;
    // Writers are exclusive: rectangles and tokens run with the triangle pipeline drained.
    wire [351:0] quad_tok_pay_w;
    assign quad_tok_pay_w = quad_pay_w ?
        {px2_cov_r, hold_cov_r[2], hold_cov_r[1], hold_cov_r[0], 26'b0, px2_pix_r, hold_r[2],
        hold_r[1], hold_r[0], tex_en_r, px2_mask_r, px2_y_r, px2_x_r, 2'd0} :
        {318'b0, job_w[34:3], job_type_w == 3'd1 ? 2'd1 : job_type_w == 3'd2 ? 2'd2 : 2'd3};
    // rect_sel_w copies equal rect_busy_w (registered next state of rect_gen).
    assign pay_data_o[175:0] = rect_sel_w[1] ? rect_pay_data_w[175:0] : quad_tok_pay_w[175:0];
    assign pay_data_o[351:176] = rect_sel_w[2] ? {32'hffffffff, rect_pay_data_w[319:176]} :
        quad_tok_pay_w[351:176];

    // ---------------------------------------------------------------- perspective and LOD
    wire [61:0] ps_w;
    wire [61:0] pt_w;
    wire [61:0] pq_w;
    wire [9:0] ps_exp_w;
    wire [9:0] pt_exp_w;
    wire [9:0] pq_exp_w;
    assign ps_w = px1_unit_r ? tex_out_w[3] : tex_out_w[0];
    assign pt_w = px1_unit_r ? tex_out_w[4] : tex_out_w[1];
    assign pq_w = px1_unit_r ? tex_out_w[5] : tex_out_w[2];
    assign ps_exp_w = px1_unit_r ? tex_exp_w[3] : tex_exp_w[0];
    assign pt_exp_w = px1_unit_r ? tex_exp_w[4] : tex_exp_w[1];
    assign pq_exp_w = px1_unit_r ? tex_exp_w[5] : tex_exp_w[2];
    wire persp_in_w;
    assign persp_in_w = px1_valid_r && px1_tex_r && !flush_i;
    wire uv_valid_w;
    wire u_sign_w;
    wire [17:0] u_mag_w;
    wire [11:0] u_exp_w;
    wire v_sign_w;
    wire [17:0] v_mag_w;
    wire [11:0] v_exp_w;
    edrv32_gpu2_tile_persp u_persp (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .flush_i(flush_i),
        .valid_i(persp_in_w),
        .s_i(ps_w),
        .s_exp_i(ps_exp_w),
        .t_i(pt_w),
        .t_exp_i(pt_exp_w),
        .q_i(pq_w),
        .q_exp_i(pq_exp_w),
        .valid_o(uv_valid_w),
        .u_sign_o(u_sign_w),
        .u_mag_o(u_mag_w),
        .u_exp_o(u_exp_w),
        .v_sign_o(v_sign_w),
        .v_mag_o(v_mag_w),
        .v_exp_o(v_exp_w)
    );
    // Pixel index, bank and unit follow the perspective latency (14). The last stage feeds
    // the LOD and request logic, so it stays a flip-flop (a LUT shift register has a slow
    // output).
    reg [6:0] side_r [1:13];
    (* syn_srlstyle = "registers" *) reg [6:0] side_last_r;
    integer d;
    always @(posedge clk_i) begin
        side_r[1] <= {px1_unit_r, px1_bank_r, px1_idx_r};
        for (d = 2; d <= 13; d = d + 1) side_r[d] <= side_r[d-1];
        side_last_r <= side_r[13];
    end
    wire uv_unit_w;
    wire [3:0] uv_bank_w;
    wire [1:0] uv_idx_w;
    assign {uv_unit_w, uv_bank_w, uv_idx_w} = side_last_r;
    wire lod_valid_w;
    wire [12:0] lod_w;
    edrv32_gpu2_tile_lod u_lod (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .flush_i(flush_i),
        .valid_i(uv_valid_w),
        .index_i(uv_idx_w),
        .u_sign_i(u_sign_w),
        .u_mag_i(u_mag_w),
        .u_exp_i(u_exp_w),
        .v_sign_i(v_sign_w),
        .v_mag_i(v_mag_w),
        .v_exp_i(v_exp_w),
        .width_log2_i(lw_r[uv_unit_w]),
        .height_log2_i(lh_r[uv_unit_w]),
        .lod_valid_o(lod_valid_w),
        .lod_o(lod_w)
    );

    // ---------------------------------------------------------------- sample requests
    // Sixteen banks of four pixels (eight are one short of the alloc-to-request lifetime
    // after the plane stage P, timing record 2026-12-07): a textured pass takes a bank at its first pixel; the
    // bank's requests issue once its LOD is known, uncovered pixels skipped.
    reg [3:0] ib_r;
    reg [1:0] ip_r;
    reg [3:0] lb_r;
    reg [15:0] lod_ready_r;
    reg [12:0] bank_lod_r [0:15];
    reg [3:0] bank_mask_r [0:15];
    reg [15:0] bank_unit_r;
    assign bank_free_w = banks_used_r != 5'd16;
    wire [5:0] rd_ptr_w;
    wire bank_ready_w;
    assign bank_ready_w = lod_ready_r[ib_r];
    wire cov_w;
    assign cov_w = bank_mask_r[ib_r][ip_r];
    wire sample_valid_w;
    assign sample_valid_w = bank_ready_w && cov_w;
    wire advance_w;
    assign advance_w = bank_ready_w && (!cov_w || req_ready_i);
    wire bank_done_w;
    assign bank_done_w = advance_w && ip_r == 2'd3;
    assign rd_ptr_w = {ib_r, ip_r} + {5'b0, advance_w};
    // Copies of {ib_r, ip_r}, one per word RAM, so each read address drives one RAM.
    (* keep = "true", syn_preserve = 1 *) reg [11:0] ptr_copy_r;
    wire [5:0] u_rd_addr_w;
    wire [5:0] v_rd_addr_w;
    assign u_rd_addr_w = ptr_copy_r[5:0] + {5'b0, advance_w};
    assign v_rd_addr_w = ptr_copy_r[11:6] + {5'b0, advance_w};
    wire [31:0] u_word_w;
    wire [31:0] v_word_w;
    edrv32_ram_gpu2_tile_64x32 u_uword (
        .clk_i(clk_i),
        .wr_en_i(uv_valid_w),
        .wr_addr_i({uv_bank_w, uv_idx_w}),
        .wr_data_i({1'b0, u_sign_w, u_mag_w, u_exp_w}),
        .rd_en_i(1'b1),
        .rd_addr_i(u_rd_addr_w),
        .rd_data_o(u_word_w)
    );
    edrv32_ram_gpu2_tile_64x32 u_vword (
        .clk_i(clk_i),
        .wr_en_i(uv_valid_w),
        .wr_addr_i({uv_bank_w, uv_idx_w}),
        .wr_data_i({1'b0, v_sign_w, v_mag_w, v_exp_w}),
        .rd_en_i(1'b1),
        .rd_addr_i(v_rd_addr_w),
        .rd_data_o(v_word_w)
    );
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            ab_r <= 4'd0;
            ib_r <= 4'd0;
            ip_r <= 2'd0;
            ptr_copy_r <= 12'd0;
            lb_r <= 4'd0;
            lod_ready_r <= 16'd0;
            banks_used_r <= 5'd0;
        end else if (flush_i) begin
            ab_r <= 4'd0;
            ib_r <= 4'd0;
            ip_r <= 2'd0;
            ptr_copy_r <= 12'd0;
            lb_r <= 4'd0;
            lod_ready_r <= 16'd0;
            banks_used_r <= 5'd0;
        end else begin
            ab_r <= ab_r + {3'b0, alloc_w};
            {ib_r, ip_r} <= rd_ptr_w;
            ptr_copy_r <= {2{rd_ptr_w}};
            lb_r <= lb_r + {3'b0, lod_valid_w};
            if (lod_valid_w) lod_ready_r[lb_r] <= 1'b1;
            if (bank_done_w) lod_ready_r[ib_r] <= 1'b0;
            banks_used_r <= banks_used_r + {4'b0, alloc_w} - {4'b0, bank_done_w};
        end
    end
    always @(posedge clk_i) begin
        if (lod_valid_w) bank_lod_r[lb_r] <= lod_w;
        if (alloc_w) begin
            bank_mask_r[ab_r] <= q_mask_r;
            bank_unit_r[ab_r] <= pass_unit_w;
        end
    end
    wire req_unit_w;
    assign req_unit_w = bank_unit_r[ib_r];
    wire [3:0] req_lw_w;
    wire [3:0] req_lh_w;
    assign req_lw_w = lw_r[req_unit_w];
    assign req_lh_w = lh_r[req_unit_w];
    // Level-0 amounts -e-8-log2(size) (tex unit contract).
    wire [11:0] amount_s_w;
    wire [11:0] amount_t_w;
    assign amount_s_w = 12'd0 - u_word_w[11:0] - 12'd8 - {8'b0, req_lw_w};
    assign amount_t_w = 12'd0 - v_word_w[11:0] - 12'd8 - {8'b0, req_lh_w};
    wire [18:0] u_signed_w;
    wire [18:0] v_signed_w;
    assign u_signed_w = u_word_w[30] ? (19'd0 - {1'b0, u_word_w[29:12]}) :
        {1'b0, u_word_w[29:12]};
    assign v_signed_w = v_word_w[30] ? (19'd0 - {1'b0, v_word_w[29:12]}) :
        {1'b0, v_word_w[29:12]};
    wire [3:0] unused_req_w;
    assign unused_req_w = {u_word_w[31], v_word_w[31], amount_s_w[11], amount_t_w[11]};

    // Requesters are exclusive: triangle samples, tokens (drained) and rectangle pairs.
    assign req_valid_o = sample_valid_w || tok_req_w || rect_req_valid_w;
    assign req_kind_o = tok_req_w ? (job_type_w == 3'd1 ? 2'd1 : 2'd2) : 2'd0;
    assign req_unit_o = rect_busy_w ? rect_req_unit_w : req_unit_w;
    assign req_pair_o = rect_busy_w;
    assign req_s_o = rect_sel_w[0] ? rect_s0_w : {{14{u_signed_w[18]}}, u_signed_w};
    assign req_t_o = rect_sel_w[0] ? rect_t0_w : {{14{v_signed_w[18]}}, v_signed_w};
    assign req_amount_s_o = rect_sel_w[3] ? 11'd8 : amount_s_w[10:0];
    assign req_amount_t_o = rect_sel_w[3] ? 11'd8 : amount_t_w[10:0];
    assign req_normalized_o = !rect_sel_w[3];
    assign req_lod_o = rect_sel_w[3] ? rect_lod_w : bank_lod_r[ib_r];
    assign req_state0_o = job_w[132:35];
    assign req_state1_o = job_w[230:133];
    wire [15:0] unused_job_w;
    assign unused_job_w = job_w[319:304];
endmodule
