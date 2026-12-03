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
    // Edge 1: parallel byte encoders and a highest-nonzero-byte selector.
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
    wire [29:0] byte_high_w;
    wire [9:0] byte_valid_w;
    genvar b;
    generate
        for (b = 0; b < 10; b = b + 1) begin : g_byte
            assign byte_high_w[b*3 +: 3] = high_bit8(mag_i[b*8 +: 8]);
            assign byte_valid_w[b] = |mag_i[b*8 +: 8];
        end
    endgenerate
    reg [6:0] high_w;
    wire [6:0] length_w;
    assign length_w = (mag_i[80] || |byte_valid_w) ? high_w + 7'd1 : 7'd0;
    always @(*) begin
        high_w = 7'd0;
        casez ({mag_i[80], byte_valid_w})
            11'b1??????????: high_w = 7'd80;
            11'b01?????????: high_w = {4'd9, byte_high_w[29:27]};
            11'b001????????: high_w = {4'd8, byte_high_w[26:24]};
            11'b0001???????: high_w = {4'd7, byte_high_w[23:21]};
            11'b00001??????: high_w = {4'd6, byte_high_w[20:18]};
            11'b000001?????: high_w = {4'd5, byte_high_w[17:15]};
            11'b0000001????: high_w = {4'd4, byte_high_w[14:12]};
            11'b00000001???: high_w = {4'd3, byte_high_w[11:9]};
            11'b000000001??: high_w = {4'd2, byte_high_w[8:6]};
            11'b0000000001?: high_w = {4'd1, byte_high_w[5:3]};
            default: high_w = {4'd0, byte_high_w[2:0]};
        endcase
    end
    reg s1_sign_r;
    reg [80:0] s1_mag_r;
    reg [11:0] s1_exp_r;
    reg [6:0] s1_length_r;
    always @(posedge clk_i) begin
        s1_sign_r <= sign_i;
        s1_mag_r <= mag_i;
        s1_exp_r <= exp_i;
        s1_length_r <= length_w;
    end

    // Edge 2: t = floor(m*2^(48-L)) has its leading one at bit 47; R = (t+1)>>1; a carry to
    // 2^47 means R(m*2^(46-L)) = 2^46 (model normal() second pass).
    wire [80:0] window_w;
    assign window_w = s1_mag_r << (7'd81 - s1_length_r);
    wire [46:0] rounded_w;
    assign rounded_w = window_w[80:34] + {46'b0, window_w[33]};
    // Renormalization carry is exactly all 47 retained bits and the round bit set.
    // Compute it in parallel with rounding so exponent selection does not wait on carry.
    wire round_overflow_w;
    assign round_overflow_w = &window_w[80:33];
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
            exp_r <= s1_exp_r + {5'b0, s1_length_r} - 12'd46;
        end else begin
            mag_r <= rounded_w;
            exp_r <= s1_exp_r + {5'b0, s1_length_r} - 12'd47;
        end
    end
    assign sign_o = sign_r;
    assign mag_o = mag_r;
    assign exp_o = exp_r;
endmodule
