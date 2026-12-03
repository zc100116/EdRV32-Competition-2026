// File: edrv32_gpu2_tile_norm48.v
// Spec: gpu-v2-spec 2.6 (N48: round half away from zero to a 48-bit signed mantissa,
//       carry renormalizes once), model tools/gpu/model/v2/setup.py normal().
// Description: Sign/magnitude input up to 81 bits with exponent; output magnitude 0 or in
//              [2^46, 2^47) with exponent; zero gives exponent 0. Free-running, two edges.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_norm48 (
    // Clock.
    input wire clk_i,

    // Value (-1)^sign * magnitude * 2^exp.
    input wire sign_i,
    input wire [80:0] mag_i,
    input wire [11:0] exp_i,

    // Normalized value.
    output wire sign_o,
    output wire [46:0] mag_o,
    output wire [11:0] exp_o
);
    // Edge 1: most significant one (tree), L = index+1.
    wire nonzero_w;
    wire [6:0] index_w;
    edrv32_gpu2_tile_msb u_msb (
        .value_i({47'b0, mag_i}),
        .nonzero_o(nonzero_w),
        .index_o(index_w)
    );
    // Both exponent candidates are formed here (A2: the rounding carry of edge 2 only selects
    // between registers and never feeds a second carry chain). Zero: exponent 0, sign +.
    reg s1_sign_r;
    reg [80:0] s1_mag_r;
    reg [6:0] s1_index_r;
    reg [11:0] s1_exp0_r;
    reg [11:0] s1_exp1_r;
    always @(posedge clk_i) begin
        s1_sign_r <= sign_i && nonzero_w;
        s1_mag_r <= mag_i;
        s1_index_r <= index_w;
        s1_exp0_r <= nonzero_w ? exp_i + {5'b0, index_w} - 12'd46 : 12'd0;
        s1_exp1_r <= exp_i + {5'b0, index_w} - 12'd45;
    end

    // Edge 2: t = floor(m*2^(48-L)) has its leading one at bit 47; R = (t+1)>>1; a carry to
    // 2^47 (all window bits from 33 up set) means R(m*2^(46-L)) = 2^46 (model normal()
    // second pass), and then the low 47 bits of the sum are zero.
    wire [80:0] window_w;
    assign window_w = s1_mag_r << (7'd80 - s1_index_r);
    wire [47:0] rounded_w;
    assign rounded_w = {1'b0, window_w[80:34]} + {47'b0, window_w[33]};
    wire carry_w;
    assign carry_w = &window_w[80:33];
    wire [33:0] unused_window_w;
    assign unused_window_w = {window_w[32:0], rounded_w[47]};
    reg sign_r;
    reg [46:0] mag_r;
    reg [11:0] exp_r;
    always @(posedge clk_i) begin
        sign_r <= s1_sign_r;
        mag_r <= {rounded_w[46] | carry_w, rounded_w[45:0]};
        exp_r <= carry_w ? s1_exp1_r : s1_exp0_r;
    end
    assign sign_o = sign_r;
    assign mag_o = mag_r;
    assign exp_o = exp_r;
endmodule
