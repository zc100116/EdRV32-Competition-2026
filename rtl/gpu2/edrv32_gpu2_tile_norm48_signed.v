// File: edrv32_gpu2_tile_norm48_signed.v
// Spec: gpu-v2-spec 2.6 (N48), model tools/gpu/model/v2/setup.py normal().
// Description: Signed coefficient with a frame sign; half-away rounding to 47 magnitude
//              bits and one carry renormalization. Free-running, two edges, II1.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_norm48_signed (
    // Clock.
    input wire clk_i,

    // Value (-1)^frame_sign * signed(coeff) * 2^exp.
    input wire frame_sign_i,
    input wire signed [80:0] coeff_i,
    input wire [11:0] exp_i,

    // Normalized value; zero has sign 0 and exponent 0.
    output wire sign_o,
    output wire [46:0] mag_o,
    output wire [11:0] exp_o
);
    function [2:0] high_bit8;
        input [7:0] value_i;
        begin
            casez (value_i)
                8'b1???????: high_bit8 = 3'd7;
                8'b01??????: high_bit8 = 3'd6;
                8'b001?????: high_bit8 = 3'd5;
                8'b0001????: high_bit8 = 3'd4;
                8'b00001???: high_bit8 = 3'd3;
                8'b000001??: high_bit8 = 3'd2;
                8'b0000001?: high_bit8 = 3'd1;
                default: high_bit8 = 3'd0;
            endcase
        end
    endfunction
    function [2:0] low_bit8;
        input [7:0] value_i;
        begin
            casez (value_i)
                8'b???????1: low_bit8 = 3'd0;
                8'b??????10: low_bit8 = 3'd1;
                8'b?????100: low_bit8 = 3'd2;
                8'b????1000: low_bit8 = 3'd3;
                8'b???10000: low_bit8 = 3'd4;
                8'b??100000: low_bit8 = 3'd5;
                8'b?1000000: low_bit8 = 3'd6;
                default: low_bit8 = 3'd7;
            endcase
        end
    endfunction

    // N1: U is abs(C)-1 for negative C; no wide absolute-value addition.
    // Two parallel banks of ten byte encoders, each selected as explicit groups of five.
    wire [80:0] unsigned_w;
    assign unsigned_w = coeff_i ^ {81{coeff_i[80]}};
    wire [29:0] byte_high_w;
    wire [29:0] byte_low_w;
    wire [9:0] high_valid_w;
    wire [9:0] low_valid_w;
    genvar b;
    generate
        for (b = 0; b < 10; b = b + 1) begin : g_byte
            assign byte_high_w[b*3 +: 3] = high_bit8(unsigned_w[b*8 +: 8]);
            assign byte_low_w[b*3 +: 3] = low_bit8(coeff_i[b*8 +: 8]);
            assign high_valid_w[b] = |unsigned_w[b*8 +: 8];
            assign low_valid_w[b] = |coeff_i[b*8 +: 8];
        end
    endgenerate
    reg [6:0] high0_w;
    always @(*) begin
        high0_w = 7'd0;
        casez (high_valid_w[4:0])
            5'b1????: high0_w = {4'd4, byte_high_w[14:12]};
            5'b01???: high0_w = {4'd3, byte_high_w[11:9]};
            5'b001??: high0_w = {4'd2, byte_high_w[8:6]};
            5'b0001?: high0_w = {4'd1, byte_high_w[5:3]};
            5'b00001: high0_w = {4'd0, byte_high_w[2:0]};
            default: high0_w = 7'd0;
        endcase
    end
    reg [6:0] high1_w;
    always @(*) begin
        high1_w = 7'd0;
        casez (high_valid_w[9:5])
            5'b1????: high1_w = {4'd9, byte_high_w[29:27]};
            5'b01???: high1_w = {4'd8, byte_high_w[26:24]};
            5'b001??: high1_w = {4'd7, byte_high_w[23:21]};
            5'b0001?: high1_w = {4'd6, byte_high_w[20:18]};
            5'b00001: high1_w = {4'd5, byte_high_w[17:15]};
            default: high1_w = 7'd0;
        endcase
    end
    reg [6:0] low0_w;
    always @(*) begin
        low0_w = 7'd0;
        casez (low_valid_w[4:0])
            5'b????1: low0_w = {4'd0, byte_low_w[2:0]};
            5'b???10: low0_w = {4'd1, byte_low_w[5:3]};
            5'b??100: low0_w = {4'd2, byte_low_w[8:6]};
            5'b?1000: low0_w = {4'd3, byte_low_w[11:9]};
            5'b10000: low0_w = {4'd4, byte_low_w[14:12]};
            default: low0_w = 7'd0;
        endcase
    end
    reg [6:0] low1_w;
    always @(*) begin
        low1_w = 7'd0;
        casez (low_valid_w[9:5])
            5'b????1: low1_w = {4'd5, byte_low_w[17:15]};
            5'b???10: low1_w = {4'd6, byte_low_w[20:18]};
            5'b??100: low1_w = {4'd7, byte_low_w[23:21]};
            5'b?1000: low1_w = {4'd8, byte_low_w[26:24]};
            5'b10000: low1_w = {4'd9, byte_low_w[29:27]};
            default: low1_w = 7'd0;
        endcase
    end

    wire [6:0] high_w;
    wire [6:0] ell_w;
    wire [6:0] zeros_w;
    wire [6:0] length_w;
    wire [6:0] span_distance_w;
    assign high_w = (|high_valid_w[9:5]) ? high1_w : high0_w;
    assign ell_w = unsigned_w[80] ? 7'd81 :
        ((|high_valid_w) ? high_w + 7'd1 : 7'd0);
    assign zeros_w = (|low_valid_w[4:0]) ? low0_w :
        ((|low_valid_w[9:5]) ? low1_w : (coeff_i[80] ? 7'd80 : 7'd81));
    // Only negative powers of two need the missing leading bit restored; -1 has L=1.
    assign length_w = ell_w + {6'd0, coeff_i[80] && ell_w == zeros_w};
    assign span_distance_w = ell_w - zeros_w;
    reg signed [80:0] s1_coeff_r;
    reg [11:0] s1_exp_r;
    reg [6:0] s1_length_r;
    reg s1_sign_r;
    reg s1_span_r;
    always @(posedge clk_i) begin
        s1_coeff_r <= coeff_i;
        s1_exp_r <= exp_i;
        s1_length_r <= length_w;
        s1_sign_r <= frame_sign_i ^ coeff_i[80];
        s1_span_r <= span_distance_w <= 7'd48;
    end

    // N2: one window and one 47-bit round adder. For negatives, span distinguishes an
    // exact half from its adjacent values without a dynamic dropped-bit mask.
    wire [80:0] window_w;
    wire [46:0] base_w;
    wire carry_w;
    wire [46:0] rounded_w;
    wire round_overflow_w;
    assign window_w = s1_coeff_r << (7'd81 - s1_length_r);
    assign base_w = window_w[80:34] ^ {47{s1_coeff_r[80]}};
    assign carry_w = s1_coeff_r[80] ? (!window_w[33] || s1_span_r) : window_w[33];
    assign rounded_w = base_w + {46'd0, carry_w};
    assign round_overflow_w = (&base_w) && carry_w;
    wire [32:0] unused_window_w;
    assign unused_window_w = window_w[32:0];
    reg sign_r;
    reg [46:0] mag_r;
    reg [11:0] exp_r;
    always @(posedge clk_i) begin
        sign_r <= s1_sign_r && s1_length_r != 7'd0;
        if (s1_length_r == 7'd0) begin
            mag_r <= 47'd0;
            exp_r <= 12'd0;
        end else if (round_overflow_w) begin
            mag_r <= 47'h400000000000;
            exp_r <= s1_exp_r + {5'd0, s1_length_r} - 12'd46;
        end else begin
            mag_r <= rounded_w;
            exp_r <= s1_exp_r + {5'd0, s1_length_r} - 12'd47;
        end
    end
    assign sign_o = sign_r;
    assign mag_o = mag_r;
    assign exp_o = exp_r;
endmodule
