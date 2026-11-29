// File: edrv32_gpu2_tile_texel_axis.v
// Spec: gpu-v2-spec 2.6.9, 2.8, unsaturated Q8 coordinates and tap addressing.
// Description: Exact P18-to-Q8 rounding followed by repeat or per-tap edge clamp.
//              Large coordinates retain their modulo bits; four edges, II1.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_texel_axis (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Canonical P18 coordinate, current-level POT size and filtering controls.
    input wire valid_i,
    input wire [28:0] coordinate_i,
    input wire [3:0] log_size_i,
    input wire clamp_i,
    input wire linear_i,

    // Nearest duplicates tap zero and sets fraction zero; linear preserves Q8 fraction.
    output wire valid_o,
    output wire [15:0] tap0_o,
    output wire [15:0] tap1_o,
    output wire [7:0] fraction_o
);
    wire [15:0] mask_w;
    assign mask_w[15] = 1'b0;
    genvar bit_index;
    generate
        for (bit_index = 0; bit_index < 15; bit_index = bit_index+1) begin : g_mask
            localparam [3:0] POSITION = bit_index;
            assign mask_w[bit_index] = log_size_i > POSITION;
        end
    endgenerate
    wire [4:0] bias_w;
    assign bias_w = {1'b0, log_size_i} + 5'd8;
    reg [17:0] s1_magnitude_r;
    reg [10:0] s1_exponent_r;
    reg s1_sign_r;
    reg s1_clamp_r;
    reg s1_linear_r;
    reg [15:0] s1_mask_r;
    always @(posedge clk_i) begin
        s1_magnitude_r <= coordinate_i[17:0];
        s1_exponent_r <= {coordinate_i[28], coordinate_i[28:19]} + {6'b0, bias_w};
        s1_sign_r <= coordinate_i[18];
        s1_clamp_r <= clamp_i;
        s1_linear_r <= linear_i;
        s1_mask_r <= mask_w;
    end
    wire [10:0] right_amount_w;
    wire [18:0] right_guard_w;
    wire [18:0] right_shifted_w;
    wire [18:0] right_rounded_w;
    wire [23:0] left_low_w;
    wire overflow_w;
    assign right_amount_w = -s1_exponent_r;
    assign right_guard_w = {s1_magnitude_r, 1'b0};
    assign right_shifted_w = right_guard_w >> right_amount_w;
    assign right_rounded_w = {1'b0, right_shifted_w[18:1]} + {18'b0, right_shifted_w[0]};
    // Only low24 bits are needed for any descriptor's <=15 integer coordinate bits.
    // For an N18 nonzero magnitude, left shift >=7 has bits above bit23.
    assign left_low_w = s1_exponent_r >= 11'd24 ? 24'b0 :
        {6'b0, s1_magnitude_r} << s1_exponent_r[4:0];
    assign overflow_w = !s1_exponent_r[10] && s1_exponent_r > 11'd6 &&
        s1_magnitude_r != 18'b0;
    reg [23:0] s2_magnitude_r;
    reg s2_overflow_r;
    reg s2_sign_r;
    reg s2_clamp_r;
    reg s2_linear_r;
    reg [15:0] s2_mask_r;
    always @(posedge clk_i) begin
        s2_magnitude_r <= s1_exponent_r[10] ? {5'b0, right_rounded_w} : left_low_w;
        s2_overflow_r <= overflow_w;
        s2_sign_r <= s1_sign_r;
        s2_clamp_r <= s1_clamp_r;
        s2_linear_r <= s1_linear_r;
        s2_mask_r <= s1_mask_r;
    end
    wire [23:0] addend_w;
    wire [23:0] coordinate_w;
    assign addend_w = (s2_linear_r ? 24'hffff80 : 24'b0) | {23'b0, s2_sign_r};
    assign coordinate_w = (s2_magnitude_r ^ {24{s2_sign_r}}) + addend_w;
    reg [23:0] s3_coordinate_r;
    reg s3_negative_r;
    reg s3_overflow_r;
    reg s3_clamp_r;
    reg s3_linear_r;
    reg [15:0] s3_mask_r;
    always @(posedge clk_i) begin
        s3_coordinate_r <= coordinate_w;
        s3_negative_r <= s2_sign_r ||
            (s2_linear_r && !s2_overflow_r && s2_magnitude_r < 24'd128);
        s3_overflow_r <= s2_overflow_r;
        s3_clamp_r <= s2_clamp_r;
        s3_linear_r <= s2_linear_r;
        s3_mask_r <= s2_mask_r;
    end
    wire [15:0] integer_w;
    wire [15:0] next_w;
    assign integer_w = s3_coordinate_r[23:8];
    assign next_w = integer_w + 16'd1;
    reg [15:0] tap0_r;
    reg [15:0] tap1_r;
    reg [7:0] fraction_r;
    always @(posedge clk_i) begin
        fraction_r <= s3_linear_r ? s3_coordinate_r[7:0] : 8'b0;
        if (!s3_clamp_r) begin
            tap0_r <= integer_w & s3_mask_r;
            tap1_r <= (s3_linear_r ? next_w : integer_w) & s3_mask_r;
        end else if (s3_negative_r) begin
            tap0_r <= 16'b0;
            tap1_r <= 16'b0;
        end else if (s3_overflow_r || integer_w >= s3_mask_r) begin
            tap0_r <= s3_mask_r;
            tap1_r <= s3_mask_r;
        end else begin
            tap0_r <= integer_w;
            tap1_r <= s3_linear_r ? next_w : integer_w;
        end
    end
    reg [3:0] valid_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) valid_r <= 4'b0;
        else valid_r <= {valid_r[2:0], valid_i};
    end
    assign valid_o = valid_r[3];
    assign tap0_o = tap0_r;
    assign tap1_o = tap1_r;
    assign fraction_o = fraction_r;
endmodule
