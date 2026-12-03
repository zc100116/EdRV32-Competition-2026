// File: edrv32_gpu2_tile_tex.v
// Spec: gpu-v2-spec 2.8 (sampling), 2.11 (rectangles, linear layout, extensions);
//       unit interfaces 4.5 (texture read port).
// Description: Texture unit of T. Requests are in order: sample (one unit, one pixel or a
//              rectangle lane pair), state load, or whole-cache invalidate. The front picks
//              levels and splits a request into passes (trilinear levels, linear-filtered
//              lane pairs); address, tag, data and filter stages keep pass order, and one
//              result per sample request leaves the output FIFO.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_tex (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,
    // Stop: drop all work, absorb read data of accepted reads (unit interfaces 4.4).
    input wire flush_i,

    // Requests. kind 0 sample, 1 state load, 2 invalidate.
    input wire req_valid_i,
    output wire req_ready_o,
    input wire [1:0] req_kind_i,
    input wire req_unit_i,
    input wire req_pair_i,
    // Coordinate mantissas; level-0 amounts (-e-8-log2 size, or 8 for rectangles).
    input wire [32:0] req_s0_i,
    input wire [32:0] req_t0_i,
    input wire [32:0] req_s1_i,
    input wire [32:0] req_t1_i,
    input wire [10:0] req_amount_s_i,
    input wire [10:0] req_amount_t_i,
    input wire req_normalized_i,
    input wire [12:0] req_lod_i,
    // Unit state for kind 1: [82:0] address state (see tex_addr), [85:83] MIN,
    // [86] MAG, [90:87] levels-1, [93:91] format, [94] R/B swap, [97:95] base format.
    input wire [97:0] req_state0_i,
    input wire [97:0] req_state1_i,

    // Results: lanes, unit, colors (lane 0 in [31:0]).
    output wire res_valid_o,
    input wire res_ready_i,
    output wire [1:0] res_lanes_o,
    output wire res_unit_o,
    output wire [63:0] res_color_o,

    // Texture read port.
    output wire ttex_arvalid_o,
    input wire ttex_arready_i,
    output wire [31:0] ttex_araddr_o,
    output wire [3:0] ttex_arlen_o,
    input wire ttex_rvalid_i,
    output wire ttex_rready_o,
    input wire [255:0] ttex_rdata_i,

    // PERF5 line misses this clock.
    output wire [2:0] perf_miss_o,

    // Nothing held and no read in flight.
    output wire idle_o
);
    localparam [5:0] RESULT_DEPTH = 6'd32;

    // ------------------------------------------------------------------
    // Unit state.
    // ------------------------------------------------------------------
    // Kept apart from the shade's equal size copies: a merged register sits in the shade, far
    // from the address pipeline it feeds.
    (* keep = "true", syn_preserve = 1 *) reg [97:0] state0_r;
    (* keep = "true", syn_preserve = 1 *) reg [97:0] state1_r;

    // ------------------------------------------------------------------
    // Front: one request, issued as up to four passes.
    // ------------------------------------------------------------------
    reg f_valid_r;
    reg f_unit_r;
    reg f_pair_r;
    reg f_split_r;
    reg [32:0] f_s0_r;
    reg [32:0] f_t0_r;
    reg [32:0] f_s1_r;
    reg [32:0] f_t1_r;
    reg [10:0] f_amount_s_r;
    reg [10:0] f_amount_t_r;
    reg f_normalized_r;
    reg [3:0] f_level0_r;
    reg [3:0] f_level1_r;
    reg f_filter_r;
    reg f_trilinear_r;
    reg [7:0] f_fraction_r;
    reg [1:0] f_pass_r;
    reg f_last_r;

    wire [7:0] req_filter_state_w;
    assign req_filter_state_w = req_unit_i ? state1_r[90:83] : state0_r[90:83];
    wire level_filter_w;
    wire [3:0] level0_w;
    wire [3:0] level1_w;
    wire level_trilinear_w;
    wire [7:0] level_fraction_w;
    edrv32_gpu2_tile_tex_level u_level (
        .lod_i(req_lod_i),
        .min_filter_i(req_filter_state_w[2:0]),
        .mag_filter_i(req_filter_state_w[3]),
        .level_max_i(req_filter_state_w[7:4]),
        .filter_linear_o(level_filter_w),
        .level0_o(level0_w),
        .level1_o(level1_w),
        .trilinear_o(level_trilinear_w),
        .fraction_o(level_fraction_w)
    );

    wire advance_w;
    wire t1_valid_w;
    wire addr_busy_w;
    wire sweep_busy_w;

    // Pass p of the request.
    wire f_sample_w;
    assign f_sample_w = f_valid_r;
    wire f_lane_w;
    assign f_lane_w = f_split_r && (f_trilinear_r ? f_pass_r[1] : f_pass_r[0]);
    wire f_second_w;
    assign f_second_w = f_trilinear_r && f_pass_r[0];
    wire f_lane_final_w;
    assign f_lane_final_w = !f_trilinear_r || f_pass_r[0];
    wire [3:0] f_level_w;
    assign f_level_w = f_second_w ? f_level1_r : f_level0_r;
    wire [1:0] f_mix_role_w;
    assign f_mix_role_w = !f_trilinear_r ? 2'd0 : f_second_w ? 2'd2 : 2'd1;
    wire [1:0] f_lane_role_w;
    assign f_lane_role_w = !f_pair_r ? 2'd0 : !f_split_r ? 2'd3 :
        !f_lane_final_w ? 2'd0 : f_lane_w ? 2'd2 : 2'd1;
    // {log2 H, log2 W} of the request unit.
    wire [7:0] f_sizes_w;
    assign f_sizes_w = f_unit_r ? state1_r[42:35] : state0_r[42:35];
    // Normalized coordinates scale by the level size max(1, size>>k): add min(k, log2).
    wire [3:0] f_step_s_w;
    wire [3:0] f_step_t_w;
    assign f_step_s_w = (f_normalized_r && f_level_w > f_sizes_w[3:0]) ?
                        f_sizes_w[3:0] : f_level_w;
    assign f_step_t_w = (f_normalized_r && f_level_w > f_sizes_w[7:4]) ?
                        f_sizes_w[7:4] : f_level_w;

    // State and invalidate wait for an empty address/tag pipeline.
    wire f_quiet_w;
    assign f_quiet_w = !addr_busy_w && !t1_valid_w && !sweep_busy_w;
    // State and invalidate requests are applied straight from the input once the front
    // is free and the address/tag pipeline is empty; only samples enter the front.
    wire f_free_w;
    assign f_free_w = !f_valid_r || (advance_w && f_last_r);
    wire req_apply_w;
    assign req_apply_w = req_valid_i && req_kind_i != 2'd0 && !f_valid_r && f_quiet_w;
    assign req_ready_o = req_kind_i == 2'd0 ? f_free_w : req_apply_w;
    wire req_take_w;
    assign req_take_w = req_valid_i && req_kind_i == 2'd0 && f_free_w;

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            f_valid_r <= 1'b0;
            f_pass_r <= 2'd0;
        end else if (flush_i) begin
            f_valid_r <= 1'b0;
            f_pass_r <= 2'd0;
        end else begin
            if (f_free_w) begin
                f_valid_r <= req_take_w;
                f_pass_r <= 2'd0;
            end else if (advance_w) begin
                f_pass_r <= f_pass_r + 2'd1;
            end
        end
    end

    always @(posedge clk_i) begin
        if (req_take_w) begin
            f_unit_r <= req_unit_i;
            f_pair_r <= req_pair_i;
            f_split_r <= req_pair_i && (level_filter_w || level_trilinear_w);
            f_s0_r <= req_s0_i;
            f_t0_r <= req_t0_i;
            f_s1_r <= req_s1_i;
            f_t1_r <= req_t1_i;
            f_amount_s_r <= req_amount_s_i;
            f_amount_t_r <= req_amount_t_i;
            f_normalized_r <= req_normalized_i;
            f_level0_r <= level0_w;
            f_level1_r <= level1_w;
            f_filter_r <= level_filter_w;
            f_trilinear_r <= level_trilinear_w;
            f_fraction_r <= level_fraction_w;
        end
    end

    // Form the last-pass flag ahead of the ready path: one, two or four passes.
    always @(posedge clk_i) begin
        if (req_take_w)
            f_last_r <= !(level_trilinear_w || (req_pair_i && level_filter_w));
        else if (advance_w)
            f_last_r <= !(f_split_r && f_trilinear_r) || f_pass_r == 2'd2;
    end

    always @(posedge clk_i) begin
        if (req_apply_w && req_kind_i == 2'd1) begin
            state0_r <= req_state0_i;
            state1_r <= req_state1_i;
        end
    end

    // ------------------------------------------------------------------
    // Address pipeline.
    // ------------------------------------------------------------------
    wire a5_valid_w;
    wire [12:0] a5_info_w;
    wire [7:0] a5_fx_w;
    wire [7:0] a5_fy_w;
    wire [187:0] a5_taps_w;
    wire a5_conflict_w;

    edrv32_gpu2_tile_tex_addr u_addr (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .flush_i(flush_i),
        .advance_i(advance_w),
        .pass_valid_i(f_sample_w),
        .pass_info_i({f_lane_role_w, f_fraction_r, f_mix_role_w, f_unit_r}),
        .lane0_s_i(f_lane_w ? f_s1_r : f_s0_r),
        .lane0_t_i(f_lane_w ? f_t1_r : f_t0_r),
        .lane1_s_i(f_s1_r),
        .lane1_t_i(f_t1_r),
        .amount_s_i(f_amount_s_r + {7'b0, f_step_s_w}),
        .amount_t_i(f_amount_t_r + {7'b0, f_step_t_w}),
        .level_i(f_level_w),
        .linear_filter_i(f_filter_r),
        .pair_i(f_pair_r && !f_split_r),
        .state0_i(state0_r[82:0]),
        .state1_i(state1_r[82:0]),
        .a5_valid_o(a5_valid_w),
        .a5_info_o(a5_info_w),
        .a5_fx_o(a5_fx_w),
        .a5_fy_o(a5_fy_w),
        .a5_taps_o(a5_taps_w),
        .a5_conflict_o(a5_conflict_w),
        .busy_o(addr_busy_w)
    );

    // ------------------------------------------------------------------
    // Tag stage.
    // ------------------------------------------------------------------
    wire pass_valid_w;
    wire pass_ready_w;
    wire [110:0] pass_data_w;
    wire beat_pop_w;
    wire [6:0] a5_decode_w;
    assign a5_decode_w = a5_info_w[0] ? state1_r[97:91] : state0_r[97:91];

    edrv32_gpu2_tile_tex_tags u_tags (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .flush_i(flush_i),
        .a5_valid_i(a5_valid_w),
        .a5_info_i(a5_info_w),
        .a5_fx_i(a5_fx_w),
        .a5_fy_i(a5_fy_w),
        .a5_taps_i(a5_taps_w),
        .a5_conflict_i(a5_conflict_w),
        .a5_decode_i(a5_decode_w),
        .advance_o(advance_w),
        .t1_valid_o(t1_valid_w),
        .pass_valid_o(pass_valid_w),
        .pass_ready_i(pass_ready_w),
        .pass_data_o(pass_data_w),
        .beat_pop_i(beat_pop_w),
        .invalidate_i(req_apply_w && req_kind_i == 2'd2),
        .sweep_busy_o(sweep_busy_w),
        .busy_o(tags_busy_w),
        .ttex_arvalid_o(ttex_arvalid_o),
        .ttex_arready_i(ttex_arready_i),
        .ttex_araddr_o(ttex_araddr_o),
        .ttex_arlen_o(ttex_arlen_o),
        .perf_miss_o(perf_miss_o)
    );

    // ------------------------------------------------------------------
    // Data stage and filter.
    // ------------------------------------------------------------------
    reg [5:0] outstanding_r;
    wire tags_busy_w;
    wire data_busy_w;
    wire filter_busy_w;
    wire issue_out_w;
    wire taps_valid_w;
    wire [127:0] taps_w;
    wire [7:0] fx_w;
    wire [7:0] fy_w;
    wire [12:0] info_w;

    edrv32_gpu2_tile_tex_data u_data (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .flush_i(flush_i),
        .pass_valid_i(pass_valid_w),
        .pass_ready_o(pass_ready_w),
        .pass_data_i(pass_data_w),
        .ttex_rvalid_i(ttex_rvalid_i),
        .ttex_rready_o(ttex_rready_o),
        .ttex_rdata_i(ttex_rdata_i),
        .beat_pop_o(beat_pop_w),
        .issue_allow_i(outstanding_r != RESULT_DEPTH),
        .issue_out_o(issue_out_w),
        .taps_valid_o(taps_valid_w),
        .taps_o(taps_w),
        .fx_o(fx_w),
        .fy_o(fy_w),
        .info_o(info_w),
        .busy_o(data_busy_w)
    );

    wire result_valid_w;
    wire [1:0] result_lanes_w;
    wire result_unit_w;
    wire [63:0] result_color_w;
    edrv32_gpu2_tile_tex_filter u_filter (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .flush_i(flush_i),
        .taps_valid_i(taps_valid_w),
        .taps_i(taps_w),
        .fx_i(fx_w),
        .fy_i(fy_w),
        .info_i(info_w),
        .result_valid_o(result_valid_w),
        .result_lanes_o(result_lanes_w),
        .result_unit_o(result_unit_w),
        .result_color_o(result_color_w),
        .busy_o(filter_busy_w)
    );

    // ------------------------------------------------------------------
    // Result FIFO; credits cover every result between read issue and pop.
    // ------------------------------------------------------------------
    wire res_pop_w;
    assign res_pop_w = res_valid_o && res_ready_i;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            outstanding_r <= 6'd0;
        end else if (flush_i) begin
            outstanding_r <= 6'd0;
        end else begin
            outstanding_r <= outstanding_r + {5'b0, issue_out_w} - {5'b0, res_pop_w};
        end
    end

    wire res_head_valid_w;
    wire unused_result_ready_w;
    wire res_wr_en_w;
    wire [4:0] res_wr_addr_w;
    wire [66:0] res_wr_data_w;
    wire res_rd_en_w;
    wire [4:0] res_rd_addr_w;
    wire [127:0] res_rd_data_w;
    wire [66:0] res_head_w;
    edrv32_sync_fifo_ram #(
        .WIDTH(67),
        .DEPTH(32)
    ) u_result_fifo (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .valid_i(result_valid_w),
        .ready_o(unused_result_ready_w),
        .data_i({result_lanes_w, result_unit_w, result_color_w}),
        .valid_o(res_head_valid_w),
        .ready_i(res_ready_i || flush_i),
        .data_o(res_head_w),
        .wr_en_o(res_wr_en_w),
        .wr_addr_o(res_wr_addr_w),
        .wr_data_o(res_wr_data_w),
        .rd_en_o(res_rd_en_w),
        .rd_addr_o(res_rd_addr_w),
        .rd_data_i(res_rd_data_w[66:0])
    );
    wire [60:0] unused_res_rd_w;
    assign unused_res_rd_w = res_rd_data_w[127:67];
    edrv32_gpu2_tile_lram64x128 u_result_ram (
        .clk_i(clk_i),
        .wr_en_i(res_wr_en_w),
        .wr_addr_i({1'b0, res_wr_addr_w}),
        .wr_data_i({61'b0, res_wr_data_w}),
        .rd_en_i(res_rd_en_w),
        .rd_addr_i({1'b0, res_rd_addr_w}),
        .rd_data_o(res_rd_data_w)
    );
    assign res_valid_o = res_head_valid_w && !flush_i;
    assign res_lanes_o = res_head_w[66:65];
    assign res_unit_o = res_head_w[64];
    assign res_color_o = res_head_w[63:0];

    // Read beats still due from accepted texture reads (a stop waits for them).
    reg [6:0] beats_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            beats_r <= 7'd0;
        end else begin
            beats_r <= beats_r + ((ttex_arvalid_o && ttex_arready_i) ?
                {3'b0, ttex_arlen_o} + 7'd1 : 7'd0) - {6'b0, ttex_rvalid_i && ttex_rready_o};
        end
    end
    assign idle_o = !f_valid_r && !addr_busy_w && !tags_busy_w && !data_busy_w &&
        !filter_busy_w && !res_head_valid_w && beats_r == 7'd0;
endmodule
