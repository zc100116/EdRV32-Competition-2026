// File: edrv32_gpu2_geom_draw.v
// Spec: gpu-v2-spec 2.2-2.5 (geometry state packet, programs, constants, DRAW_ARRAYS/
//       DRAW_ELEMENTS); design 2026-12-08-gpu2-geom-rewrite section 4.
// Description: Geometry draw: state packet registers and viewport constants, attribute and
//              output scan at each draw, index lookup, attribute fetch, vertex engine, SFU,
//              post (distances, projection, records, emit) and the record writer. The draw
//              owns the read port during DRAW; index and attribute reads share it in order.
// Clock domain: clk_gpu.
module edrv32_gpu2_geom_draw (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // STATE packet beats, PROGRAM rows, CONSTANTS rows.
    input wire cfg_valid_i,
    input wire [1:0] cfg_beat_i,
    input wire [255:0] cfg_data_i,
    input wire [31:0] cfg_pixel_i,
    output reg cfg_done_o,
    input wire program_write_i,
    input wire [9:0] program_addr_i,
    input wire [175:0] program_data_i,
    input wire constant_write_i,
    input wire [6:0] constant_addr_i,
    input wire [127:0] constant_data_i,

    // FRAME_BEGIN.
    input wire frame_valid_i,
    input wire [11:0] frame_width_i,
    input wire [11:0] frame_height_i,
    input wire [4:0] frame_columns_i,
    input wire [31:0] frame_vertex_i,
    input wire [31:0] frame_clip_i,

    // DRAW.
    input wire draw_valid_i,
    output wire draw_ready_o,
    input wire [2:0] draw_kind_i,
    input wire draw_indexed_i,
    input wire [31:0] draw_index_base_i,
    input wire [31:0] draw_first_i,
    input wire [31:0] draw_count_i,
    output reg done_o,
    output wire idle_o,

    // Bin appends.
    output wire bin_valid_o,
    input wire bin_ready_i,
    output wire [7:0] bin_tile_o,
    output wire [95:0] bin_item_o,
    output wire [31:0] bin_pixel_o,
    input wire bin_done_i,

    // Reads (index beats, attribute beats) and record writes.
    output wire grd_arvalid_o,
    input wire grd_arready_i,
    output wire [31:0] grd_araddr_o,
    output wire [3:0] grd_arlen_o,
    input wire grd_rvalid_i,
    output wire grd_rready_o,
    input wire [255:0] grd_rdata_i,
    input wire [1:0] grd_rresp_i,
    input wire grd_rlast_i,
    output wire gwr_awvalid_o,
    input wire gwr_awready_i,
    output wire [31:0] gwr_awaddr_o,
    output wire [3:0] gwr_awlen_o,
    output wire gwr_wvalid_o,
    input wire gwr_wready_i,
    output wire [255:0] gwr_wdata_o,
    output wire [31:0] gwr_wstrb_o,
    output wire gwr_wlast_o,
    input wire gwr_bvalid_i,
    output wire gwr_bready_o,
    input wire [1:0] gwr_bresp_i,
    output wire write_active_o,

    // Stop, quiet and events.
    input wire gpu_stop_i,
    output wire quiet_o,
    output reg [19:0] perf_o
);
    localparam [2:0] G_IDLE = 3'd0;
    localparam [2:0] G_SCAN = 3'd1;
    localparam [2:0] G_SCAN_WAIT = 3'd2;
    localparam [2:0] G_BEGIN = 3'd3;
    localparam [2:0] G_RUN0 = 3'd4;
    localparam [2:0] G_RUN = 3'd5;

    integer k;
    // Compute units restart on stop; the record writer and read routing drain instead.
    wire unit_rst_n_w = rst_n_i && !gpu_stop_i;

    // ------------------------------------------------------------------
    // State packet (spec 2.2 w0-w31) and frame registers.
    // ------------------------------------------------------------------
    reg [1023:0] state_r;
    reg [31:0] pixel_r;
    reg [11:0] width_r;
    reg [11:0] height_r;
    reg [4:0] columns_r;
    wire [31:0] flags_w = state_r[12*32 +: 32];
    wire [31:0] vp_w = state_r[13*32 +: 32];
    wire [31:0] size_w = state_r[14*32 +: 32];
    wire [31:0] scissor0_w = state_r[17*32 +: 32];
    wire [31:0] scissor1_w = state_r[18*32 +: 32];
    // STATE beats are registered at the receiver with one write strobe per beat, so the
    // 1024-bit packet register is enabled from flops only.
    reg [3:0] cfg_we_r;
    reg [255:0] cfg_data_r;
    reg [31:0] cfg_pixel_r;
    always @(posedge clk_i or negedge unit_rst_n_w) begin
        if (!unit_rst_n_w) cfg_we_r <= 4'd0;
        else begin
            for (k = 0; k < 4; k = k + 1) begin
                cfg_we_r[k] <= cfg_valid_i && (cfg_beat_i == k[1:0]);
            end
        end
    end
    always @(posedge clk_i) begin
        cfg_data_r <= cfg_data_i;
        cfg_pixel_r <= cfg_pixel_i;
        for (k = 0; k < 4; k = k + 1) begin
            if (cfg_we_r[k]) state_r[k*256 +: 256] <= cfg_data_r;
        end
        if (cfg_we_r[0]) pixel_r <= cfg_pixel_r;
        if (frame_valid_i) begin
            width_r <= frame_width_i;
            height_r <= frame_height_i;
            columns_r <= frame_columns_i;
        end
    end
    // Unused: words 19-31, layout bits [31:10], reserved bits.
    wire unused_state_w = ^{state_r[1023:19*32], state_r[11*32+10 +: 22],
        state_r[9*32+10 +: 22], state_r[7*32+10 +: 22], state_r[5*32+10 +: 22],
        state_r[3*32+10 +: 22], state_r[1*32+10 +: 22], flags_w[31:18],
        scissor0_w[31:25], scissor1_w[31:24], program_data_i[175:64], grd_rresp_i};

    // Viewport constants (model geometry.project): 8 W, 16 vx + 8 W, -8 H, 16 vy + 8 H,
    // exact integers in FP32. Registered after the last STATE beat lands, cfg_done one clock
    // later.
    wire [21:0] off_x_w = {{2{vp_w[15]}}, vp_w[15:0], 4'd0} + {3'd0, size_w[15:0], 3'd0};
    wire [21:0] off_y_w = {{2{vp_w[31]}}, vp_w[31:16], 4'd0} + {3'd0, size_w[31:16], 3'd0};
    reg [22:0] off_x_r;
    reg [22:0] off_y_r;
    reg cfg_last_r;
    wire [31:0] sx_scale_w;
    wire [31:0] sy_scale_w;
    wire [31:0] sx_offset_w;
    wire [31:0] sy_offset_w;
    reg [31:0] sx_scale_r;
    reg [31:0] sy_scale_r;
    reg [31:0] sx_offset_r;
    reg [31:0] sy_offset_r;
    edrv32_gpu2_sfu_integer u_scale_x (
        .sign_i(1'b0),
        .magnitude_i({5'd0, size_w[15:0], 3'd0}),
        .biased_i(8'd150),
        .data_o(sx_scale_w)
    );
    edrv32_gpu2_sfu_integer u_scale_y (
        .sign_i(1'b1),
        .magnitude_i({5'd0, size_w[31:16], 3'd0}),
        .biased_i(8'd150),
        .data_o(sy_scale_w)
    );
    edrv32_gpu2_sfu_integer u_offset_x (
        .sign_i(off_x_r[22]),
        .magnitude_i({2'd0, off_x_r[21:0]}),
        .biased_i(8'd150),
        .data_o(sx_offset_w)
    );
    edrv32_gpu2_sfu_integer u_offset_y (
        .sign_i(off_y_r[22]),
        .magnitude_i({2'd0, off_y_r[21:0]}),
        .biased_i(8'd150),
        .data_o(sy_offset_w)
    );
    always @(posedge clk_i) begin
        off_x_r <= {off_x_w[21], off_x_w[21] ? -off_x_w : off_x_w};
        off_y_r <= {off_y_w[21], off_y_w[21] ? -off_y_w : off_y_w};
        sx_scale_r <= sx_scale_w;
        sy_scale_r <= sy_scale_w;
        sx_offset_r <= sx_offset_w;
        sy_offset_r <= sy_offset_w;
    end

    // ------------------------------------------------------------------
    // Draw control.
    // ------------------------------------------------------------------
    reg [2:0] g_state_r;
    reg [2:0] kind_r;
    reg indexed_r;
    reg [31:0] base_r;
    reg [31:0] first_r;
    reg [31:0] count_r;
    reg [5:0] used_r;
    reg [6:0] out_mask_r;
    wire scan_done_w;
    wire [5:0] scan_attr_w;
    wire [6:0] scan_out_w;
    wire lookup_ready_w;
    wire lookup_busy_w;
    wire fetch_idle_w;
    wire engine_idle_w;
    wire sfu_idle_w;
    wire post_idle_w;
    wire rec_idle_w;
    wire units_idle_w = !lookup_busy_w && fetch_idle_w && engine_idle_w && sfu_idle_w &&
        post_idle_w && rec_idle_w;
    assign draw_ready_o = (g_state_r == G_IDLE) && !gpu_stop_i;
    assign idle_o = (g_state_r == G_IDLE) && units_idle_w;
    wire draw_begin_w = g_state_r == G_BEGIN;
    // Vertices per primitive: points 1, lines 2, triangles 3.
    wire [1:0] draw_size_w = (kind_r == 3'd0) ? 2'd1 : (kind_r <= 3'd3) ? 2'd2 : 2'd3;
    always @(posedge clk_i or negedge unit_rst_n_w) begin
        if (!unit_rst_n_w) begin
            g_state_r <= G_IDLE;
            cfg_done_o <= 1'b0;
            cfg_last_r <= 1'b0;
            done_o <= 1'b0;
        end else begin
            cfg_last_r <= cfg_we_r[3];
            cfg_done_o <= cfg_last_r;
            done_o <= 1'b0;
            case (g_state_r)
                G_IDLE: if (draw_valid_i) g_state_r <= G_SCAN;
                G_SCAN: g_state_r <= G_SCAN_WAIT;
                G_SCAN_WAIT: if (scan_done_w) g_state_r <= G_BEGIN;
                G_BEGIN: if (lookup_ready_w) g_state_r <= G_RUN0;
                G_RUN0: g_state_r <= G_RUN;
                default: begin
                    if (units_idle_w) begin
                        g_state_r <= G_IDLE;
                        done_o <= 1'b1;
                    end
                end
            endcase
        end
    end
    always @(posedge clk_i) begin
        if (draw_valid_i && draw_ready_o) begin
            kind_r <= draw_kind_i;
            indexed_r <= draw_indexed_i;
            base_r <= draw_index_base_i;
            first_r <= draw_first_i;
            count_r <= draw_count_i;
        end
        if (g_state_r == G_SCAN_WAIT && scan_done_w) begin
            used_r <= scan_attr_w;
            out_mask_r <= scan_out_w;
        end
    end

    // ------------------------------------------------------------------
    // Read port: lookup (one beat, always accepted) first, then fetch; R routed in AR
    // order by a 32-entry owner ring (1 = fetch), popped on RLAST.
    // ------------------------------------------------------------------
    wire ird_arvalid_w;
    wire [31:0] ird_araddr_w;
    wire ard_arvalid_w;
    wire [31:0] ard_araddr_w;
    wire ard_arlen_w;
    wire ard_rready_w;
    reg [31:0] owner_r;
    reg [4:0] owner_wr_r;
    reg [4:0] owner_rd_r;
    reg [5:0] owner_count_r;
    wire ar_fetch_w = !ird_arvalid_w;
    assign grd_arvalid_o = (ird_arvalid_w || ard_arvalid_w) && (owner_count_r != 6'd32);
    assign grd_araddr_o = ar_fetch_w ? ard_araddr_w : ird_araddr_w;
    assign grd_arlen_o = ar_fetch_w ? {3'd0, ard_arlen_w} : 4'd0;
    wire ar_fire_w = grd_arvalid_o && grd_arready_i;
    reg owner_head_w;
    always @(*) begin
        owner_head_w = 1'b0;
        for (k = 0; k < 32; k = k + 1) begin
            if (owner_rd_r == k[4:0]) owner_head_w = owner_r[k];
        end
    end
    // After a stop the compute units restart; outstanding beats are accepted and dropped.
    assign grd_rready_o = !owner_head_w || ard_rready_w || gpu_stop_i;
    wire r_fire_w = grd_rvalid_i && grd_rready_o;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            owner_wr_r <= 5'd0;
            owner_rd_r <= 5'd0;
            owner_count_r <= 6'd0;
        end else begin
            if (ar_fire_w) owner_wr_r <= owner_wr_r + 5'd1;
            if (r_fire_w && grd_rlast_i) owner_rd_r <= owner_rd_r + 5'd1;
            owner_count_r <= owner_count_r + {5'd0, ar_fire_w} -
                {5'd0, r_fire_w && grd_rlast_i};
        end
    end
    always @(posedge clk_i) begin
        for (k = 0; k < 32; k = k + 1) begin
            if (ar_fire_w && owner_wr_r == k[4:0]) owner_r[k] <= ar_fetch_w;
        end
    end
    wire ird_rvalid_w = grd_rvalid_i && !owner_head_w && !gpu_stop_i;
    wire ard_rvalid_w = grd_rvalid_i && owner_head_w && !gpu_stop_i;
    assign quiet_o = (owner_count_r == 6'd0) && !write_active_o;

    // ------------------------------------------------------------------
    // Units.
    // ------------------------------------------------------------------
    wire miss_valid_w;
    wire miss_ready_w;
    wire [31:0] miss_index_w;
    wire [6:0] miss_vslot_w;
    wire prim_valid_w;
    wire prim_pop_w;
    wire [20:0] prim_vslot_w;
    wire [7:0] prim_miss_w;
    edrv32_gpu2_geom_lookup u_lookup (
        .clk_i(clk_i),
        .rst_n_i(unit_rst_n_w),
        .draw_valid_i(draw_begin_w),
        .draw_ready_o(lookup_ready_w),
        .draw_kind_i(kind_r),
        .draw_indexed_i(indexed_r),
        .draw_base_i(base_r),
        .draw_first_i(first_r),
        .draw_count_i(count_r),
        .ird_arvalid_o(ird_arvalid_w),
        .ird_arready_i(grd_arready_i && (owner_count_r != 6'd32)),
        .ird_araddr_o(ird_araddr_w),
        .ird_rvalid_i(ird_rvalid_w),
        .ird_rdata_i(grd_rdata_i),
        .miss_valid_o(miss_valid_w),
        .miss_ready_i(miss_ready_w),
        .miss_index_o(miss_index_w),
        .miss_vslot_o(miss_vslot_w),
        .prim_valid_o(prim_valid_w),
        .prim_pop_i(prim_pop_w),
        .prim_vslot_o(prim_vslot_w),
        .prim_miss_o(prim_miss_w),
        .busy_o(lookup_busy_w)
    );

    wire attr_wr_valid_w;
    wire [5:0] attr_wr_aslot_w;
    wire [2:0] attr_wr_index_w;
    wire [127:0] attr_wr_data_w;
    wire start_valid_w;
    wire start_ready_w;
    wire [5:0] start_aslot_w;
    wire [6:0] start_vslot_w;
    wire done_valid_w;
    wire [5:0] done_aslot_w;
    wire [6:0] done_vslot_w;
    wire [11:0] comps_w;
    genvar ga;
    generate
        for (ga = 0; ga < 6; ga = ga + 1) begin : g_comps
            assign comps_w[ga*2 +: 2] = state_r[(2*ga+1)*32 + 8 +: 2];
        end
    endgenerate
    wire [191:0] attr_base_w;
    wire [47:0] attr_stride_w;
    generate
        for (ga = 0; ga < 6; ga = ga + 1) begin : g_attr
            assign attr_base_w[ga*32 +: 32] = state_r[(2*ga)*32 +: 32];
            assign attr_stride_w[ga*8 +: 8] = state_r[(2*ga+1)*32 +: 8];
        end
    endgenerate
    edrv32_gpu2_geom_fetch u_fetch (
        .clk_i(clk_i),
        .rst_n_i(unit_rst_n_w),
        .draw_begin_i(draw_begin_w),
        .used_i(used_r),
        .base_i(attr_base_w),
        .stride_i(attr_stride_w),
        .comps_i(comps_w),
        .miss_valid_i(miss_valid_w),
        .miss_ready_o(miss_ready_w),
        .miss_index_i(miss_index_w),
        .miss_vslot_i(miss_vslot_w),
        .ard_arvalid_o(ard_arvalid_w),
        .ard_arready_i(grd_arready_i && ar_fetch_w && (owner_count_r != 6'd32)),
        .ard_araddr_o(ard_araddr_w),
        .ard_arlen_o(ard_arlen_w),
        .ard_rvalid_i(ard_rvalid_w),
        .ard_rready_o(ard_rready_w),
        .ard_rdata_i(grd_rdata_i),
        .attr_wr_valid_o(attr_wr_valid_w),
        .attr_wr_aslot_o(attr_wr_aslot_w),
        .attr_wr_index_o(attr_wr_index_w),
        .attr_wr_data_o(attr_wr_data_w),
        .start_valid_o(start_valid_w),
        .start_ready_i(start_ready_w),
        .start_aslot_o(start_aslot_w),
        .start_vslot_o(start_vslot_w),
        .done_valid_i(done_valid_w),
        .done_aslot_i(done_aslot_w),
        .idle_o(fetch_idle_w)
    );

    wire store_valid_w;
    wire [6:0] store_vslot_w;
    wire [2:0] store_out_w;
    wire [127:0] store_data_w;
    wire eng_sfu_valid_w;
    wire [1:0] eng_sfu_op_w;
    wire [31:0] eng_sfu_data_w;
    wire [3:0] eng_sfu_tag_w;
    wire sfu_res_valid_w;
    wire sfu_res_post_w;
    wire [3:0] sfu_res_tag_w;
    wire [31:0] sfu_res_data_w;
    edrv32_gpu2_geom_engine u_engine (
        .clk_i(clk_i),
        .rst_n_i(unit_rst_n_w),
        .prog_wr_valid_i(program_write_i),
        .prog_wr_addr_i(program_addr_i),
        .prog_wr_data_i(program_data_i[63:0]),
        .const_wr_valid_i(constant_write_i),
        .const_wr_addr_i(constant_addr_i),
        .const_wr_data_i(constant_data_i),
        .scan_valid_i(g_state_r == G_SCAN),
        .scan_pc_i(flags_w[9:0]),
        .scan_done_o(scan_done_w),
        .scan_attr_o(scan_attr_w),
        .scan_out_o(scan_out_w),
        .attr_wr_valid_i(attr_wr_valid_w),
        .attr_wr_aslot_i(attr_wr_aslot_w),
        .attr_wr_index_i(attr_wr_index_w),
        .attr_wr_data_i(attr_wr_data_w),
        .start_valid_i(start_valid_w),
        .start_ready_o(start_ready_w),
        .start_aslot_i(start_aslot_w),
        .start_vslot_i(start_vslot_w),
        .start_pc_i(flags_w[9:0]),
        .store_valid_o(store_valid_w),
        .store_vslot_o(store_vslot_w),
        .store_out_o(store_out_w),
        .store_data_o(store_data_w),
        .done_valid_o(done_valid_w),
        .done_aslot_o(done_aslot_w),
        .done_vslot_o(done_vslot_w),
        .sfu_req_valid_o(eng_sfu_valid_w),
        .sfu_req_op_o(eng_sfu_op_w),
        .sfu_req_data_o(eng_sfu_data_w),
        .sfu_req_tag_o(eng_sfu_tag_w),
        .sfu_resp_valid_i(sfu_res_valid_w && !sfu_res_post_w),
        .sfu_resp_tag_i(sfu_res_tag_w),
        .sfu_resp_data_i(sfu_res_data_w),
        .idle_o(engine_idle_w)
    );

    wire post_sfu_valid_w;
    wire post_sfu_ready_w;
    wire [1:0] post_sfu_op_w;
    wire [31:0] post_sfu_data_w;
    wire [3:0] post_sfu_tag_w;
    edrv32_gpu2_geom_sfu u_sfu (
        .clk_i(clk_i),
        .rst_n_i(unit_rst_n_w),
        .eng_valid_i(eng_sfu_valid_w),
        .eng_op_i(eng_sfu_op_w),
        .eng_data_i(eng_sfu_data_w),
        .eng_tag_i(eng_sfu_tag_w),
        .post_valid_i(post_sfu_valid_w),
        .post_ready_o(post_sfu_ready_w),
        .post_op_i(post_sfu_op_w),
        .post_data_i(post_sfu_data_w),
        .post_tag_i(post_sfu_tag_w),
        .res_valid_o(sfu_res_valid_w),
        .res_post_o(sfu_res_post_w),
        .res_tag_o(sfu_res_tag_w),
        .res_data_o(sfu_res_data_w),
        .idle_o(sfu_idle_w)
    );

    wire rec_wr_valid_w;
    wire rec_wr_buf_w;
    wire [1:0] rec_wr_beat_w;
    wire [7:0] rec_wr_mask_w;
    wire [255:0] rec_wr_data_w;
    wire rec_commit_w;
    wire rec_commit_buf_w;
    wire [31:0] rec_commit_addr_w;
    wire rec_commit_three_w;
    wire [1:0] rec_free_w;
    wire tri_event_w;
    wire const_ready_w;
    edrv32_gpu2_geom_post u_post (
        .clk_i(clk_i),
        .rst_n_i(unit_rst_n_w),
        .frame_valid_i(frame_valid_i),
        .frame_vertex_i(frame_vertex_i),
        .frame_clip_i(frame_clip_i),
        .draw_begin_i(draw_begin_w && lookup_ready_w),
        .draw_size_i(draw_size_w),
        .planes7_i(flags_w[12]),
        .extended_i(flags_w[10]),
        .flat_i(flags_w[11]),
        .out_mask_i(out_mask_r),
        .near_i(state_r[15*32 +: 32]),
        .far_i(state_r[16*32 +: 32]),
        .sx_scale_i(sx_scale_r),
        .sx_offset_i(sx_offset_r),
        .sy_scale_i(sy_scale_r),
        .sy_offset_i(sy_offset_r),
        .cull_enable_i(flags_w[13]),
        .cull_face_i(flags_w[15:14]),
        .front_cw_i(flags_w[16]),
        .point_smooth_i(flags_w[17]),
        .width_i(width_r),
        .height_i(height_r),
        .columns_i(columns_r),
        .scissor_enable_i(scissor0_w[24]),
        .scissor_x_i(scissor0_w[11:0]),
        .scissor_y_i(scissor0_w[23:12]),
        .scissor_width_i(scissor1_w[11:0]),
        .scissor_height_i(scissor1_w[23:12]),
        .pixel_i(pixel_r),
        .store_valid_i(store_valid_w),
        .store_vslot_i(store_vslot_w),
        .store_out_i(store_out_w),
        .store_data_i(store_data_w),
        .vdone_valid_i(done_valid_w),
        .vdone_vslot_i(done_vslot_w),
        .prim_valid_i(prim_valid_w),
        .prim_pop_o(prim_pop_w),
        .prim_vslot_i(prim_vslot_w),
        .prim_miss_i(prim_miss_w),
        .sfu_valid_o(post_sfu_valid_w),
        .sfu_ready_i(post_sfu_ready_w),
        .sfu_op_o(post_sfu_op_w),
        .sfu_data_o(post_sfu_data_w),
        .sfu_tag_o(post_sfu_tag_w),
        .sfu_res_valid_i(sfu_res_valid_w && sfu_res_post_w),
        .sfu_res_tag_i(sfu_res_tag_w),
        .sfu_res_data_i(sfu_res_data_w),
        .bin_valid_o(bin_valid_o),
        .bin_ready_i(bin_ready_i),
        .bin_tile_o(bin_tile_o),
        .bin_item_o(bin_item_o),
        .bin_pixel_o(bin_pixel_o),
        .bin_done_i(bin_done_i),
        .rec_wr_valid_o(rec_wr_valid_w),
        .rec_wr_buf_o(rec_wr_buf_w),
        .rec_wr_beat_o(rec_wr_beat_w),
        .rec_wr_mask_o(rec_wr_mask_w),
        .rec_wr_data_o(rec_wr_data_w),
        .rec_commit_o(rec_commit_w),
        .rec_commit_buf_o(rec_commit_buf_w),
        .rec_commit_addr_o(rec_commit_addr_w),
        .rec_commit_three_o(rec_commit_three_w),
        .rec_free_i(rec_free_w),
        .rec_idle_i(rec_idle_w),
        .tri_event_o(tri_event_w),
        .const_ready_o(const_ready_w),
        .idle_o(post_idle_w)
    );
    wire unused_const_w = const_ready_w;

    edrv32_gpu2_geom_record u_record (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .wr_valid_i(rec_wr_valid_w),
        .wr_buf_i(rec_wr_buf_w),
        .wr_beat_i(rec_wr_beat_w),
        .wr_mask_i(rec_wr_mask_w),
        .wr_data_i(rec_wr_data_w),
        .commit_valid_i(rec_commit_w),
        .commit_buf_i(rec_commit_buf_w),
        .commit_addr_i(rec_commit_addr_w),
        .commit_three_i(rec_commit_three_w),
        .buf_free_o(rec_free_w),
        .gwr_awvalid_o(gwr_awvalid_o),
        .gwr_awready_i(gwr_awready_i),
        .gwr_awaddr_o(gwr_awaddr_o),
        .gwr_awlen_o(gwr_awlen_o),
        .gwr_wvalid_o(gwr_wvalid_o),
        .gwr_wready_i(gwr_wready_i),
        .gwr_wdata_o(gwr_wdata_o),
        .gwr_wstrb_o(gwr_wstrb_o),
        .gwr_wlast_o(gwr_wlast_o),
        .gwr_bvalid_i(gwr_bvalid_i),
        .gwr_bready_o(gwr_bready_o),
        .gwr_bresp_i(gwr_bresp_i),
        .gpu_stop_i(gpu_stop_i),
        .active_o(write_active_o),
        .idle_o(rec_idle_w)
    );

    // PERF events (spec PERF 1, 2, 3, 8, 13): transformed vertices, triangles with nonzero
    // area, tile references, vertex-engine busy cycles, index-cache misses.
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            perf_o <= 20'd0;
        end else begin
            perf_o <= {3'd0, miss_valid_w && miss_ready_w, 3'd0, !engine_idle_w,
                3'd0, bin_valid_o && bin_ready_i, 3'd0, tri_event_w, 3'd0, done_valid_w};
        end
    end
endmodule
