// File: edrv32_gpu2_tile_normalize.v
// Spec: gpu-v2-spec 2.6.9, N18 applied directly to signed62 T/e.
// Description: Absolute value, byte-selected 26-bit window, fine shift and rounding.
//              Four clocks, II1; zero is canonical and halfway rounds away from zero.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_normalize (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Plane evaluation T/e, without an intervening FP32 conversion.
    input wire valid_i,
    input wire [61:0] mantissa_i,
    input wire [9:0] exponent_i,

    // e[28:19], sign[18], magnitude[17:0]; zero is 29'b0.
    output wire valid_o,
    output wire [28:0] normal_o
);
    reg [3:0] valid_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) valid_r <= 4'b0;
        else valid_r <= {valid_r[2:0], valid_i};
    end
    reg [61:0] magnitude_r;
    reg sign_r;
    reg [9:0] base_exponent_r;
    always @(posedge clk_i) begin
        magnitude_r <= mantissa_i[61] ? -mantissa_i : mantissa_i;
        sign_r <= mantissa_i[61];
        base_exponent_r <= exponent_i - 10'd17;
    end
    wire [63:0] padded_w;
    wire [7:0] group_valid_w;
    wire [23:0] group_position_w;
    assign padded_w = {2'b0, magnitude_r};
    genvar group;
    generate
        for (group = 0; group < 8; group = group+1) begin : g_group
            wire [7:0] bits_w;
            reg [2:0] position_w;
            assign bits_w = padded_w[group*8 +: 8];
            assign group_valid_w[group] = |bits_w;
            assign group_position_w[group*3 +: 3] = position_w;
            always @(*) begin
                position_w = 3'd0;
                casez (bits_w)
                    8'b1???????: position_w = 3'd7;
                    8'b01??????: position_w = 3'd6;
                    8'b001?????: position_w = 3'd5;
                    8'b0001????: position_w = 3'd4;
                    8'b00001???: position_w = 3'd3;
                    8'b000001??: position_w = 3'd2;
                    8'b0000001?: position_w = 3'd1;
                    default: begin end
                endcase
            end
        end
    endgenerate
    reg [2:0] group_w;
    always @(*) begin
        group_w = 3'd0;
        casez (group_valid_w)
            8'b1???????: group_w = 3'd7;
            8'b01??????: group_w = 3'd6;
            8'b001?????: group_w = 3'd5;
            8'b0001????: group_w = 3'd4;
            8'b00001???: group_w = 3'd3;
            8'b000001??: group_w = 3'd2;
            8'b0000001?: group_w = 3'd1;
            default: begin end
        endcase
    end
    reg [25:0] window_w;
    reg [2:0] fine_w;
    always @(*) begin
        window_w = {magnitude_r[7:0], 18'b0};
        fine_w = group_position_w[2:0];
        case (group_w)
            3'd0: begin
                window_w = {magnitude_r[7:0], 18'b0};
                fine_w = group_position_w[2:0];
            end
            3'd1: begin
                window_w = {magnitude_r[15:0], 10'b0};
                fine_w = group_position_w[5:3];
            end
            3'd2: begin
                window_w = {magnitude_r[23:0], 2'b0};
                fine_w = group_position_w[8:6];
            end
            3'd3: begin
                window_w = magnitude_r[31:6];
                fine_w = group_position_w[11:9];
            end
            3'd4: begin
                window_w = magnitude_r[39:14];
                fine_w = group_position_w[14:12];
            end
            3'd5: begin
                window_w = magnitude_r[47:22];
                fine_w = group_position_w[17:15];
            end
            3'd6: begin
                window_w = magnitude_r[55:30];
                fine_w = group_position_w[20:18];
            end
            3'd7: begin
                window_w = {2'b0, magnitude_r[61:38]};
                fine_w = group_position_w[23:21];
            end
            default: begin end
        endcase
    end
    reg [25:0] s2_window_r;
    reg [2:0] s2_fine_r;
    reg [9:0] s2_exponent_r;
    reg s2_sign_r;
    reg s2_zero_r;
    always @(posedge clk_i) begin
        s2_window_r <= window_w;
        s2_fine_r <= fine_w;
        s2_exponent_r <= base_exponent_r + {4'b0, group_w, fine_w};
        s2_sign_r <= sign_r;
        s2_zero_r <= magnitude_r == 62'b0;
    end
    wire [25:0] shifted_w;
    assign shifted_w = s2_window_r >> s2_fine_r;
    reg [18:0] s3_guard_r;
    reg [9:0] s3_exponent_r;
    reg s3_sign_r;
    reg s3_zero_r;
    always @(posedge clk_i) begin
        s3_guard_r <= shifted_w[18:0];
        s3_exponent_r <= s2_exponent_r;
        s3_sign_r <= s2_sign_r;
        s3_zero_r <= s2_zero_r;
    end
    wire [18:0] rounded_w;
    wire [17:0] rounded_mantissa_w;
    wire [9:0] rounded_exponent_w;
    assign rounded_w = {1'b0, s3_guard_r[18:1]} + {18'b0, s3_guard_r[0]};
    assign rounded_mantissa_w = rounded_w[18] ? 18'd131072 : rounded_w[17:0];
    assign rounded_exponent_w = s3_exponent_r + {9'b0, rounded_w[18]};
    reg [28:0] normal_r;
    always @(posedge clk_i) begin
        normal_r <= s3_zero_r ? 29'b0 :
            {rounded_exponent_w, s3_sign_r, rounded_mantissa_w};
    end
    assign normal_o = normal_r;
    assign valid_o = valid_r[3];
    wire unused_w;
    assign unused_w = ^shifted_w[25:19];
endmodule
