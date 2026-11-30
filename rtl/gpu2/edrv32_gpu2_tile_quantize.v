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
        else valid_r <= {valid_r[1:0],valid_i};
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
        s1_cap_r <= !exponent_i[9];
    end
    // Product is already registered: no input/odd-lane adder -> priority path.
    function [2:0] high8;
        input [7:0] value_i;
        begin
            if (value_i[7]) high8 = 3'd7;
            else if (value_i[6]) high8 = 3'd6;
            else if (value_i[5]) high8 = 3'd5;
            else if (value_i[4]) high8 = 3'd4;
            else if (value_i[3]) high8 = 3'd3;
            else if (value_i[2]) high8 = 3'd2;
            else if (value_i[1]) high8 = 3'd1;
            else if (value_i[0]) high8 = 3'd0;
            else high8 = 3'd0;
        end
    endfunction
    wire [87:0] magnitude_w;
    wire [10:0] groups_w;
    wire [32:0] positions_w;
    reg [5:0] low_position_w;
    reg [6:0] high_position_w;
    wire [6:0] position_w;
    wire [4:0] result_bits_w;
    wire [10:0] threshold_w;
    assign magnitude_w = {2'b0,s1_product_r};
    genvar group;
    generate for (group = 0; group < 11; group = group+1) begin : g_position
        assign groups_w[group] = |magnitude_w[group*8 +: 8];
        assign positions_w[group*3 +: 3] = high8(magnitude_w[group*8 +: 8]);
    end endgenerate
    wire unused_group_w;
    assign unused_group_w = groups_w[0];
    always @(*) begin
        low_position_w = {3'd0,positions_w[2:0]};
        if (groups_w[7]) low_position_w = {3'd7,positions_w[23:21]};
        else if (groups_w[6]) low_position_w = {3'd6,positions_w[20:18]};
        else if (groups_w[5]) low_position_w = {3'd5,positions_w[17:15]};
        else if (groups_w[4]) low_position_w = {3'd4,positions_w[14:12]};
        else if (groups_w[3]) low_position_w = {3'd3,positions_w[11:9]};
        else if (groups_w[2]) low_position_w = {3'd2,positions_w[8:6]};
        else if (groups_w[1]) low_position_w = {3'd1,positions_w[5:3]};
        high_position_w = {4'd8,positions_w[26:24]};
        if (groups_w[10]) high_position_w = {4'd10,positions_w[32:30]};
        else if (groups_w[9]) high_position_w = {4'd9,positions_w[29:27]};
    end
    assign position_w = |groups_w[10:8] ? high_position_w : {1'b0,low_position_w};
    assign result_bits_w = s1_maximum_r == 25'd255 ? 5'd8 :
        s1_maximum_r == 25'd65535 ? 5'd16 : s1_maximum_r == 25'd4096 ? 5'd13 : 5'd24;
    assign threshold_w = {1'b0,s1_shift_r}+{6'b0,result_bits_w};
    wire [86:0] guard_w;
    reg [55:0] window_w;
    wire [39:0] shift16_w;
    wire [31:0] shift8_w;
    wire [27:0] shift4_w;
    wire [25:0] shift2_w;
    wire [24:0] shift1_w;
    wire [24:0] shifted_w;
    assign guard_w = {s1_product_r,1'b0};
    always @(*) begin
        window_w = guard_w[55:0];
        case (s1_shift_r[6:5])
            2'd0: window_w = guard_w[55:0];
            2'd1: window_w = {1'b0,guard_w[86:32]};
            2'd2: window_w = {33'b0,guard_w[86:64]};
            2'd3: window_w = 56'b0;
            default: begin end
        endcase
    end
    assign shift16_w = s1_shift_r[4] ? window_w[55:16] : window_w[39:0];
    assign shift8_w = s1_shift_r[3] ? shift16_w[39:8] : shift16_w[31:0];
    assign shift4_w = s1_shift_r[2] ? shift8_w[31:4] : shift8_w[27:0];
    assign shift2_w = s1_shift_r[1] ? shift4_w[27:2] : shift4_w[25:0];
    assign shift1_w = s1_shift_r[0] ? shift2_w[25:1] : shift2_w[24:0];
    assign shifted_w = |s1_shift_r[9:7] ? 25'b0 : shift1_w;
    reg [23:0] s2_integer_r;
    reg s2_round_r;
    reg [23:0] s2_maximum_r;
    reg s2_zero_r;
    reg s2_cap_r;
    always @(posedge clk_i) begin
        case (s1_maximum_r)
            25'd255: s2_integer_r <= {16'b0,shifted_w[8:1]};
            25'd65535: s2_integer_r <= {8'b0,shifted_w[16:1]};
            25'd4096: s2_integer_r <= {11'b0,shifted_w[13:1]};
            default: s2_integer_r <= shifted_w[24:1];
        endcase
        s2_round_r <= shifted_w[0];
        s2_maximum_r <= s1_maximum_r[23:0];
        s2_zero_r <= s1_zero_r;
        s2_cap_r <= s1_cap_r || threshold_w <= {4'b0,position_w};
    end
    wire [24:0] rounded_w;
    assign rounded_w = {1'b0,s2_integer_r}+{24'b0,s2_round_r};
    reg [23:0] code_r;
    always @(posedge clk_i) begin
        if (s2_zero_r) code_r <= 24'b0;
        else if (s2_cap_r || rounded_w > {1'b0,s2_maximum_r}) code_r <= s2_maximum_r[23:0];
        else code_r <= rounded_w[23:0];
    end
    assign valid_o = valid_r[2];
    assign code_o = code_r;
endmodule
