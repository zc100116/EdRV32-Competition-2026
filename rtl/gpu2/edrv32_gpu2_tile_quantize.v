// File: edrv32_gpu2_tile_quantize.v
// Spec: gpu-v2-spec 2.6.10 and 2.9, sole UNORM/depth rounding and Q12 fog.
// Description: signed62 T/e to UNORM8, D16, D24, or fog 0..4096, three edges, II1.
//              Constant scales use one shift/subtract; rounding precedes output clamp.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_quantize (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // kind 0=PRIMARY UNORM8, 1=D16, 2=D24, 3=Q12 fog.
    input wire valid_i,
    input wire [61:0] mantissa_i,
    input wire [9:0] exponent_i,
    input wire [1:0] kind_i,

    // Integer code; narrow formats occupy low bits.
    output wire valid_o,
    output wire [23:0] code_o
);
    reg [85:0] scaled_w;
    reg [24:0] maximum_w;
    always @(*) begin
        scaled_w = {16'b0, mantissa_i, 8'b0};
        maximum_w = 25'd255;
        case (kind_i)
            2'd0: begin
                scaled_w = {16'b0, mantissa_i, 8'b0};
                maximum_w = 25'd255;
            end
            2'd1: begin
                scaled_w = {8'b0, mantissa_i, 16'b0};
                maximum_w = 25'd65535;
            end
            2'd2: begin
                scaled_w = {mantissa_i, 24'b0};
                maximum_w = 25'd16777215;
            end
            2'd3: begin
                scaled_w = {12'b0, mantissa_i, 12'b0};
                maximum_w = 25'd4096;
            end
            default: begin end
        endcase
    end
    wire [85:0] product_w;
    assign product_w = scaled_w - (kind_i == 2'd3 ? 86'b0 : {24'b0, mantissa_i});
    reg [2:0] valid_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) valid_r <= 3'b0;
        else valid_r <= {valid_r[1:0], valid_i};
    end
    reg [85:0] s1_product_r;
    reg [9:0] s1_shift_r;
    reg [24:0] s1_maximum_r;
    reg s1_zero_r;
    reg s1_cap_r;
    always @(posedge clk_i) begin
        s1_product_r <= product_w;
        s1_shift_r <= -exponent_i;
        s1_maximum_r <= maximum_w;
        s1_zero_r <= mantissa_i[61] || mantissa_i == 62'b0;
        s1_cap_r <= !exponent_i[9] && mantissa_i != 62'b0;
    end
    wire [86:0] guard_w;
    wire [86:0] shift1_w;
    wire [86:0] shift4_w;
    wire [86:0] shift16_w;
    wire [86:0] shift64_w;
    wire [86:0] shifted_w;
    assign guard_w = {s1_product_r, 1'b0};
    assign shift1_w = s1_shift_r[1] ?
        (s1_shift_r[0] ? {3'b0, guard_w[86:3]} : {2'b0, guard_w[86:2]}) :
        (s1_shift_r[0] ? {1'b0, guard_w[86:1]} : guard_w);
    assign shift4_w = s1_shift_r[3] ?
        (s1_shift_r[2] ? {12'b0, shift1_w[86:12]} : {8'b0, shift1_w[86:8]}) :
        (s1_shift_r[2] ? {4'b0, shift1_w[86:4]} : shift1_w);
    assign shift16_w = s1_shift_r[5] ?
        (s1_shift_r[4] ? {48'b0, shift4_w[86:48]} : {32'b0, shift4_w[86:32]}) :
        (s1_shift_r[4] ? {16'b0, shift4_w[86:16]} : shift4_w);
    assign shift64_w = s1_shift_r[6] ? {64'b0, shift16_w[86:64]} : shift16_w;
    assign shifted_w = |s1_shift_r[9:7] ? 87'b0 : shift64_w;
    // Fold bits above the selected format into overflow before capture. Constant
    // PRIMARY/fog instances then carry only 8/13 integer bits through stage two.
    wire narrow8_w;
    wire fog_w;
    wire wide24_w;
    wire [24:0] integer_w;
    wire [14:0] overflow_terms_w;
    assign narrow8_w = s1_maximum_r == 25'd255;
    assign fog_w = s1_maximum_r == 25'd4096;
    assign wide24_w = s1_maximum_r == 25'd16777215;
    assign integer_w[7:0] = shifted_w[8:1];
    assign integer_w[12:8] = narrow8_w ? 5'b0 : shifted_w[13:9];
    assign integer_w[15:13] = narrow8_w || fog_w ? 3'b0 : shifted_w[16:14];
    assign integer_w[23:16] = wide24_w ? shifted_w[24:17] : 8'b0;
    assign integer_w[24] = 1'b0;
    assign overflow_terms_w[0] = narrow8_w && |shifted_w[13:9];
    assign overflow_terms_w[1] = (narrow8_w || fog_w) && |shifted_w[16:14];
    assign overflow_terms_w[2] = !wide24_w && |shifted_w[20:17];
    assign overflow_terms_w[3] = !wide24_w && |shifted_w[24:21];
    assign overflow_terms_w[14] = |shifted_w[86:85];
    genvar group;
    generate
        for (group = 0; group < 10; group = group+1) begin : g_overflow
            assign overflow_terms_w[group+4] = |shifted_w[25+group*6 +: 6];
        end
    endgenerate
    reg [24:0] s2_integer_r;
    reg s2_round_r;
    reg s2_overflow_r;
    reg [24:0] s2_maximum_r;
    reg s2_zero_r;
    reg s2_cap_r;
    always @(posedge clk_i) begin
        s2_integer_r <= integer_w;
        s2_round_r <= shifted_w[0];
        s2_overflow_r <= |overflow_terms_w;
        s2_maximum_r <= s1_maximum_r;
        s2_zero_r <= s1_zero_r;
        s2_cap_r <= s1_cap_r;
    end
    wire [25:0] rounded_w;
    assign rounded_w = {1'b0, s2_integer_r} + {25'b0, s2_round_r};
    reg [23:0] code_r;
    always @(posedge clk_i) begin
        if (s2_zero_r) code_r <= 24'b0;
        else if (s2_cap_r || s2_overflow_r || rounded_w > {1'b0, s2_maximum_r})
            code_r <= s2_maximum_r[23:0];
        else code_r <= rounded_w[23:0];
    end
    assign valid_o = valid_r[2];
    assign code_o = code_r;
endmodule
