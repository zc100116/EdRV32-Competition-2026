// File: edrv32_gpu2_tile_setup_attr.v
// Spec: gpu-v2-spec 2.6.3-7 (source48 per attribute, tile relocation) and 2.6.11 (Q16
//       fixed planes for Z/RGBA/fog); model setup.source48/relocate/fixed_plane.
// Description: Attribute plane pipeline, one attribute every two clocks (issue on even
//              phase only). Three FP32 vertex values -> aligned v0/d1/d2 -> N48 numerators ->
//              gradients (x inverse area) -> anchor products -> start -> common exponent ->
//              integer relocation. Texture planes leave as (S at the first pixel, gx, gy, e);
//              fixed planes as Q16 (P at the first pixel, P_gx, P_gy). Each shared unit serves
//              the x half of an attribute at stage k and the y half at stage k+1; issue on even
//              clocks keeps uses of different parity apart. Per-primitive constants live in
//              two context banks selected by the bank bit each attribute carries.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_setup_attr (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,
    // Stop: drop all work in flight (unit interfaces 4.4).
    input wire flush_i,

    // Context bank write: Q4 vertex deltas (lines/points already substituted), inverse area
    // y*2^inv_e (y unsigned33), anchor offsets 16*a+8-v0 (sign/magnitude), relocation
    // multipliers (texture: x0-ax in pixels; fixed: tx-ax), first-quad position, plane slot.
    input wire ctx_we_i,
    input wire ctx_bank_i,
    input wire [17:0] ctx_dx1_i,
    input wire [17:0] ctx_dy1_i,
    input wire [17:0] ctx_dx2_i,
    input wire [17:0] ctx_dy2_i,
    input wire [32:0] ctx_inv_m_i,
    input wire [11:0] ctx_inv_e_i,
    input wire ctx_ox_sign_i,
    input wire [17:0] ctx_ox_mag_i,
    input wire ctx_oy_sign_i,
    input wire [17:0] ctx_oy_mag_i,
    input wire [12:0] ctx_rx_tex_i,
    input wire [12:0] ctx_ry_tex_i,
    input wire [12:0] ctx_rx_fix_i,
    input wire [12:0] ctx_ry_fix_i,
    input wire [4:0] ctx_qx0_i,
    input wire [4:0] ctx_qy0_i,
    input wire [3:0] ctx_slot_i,
    // PolygonOffset (triangles only): enable and the FP32 factor/units words.
    input wire ctx_offset_en_i,
    input wire [31:0] ctx_factor_i,
    input wire [31:0] ctx_units_i,
    // A bank is busy while any of its attributes is in flight.
    output wire [1:0] busy_o,

    // Attribute issue (only when attr_ready_o): kind 0 texture, 1 RGBA, 2 fog, 3 D16, 4 D24.
    output wire attr_ready_o,
    input wire attr_valid_i,
    input wire attr_bank_i,
    input wire [2:0] attr_kind_i,
    input wire [3:0] attr_tag_i,
    // Raw physical vertices and the logical ordering, captured together at p1.
    input wire [31:0] attr_raw0_i,
    input wire [31:0] attr_raw1_i,
    input wire [31:0] attr_raw2_i,
    input wire [2:0] attr_vertex0_i,
    input wire [2:0] attr_vertex1_i,
    input wire [2:0] attr_vertex2_i,
    input wire attr_flat_i,

    // Quantized gradients of every attribute (stage 32): signed48 gx, gy, exponent e.
    output wire grad_valid_o,
    output wire [2:0] grad_kind_o,
    output wire [3:0] grad_tag_o,
    output wire [3:0] grad_slot_o,
    output wire [47:0] grad_x_o,
    output wire [47:0] grad_y_o,
    output wire [9:0] grad_exp_o,

    // Texture plane value at the first pixel (stage 37).
    output wire tex_start_valid_o,
    output wire [3:0] tex_start_tag_o,
    output wire [3:0] tex_start_slot_o,
    output wire [61:0] tex_start_o,

    // Fixed gradients (stage 36) and fixed value at the first pixel (stage 41), low 42 bits.
    output wire fix_grad_valid_o,
    output wire [3:0] fix_grad_tag_o,
    output wire [3:0] fix_grad_slot_o,
    output wire [41:0] fix_grad_x_o,
    output wire [41:0] fix_grad_y_o,
    output wire fix_start_valid_o,
    output wire [3:0] fix_start_tag_o,
    output wire [3:0] fix_start_slot_o,
    output wire [41:0] fix_start_o
);
    localparam DEPTH = 41;

    // ---------------------------------------------------------------- control
    reg phase_r;
    reg [DEPTH:1] v_r;
    reg [DEPTH:1] bank_r;
    wire [DEPTH:1] v_next_w;
    assign v_next_w = flush_i ? {DEPTH{1'b0}} : {v_r[DEPTH-1:1], attr_valid_i};
    wire [DEPTH:1] bank_next_w;
    assign bank_next_w = {bank_r[DEPTH-1:1], attr_bank_i};
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            phase_r <= 1'b0;
            v_r <= {DEPTH{1'b0}};
        end else begin
            phase_r <= !phase_r;
            v_r <= v_next_w;
        end
    end
    always @(posedge clk_i) begin
        bank_r <= bank_next_w;
    end
    assign attr_ready_o = !phase_r;
    // Bank busy, registered from the next-clock pipeline contents (same value as the
    // combinational OR one clock later) so the context write enable starts at a flip-flop.
    reg [1:0] busy_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            busy_r <= 2'b0;
        end else begin
            busy_r <= {|(v_next_w & bank_next_w), |(v_next_w & ~bank_next_w)};
        end
    end
    assign busy_o = busy_r;

    // Context banks.
    reg [17:0] dx1_r [0:1];
    reg [17:0] dy1_r [0:1];
    reg [17:0] dx2_r [0:1];
    reg [17:0] dy2_r [0:1];
    reg [32:0] inv_m_r [0:1];
    reg [11:0] inv_e_r [0:1];
    reg [18:0] ox_r [0:1];
    reg [18:0] oy_r [0:1];
    reg [12:0] rx_tex_r [0:1];
    reg [12:0] ry_tex_r [0:1];
    reg [12:0] rx_fix_r [0:1];
    reg [12:0] ry_fix_r [0:1];
    reg [4:0] qx0_r [0:1];
    reg [4:0] qy0_r [0:1];
    reg [3:0] slot_r [0:1];
    reg offset_en_r [0:1];
    reg [31:0] factor_r [0:1];
    reg [31:0] units_r [0:1];
    always @(posedge clk_i) begin
        if (ctx_we_i) begin
            dx1_r[ctx_bank_i] <= ctx_dx1_i;
            dy1_r[ctx_bank_i] <= ctx_dy1_i;
            dx2_r[ctx_bank_i] <= ctx_dx2_i;
            dy2_r[ctx_bank_i] <= ctx_dy2_i;
            inv_m_r[ctx_bank_i] <= ctx_inv_m_i;
            inv_e_r[ctx_bank_i] <= ctx_inv_e_i;
            ox_r[ctx_bank_i] <= {ctx_ox_sign_i, ctx_ox_mag_i};
            oy_r[ctx_bank_i] <= {ctx_oy_sign_i, ctx_oy_mag_i};
            rx_tex_r[ctx_bank_i] <= ctx_rx_tex_i;
            ry_tex_r[ctx_bank_i] <= ctx_ry_tex_i;
            rx_fix_r[ctx_bank_i] <= ctx_rx_fix_i;
            ry_fix_r[ctx_bank_i] <= ctx_ry_fix_i;
            qx0_r[ctx_bank_i] <= ctx_qx0_i;
            qy0_r[ctx_bank_i] <= ctx_qy0_i;
            slot_r[ctx_bank_i] <= ctx_slot_i;
            offset_en_r[ctx_bank_i] <= ctx_offset_en_i;
            factor_r[ctx_bank_i] <= ctx_factor_i;
            units_r[ctx_bank_i] <= ctx_units_i;
        end
    end

    // Kind and tag wait in a LUTRAM FIFO from issue to stage 31.
    reg [4:0] meta_wp_r;
    reg [4:0] meta_rp_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            meta_wp_r <= 5'd0;
            meta_rp_r <= 5'd0;
        end else if (flush_i) begin
            meta_wp_r <= 5'd0;
            meta_rp_r <= 5'd0;
        end else begin
            if (attr_valid_i) meta_wp_r <= meta_wp_r + 5'd1;
            if (v_r[31]) meta_rp_r <= meta_rp_r + 5'd1;
        end
    end
    wire [31:0] meta_w;
    edrv32_ram_gpu2_tile_32x32 u_meta (
        .clk_i(clk_i),
        .wr_en_i(attr_valid_i),
        .wr_addr_i(meta_wp_r),
        .wr_data_i({25'b0, attr_kind_i, attr_tag_i}),
        .rd_en_i(v_r[31]),
        .rd_addr_i(meta_rp_r),
        .rd_data_o(meta_w)
    );
    wire [24:0] unused_meta_w;
    assign unused_meta_w = meta_w[31:7];

    // ---------------------------------------------------------------- stage 1: unpack
    // fp32.finite: m = frac | hidden, e = max(exp,1) - 150; N48 form exponent er+L-47.
    reg [2:0] p1_zero_r;
    reg [2:0] p1_sign_r;
    reg [23:0] p1_mag_r [0:2];
    // Local FP32 ranges: er [-149,105], ep [-196,82], both exact signed9.
    reg [8:0] p1_er_r [0:2];
    reg [8:0] p1_ep_r [0:2];
    reg [2:0] p1_vertex0_r;
    reg [2:0] p1_vertex1_r;
    reg [2:0] p1_vertex2_r;
    reg p1_flat_r;
    function [6:0] biased_length8;
        input [7:0] value_i;
        input [6:0] base_i;
        begin
            casez (value_i)
                8'b1???????: biased_length8 = base_i + 7'd8;
                8'b01??????: biased_length8 = base_i + 7'd7;
                8'b001?????: biased_length8 = base_i + 7'd6;
                8'b0001????: biased_length8 = base_i + 7'd5;
                8'b00001???: biased_length8 = base_i + 7'd4;
                8'b000001??: biased_length8 = base_i + 7'd3;
                8'b0000001?: biased_length8 = base_i + 7'd2;
                8'b00000001: biased_length8 = base_i + 7'd1;
                default: biased_length8 = base_i;
            endcase
        end
    endfunction
    wire [31:0] word_w [0:2];
    assign word_w[0] = attr_raw0_i;
    assign word_w[1] = attr_raw1_i;
    assign word_w[2] = attr_raw2_i;
    wire [23:0] mag_w [0:2];
    wire [8:0] er_w [0:2];
    wire [8:0] ep_w [0:2];
    genvar u1;
    generate
        for (u1 = 0; u1 < 3; u1 = u1 + 1) begin : g_unpack
            wire [31:0] value_w;
            assign value_w = word_w[u1];
            wire normal_w;
            assign normal_w = value_w[30:23] != 8'd0;
            assign mag_w[u1] = {normal_w, value_w[22:0]};
            assign er_w[u1] = {1'b0, normal_w ? value_w[30:23] : 8'd1} - 9'd150;
            // Each byte encoder emits the biased exponent directly. Its base is
            // constant, so no carry chain follows the highest-byte selection.
            wire [6:0] sub_exp_w;
            assign sub_exp_w = (|value_w[22:16]) ?
                biased_length8({1'b0, value_w[22:16]}, 7'd76) :
                (|value_w[15:8]) ? biased_length8(value_w[15:8], 7'd68) :
                biased_length8(value_w[7:0], 7'd60);
            // Normal: (exp-150)+24-47 = exp-173; subnormal: -149+length-47.
            // Compute these candidates directly instead of chaining er + length - 47.
            assign ep_w[u1] = normal_w ? {1'b0, value_w[30:23]} - 9'd173 :
                {2'b10, sub_exp_w};
            wire unused_sign_w;
            assign unused_sign_w = value_w[31];
        end
    endgenerate
    integer k1;
    always @(posedge clk_i) begin
        for (k1 = 0; k1 < 3; k1 = k1 + 1) begin
            p1_zero_r[k1] <= mag_w[k1] == 24'd0;
            p1_mag_r[k1] <= mag_w[k1];
            p1_er_r[k1] <= er_w[k1];
            p1_ep_r[k1] <= ep_w[k1];
        end
        p1_sign_r <= {attr_raw2_i[31], attr_raw1_i[31], attr_raw0_i[31]};
        p1_vertex0_r <= attr_vertex0_i;
        p1_vertex1_r <= attr_vertex1_i;
        p1_vertex2_r <= attr_vertex2_i;
        p1_flat_r <= attr_flat_i;
    end

    // ---------------------------------------------------------------- stage 2: common e
    // e = max over nonzero values (0 if all zero); net shift of the 24-bit mantissa er-e.
    // Smooth order is a permutation. Flat's repeated provoking vertex is the only
    // eligible physical value, so unrelated large exponents cannot affect its rounding.
    wire [2:0] eligible_w;
    assign eligible_w = ~p1_zero_r & ({3{!p1_flat_r}} | p1_vertex0_r);
    wire p1_ge01_w;
    wire p1_ge02_w;
    wire p1_ge12_w;
    assign p1_ge01_w = $signed(p1_ep_r[0]) >= $signed(p1_ep_r[1]);
    assign p1_ge02_w = $signed(p1_ep_r[0]) >= $signed(p1_ep_r[2]);
    assign p1_ge12_w = $signed(p1_ep_r[1]) >= $signed(p1_ep_r[2]);
    wire [2:0] winner_w;
    assign winner_w[0] = eligible_w[0] && (!eligible_w[1] || p1_ge01_w) &&
        (!eligible_w[2] || p1_ge02_w);
    assign winner_w[1] = eligible_w[1] && (!eligible_w[0] || !p1_ge01_w) &&
        (!eligible_w[2] || p1_ge12_w);
    assign winner_w[2] = eligible_w[2] && (!eligible_w[0] || !p1_ge02_w) &&
        (!eligible_w[1] || !p1_ge12_w);
    wire [8:0] e_w;
    assign e_w = ({9{winner_w[0]}} & p1_ep_r[0]) |
        ({9{winner_w[1]}} & p1_ep_r[1]) | ({9{winner_w[2]}} & p1_ep_r[2]);
    // Three 35-bit one-hot selectors, before the shift subtractors: 105 bit functions.
    wire [34:0] physical_w [0:2];
    wire [34:0] ordered_w [0:2];
    wire [2:0] vertex_w [0:2];
    assign vertex_w[0] = p1_vertex0_r;
    assign vertex_w[1] = p1_vertex1_r;
    assign vertex_w[2] = p1_vertex2_r;
    genvar u2;
    generate
        for (u2 = 0; u2 < 3; u2 = u2 + 1) begin : g_order
            assign physical_w[u2] = {p1_zero_r[u2], p1_sign_r[u2], p1_mag_r[u2], p1_er_r[u2]};
            assign ordered_w[u2] = ({35{vertex_w[u2][0]}} & physical_w[0]) |
                ({35{vertex_w[u2][1]}} & physical_w[1]) |
                ({35{vertex_w[u2][2]}} & physical_w[2]);
        end
    endgenerate
    reg [2:0] p2_zero_r;
    reg [2:0] p2_sign_r;
    reg [23:0] p2_mag_r [0:2];
    reg [8:0] p2_shift_r [0:2];
    reg [9:0] p2_e_r;
    integer k2;
    always @(posedge clk_i) begin
        for (k2 = 0; k2 < 3; k2 = k2 + 1) begin
            p2_mag_r[k2] <= ordered_w[k2][32:9];
            p2_sign_r[k2] <= ordered_w[k2][33];
            p2_zero_r[k2] <= ordered_w[k2][34];
            // Only selected logical vertices have er-common in [-231,46].
            p2_shift_r[k2] <= ordered_w[k2][8:0] - e_w;
        end
        p2_e_r <= {e_w[8], e_w};
    end

    // ---------------------------------------------------------------- stage 3: align
    wire [10:0] align_shift_w [0:2];
    genvar u3;
    generate
        for (u3 = 0; u3 < 3; u3 = u3 + 1) begin : g_shift_extend
            assign align_shift_w[u3] = {{2{p2_shift_r[u3][8]}}, p2_shift_r[u3]};
        end
    endgenerate
    reg [47:0] aligned_w [0:2];
    reg [25:0] round_w [0:2];
    reg [10:0] right_w;
    integer i3;
    always @(*) begin
        right_w = 11'd0;
        for (i3 = 0; i3 < 3; i3 = i3 + 1) begin
            round_w[i3] = 26'd0;
            right_w = 11'd0 - align_shift_w[i3];
            if (p2_zero_r[i3]) begin
                aligned_w[i3] = 48'd0;
            end else if (!align_shift_w[i3][10]) begin
                aligned_w[i3] = {24'b0, p2_mag_r[i3]} << align_shift_w[i3][5:0];
            end else if (right_w <= 11'd25) begin
                round_w[i3] = ({2'b0, p2_mag_r[i3]} << 1 >> right_w[4:0]) + 26'd1;
                aligned_w[i3] = {23'b0, round_w[i3][25:1]};
            end else begin
                aligned_w[i3] = 48'd0;
            end
        end
    end
    reg [47:0] p3_a_r [0:2];
    reg [2:0] p3_sign_r;
    reg [9:0] p3_e_r;
    integer k3;
    always @(posedge clk_i) begin
        for (k3 = 0; k3 < 3; k3 = k3 + 1) begin
            p3_a_r[k3] <= aligned_w[k3];
        end
        p3_sign_r <= p2_sign_r;
        p3_e_r <= p2_e_r;
    end

    // ---------------------------------------------------------------- stage 4: v0, d1, d2
    wire [48:0] v0_w;
    wire [48:0] v1_w;
    wire [48:0] v2_w;
    assign v0_w = p3_sign_r[0] ? (49'd0 - {1'b0, p3_a_r[0]}) : {1'b0, p3_a_r[0]};
    assign v1_w = p3_sign_r[1] ? (49'd0 - {1'b0, p3_a_r[1]}) : {1'b0, p3_a_r[1]};
    assign v2_w = p3_sign_r[2] ? (49'd0 - {1'b0, p3_a_r[2]}) : {1'b0, p3_a_r[2]};
    reg [48:0] p4_d1_r;
    reg [48:0] p4_d2_r;
    reg [48:0] p5_d1_r;
    reg [48:0] p5_d2_r;
    reg [9:0] e_r [4:8];
    always @(posedge clk_i) begin
        p4_d1_r <= v1_w - v0_w;
        p4_d2_r <= v2_w - v0_w;
        p5_d1_r <= p4_d1_r;
        p5_d2_r <= p4_d2_r;
        e_r[4] <= p3_e_r;
        e_r[5] <= e_r[4];
        e_r[6] <= e_r[5];
        e_r[7] <= e_r[6];
        e_r[8] <= e_r[7];
    end
    // v0 (sign, magnitude47) and e wait for the second add (stage 25 read).
    reg [4:0] v_wp_r;
    reg [4:0] v_rp_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            v_wp_r <= 5'd0;
            v_rp_r <= 5'd0;
        end else if (flush_i) begin
            v_wp_r <= 5'd0;
            v_rp_r <= 5'd0;
        end else begin
            if (v_r[3]) v_wp_r <= v_wp_r + 5'd1;
            if (v_r[25]) v_rp_r <= v_rp_r + 5'd1;
        end
    end
    wire [63:0] v0_fifo_w;
    edrv32_ram_gpu2_tile_32x32 u_v0_lo (
        .clk_i(clk_i),
        .wr_en_i(v_r[3]),
        .wr_addr_i(v_wp_r),
        .wr_data_i(p3_a_r[0][31:0]),
        .rd_en_i(v_r[25]),
        .rd_addr_i(v_rp_r),
        .rd_data_o(v0_fifo_w[31:0])
    );
    edrv32_ram_gpu2_tile_32x32 u_v0_hi (
        .clk_i(clk_i),
        .wr_en_i(v_r[3]),
        .wr_addr_i(v_wp_r),
        .wr_data_i({6'b0, p3_sign_r[0], p3_e_r, p3_a_r[0][46:32]}),
        .rd_en_i(v_r[25]),
        .rd_addr_i(v_rp_r),
        .rd_data_o(v0_fifo_w[63:32])
    );
    wire [46:0] v0_mag_w;
    wire v0_sign_w;
    wire [9:0] v0_e_w;
    assign v0_mag_w = v0_fifo_w[46:0];
    assign v0_e_w = v0_fifo_w[56:47];
    assign v0_sign_w = v0_fifo_w[57];
    wire [6:0] unused_v0_w;
    assign unused_v0_w = {v0_fifo_w[63:58], p3_a_r[0][47]};

    // ---------------------------------------------------------------- numerators (4/5 -> 7/8)
    // x: nx = d1*dy2 - d2*dy1; y: ny = d2*dx1 - d1*dx2.
    wire sel_n_w;
    assign sel_n_w = v_r[5];
    wire [48:0] a1_w;
    wire [48:0] a2_w;
    wire [17:0] b1_w;
    wire [17:0] b2_w;
    assign a1_w = sel_n_w ? p5_d1_r : p4_d1_r;
    assign a2_w = sel_n_w ? p5_d2_r : p4_d2_r;
    assign b1_w = sel_n_w ? dx2_r[bank_r[5]] : dy2_r[bank_r[4]];
    assign b2_w = sel_n_w ? dx1_r[bank_r[5]] : dy1_r[bank_r[4]];
    wire [42:0] m1_lo_w;
    wire [42:0] m1_hi_w;
    wire [42:0] m2_lo_w;
    wire [42:0] m2_hi_w;
    edrv32_apm_gpu2_tile_s25xs18 u_m1_lo (
        .clk_i(clk_i),
        .enable_i(1'b1),
        .a_i({1'b0, a1_w[23:0]}),
        .b_i(b1_w),
        .product_o(m1_lo_w)
    );
    edrv32_apm_gpu2_tile_s25xs18 u_m1_hi (
        .clk_i(clk_i),
        .enable_i(1'b1),
        .a_i(a1_w[48:24]),
        .b_i(b1_w),
        .product_o(m1_hi_w)
    );
    edrv32_apm_gpu2_tile_s25xs18 u_m2_lo (
        .clk_i(clk_i),
        .enable_i(1'b1),
        .a_i({1'b0, a2_w[23:0]}),
        .b_i(b2_w),
        .product_o(m2_lo_w)
    );
    edrv32_apm_gpu2_tile_s25xs18 u_m2_hi (
        .clk_i(clk_i),
        .enable_i(1'b1),
        .a_i(a2_w[48:24]),
        .b_i(b2_w),
        .product_o(m2_hi_w)
    );
    wire [67:0] p1_w;
    wire [67:0] p2_w;
    assign p1_w = {m1_hi_w[42], m1_hi_w, 24'b0} + {{25{m1_lo_w[42]}}, m1_lo_w};
    assign p2_w = {m2_hi_w[42], m2_hi_w, 24'b0} + {{25{m2_lo_w[42]}}, m2_lo_w};
    wire [67:0] diff12_w;
    wire [67:0] diff21_w;
    assign diff12_w = p1_w - p2_w;
    assign diff21_w = p2_w - p1_w;
    reg n_sign_r;
    reg [67:0] n_mag_r;
    reg [11:0] n_exp_r;
    always @(posedge clk_i) begin
        // Products of stage 6 (x) or stage 7 (y); |nx| = |ny| form either difference.
        n_mag_r <= diff12_w[67] ? diff21_w : diff12_w;
        n_sign_r <= v_r[7] ? diff21_w[67] : diff12_w[67];
        n_exp_r <= {{2{e_r[6][9]}}, e_r[6]} + 12'd4;
        if (v_r[7]) n_exp_r <= {{2{e_r[7][9]}}, e_r[7]} + 12'd4;
    end
    wire na_sign_w;
    wire [46:0] na_mag_w;
    wire [11:0] na_exp_w;
    edrv32_gpu2_tile_norm48 u_na (
        .clk_i(clk_i),
        .sign_i(n_sign_r),
        .mag_i({13'b0, n_mag_r}),
        .exp_i(n_exp_r),
        .sign_o(na_sign_w),
        .mag_o(na_mag_w),
        .exp_o(na_exp_w)
    );

    // ---------------------------------------------------------------- gradients (9/10 -> 15/16)
    wire [32:0] inv_w;
    assign inv_w = v_r[10] ? inv_m_r[bank_r[10]] : inv_m_r[bank_r[9]];
    wire [42:0] g_ll_w;
    wire [42:0] g_lh_w;
    wire [42:0] g_hl_w;
    wire [42:0] g_hh_w;
    edrv32_apm_gpu2_tile_s25xs18 u_g_ll (
        .clk_i(clk_i),
        .enable_i(1'b1),
        .a_i({1'b0, na_mag_w[23:0]}),
        .b_i({1'b0, inv_w[16:0]}),
        .product_o(g_ll_w)
    );
    edrv32_apm_gpu2_tile_s25xs18 u_g_lh (
        .clk_i(clk_i),
        .enable_i(1'b1),
        .a_i({1'b0, na_mag_w[23:0]}),
        .b_i({2'b0, inv_w[32:17]}),
        .product_o(g_lh_w)
    );
    edrv32_apm_gpu2_tile_s25xs18 u_g_hl (
        .clk_i(clk_i),
        .enable_i(1'b1),
        .a_i({2'b0, na_mag_w[46:24]}),
        .b_i({1'b0, inv_w[16:0]}),
        .product_o(g_hl_w)
    );
    edrv32_apm_gpu2_tile_s25xs18 u_g_hh (
        .clk_i(clk_i),
        .enable_i(1'b1),
        .a_i({2'b0, na_mag_w[46:24]}),
        .b_i({2'b0, inv_w[32:17]}),
        .product_o(g_hh_w)
    );
    reg na_sign_r [10:11];
    reg [11:0] na_exp_r [10:11];
    always @(posedge clk_i) begin
        na_sign_r[10] <= na_sign_w;
        na_sign_r[11] <= na_sign_r[10];
        na_exp_r[10] <= na_exp_w;
        na_exp_r[11] <= na_exp_r[10];
    end
    reg [57:0] gs_a_r;
    reg [57:0] gs_b_r;
    reg gs_sign_r;
    reg [11:0] gs_exp_r;
    always @(posedge clk_i) begin
        gs_a_r <= {17'b0, g_ll_w[40:0]} + {1'b0, g_lh_w[39:0], 17'b0};
        gs_b_r <= {17'b0, g_hl_w[40:0]} + {2'b0, g_hh_w[38:0], 17'b0};
        gs_sign_r <= na_sign_r[11];
        gs_exp_r <= na_exp_r[11] + (v_r[12] ? inv_e_r[bank_r[12]] : inv_e_r[bank_r[11]]);
    end
    reg [80:0] g_mag_r;
    reg g_sign_r;
    reg [11:0] g_exp_r;
    always @(posedge clk_i) begin
        g_mag_r <= {23'b0, gs_a_r} + {gs_b_r[56:0], 24'b0};
        g_sign_r <= gs_sign_r;
        g_exp_r <= gs_exp_r;
    end
    // Unsigned partial products: N lo24/hi23 times inverse lo17/hi16.
    wire [12:0] unused_g_w;
    assign unused_g_w = {g_ll_w[42:41], g_lh_w[42:40], g_hl_w[42:40], g_hh_w[42:39],
        gs_b_r[57]};
    wire nb_sign_w;
    wire [46:0] nb_mag_w;
    wire [11:0] nb_exp_w;
    edrv32_gpu2_tile_norm48 u_nb (
        .clk_i(clk_i),
        .sign_i(g_sign_r),
        .mag_i(g_mag_r),
        .exp_i(g_exp_r),
        .sign_o(nb_sign_w),
        .mag_o(nb_mag_w),
        .exp_o(nb_exp_w)
    );
    // gx, gy wait for the common exponent (read at stages 28/29).
    reg [4:0] g_wp_r;
    reg [4:0] g_rp_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            g_wp_r <= 5'd0;
            g_rp_r <= 5'd0;
        end else if (flush_i) begin
            g_wp_r <= 5'd0;
            g_rp_r <= 5'd0;
        end else begin
            if (v_r[15] || v_r[16]) g_wp_r <= g_wp_r + 5'd1;
            if (v_r[28] || v_r[29]) g_rp_r <= g_rp_r + 5'd1;
        end
    end
    wire [63:0] g_fifo_w;
    edrv32_ram_gpu2_tile_32x32 u_g_lo (
        .clk_i(clk_i),
        .wr_en_i(v_r[15] || v_r[16]),
        .wr_addr_i(g_wp_r),
        .wr_data_i(nb_mag_w[31:0]),
        .rd_en_i(v_r[28] || v_r[29]),
        .rd_addr_i(g_rp_r),
        .rd_data_o(g_fifo_w[31:0])
    );
    edrv32_ram_gpu2_tile_32x32 u_g_hi (
        .clk_i(clk_i),
        .wr_en_i(v_r[15] || v_r[16]),
        .wr_addr_i(g_wp_r),
        .wr_data_i({4'b0, nb_sign_w, nb_exp_w, nb_mag_w[46:32]}),
        .rd_en_i(v_r[28] || v_r[29]),
        .rd_addr_i(g_rp_r),
        .rd_data_o(g_fifo_w[63:32])
    );

    // ---------------------------------------------------------------- anchor products (15/16)
    wire [18:0] o_w;
    assign o_w = v_r[16] ? oy_r[bank_r[16]] : ox_r[bank_r[15]];
    wire [42:0] p_0_w;
    wire [42:0] p_1_w;
    wire [42:0] p_2_w;
    edrv32_apm_gpu2_tile_s25xs18 u_p0 (
        .clk_i(clk_i),
        .enable_i(1'b1),
        .a_i({7'b0, o_w[17:0]}),
        .b_i({1'b0, nb_mag_w[16:0]}),
        .product_o(p_0_w)
    );
    edrv32_apm_gpu2_tile_s25xs18 u_p1 (
        .clk_i(clk_i),
        .enable_i(1'b1),
        .a_i({7'b0, o_w[17:0]}),
        .b_i({1'b0, nb_mag_w[33:17]}),
        .product_o(p_1_w)
    );
    edrv32_apm_gpu2_tile_s25xs18 u_p2 (
        .clk_i(clk_i),
        .enable_i(1'b1),
        .a_i({7'b0, o_w[17:0]}),
        .b_i({5'b0, nb_mag_w[46:34]}),
        .product_o(p_2_w)
    );
    reg pg_sign_r [16:17];
    reg [11:0] pg_exp_r [16:17];
    reg po_sign_r [16:17];
    always @(posedge clk_i) begin
        pg_sign_r[16] <= nb_sign_w;
        pg_sign_r[17] <= pg_sign_r[16];
        pg_exp_r[16] <= nb_exp_w;
        pg_exp_r[17] <= pg_exp_r[16];
        po_sign_r[16] <= o_w[18];
        po_sign_r[17] <= po_sign_r[16];
    end
    reg [64:0] pp_mag_r;
    reg pp_sign_r;
    reg [11:0] pp_exp_r;
    always @(posedge clk_i) begin
        pp_mag_r <= {30'b0, p_0_w[34:0]} + {13'b0, p_1_w[34:0], 17'b0} +
            {p_2_w[30:0], 34'b0};
        pp_sign_r <= pg_sign_r[17] ^ po_sign_r[17];
        pp_exp_r <= pg_exp_r[17] - 12'd4;
    end
    wire [27:0] unused_p_w;
    assign unused_p_w = {p_0_w[42:35], p_1_w[42:35], p_2_w[42:31]};
    wire nc_sign_w;
    wire [46:0] nc_mag_w;
    wire [11:0] nc_exp_w;
    edrv32_gpu2_tile_norm48 u_nc (
        .clk_i(clk_i),
        .sign_i(pp_sign_r),
        .mag_i({16'b0, pp_mag_r}),
        .exp_i(pp_exp_r),
        .sign_o(nc_sign_w),
        .mag_o(nc_mag_w),
        .exp_o(nc_exp_w)
    );

    // ---------------------------------------------------------------- start (21 and 26)
    reg px_sign_r;
    reg [46:0] px_mag_r;
    reg [11:0] px_exp_r;
    always @(posedge clk_i) begin
        px_sign_r <= nc_sign_w;
        px_mag_r <= nc_mag_w;
        px_exp_r <= nc_exp_w;
    end
    wire plus_sign_w;
    wire [46:0] plus_mag_w;
    wire [11:0] plus_exp_w;
    wire [5:0] plus_len_w;
    reg ps_sign_r;
    reg [46:0] ps_mag_r;
    reg [11:0] ps_exp_r;
    always @(posedge clk_i) begin
        ps_sign_r <= plus_sign_w;
        ps_mag_r <= plus_mag_w;
        ps_exp_r <= plus_exp_w;
    end
    // Stage 21: px + py; stage 26: v0*2^e + (px + py).
    wire second_w;
    assign second_w = v_r[26];
    edrv32_gpu2_tile_plus48 u_plus (
        .clk_i(clk_i),
        .a_sign_i(second_w ? v0_sign_w : px_sign_r),
        .a_mag_i(second_w ? v0_mag_w : px_mag_r),
        .a_exp_i(second_w ? {{2{v0_e_w[9]}}, v0_e_w} : px_exp_r),
        .b_sign_i(second_w ? ps_sign_r : nc_sign_w),
        .b_mag_i(second_w ? ps_mag_r : nc_mag_w),
        .b_exp_i(second_w ? ps_exp_r : nc_exp_w),
        .sign_o(plus_sign_w),
        .mag_o(plus_mag_w),
        .exp_o(plus_exp_w),
        .len_o(plus_len_w)
    );

    // ---------------------------------------------------------------- common exponent (30-32)
    reg [59:0] gx_held_r;
    always @(posedge clk_i) begin
        gx_held_r <= g_fifo_w[59:0];
    end
    wire [59:0] gy_fifo_w;
    assign gy_fifo_w = g_fifo_w[59:0];
    wire [3:0] unused_g_fifo_w;
    assign unused_g_fifo_w = g_fifo_w[63:60];
    // Field order 0 start, 1 gx, 2 gy: {sign, exponent12, magnitude47}.
    wire [59:0] field_w [0:2];
    assign field_w[0] = {plus_sign_w, plus_exp_w, plus_mag_w};
    assign field_w[1] = gx_held_r;
    assign field_w[2] = gy_fifo_w;
    // Compare normalized exponents directly; gx and gy already have length 47.
    wire [2:0] nonzero_w;
    assign nonzero_w = {gy_fifo_w[46:0] != 47'd0, gx_held_r[46:0] != 47'd0,
        plus_len_w != 6'd0};
    wire [6:0] start_adjust_w;
    assign start_adjust_w = {1'b0, plus_len_w} - 7'd47;
    wire [12:0] exponent_w [0:2];
    assign exponent_w[0] = {plus_exp_w[11], plus_exp_w} +
        {{6{start_adjust_w[6]}}, start_adjust_w};
    assign exponent_w[1] = {gx_held_r[58], gx_held_r[58:47]};
    assign exponent_w[2] = {gy_fifo_w[58], gy_fifo_w[58:47]};
    // Three parallel comparisons, then a one-hot maximum; ties prefer the first field.
    wire ge01_w;
    wire ge02_w;
    wire ge12_w;
    assign ge01_w = $signed(exponent_w[0]) >= $signed(exponent_w[1]);
    assign ge02_w = $signed(exponent_w[0]) >= $signed(exponent_w[2]);
    assign ge12_w = $signed(exponent_w[1]) >= $signed(exponent_w[2]);
    wire [2:0] common_sel_w;
    assign common_sel_w[0] = nonzero_w[0] && (!nonzero_w[1] || ge01_w) &&
        (!nonzero_w[2] || ge02_w);
    assign common_sel_w[1] = nonzero_w[1] && (!nonzero_w[0] || !ge01_w) &&
        (!nonzero_w[2] || ge12_w);
    assign common_sel_w[2] = nonzero_w[2] && (!nonzero_w[0] || !ge02_w) &&
        (!nonzero_w[1] || !ge12_w);
    wire [12:0] common_exp_w;
    assign common_exp_w = ({13{common_sel_w[0]}} & exponent_w[0]) |
        ({13{common_sel_w[1]}} & exponent_w[1]) |
        ({13{common_sel_w[2]}} & exponent_w[2]);
    reg [46:0] q1_mag_r [0:2];
    reg [2:0] q1_sign_r;
    reg [12:0] q1_shift_r [0:2];
    reg [12:0] q1_common_r;
    integer k31;
    always @(posedge clk_i) begin
        for (k31 = 0; k31 < 3; k31 = k31 + 1) begin
            q1_mag_r[k31] <= field_w[k31][46:0];
            q1_sign_r[k31] <= field_w[k31][59];
            // Right shift common - e (negative only for the start: left by 47 - L).
            q1_shift_r[k31] <= common_exp_w -
                {field_w[k31][58], field_w[k31][58:47]};
        end
        q1_common_r <= common_exp_w;
    end
    reg [47:0] quant_w [0:2];
    reg [47:0] quant_round_w [0:2];
    reg [12:0] quant_left_w;
    integer i32;
    always @(*) begin
        quant_left_w = 13'd0;
        // Only the start can shift left: a nonzero gx/gy has key e+47 <= common key, and a
        // zero field quantizes to 0 either way.
        for (i32 = 0; i32 < 3; i32 = i32 + 1) begin
            quant_round_w[i32] = 48'd0;
            quant_left_w = 13'd0 - q1_shift_r[i32];
            if (i32 == 0 && q1_shift_r[i32][12]) begin
                quant_w[i32] = {1'b0, q1_mag_r[i32]} << quant_left_w[5:0];
            end else if (q1_shift_r[i32] <= 13'd48) begin
                quant_round_w[i32] = ({1'b0, q1_mag_r[i32]} << 1 >> q1_shift_r[i32][5:0]) +
                    48'd1;
                quant_w[i32] = {1'b0, quant_round_w[i32][47:1]};
            end else begin
                quant_w[i32] = 48'd0;
            end
        end
    end
    reg [47:0] q_s_r;
    reg [47:0] q_gx_r;
    reg [47:0] q_gy_r;
    reg [9:0] q_e_r;
    always @(posedge clk_i) begin
        q_s_r <= q1_sign_r[0] ? (48'd0 - quant_w[0]) : quant_w[0];
        q_gx_r <= q1_sign_r[1] ? (48'd0 - quant_w[1]) : quant_w[1];
        q_gy_r <= q1_sign_r[2] ? (48'd0 - quant_w[2]) : quant_w[2];
        q_e_r <= q1_common_r[9:0];
    end
    wire [9:0] unused_q_w;
    assign unused_q_w = {q1_common_r[12:10], quant_left_w[12:6]};
    wire [2:0] q_kind_w;
    wire [3:0] q_tag_w;
    assign q_kind_w = meta_w[6:4];
    assign q_tag_w = meta_w[3:0];

    assign grad_valid_o = v_r[32];
    assign grad_kind_o = q_kind_w;
    assign grad_tag_o = q_tag_w;
    assign grad_slot_o = slot_r[bank_r[32]];
    assign grad_x_o = q_gx_r;
    assign grad_y_o = q_gy_r;
    assign grad_exp_o = q_e_r;

    // ---------------------------------------------------------------- relocation (32/33)
    reg [47:0] q_gy_held_r;
    reg [2:0] kind_r [33:41];
    reg [3:0] tag_r [33:41];
    reg [9:0] e_held_r;
    reg [47:0] s_held_r [33:35];
    integer k33;
    always @(posedge clk_i) begin
        q_gy_held_r <= q_gy_r;
        e_held_r <= q_e_r;
        kind_r[33] <= q_kind_w;
        tag_r[33] <= q_tag_w;
        for (k33 = 34; k33 < 42; k33 = k33 + 1) begin
            kind_r[k33] <= kind_r[k33-1];
            tag_r[k33] <= tag_r[k33-1];
        end
        s_held_r[33] <= q_s_r;
        s_held_r[34] <= s_held_r[33];
        s_held_r[35] <= s_held_r[34];
    end
    wire reloc_y_w;
    assign reloc_y_w = v_r[33];
    wire [47:0] reloc_g_w;
    assign reloc_g_w = reloc_y_w ? q_gy_held_r : q_gx_r;
    wire tex_kind_w;
    assign tex_kind_w = reloc_y_w ? (kind_r[33] == 3'd0) : (q_kind_w == 3'd0);
    reg [12:0] reloc_m_w;
    always @(*) begin
        if (reloc_y_w) begin
            reloc_m_w = tex_kind_w ? ry_tex_r[bank_r[33]] : ry_fix_r[bank_r[33]];
        end else begin
            reloc_m_w = tex_kind_w ? rx_tex_r[bank_r[32]] : rx_fix_r[bank_r[32]];
        end
    end
    wire [42:0] r_lo_w;
    wire [42:0] r_hi_w;
    edrv32_apm_gpu2_tile_s25xs18 u_r_lo (
        .clk_i(clk_i),
        .enable_i(1'b1),
        .a_i({1'b0, reloc_g_w[23:0]}),
        .b_i({5'b0, reloc_m_w}),
        .product_o(r_lo_w)
    );
    edrv32_apm_gpu2_tile_s25xs18 u_r_hi (
        .clk_i(clk_i),
        .enable_i(1'b1),
        .a_i({reloc_g_w[47], reloc_g_w[47:24]}),
        .b_i({5'b0, reloc_m_w}),
        .product_o(r_hi_w)
    );
    reg [61:0] r_sum_r;
    always @(posedge clk_i) begin
        // The low product is unsigned (24-bit field times 13-bit multiplier).
        r_sum_r <= {r_hi_w[37:0], 24'b0} + {25'b0, r_lo_w[36:0]};
    end
    wire [10:0] unused_r_w;
    assign unused_r_w = {r_hi_w[42:38], r_lo_w[42:37]};
    reg [61:0] acc_r;
    reg [61:0] start_r;
    always @(posedge clk_i) begin
        acc_r <= {{14{s_held_r[35][47]}}, s_held_r[35]} + r_sum_r;
        start_r <= acc_r + r_sum_r;
    end
    assign tex_start_valid_o = v_r[37] && kind_r[37] == 3'd0;
    assign tex_start_tag_o = tag_r[37];
    assign tex_start_slot_o = slot_r[bank_r[37]];
    assign tex_start_o = start_r;

    // ---------------------------------------------------------------- fixed conversion
    function [1:0] scale;
        input [2:0] kind_i;
        begin
            case (kind_i)
                3'd1: scale = 2'd0;
                3'd2: scale = 2'd1;
                3'd3: scale = 2'd2;
                default: scale = 2'd3;
            endcase
        end
    endfunction
    wire [41:0] c1_w;
    edrv32_gpu2_tile_fixed_conv u_c1 (
        .clk_i(clk_i),
        .value_i({{14{reloc_g_w[47]}}, reloc_g_w}),
        .exp_i(reloc_y_w ? e_held_r : q_e_r),
        .scale_i(scale(reloc_y_w ? kind_r[33] : q_kind_w)),
        .fixed_o(c1_w)
    );
    reg [41:0] pgx_r;
    reg [9:0] e_conv_r [34:37];
    always @(posedge clk_i) begin
        pgx_r <= c1_w;
        e_conv_r[34] <= e_held_r;
        e_conv_r[35] <= e_conv_r[34];
        e_conv_r[36] <= e_conv_r[35];
        e_conv_r[37] <= e_conv_r[36];
    end
    assign fix_grad_valid_o = v_r[36] && kind_r[36] != 3'd0;
    assign fix_grad_tag_o = tag_r[36];
    assign fix_grad_slot_o = slot_r[bank_r[36]];
    assign fix_grad_x_o = pgx_r;
    assign fix_grad_y_o = c1_w;

    // First-pixel offset in fixed point: x at 35 (P_gx * 2qx0), y at 36 (P_gy * 2qy0).
    wire [5:0] f_m_w;
    assign f_m_w = v_r[36] ? {qy0_r[bank_r[36]], 1'b0} : {qx0_r[bank_r[35]], 1'b0};
    wire [42:0] f_lo_w;
    wire [42:0] f_hi_w;
    edrv32_apm_gpu2_tile_s25xs18 u_f_lo (
        .clk_i(clk_i),
        .enable_i(1'b1),
        .a_i({1'b0, c1_w[23:0]}),
        .b_i({12'b0, f_m_w}),
        .product_o(f_lo_w)
    );
    edrv32_apm_gpu2_tile_s25xs18 u_f_hi (
        .clk_i(clk_i),
        .enable_i(1'b1),
        .a_i({7'b0, c1_w[41:24]}),
        .b_i({12'b0, f_m_w}),
        .product_o(f_hi_w)
    );
    reg [41:0] f_sum_r [38:40];
    always @(posedge clk_i) begin
        f_sum_r[38] <= f_lo_w[41:0] + {f_hi_w[17:0], 24'b0};
        f_sum_r[39] <= f_sum_r[38];
        f_sum_r[40] <= f_sum_r[39] + f_sum_r[38];
    end
    wire [25:0] unused_f_w;
    assign unused_f_w = {f_lo_w[42], f_hi_w[42:18]};

    wire [41:0] c2_w;
    edrv32_gpu2_tile_fixed_conv u_c2 (
        .clk_i(clk_i),
        .value_i(start_r),
        .exp_i(e_conv_r[37]),
        .scale_i(scale(kind_r[37])),
        .fixed_o(c2_w)
    );
    // PolygonOffset of the Z attribute: its gradients enter at stage 32, the offset is
    // ready at stage 40.
    wire [41:0] offset_w;
    edrv32_gpu2_tile_setup_offset u_offset (
        .clk_i(clk_i),
        .gx_i(q_gx_r),
        .gy_i(q_gy_r),
        .exp_i(q_e_r),
        .depth24_i(q_kind_w == 3'd4),
        .factor_i(factor_r[bank_r[32]]),
        .units_i(units_r[bank_r[32]]),
        .offset_o(offset_w)
    );
    wire offset_add_w;
    assign offset_add_w = (kind_r[40] == 3'd3 || kind_r[40] == 3'd4) &&
        offset_en_r[bank_r[40]];
    reg [41:0] fix_start_r;
    always @(posedge clk_i) begin
        fix_start_r <= c2_w + f_sum_r[40] + (offset_add_w ? offset_w : 42'd0);
    end
    assign fix_start_valid_o = v_r[41] && kind_r[41] != 3'd0;
    assign fix_start_tag_o = tag_r[41];
    assign fix_start_slot_o = slot_r[bank_r[41]];
    assign fix_start_o = fix_start_r;
endmodule
