// File: edrv32_gpu2_tile_tex_addr.v
// Spec: gpu-v2-spec 2.2 (64 B block layout, mip chain), 2.8 (taps, wrap), 2.11 (linear).
// Description: Texture address pipeline A0, M, A1, O, A2..A5. One pass = one level of one unit: either a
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

    // Pass presented by the front; loaded into A1 on advance.
    input wire pass_valid_i,
    input wire [12:0] pass_info_i,
    input wire [32:0] lane0_s_i,
    input wire [32:0] lane0_t_i,
    input wire [32:0] lane1_s_i,
    input wire [32:0] lane1_t_i,
    input wire [10:0] amount_s_i,
    input wire [10:0] amount_t_i,
    // Rectangle request: coordinates are arithmetically right-shifted (2.11).
    input wire floor_i,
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

    // Any pass in A1..A5.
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
    reg a0_floor_r;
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
            a0_floor_r <= floor_i;
            a0_level_r <= level_i;
            a0_linear_filter_r <= linear_filter_i;
            a0_pair_r <= pair_i;
        end
    end

    // A0 logic: base magnitudes and clamped amounts of the lane-0 axes; level-0 block
    // counts of the unit (timing record 2026-12-07: one carry chain per stage).
    wire a0_s0_sign_w;
    wire [31:0] a0_s0_mag_w;
    wire [5:0] a0_s0_amount_w;
    wire a0_t0_sign_w;
    wire [31:0] a0_t0_mag_w;
    wire [5:0] a0_t0_amount_w;
    edrv32_gpu2_tile_tex_axis_mag u_mag_s0 (
        .mantissa_i(a0_s0_r),
        .amount_i(a0_amount_s_r),
        .floor_i(a0_floor_r),
        .sign_o(a0_s0_sign_w),
        .magnitude_o(a0_s0_mag_w),
        .amount_o(a0_s0_amount_w)
    );
    edrv32_gpu2_tile_tex_axis_mag u_mag_t0 (
        .mantissa_i(a0_t0_r),
        .amount_i(a0_amount_t_r),
        .floor_i(a0_floor_r),
        .sign_o(a0_t0_sign_w),
        .magnitude_o(a0_t0_mag_w),
        .amount_o(a0_t0_amount_w)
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

    // ------------------------------------------------------------------
    // M: shifts of the four axes; level-chain mask.
    // ------------------------------------------------------------------
    reg m_valid_r;
    // The unit bit selects the state words downstream, so it stays a flip-flop.
    (* syn_srlstyle = "registers" *) reg [12:0] m_info_r;
    reg m_s0_sign_r;
    reg [31:0] m_s0_mag_r;
    reg [5:0] m_s0_amount_r;
    reg m_t0_sign_r;
    reg [31:0] m_t0_mag_r;
    reg [5:0] m_t0_amount_r;
    reg [32:0] m_s1_r;
    reg [32:0] m_t1_r;
    reg [4:0] m_amount_s_r;
    reg [4:0] m_amount_t_r;
    reg m_floor_r;
    reg [3:0] m_level_r;
    reg m_linear_filter_r;
    reg m_pair_r;
    reg [3:0] m_blocks_w_r;
    reg [3:0] m_blocks_h_r;

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            m_valid_r <= 1'b0;
        end else if (flush_i) begin
            m_valid_r <= 1'b0;
        end else if (advance_i) begin
            m_valid_r <= a0_valid_r;
        end
    end

    always @(posedge clk_i) begin
        if (advance_i) begin
            m_info_r <= a0_info_r;
            m_s0_sign_r <= a0_s0_sign_w;
            m_s0_mag_r <= a0_s0_mag_w;
            m_s0_amount_r <= a0_s0_amount_w;
            m_t0_sign_r <= a0_t0_sign_w;
            m_t0_mag_r <= a0_t0_mag_w;
            m_t0_amount_r <= a0_t0_amount_w;
            m_s1_r <= a0_s1_r;
            m_t1_r <= a0_t1_r;
            m_amount_s_r <= a0_amount_s_r[4:0];
            m_amount_t_r <= a0_amount_t_r[4:0];
            m_floor_r <= a0_floor_r;
            m_level_r <= a0_level_r;
            m_linear_filter_r <= a0_linear_filter_r;
            m_pair_r <= a0_pair_r;
            m_blocks_w_r <= blocks_w_w;
            m_blocks_h_r <= blocks_h_w;
        end
    end

    // Shift results: {sign, value22, beyond} per axis (lane 1 only for rectangle pairs).
    wire [23:0] m_s0_w;
    wire [23:0] m_t0_w;
    wire [23:0] m_s1_w;
    wire [23:0] m_t1_w;
    edrv32_gpu2_tile_tex_axis_shift u_shift_s0 (
        .sign_i(m_s0_sign_r),
        .magnitude_i(m_s0_mag_r),
        .amount_i(m_s0_amount_r),
        .floor_i(m_floor_r),
        .sign_o(m_s0_w[23]),
        .value_o(m_s0_w[22:1]),
        .beyond_o(m_s0_w[0])
    );
    edrv32_gpu2_tile_tex_axis_shift u_shift_t0 (
        .sign_i(m_t0_sign_r),
        .magnitude_i(m_t0_mag_r),
        .amount_i(m_t0_amount_r),
        .floor_i(m_floor_r),
        .sign_o(m_t0_w[23]),
        .value_o(m_t0_w[22:1]),
        .beyond_o(m_t0_w[0])
    );
    edrv32_gpu2_tile_tex_axis_rect u_shift_s1 (
        .mantissa_i(m_s1_r),
        .amount_i(m_amount_s_r),
        .sign_o(m_s1_w[23]),
        .value_o(m_s1_w[22:1]),
        .beyond_o(m_s1_w[0])
    );
    edrv32_gpu2_tile_tex_axis_rect u_shift_t1 (
        .mantissa_i(m_t1_r),
        .amount_i(m_amount_t_r),
        .sign_o(m_t1_w[23]),
        .value_o(m_t1_w[22:1]),
        .beyond_o(m_t1_w[0])
    );

    wire [3:0] blocks_hi_w;
    assign blocks_hi_w = (m_blocks_w_r > m_blocks_h_r) ? m_blocks_w_r : m_blocks_h_r;
    reg [17:0] level_mask_w;
    reg [3:0] mask_k;
    reg [4:0] mask_ew;
    reg [4:0] mask_eh;
    integer k;
    always @(*) begin
        level_mask_w = 18'd0;
        for (k = 0; k < 10; k = k + 1) begin
            mask_k = k[3:0];
            mask_ew = (m_blocks_w_r > mask_k) ? {1'b0, m_blocks_w_r - mask_k} : 5'd0;
            mask_eh = (m_blocks_h_r > mask_k) ? {1'b0, m_blocks_h_r - mask_k} : 5'd0;
            if (mask_k < m_level_r && mask_k < blocks_hi_w) begin
                level_mask_w = level_mask_w | (18'd1 << (mask_ew + mask_eh));
            end
        end
    end
    wire [3:0] level_ones_w;
    assign level_ones_w = (m_level_r > blocks_hi_w) ? m_level_r - blocks_hi_w : 4'd0;

    // ------------------------------------------------------------------
    // A1: per-level sizes, level base, signed offsets and tap positions of the four axes.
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
            a1_valid_r <= m_valid_r;
        end
    end

    always @(posedge clk_i) begin
        if (advance_i) begin
            a1_info_r <= m_info_r;
            a1_s0_r <= m_s0_w;
            a1_t0_r <= m_t0_w;
            a1_s1_r <= m_s1_w;
            a1_t1_r <= m_t1_w;
            a1_level_r <= m_level_r;
            a1_linear_filter_r <= m_linear_filter_r;
            a1_pair_r <= m_pair_r;
            a1_level_mask_r <= level_mask_w;
            a1_level_ones_r <= level_ones_w;
        end
    end

    wire [25:0] a1_base_w;
    assign a1_base_w = a1_info_r[0] ? state1_i[31:6] : state0_i[31:6];
    wire [3:0] a1_width_log2_w;
    assign a1_width_log2_w = a1_info_r[0] ? state1_i[38:35] : state0_i[38:35];
    wire [3:0] a1_height_log2_w;
    assign a1_height_log2_w = a1_info_r[0] ? state1_i[42:39] : state0_i[42:39];

    // Level k axis sizes: max(0, log2 - k).
    wire [3:0] a1_lw_w;
    wire [3:0] a1_lh_w;
    assign a1_lw_w = (a1_width_log2_w > a1_level_r) ? a1_width_log2_w - a1_level_r : 4'd0;
    assign a1_lh_w = (a1_height_log2_w > a1_level_r) ? a1_height_log2_w - a1_level_r : 4'd0;

    // Tap positions {position1, position0, huge, negative1, negative0} and fractions.
    wire [26:0] a1_ps0_w;
    wire [26:0] a1_pt0_w;
    wire [26:0] a1_ps1_w;
    wire [26:0] a1_pt1_w;
    wire [7:0] a1_fx_w;
    wire [7:0] a1_fy_w;
    edrv32_gpu2_tile_tex_axis_offset u_offset_s0 (
        .sign_i(a1_s0_r[23]),
        .value_i(a1_s0_r[22:1]),
        .beyond_i(a1_s0_r[0]),
        .filter_linear_i(a1_linear_filter_r),
        .position0_o(a1_ps0_w[14:3]),
        .position1_o(a1_ps0_w[26:15]),
        .huge_o(a1_ps0_w[2]),
        .negative0_o(a1_ps0_w[0]),
        .negative1_o(a1_ps0_w[1]),
        .fraction_o(a1_fx_w)
    );
    edrv32_gpu2_tile_tex_axis_offset u_offset_t0 (
        .sign_i(a1_t0_r[23]),
        .value_i(a1_t0_r[22:1]),
        .beyond_i(a1_t0_r[0]),
        .filter_linear_i(a1_linear_filter_r),
        .position0_o(a1_pt0_w[14:3]),
        .position1_o(a1_pt0_w[26:15]),
        .huge_o(a1_pt0_w[2]),
        .negative0_o(a1_pt0_w[0]),
        .negative1_o(a1_pt0_w[1]),
        .fraction_o(a1_fy_w)
    );
    // Lane 1 exists only for nearest rectangle pairs, whose amounts are 8+k (2.11).
    wire [7:0] unused_offset_s1_w;
    wire [7:0] unused_offset_t1_w;
    edrv32_gpu2_tile_tex_axis_offset u_offset_s1 (
        .sign_i(a1_s1_r[23]),
        .value_i(a1_s1_r[22:1]),
        .beyond_i(a1_s1_r[0]),
        .filter_linear_i(1'b0),
        .position0_o(a1_ps1_w[14:3]),
        .position1_o(a1_ps1_w[26:15]),
        .huge_o(a1_ps1_w[2]),
        .negative0_o(a1_ps1_w[0]),
        .negative1_o(a1_ps1_w[1]),
        .fraction_o(unused_offset_s1_w)
    );
    edrv32_gpu2_tile_tex_axis_offset u_offset_t1 (
        .sign_i(a1_t1_r[23]),
        .value_i(a1_t1_r[22:1]),
        .beyond_i(a1_t1_r[0]),
        .filter_linear_i(1'b0),
        .position0_o(a1_pt1_w[14:3]),
        .position1_o(a1_pt1_w[26:15]),
        .huge_o(a1_pt1_w[2]),
        .negative0_o(a1_pt1_w[0]),
        .negative1_o(a1_pt1_w[1]),
        .fraction_o(unused_offset_t1_w)
    );

    wire [25:0] a1_level_base_w;
    assign a1_level_base_w = a1_base_w + {8'b0, a1_level_mask_r} + {22'b0, a1_level_ones_r};

    // ------------------------------------------------------------------
    // O: wrap of the tap positions.
    // ------------------------------------------------------------------
    reg o_valid_r;
    (* syn_srlstyle = "registers" *) reg [12:0] o_info_r;
    reg o_pair_r;
    reg o_bilinear_r;
    reg [3:0] o_level_r;
    reg [3:0] o_lw_r;
    reg [3:0] o_lh_r;
    reg [25:0] o_level_base_r;
    reg [26:0] o_ps0_r;
    reg [26:0] o_pt0_r;
    reg [14:0] o_ps1_r;
    reg [14:0] o_pt1_r;
    reg [7:0] o_fx_r;
    reg [7:0] o_fy_r;

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            o_valid_r <= 1'b0;
        end else if (flush_i) begin
            o_valid_r <= 1'b0;
        end else if (advance_i) begin
            o_valid_r <= a1_valid_r;
        end
    end

    always @(posedge clk_i) begin
        if (advance_i) begin
            o_info_r <= a1_info_r;
            o_pair_r <= a1_pair_r;
            o_bilinear_r <= a1_linear_filter_r;
            o_level_r <= a1_level_r;
            o_lw_r <= a1_lw_w;
            o_lh_r <= a1_lh_w;
            o_level_base_r <= a1_level_base_w;
            o_ps0_r <= a1_ps0_w;
            o_pt0_r <= a1_pt0_w;
            o_ps1_r <= a1_ps1_w[14:0];
            o_pt1_r <= a1_pt1_w[14:0];
            o_fx_r <= a1_linear_filter_r ? a1_fx_w : 8'd0;
            o_fy_r <= a1_linear_filter_r ? a1_fy_w : 8'd0;
        end
    end
    // Lane 1 uses only its first tap.
    wire [23:0] unused_lane1_w;
    assign unused_lane1_w = {a1_ps1_w[26:15], a1_pt1_w[26:15]};

    wire o_linear_w;
    assign o_linear_w = o_info_r[0] ? state1_i[34] : state0_i[34];
    wire [9:0] o_width_m1_w;
    assign o_width_m1_w = o_info_r[0] ? state1_i[52:43] : state0_i[52:43];
    wire [9:0] o_height_m1_w;
    assign o_height_m1_w = o_info_r[0] ? state1_i[62:53] : state0_i[62:53];
    wire [1:0] o_wrap_s_w;
    assign o_wrap_s_w = o_info_r[0] ? state1_i[80:79] : state0_i[80:79];
    wire [1:0] o_wrap_t_w;
    assign o_wrap_t_w = o_info_r[0] ? state1_i[82:81] : state0_i[82:81];

    wire [9:0] o_xa0_w;
    wire [9:0] o_xa1_w;
    wire [9:0] o_ya0_w;
    wire [9:0] o_ya1_w;
    wire [9:0] o_xb0_w;
    wire [9:0] o_yb0_w;
    edrv32_gpu2_tile_tex_axis u_axis_s0 (
        .position0_i(o_ps0_r[14:3]),
        .position1_i(o_ps0_r[26:15]),
        .huge_i(o_ps0_r[2]),
        .negative0_i(o_ps0_r[0]),
        .negative1_i(o_ps0_r[1]),
        .size_log2_i(o_lw_r),
        .linear_size_i(o_linear_w),
        .size_minus1_i(o_width_m1_w),
        .wrap_i(o_wrap_s_w),
        .index0_o(o_xa0_w),
        .index1_o(o_xa1_w)
    );
    edrv32_gpu2_tile_tex_axis u_axis_t0 (
        .position0_i(o_pt0_r[14:3]),
        .position1_i(o_pt0_r[26:15]),
        .huge_i(o_pt0_r[2]),
        .negative0_i(o_pt0_r[0]),
        .negative1_i(o_pt0_r[1]),
        .size_log2_i(o_lh_r),
        .linear_size_i(o_linear_w),
        .size_minus1_i(o_height_m1_w),
        .wrap_i(o_wrap_t_w),
        .index0_o(o_ya0_w),
        .index1_o(o_ya1_w)
    );
    wire [9:0] unused_axis_s1_w;
    wire [9:0] unused_axis_t1_w;
    edrv32_gpu2_tile_tex_axis u_axis_s1 (
        .position0_i(o_ps1_r[14:3]),
        .position1_i(o_ps1_r[14:3]),
        .huge_i(o_ps1_r[2]),
        .negative0_i(o_ps1_r[0]),
        .negative1_i(o_ps1_r[0]),
        .size_log2_i(o_lw_r),
        .linear_size_i(o_linear_w),
        .size_minus1_i(o_width_m1_w),
        .wrap_i(o_wrap_s_w),
        .index0_o(o_xb0_w),
        .index1_o(unused_axis_s1_w)
    );
    edrv32_gpu2_tile_tex_axis u_axis_t1 (
        .position0_i(o_pt1_r[14:3]),
        .position1_i(o_pt1_r[14:3]),
        .huge_i(o_pt1_r[2]),
        .negative0_i(o_pt1_r[0]),
        .negative1_i(o_pt1_r[0]),
        .size_log2_i(o_lh_r),
        .linear_size_i(o_linear_w),
        .size_minus1_i(o_height_m1_w),
        .wrap_i(o_wrap_t_w),
        .index0_o(o_yb0_w),
        .index1_o(unused_axis_t1_w)
    );
    wire unused_neg1_w;
    assign unused_neg1_w = o_ps1_r[1] | o_pt1_r[1];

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
            a2_valid_r <= o_valid_r;
        end
    end

    always @(posedge clk_i) begin
        if (advance_i) begin
            a2_info_r <= o_info_r;
            a2_pair_r <= o_pair_r;
            a2_bilinear_r <= o_bilinear_r;
            a2_level_r <= o_level_r;
            a2_lw_r <= o_lw_r;
            a2_level_base_r <= o_level_base_r;
            a2_xa0_r <= o_xa0_w;
            a2_xa1_r <= o_xa1_w;
            a2_ya0_r <= o_ya0_w;
            a2_ya1_r <= o_ya1_w;
            a2_xb0_r <= o_xb0_w;
            a2_yb0_r <= o_yb0_w;
            a2_fx_r <= o_fx_r;
            a2_fy_r <= o_fy_r;
        end
    end

    // Row products for linear layout: lane 0 row y0 and lane 1 row (pairs).
    wire [35:0] row_a_w;
    wire [35:0] row_b_w;
    wire [19:0] unused_row_w;
    assign unused_row_w = {row_a_w[35:26], row_b_w[35:26]};
    // Operands from the A2 flip-flops into the multiplier register (same A3 arrival as
    // input + multiplier registers fed from A1; no coordinate logic before the APM pins).
    wire [15:0] a2_pitch_w;
    assign a2_pitch_w = a2_info_r[0] ? state1_i[78:63] : state0_i[78:63];
    edrv32_apm_gpu2_tile_s18xs18_m u_row_a (
        .clk_i(clk_i),
        .enable_i(advance_i),
        .a_i({8'b0, a2_ya0_r}),
        .b_i({2'b0, a2_pitch_w}),
        .product_o(row_a_w)
    );
    edrv32_apm_gpu2_tile_s18xs18_m u_row_b (
        .clk_i(clk_i),
        .enable_i(advance_i),
        .a_i({8'b0, a2_yb0_r}),
        .b_i({2'b0, a2_pitch_w}),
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
    assign busy_o = a0_valid_r || m_valid_r || a1_valid_r || o_valid_r || a2_valid_r ||
        a3_valid_r || a4_valid_r || a5_valid_r;
endmodule
