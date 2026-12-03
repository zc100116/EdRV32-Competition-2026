// File: edrv32_gpu2_tile_tex_addr.v
// Spec: gpu-v2-spec 2.2 (64 B block layout, mip chain), 2.8 (taps, wrap), 2.11 (linear).
// Description: Texture address pipeline A0, A1, A1p, A2..A5. One pass = one level of one unit:
//              bilinear 2x2 (taps 0..3), one nearest tap, or a nearest lane pair (tap 0 =
//              lane 0, tap 1 = lane 1). Each tap gets its cache line, tag bank (line class),
//              set, data bank (texel parity) and texel index inside the 16 B bank slot.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_tex_addr (
    // Clock, reset and the shared address-pipeline advance.
    input wire clk_i,
    input wire rst_n_i,
    // Stop: drop all work in flight (unit interfaces 4.4).
    input wire flush_i,
    input wire advance_i,

    // Pass presented by the front; loaded into A0 on advance.
    input wire pass_valid_i,
    input wire [12:0] pass_info_i,
    input wire [32:0] lane0_s_i,
    input wire [32:0] lane0_t_i,
    input wire [32:0] lane1_s_i,
    input wire [32:0] lane1_t_i,
    input wire [10:0] amount_s_i,
    input wire [10:0] amount_t_i,
    input wire [3:0] level_i,
    input wire linear_filter_i,
    input wire pair_i,

    // Unit 0/1 state, stable while passes are in flight; each stage selects by its unit:
    // [31:0] base, [33:32] bytes code (0 1 B, 1 2 B, 2 4 B), [34] linear, [38:35] log2 W,
    // [42:39] log2 H, [52:43] W-1, [62:53] H-1, [78:63] pitch, [80:79] wrap S, [82:81] wrap T.
    input wire [82:0] state0_i,
    input wire [82:0] state1_i,

    // A5 output: per tap {active, tb[1:0], set[7:0], tag[29:0], db[1:0], idx[3:0]} x4.
    output wire a5_valid_o,
    output wire [12:0] a5_info_o,
    output wire [7:0] a5_fx_o,
    output wire [7:0] a5_fy_o,
    output wire [187:0] a5_taps_o,
    output wire a5_conflict_o,

    // Any pass in A0, A1, A1p, A2..A5.
    output wire busy_o
);
    // ------------------------------------------------------------------
    // A0: input registers and the shift halves of the four axes.
    // ------------------------------------------------------------------
    reg a0_valid_r;
    // The unit bit selects the state words of A0, so it stays a flip-flop (a LUT shift
    // register has a slow output).
    (* syn_srlstyle = "registers" *) reg [12:0] a0_info_r;
    reg [32:0] a0_s0_r;
    reg [32:0] a0_t0_r;
    reg [32:0] a0_s1_r;
    reg [32:0] a0_t1_r;
    reg [10:0] a0_amount_s_r;
    reg [10:0] a0_amount_t_r;
    reg [3:0] a0_level_r;
    reg a0_linear_filter_r;
    reg a0_pair_r;

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            a0_valid_r <= 1'b0;
        end else if (flush_i) begin
            a0_valid_r <= 1'b0;
        end else if (advance_i) begin
            a0_valid_r <= pass_valid_i;
        end
    end

    always @(posedge clk_i) begin
        if (advance_i) begin
            a0_info_r <= pass_info_i;
            a0_s0_r <= lane0_s_i;
            a0_t0_r <= lane0_t_i;
            a0_s1_r <= lane1_s_i;
            a0_t1_r <= lane1_t_i;
            a0_amount_s_r <= amount_s_i;
            a0_amount_t_r <= amount_t_i;
            a0_level_r <= level_i;
            a0_linear_filter_r <= linear_filter_i;
            a0_pair_r <= pair_i;
        end
    end

    // Shift halves: {sign, value22, beyond} per axis (lane 1 only for rectangle pairs).
    wire [23:0] a0_s0_w;
    wire [23:0] a0_t0_w;
    wire [23:0] a0_s1_w;
    wire [23:0] a0_t1_w;
    edrv32_gpu2_tile_tex_axis_shift u_shift_s0 (
        .mantissa_i(a0_s0_r),
        .amount_i(a0_amount_s_r),
        .sign_o(a0_s0_w[23]),
        .value_o(a0_s0_w[22:1]),
        .beyond_o(a0_s0_w[0])
    );
    edrv32_gpu2_tile_tex_axis_shift u_shift_t0 (
        .mantissa_i(a0_t0_r),
        .amount_i(a0_amount_t_r),
        .sign_o(a0_t0_w[23]),
        .value_o(a0_t0_w[22:1]),
        .beyond_o(a0_t0_w[0])
    );
    edrv32_gpu2_tile_tex_axis_rect u_shift_s1 (
        .mantissa_i(a0_s1_r),
        .amount_i(a0_amount_s_r[4:0]),
        .sign_o(a0_s1_w[23]),
        .value_o(a0_s1_w[22:1]),
        .beyond_o(a0_s1_w[0])
    );
    edrv32_gpu2_tile_tex_axis_rect u_shift_t1 (
        .mantissa_i(a0_t1_r),
        .amount_i(a0_amount_t_r[4:0]),
        .sign_o(a0_t1_w[23]),
        .value_o(a0_t1_w[22:1]),
        .beyond_o(a0_t1_w[0])
    );

    // Level base in 64 B lines: base/64 + sum over k<level of 2^(max(0,a-k)+max(0,b-k)),
    // a/b = level-0 block counts log2. Terms before the larger count are distinct powers
    // (OR); later terms are ones (count).
    wire [1:0] a0_bytes_code_w;
    assign a0_bytes_code_w = a0_info_r[0] ? state1_i[33:32] : state0_i[33:32];
    wire [3:0] a0_width_log2_w;
    assign a0_width_log2_w = a0_info_r[0] ? state1_i[38:35] : state0_i[38:35];
    wire [3:0] a0_height_log2_w;
    assign a0_height_log2_w = a0_info_r[0] ? state1_i[42:39] : state0_i[42:39];

    // Per-level sizes run in parallel with coordinate shifting, before sign restoration.
    wire [3:0] a0_lw_w;
    wire [3:0] a0_lh_w;
    assign a0_lw_w = (a0_width_log2_w > a0_level_r) ? a0_width_log2_w - a0_level_r : 4'd0;
    assign a0_lh_w = (a0_height_log2_w > a0_level_r) ? a0_height_log2_w - a0_level_r : 4'd0;
    wire [3:0] block_w_log2_w;
    wire [3:0] block_h_log2_w;
    assign block_w_log2_w = (a0_bytes_code_w == 2'd2) ? 4'd2 : 4'd3;
    assign block_h_log2_w = (a0_bytes_code_w == 2'd0) ? 4'd3 : 4'd2;
    wire [3:0] blocks_w_w;
    wire [3:0] blocks_h_w;
    assign blocks_w_w = (a0_width_log2_w > block_w_log2_w) ?
        a0_width_log2_w - block_w_log2_w : 4'd0;
    assign blocks_h_w = (a0_height_log2_w > block_h_log2_w) ?
                        a0_height_log2_w - block_h_log2_w : 4'd0;
    wire [3:0] blocks_hi_w;
    assign blocks_hi_w = (blocks_w_w > blocks_h_w) ? blocks_w_w : blocks_h_w;

    reg [17:0] level_mask_w;
    reg [3:0] mask_k;
    reg [4:0] mask_ew;
    reg [4:0] mask_eh;
    integer k;
    always @(*) begin
        level_mask_w = 18'd0;
        for (k = 0; k < 10; k = k + 1) begin
            mask_k = k[3:0];
            mask_ew = (blocks_w_w > mask_k) ? {1'b0, blocks_w_w - mask_k} : 5'd0;
            mask_eh = (blocks_h_w > mask_k) ? {1'b0, blocks_h_w - mask_k} : 5'd0;
            if (mask_k < a0_level_r && mask_k < blocks_hi_w) begin
                level_mask_w = level_mask_w | (18'd1 << (mask_ew + mask_eh));
            end
        end
    end
    wire [3:0] level_ones_w;
    assign level_ones_w = (a0_level_r > blocks_hi_w) ? a0_level_r - blocks_hi_w : 4'd0;
    // ------------------------------------------------------------------
    // A1: four offset halves, size masks/clamp maxima and level base preparation.
    // ------------------------------------------------------------------
    reg a1_valid_r;
    // The unit bit selects the state words of A1, so it stays a flip-flop (a LUT shift
    // register has a slow output).
    (* syn_srlstyle = "registers" *) reg [12:0] a1_info_r;
    reg [23:0] a1_s0_r;
    reg [23:0] a1_t0_r;
    reg [23:0] a1_s1_r;
    reg [23:0] a1_t1_r;
    reg [3:0] a1_level_r;
    reg [3:0] a1_lw_r;
    reg [3:0] a1_lh_r;
    reg a1_linear_filter_r;
    reg a1_pair_r;
    reg [17:0] a1_level_mask_r;
    reg [3:0] a1_level_ones_r;

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            a1_valid_r <= 1'b0;
        end else if (flush_i) begin
            a1_valid_r <= 1'b0;
        end else if (advance_i) begin
            a1_valid_r <= a0_valid_r;
        end
    end

    always @(posedge clk_i) begin
        if (advance_i) begin
            a1_info_r <= a0_info_r;
            a1_s0_r <= a0_s0_w;
            a1_t0_r <= a0_t0_w;
            a1_s1_r <= a0_s1_w;
            a1_t1_r <= a0_t1_w;
            a1_level_r <= a0_level_r;
            a1_lw_r <= a0_lw_w;
            a1_lh_r <= a0_lh_w;
            a1_linear_filter_r <= a0_linear_filter_r;
            a1_pair_r <= a0_pair_r;
            a1_level_mask_r <= level_mask_w;
            a1_level_ones_r <= level_ones_w;
        end
    end

    wire [25:0] a1_base_w;
    assign a1_base_w = a1_info_r[0] ? state1_i[31:6] : state0_i[31:6];
    wire a1_linear_w;
    assign a1_linear_w = a1_info_r[0] ? state1_i[34] : state0_i[34];
    wire [9:0] a1_width_m1_w;
    assign a1_width_m1_w = a1_info_r[0] ? state1_i[52:43] : state0_i[52:43];
    wire [9:0] a1_height_m1_w;
    assign a1_height_m1_w = a1_info_r[0] ? state1_i[62:53] : state0_i[62:53];
    wire [15:0] a1_pitch_w;
    assign a1_pitch_w = a1_info_r[0] ? state1_i[78:63] : state0_i[78:63];
    wire [1:0] a1_wrap_s_w;
    assign a1_wrap_s_w = a1_info_r[0] ? state1_i[80:79] : state0_i[80:79];
    wire [1:0] a1_wrap_t_w;
    assign a1_wrap_t_w = a1_info_r[0] ? state1_i[82:81] : state0_i[82:81];

    wire [9:0] a1_size_mask_s_w;
    wire [9:0] a1_size_mask_t_w;
    wire [9:0] a1_clamp_max_s_w;
    wire [9:0] a1_clamp_max_t_w;
    assign a1_size_mask_s_w = (10'd1 << a1_lw_r) - 10'd1;
    assign a1_size_mask_t_w = (10'd1 << a1_lh_r) - 10'd1;
    assign a1_clamp_max_s_w = a1_linear_w ? a1_width_m1_w : a1_size_mask_s_w;
    assign a1_clamp_max_t_w = a1_linear_w ? a1_height_m1_w : a1_size_mask_t_w;

    wire [21:0] a1_s0_w;
    edrv32_gpu2_tile_tex_axis_offset u_offset_s0 (
        .sign_i(a1_s0_r[23]),
        .value_i(a1_s0_r[22:1]),
        .beyond_i(a1_s0_r[0]),
        .filter_linear_i(a1_linear_filter_r),
        .sign_o(a1_s0_w[21]),
        .huge_o(a1_s0_w[20]),
        .position0_o(a1_s0_w[19:8]),
        .fraction_o(a1_s0_w[7:0])
    );

    wire [21:0] a1_t0_w;
    edrv32_gpu2_tile_tex_axis_offset u_offset_t0 (
        .sign_i(a1_t0_r[23]),
        .value_i(a1_t0_r[22:1]),
        .beyond_i(a1_t0_r[0]),
        .filter_linear_i(a1_linear_filter_r),
        .sign_o(a1_t0_w[21]),
        .huge_o(a1_t0_w[20]),
        .position0_o(a1_t0_w[19:8]),
        .fraction_o(a1_t0_w[7:0])
    );

    wire [21:0] a1_s1_w;
    edrv32_gpu2_tile_tex_axis_offset u_offset_s1 (
        .sign_i(a1_s1_r[23]),
        .value_i(a1_s1_r[22:1]),
        .beyond_i(a1_s1_r[0]),
        .filter_linear_i(1'b0),
        .sign_o(a1_s1_w[21]),
        .huge_o(a1_s1_w[20]),
        .position0_o(a1_s1_w[19:8]),
        .fraction_o(a1_s1_w[7:0])
    );

    wire [21:0] a1_t1_w;
    edrv32_gpu2_tile_tex_axis_offset u_offset_t1 (
        .sign_i(a1_t1_r[23]),
        .value_i(a1_t1_r[22:1]),
        .beyond_i(a1_t1_r[0]),
        .filter_linear_i(1'b0),
        .sign_o(a1_t1_w[21]),
        .huge_o(a1_t1_w[20]),
        .position0_o(a1_t1_w[19:8]),
        .fraction_o(a1_t1_w[7:0])
    );

    wire [25:0] a1_level_base_w;
    assign a1_level_base_w = a1_base_w + {8'b0, a1_level_mask_r} + {22'b0, a1_level_ones_r};

    // ------------------------------------------------------------------
    // A1p: prepared axes and shared size controls; wrap selection feeds A2/APM inputs.
    // ------------------------------------------------------------------
    reg a1p_valid_r;
    // Keep the unit identity in real flip-flops throughout this selection stage.
    (* syn_srlstyle = "registers" *) reg [12:0] a1p_info_r;
    reg [21:0] a1p_s0_r;
    reg [21:0] a1p_t0_r;
    reg [21:0] a1p_s1_r;
    reg [21:0] a1p_t1_r;
    reg [3:0] a1p_level_r;
    reg a1p_linear_filter_r;
    reg a1p_pair_r;
    reg [3:0] a1p_lw_r;
    reg [3:0] a1p_lh_r;
    reg [9:0] a1p_size_mask_s_r;
    reg [9:0] a1p_size_mask_t_r;
    reg [9:0] a1p_clamp_max_s_r;
    reg [9:0] a1p_clamp_max_t_r;
    reg [1:0] a1p_wrap_s_r;
    reg [1:0] a1p_wrap_t_r;
    reg [15:0] a1p_pitch_r;
    reg [25:0] a1p_level_base_r;

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            a1p_valid_r <= 1'b0;
        end else if (flush_i) begin
            a1p_valid_r <= 1'b0;
        end else if (advance_i) begin
            a1p_valid_r <= a1_valid_r;
        end
    end

    always @(posedge clk_i) begin
        if (advance_i) begin
            a1p_info_r <= a1_info_r;
            a1p_s0_r <= a1_s0_w;
            a1p_t0_r <= a1_t0_w;
            a1p_s1_r <= a1_s1_w;
            a1p_t1_r <= a1_t1_w;
            a1p_level_r <= a1_level_r;
            a1p_linear_filter_r <= a1_linear_filter_r;
            a1p_pair_r <= a1_pair_r;
            a1p_lw_r <= a1_lw_r;
            a1p_lh_r <= a1_lh_r;
            a1p_size_mask_s_r <= a1_size_mask_s_w;
            a1p_size_mask_t_r <= a1_size_mask_t_w;
            a1p_clamp_max_s_r <= a1_clamp_max_s_w;
            a1p_clamp_max_t_r <= a1_clamp_max_t_w;
            a1p_wrap_s_r <= a1_wrap_s_w;
            a1p_wrap_t_r <= a1_wrap_t_w;
            a1p_pitch_r <= a1_pitch_w;
            a1p_level_base_r <= a1_level_base_w;
        end
    end

    wire [9:0] a1p_xa0_w;
    wire [9:0] a1p_xa1_w;
    wire [9:0] a1p_ya0_w;
    wire [9:0] a1p_ya1_w;
    wire [9:0] a1p_xb0_w;
    wire [9:0] a1p_yb0_w;
    wire [7:0] a1p_fx_w;
    wire [7:0] a1p_fy_w;

    edrv32_gpu2_tile_tex_axis_wrap u_wrap_s0 (
        .sign_i(a1p_s0_r[21]),
        .huge_i(a1p_s0_r[20]),
        .position0_i(a1p_s0_r[19:8]),
        .fraction_i(a1p_s0_r[7:0]),
        .size_log2_i(a1p_lw_r),
        .size_mask_i(a1p_size_mask_s_r),
        .clamp_max_i(a1p_clamp_max_s_r),
        .wrap_i(a1p_wrap_s_r),
        .index0_o(a1p_xa0_w),
        .index1_o(a1p_xa1_w),
        .fraction_o(a1p_fx_w)
    );

    edrv32_gpu2_tile_tex_axis_wrap u_wrap_t0 (
        .sign_i(a1p_t0_r[21]),
        .huge_i(a1p_t0_r[20]),
        .position0_i(a1p_t0_r[19:8]),
        .fraction_i(a1p_t0_r[7:0]),
        .size_log2_i(a1p_lh_r),
        .size_mask_i(a1p_size_mask_t_r),
        .clamp_max_i(a1p_clamp_max_t_r),
        .wrap_i(a1p_wrap_t_r),
        .index0_o(a1p_ya0_w),
        .index1_o(a1p_ya1_w),
        .fraction_o(a1p_fy_w)
    );

    wire [17:0] unused_axis_s1_w;
    edrv32_gpu2_tile_tex_axis_wrap u_wrap_s1 (
        .sign_i(a1p_s1_r[21]),
        .huge_i(a1p_s1_r[20]),
        .position0_i(a1p_s1_r[19:8]),
        .fraction_i(a1p_s1_r[7:0]),
        .size_log2_i(a1p_lw_r),
        .size_mask_i(a1p_size_mask_s_r),
        .clamp_max_i(a1p_clamp_max_s_r),
        .wrap_i(a1p_wrap_s_r),
        .index0_o(a1p_xb0_w),
        .index1_o(unused_axis_s1_w[17:8]),
        .fraction_o(unused_axis_s1_w[7:0])
    );

    wire [17:0] unused_axis_t1_w;
    edrv32_gpu2_tile_tex_axis_wrap u_wrap_t1 (
        .sign_i(a1p_t1_r[21]),
        .huge_i(a1p_t1_r[20]),
        .position0_i(a1p_t1_r[19:8]),
        .fraction_i(a1p_t1_r[7:0]),
        .size_log2_i(a1p_lh_r),
        .size_mask_i(a1p_size_mask_t_r),
        .clamp_max_i(a1p_clamp_max_t_r),
        .wrap_i(a1p_wrap_t_r),
        .index0_o(a1p_yb0_w),
        .index1_o(unused_axis_t1_w[17:8]),
        .fraction_o(unused_axis_t1_w[7:0])
    );

    // ------------------------------------------------------------------
    // A2: block layout taps. APMs start y*pitch for the linear layout.
    // ------------------------------------------------------------------
    reg a2_valid_r;
    reg [12:0] a2_info_r;
    reg a2_pair_r;
    reg a2_bilinear_r;
    reg [3:0] a2_level_r;
    reg [3:0] a2_lw_r;
    reg [25:0] a2_level_base_r;
    reg [9:0] a2_xa0_r;
    reg [9:0] a2_xa1_r;
    reg [9:0] a2_ya0_r;
    reg [9:0] a2_ya1_r;
    reg [9:0] a2_xb0_r;
    reg [9:0] a2_yb0_r;
    reg [7:0] a2_fx_r;
    reg [7:0] a2_fy_r;

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            a2_valid_r <= 1'b0;
        end else if (flush_i) begin
            a2_valid_r <= 1'b0;
        end else if (advance_i) begin
            a2_valid_r <= a1p_valid_r;
        end
    end

    always @(posedge clk_i) begin
        if (advance_i) begin
            a2_info_r <= a1p_info_r;
            a2_pair_r <= a1p_pair_r;
            a2_bilinear_r <= a1p_linear_filter_r;
            a2_level_r <= a1p_level_r;
            a2_lw_r <= a1p_lw_r;
            a2_level_base_r <= a1p_level_base_r;
            a2_xa0_r <= a1p_xa0_w;
            a2_xa1_r <= a1p_xa1_w;
            a2_ya0_r <= a1p_ya0_w;
            a2_ya1_r <= a1p_ya1_w;
            a2_xb0_r <= a1p_xb0_w;
            a2_yb0_r <= a1p_yb0_w;
            a2_fx_r <= a1p_linear_filter_r ? a1p_fx_w : 8'd0;
            a2_fy_r <= a1p_linear_filter_r ? a1p_fy_w : 8'd0;
        end
    end

    // Row products for linear layout: lane 0 row y0 and lane 1 row (pairs).
    wire [35:0] row_a_w;
    wire [35:0] row_b_w;
    wire [19:0] unused_row_w;
    assign unused_row_w = {row_a_w[35:26], row_b_w[35:26]};
    edrv32_apm_gpu2_geom_s18xs18 u_row_a (
        .clk_i(clk_i),
        .enable_i(advance_i),
        .a_i({8'b0, a1p_ya0_w}),
        .b_i({2'b0, a1p_pitch_r}),
        .product_o(row_a_w)
    );
    edrv32_apm_gpu2_geom_s18xs18 u_row_b (
        .clk_i(clk_i),
        .enable_i(advance_i),
        .a_i({8'b0, a1p_yb0_w}),
        .b_i({2'b0, a1p_pitch_r}),
        .product_o(row_b_w)
    );

    wire [3:0] a2_base_w;
    assign a2_base_w = a2_info_r[0] ? state1_i[13:10] : state0_i[13:10];
    wire [1:0] a2_bytes_code_w;
    assign a2_bytes_code_w = a2_info_r[0] ? state1_i[33:32] : state0_i[33:32];

    // Tap coordinates: bilinear (xa0,ya0) (xa1,ya0) (xa0,ya1) (xa1,ya1); pair tap 1 = lane 1.
    wire [39:0] a2_tap_x_w;
    wire [39:0] a2_tap_y_w;
    assign a2_tap_x_w = {a2_xa1_r, a2_xa0_r, a2_pair_r ? a2_xb0_r : a2_xa1_r, a2_xa0_r};
    assign a2_tap_y_w = {a2_ya1_r, a2_ya1_r, a2_pair_r ? a2_yb0_r : a2_ya0_r, a2_ya0_r};
    wire [3:0] a2_active_w;
    assign a2_active_w = a2_bilinear_r ? 4'b1111 : a2_pair_r ? 4'b0011 : 4'b0001;

    // Set hash: mip level and unit decorrelate trilinear and dual-texture lines.
    wire a2_unit_w;
    assign a2_unit_w = a2_info_r[0];
    wire [3:0] a2_hash_y_w;
    assign a2_hash_y_w = {a2_level_r[1:0], a2_unit_w, a2_level_r[2] ^ a2_level_r[3]};

    wire [3:0] a2_block_w_log2_w;
    wire [3:0] a2_rows_log2_w;
    assign a2_block_w_log2_w = (a2_bytes_code_w == 2'd2) ? 4'd2 : 4'd3;
    assign a2_rows_log2_w = (a2_lw_r > a2_block_w_log2_w) ? a2_lw_r - a2_block_w_log2_w : 4'd0;

    // Per tap block info {tb, set, line26, db, idx}.
    reg [167:0] a2_block_w;
    integer t;
    reg [9:0] bx_x;
    reg [9:0] bx_y;
    reg [7:0] bx_bx;
    reg [7:0] bx_by;
    reg [15:0] bx_index;
    reg [25:0] bx_line;
    reg [3:0] bx_idx;
    always @(*) begin
        a2_block_w = 168'd0;
        for (t = 0; t < 4; t = t + 1) begin
            bx_x = a2_tap_x_w[t*10 +: 10];
            bx_y = a2_tap_y_w[t*10 +: 10];
            bx_bx = (a2_bytes_code_w == 2'd2) ? bx_x[9:2] : {1'b0, bx_x[9:3]};
            bx_by = (a2_bytes_code_w == 2'd0) ? {1'b0, bx_y[9:3]} : bx_y[9:2];
            bx_index = ({8'b0, bx_by} << a2_rows_log2_w) | {8'b0, bx_bx};
            bx_line = a2_level_base_r + {10'b0, bx_index};
            case (a2_bytes_code_w)
                2'd2: bx_idx = {2'b0, bx_y[1], bx_x[1]};
                2'd1: bx_idx = {1'b0, bx_y[1], bx_x[2:1]};
                default: bx_idx = {bx_y[2:1], bx_x[2:1]};
            endcase
            a2_block_w[t*42 +: 42] = {bx_by[0], bx_bx[0],
                bx_by[4:1] ^ a2_hash_y_w, bx_bx[4:1] ^ a2_base_w,
                    bx_line, bx_y[0], bx_x[0], bx_idx};
        end
    end

    // ------------------------------------------------------------------
    // A3: delay while the row multiply completes.
    // ------------------------------------------------------------------
    reg a3_valid_r;
    reg [12:0] a3_info_r;
    reg a3_pair_r;
    reg [3:0] a3_active_r;
    reg [167:0] a3_block_r;
    reg [39:0] a3_tap_x_r;
    reg [39:0] a3_tap_y_r;
    reg a3_row_step_r;
    reg [7:0] a3_fx_r;
    reg [7:0] a3_fy_r;

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            a3_valid_r <= 1'b0;
        end else if (flush_i) begin
            a3_valid_r <= 1'b0;
        end else if (advance_i) begin
            a3_valid_r <= a2_valid_r;
        end
    end

    always @(posedge clk_i) begin
        if (advance_i) begin
            a3_info_r <= a2_info_r;
            a3_pair_r <= a2_pair_r;
            a3_active_r <= a2_active_w;
            a3_block_r <= a2_block_w;
            a3_tap_x_r <= a2_tap_x_w;
            a3_tap_y_r <= a2_tap_y_w;
            a3_row_step_r <= a2_ya1_r != a2_ya0_r;
            a3_fx_r <= a2_fx_r;
            a3_fy_r <= a2_fy_r;
        end
    end

    // ------------------------------------------------------------------
    // A4: linear rows registered from the APMs.
    // ------------------------------------------------------------------
    reg a4_valid_r;
    reg [12:0] a4_info_r;
    reg a4_pair_r;
    reg [3:0] a4_active_r;
    reg [167:0] a4_block_r;
    reg [39:0] a4_tap_x_r;
    reg [39:0] a4_tap_y_r;
    reg a4_row_step_r;
    reg [25:0] a4_row_a_r;
    reg [25:0] a4_row_b_r;
    reg [7:0] a4_fx_r;
    reg [7:0] a4_fy_r;

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            a4_valid_r <= 1'b0;
        end else if (flush_i) begin
            a4_valid_r <= 1'b0;
        end else if (advance_i) begin
            a4_valid_r <= a3_valid_r;
        end
    end

    always @(posedge clk_i) begin
        if (advance_i) begin
            a4_info_r <= a3_info_r;
            a4_pair_r <= a3_pair_r;
            a4_active_r <= a3_active_r;
            a4_block_r <= a3_block_r;
            a4_tap_x_r <= a3_tap_x_r;
            a4_tap_y_r <= a3_tap_y_r;
            a4_row_step_r <= a3_row_step_r;
            a4_row_a_r <= row_a_w[25:0];
            a4_row_b_r <= row_b_w[25:0];
            a4_fx_r <= a3_fx_r;
            a4_fy_r <= a3_fy_r;
        end
    end

    wire [31:0] a4_base_w;
    assign a4_base_w = a4_info_r[0] ? state1_i[31:0] : state0_i[31:0];
    wire [1:0] a4_bytes_code_w;
    assign a4_bytes_code_w = a4_info_r[0] ? state1_i[33:32] : state0_i[33:32];
    wire a4_linear_w;
    assign a4_linear_w = a4_info_r[0] ? state1_i[34] : state0_i[34];
    wire [15:0] a4_pitch_w;
    assign a4_pitch_w = a4_info_r[0] ? state1_i[78:63] : state0_i[78:63];

    // Linear row starts: lane-0 rows y0 and y0+1 (or y0 when clamped), lane-1 row.
    wire [31:0] a4_start0_w;
    wire [31:0] a4_start1_w;
    wire [31:0] a4_startb_w;
    assign a4_start0_w = a4_base_w + {6'b0, a4_row_a_r};
    assign a4_start1_w = a4_start0_w + (a4_row_step_r ? {16'b0, a4_pitch_w} : 32'd0);
    assign a4_startb_w = a4_base_w + {6'b0, a4_row_b_r};

    reg [187:0] a4_taps_w;
    integer u;
    reg [31:0] lin_start;
    reg [9:0] lin_x;
    reg [4:0] lin_y;
    reg [31:0] lin_addr;
    reg [4:0] lin_pos;
    reg [41:0] blk;
    reg [29:0] tap_tag;
    reg [1:0] tap_tb;
    reg [7:0] tap_set;
    reg [1:0] tap_db;
    reg [3:0] tap_idx;
    always @(*) begin
        a4_taps_w = 188'd0;
        for (u = 0; u < 4; u = u + 1) begin
            lin_x = a4_tap_x_r[u*10 +: 10];
            lin_y = a4_tap_y_r[u*10 +: 5];
            lin_start = (u >= 2) ? a4_start1_w : (u == 1 && a4_pair_r) ? a4_startb_w :
                        a4_start0_w;
            case (a4_bytes_code_w)
                2'd2: lin_addr = lin_start + {20'b0, lin_x, 2'b0};
                2'd1: lin_addr = lin_start + {21'b0, lin_x, 1'b0};
                default: lin_addr = lin_start + {22'b0, lin_x};
            endcase
            lin_pos = (a4_bytes_code_w == 2'd2) ? {2'b0, lin_addr[4:2]} :
                (a4_bytes_code_w == 2'd1) ? {1'b0, lin_addr[4:1]} : lin_addr[4:0];
            blk = a4_block_r[u*42 +: 42];
            if (a4_linear_w) begin
                tap_tb = {lin_y[0], lin_addr[5]};
                tap_set = {lin_y[4:1] ^ {2'b0, a4_info_r[0], 1'b0}, lin_addr[9:6]};
                tap_tag = {1'b1, a4_bytes_code_w, lin_addr[31:5]};
                tap_db = {lin_y[0], lin_pos[0]};
                tap_idx = lin_pos[4:1];
            end else begin
                tap_tb = blk[41:40];
                tap_set = blk[39:32];
                tap_tag = {1'b0, a4_bytes_code_w, blk[31:6], 1'b0};
                tap_db = blk[5:4];
                tap_idx = blk[3:0];
            end
            a4_taps_w[u*47 +: 47] = {a4_active_r[u], tap_tb, tap_set, tap_tag, tap_db, tap_idx};
        end
    end

    // Pair conflict: two lines in one tag bank, or one data bank needing two words/texels.
    wire [45:0] tap0_w;
    wire [45:0] tap1_w;
    assign tap0_w = a4_taps_w[45:0];
    assign tap1_w = a4_taps_w[92:47];
    wire same_line_w;
    assign same_line_w = tap0_w[45:6] == tap1_w[45:6];
    wire a4_conflict_w;
    assign a4_conflict_w = a4_pair_r &&
        ((tap0_w[45:44] == tap1_w[45:44] && !same_line_w) ||
                            (tap0_w[5:4] == tap1_w[5:4] &&
                                !(same_line_w && tap0_w[3:0] == tap1_w[3:0])));

    // ------------------------------------------------------------------
    // A5: output register.
    // ------------------------------------------------------------------
    reg a5_valid_r;
    reg [12:0] a5_info_r;
    reg [7:0] a5_fx_r;
    reg [7:0] a5_fy_r;
    reg [187:0] a5_taps_r;
    reg a5_conflict_r;

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            a5_valid_r <= 1'b0;
        end else if (flush_i) begin
            a5_valid_r <= 1'b0;
        end else if (advance_i) begin
            a5_valid_r <= a4_valid_r;
        end
    end

    always @(posedge clk_i) begin
        if (advance_i) begin
            a5_info_r <= a4_info_r;
            a5_fx_r <= a4_fx_r;
            a5_fy_r <= a4_fy_r;
            a5_taps_r <= a4_taps_w;
            a5_conflict_r <= a4_conflict_w;
        end
    end

    assign a5_valid_o = a5_valid_r;
    assign a5_info_o = a5_info_r;
    assign a5_fx_o = a5_fx_r;
    assign a5_fy_o = a5_fy_r;
    assign a5_taps_o = a5_taps_r;
    assign a5_conflict_o = a5_conflict_r;
    assign busy_o = a0_valid_r || a1_valid_r || a1p_valid_r || a2_valid_r || a3_valid_r ||
        a4_valid_r || a5_valid_r;
endmodule
