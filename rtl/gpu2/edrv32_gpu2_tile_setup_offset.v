// File: edrv32_gpu2_tile_setup_offset.v
// Spec: gpu-v2-spec 2.6.11 and 2.9 (PolygonOffset Q16: R(max(|gx|,|gy|)*2^e*M*factor*2^16)
//       + R(units*2^16), modulo 2^42), model tile.py primitive().
// Description: Z offset from the quantized Z gradients and the FP32 factor/units words.
//              Free-running; the offset of the input at clock t is registered at edge t+8.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_setup_offset (
    // Clock.
    input wire clk_i,

    // Quantized Z plane gradients and exponent; depth scale 0 D16 (65535), 1 D24 (2^24-1).
    input wire [47:0] gx_i,
    input wire [47:0] gy_i,
    input wire [9:0] exp_i,
    input wire depth24_i,
    input wire [31:0] factor_i,
    input wire [31:0] units_i,

    // Q16 offset, low 42 bits.
    output wire [41:0] offset_o
);
    // FP32 as fp32.finite: magnitude with hidden bit, exponent max(exp,1) - 150.
    function [33:0] unpack;
        input [30:0] word_i;
        begin
            unpack = {{2'b0, (word_i[30:23] == 8'd0) ? 8'd1 : word_i[30:23]} - 10'd150,
                word_i[30:23] != 8'd0, word_i[22:0]};
        end
    endfunction

    // Edge 1: G = max(|gx|, |gy|); factor and units fields.
    wire [47:0] abs_x_w;
    wire [47:0] abs_y_w;
    assign abs_x_w = gx_i[47] ? (48'd0 - gx_i) : gx_i;
    assign abs_y_w = gy_i[47] ? (48'd0 - gy_i) : gy_i;
    wire [33:0] factor_w;
    wire [33:0] units_w;
    assign factor_w = unpack(factor_i[30:0]);
    assign units_w = unpack(units_i[30:0]);
    reg [46:0] s1_g_r;
    reg [23:0] s1_fm_r;
    reg [11:0] s1_shift_r;
    reg s1_sign_r;
    reg s1_depth24_r;
    reg [42:0] s1_units_q_r;
    reg s1_units_sign_r;
    // Units: q = floor(um*2^(ue+17)) low 43 bits (ue+17 in [-132, 121]).
    wire [11:0] units_shift_w;
    assign units_shift_w = {{2{units_w[33]}}, units_w[33:24]} + 12'd17;
    reg [42:0] units_q_w;
    always @(*) begin
        if (units_shift_w[11]) begin
            units_q_w = ((12'd0 - units_shift_w) > 12'd24) ? 43'd0 :
                {19'b0, units_w[23:0] >> (5'd0 - units_shift_w[4:0])};
        end else begin
            units_q_w = (units_shift_w > 12'd43) ? 43'd0 :
                {19'b0, units_w[23:0]} << units_shift_w[5:0];
        end
    end
    always @(posedge clk_i) begin
        s1_g_r <= (abs_x_w > abs_y_w) ? abs_x_w[46:0] : abs_y_w[46:0];
        s1_fm_r <= factor_w[23:0];
        // n+1 = e + fe + 16 + 1.
        s1_shift_r <= {{2{exp_i[9]}}, exp_i} + {{2{factor_w[33]}}, factor_w[33:24]} + 12'd17;
        s1_sign_r <= factor_i[31];
        s1_depth24_r <= depth24_i;
        s1_units_q_r <= units_q_w;
        s1_units_sign_r <= units_i[31];
    end
    // |gx|,|gy| < 2^47 (quantized fields are signed48).
    wire [1:0] unused_abs_w;
    assign unused_abs_w = {abs_x_w[47], abs_y_w[47]};

    // Edges 2-3: G * fm on three APMs (fm on X, G in 17/17/13-bit pieces on Y).
    wire [42:0] p0_w;
    wire [42:0] p1_w;
    wire [42:0] p2_w;
    edrv32_apm_gpu2_tile_s25xs18 u_p0 (
        .clk_i(clk_i),
        .enable_i(1'b1),
        .a_i({1'b0, s1_fm_r}),
        .b_i({1'b0, s1_g_r[16:0]}),
        .product_o(p0_w)
    );
    edrv32_apm_gpu2_tile_s25xs18 u_p1 (
        .clk_i(clk_i),
        .enable_i(1'b1),
        .a_i({1'b0, s1_fm_r}),
        .b_i({1'b0, s1_g_r[33:17]}),
        .product_o(p1_w)
    );
    edrv32_apm_gpu2_tile_s25xs18 u_p2 (
        .clk_i(clk_i),
        .enable_i(1'b1),
        .a_i({1'b0, s1_fm_r}),
        .b_i({5'b0, s1_g_r[46:34]}),
        .product_o(p2_w)
    );
    reg [11:0] shift_r [2:4];
    reg sign_r [2:6];
    reg depth24_r [2:4];
    reg [42:0] units_q_r [2:3];
    reg units_sign_r [2:3];
    integer k;
    always @(posedge clk_i) begin
        shift_r[2] <= s1_shift_r;
        sign_r[2] <= s1_sign_r;
        depth24_r[2] <= s1_depth24_r;
        units_q_r[2] <= s1_units_q_r;
        units_sign_r[2] <= s1_units_sign_r;
        units_q_r[3] <= units_q_r[2];
        units_sign_r[3] <= units_sign_r[2];
        for (k = 3; k < 5; k = k + 1) begin
            shift_r[k] <= shift_r[k-1];
            depth24_r[k] <= depth24_r[k-1];
        end
        for (k = 3; k < 7; k = k + 1) begin
            sign_r[k] <= sign_r[k-1];
        end
    end

    // Edge 4: GF = G * fm (71 bits).
    reg [70:0] gf_r;
    always @(posedge clk_i) begin
        gf_r <= {30'b0, p0_w[40:0]} + {13'b0, p1_w[40:0], 17'b0} + {p2_w[36:0], 34'b0};
    end
    wire [13:0] unused_p_w;
    assign unused_p_w = {p0_w[42:41], p1_w[42:41], p2_w[42:37], 4'b0};

    // Units term: R2 = (q + 1) >> 1 with the units sign (edge 4).
    reg [41:0] units_r [4:7];
    wire [42:0] units_round_w;
    assign units_round_w = units_q_r[3] + 43'd1;
    always @(posedge clk_i) begin
        units_r[4] <= units_sign_r[3] ? (42'd0 - units_round_w[42:1]) : units_round_w[42:1];
        units_r[5] <= units_r[4];
        units_r[6] <= units_r[5];
        units_r[7] <= units_r[6];
    end
    wire unused_units_w;
    assign unused_units_w = units_round_w[0];

    // Edge 5: V = GF * M (95 bits).
    reg [94:0] v_r;
    always @(posedge clk_i) begin
        if (depth24_r[4]) begin
            v_r <= {gf_r, 24'b0} - {24'b0, gf_r};
        end else begin
            v_r <= {8'b0, gf_r, 16'b0} - {24'b0, gf_r};
        end
    end

    // Edge 6: q = floor(V * 2^(n+1)) low 43 bits, n+1 clamped to [-96, 44].
    reg [11:0] shift5_r;
    always @(posedge clk_i) begin
        shift5_r <= shift_r[4];
    end
    wire [11:0] right_w;
    assign right_w = 12'd0 - shift5_r;
    wire [94:0] v_right_w;
    assign v_right_w = v_r >> right_w[6:0];
    wire [51:0] unused_right_w;
    assign unused_right_w = v_right_w[94:43];
    reg [42:0] q_r;
    always @(posedge clk_i) begin
        if (!shift5_r[11]) begin
            q_r <= (shift5_r > 12'd43) ? 43'd0 : (v_r[42:0] << shift5_r[5:0]);
        end else if (right_w > 12'd95) begin
            q_r <= 43'd0;
        end else begin
            q_r <= v_right_w[42:0];
        end
    end

    // Edge 7: R1 = (q + 1) >> 1 with the factor sign; edge 8: sum.
    wire [42:0] slope_round_w;
    assign slope_round_w = q_r + 43'd1;
    reg [41:0] slope_r;
    reg [41:0] offset_r;
    always @(posedge clk_i) begin
        slope_r <= sign_r[6] ? (42'd0 - slope_round_w[42:1]) : slope_round_w[42:1];
        offset_r <= slope_r + units_r[7];
    end
    wire unused_slope_w;
    assign unused_slope_w = slope_round_w[0];
    assign offset_o = offset_r;
endmodule
