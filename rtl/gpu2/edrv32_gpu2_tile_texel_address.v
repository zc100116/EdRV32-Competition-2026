// File: edrv32_gpu2_tile_texel_address.v
// Spec: gpu-v2-spec 2.2, byte-exact 64-byte block texture layout.
// Description: Four already-wrapped taps to little-endian DDR byte addresses.
//              Two edges, II1; RGB8 uses four bytes, all mip padding is retained.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_texel_address (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Current mip base and axis taps, lane order (00,10,01,11).
    input wire valid_i,
    input wire [31:0] level_base_i,
    input wire [3:0] level_log_width_i,
    input wire [2:0] format_i,
    input wire [15:0] x0_i,
    input wire [15:0] x1_i,
    input wire [15:0] y0_i,
    input wire [15:0] y1_i,

    // tap0 low, tap3 high; each address identifies the texel's first byte.
    output wire valid_o,
    output wire [127:0] addresses_o
);
    wire four_bytes_w;
    wire one_byte_w;
    wire [3:0] block_width_w;
    wire [3:0] columns_power_w;
    wire [25:0] row0_w;
    wire [25:0] row1_w;
    assign four_bytes_w = format_i == 3'd0 || format_i == 3'd1;
    assign one_byte_w = format_i == 3'd3 || format_i == 3'd4;
    assign block_width_w = four_bytes_w ? 4'd2 : 4'd3;
    assign columns_power_w = level_log_width_i > block_width_w ?
        level_log_width_i - block_width_w : 4'b0;
    assign row0_w = one_byte_w ? {13'b0, y0_i[15:3]} : {12'b0, y0_i[15:2]};
    assign row1_w = one_byte_w ? {13'b0, y1_i[15:3]} : {12'b0, y1_i[15:2]};
    reg [25:0] s1_base_r;
    reg [25:0] s1_row0_r;
    reg [25:0] s1_row1_r;
    reg [13:0] s1_column0_r;
    reg [13:0] s1_column1_r;
    reg [5:0] s1_offset0_r;
    reg [5:0] s1_offset1_r;
    reg [5:0] s1_offset2_r;
    reg [5:0] s1_offset3_r;
    always @(posedge clk_i) begin
        s1_base_r <= level_base_i[31:6];
        s1_row0_r <= row0_w << columns_power_w;
        s1_row1_r <= row1_w << columns_power_w;
        s1_column0_r <= four_bytes_w ? x0_i[15:2] : {1'b0, x0_i[15:3]};
        s1_column1_r <= four_bytes_w ? x1_i[15:2] : {1'b0, x1_i[15:3]};
        s1_offset0_r <= four_bytes_w ? {y0_i[1:0], x0_i[1:0], 2'b0} :
            one_byte_w ? {y0_i[2:0], x0_i[2:0]} : {y0_i[1:0], x0_i[2:0], 1'b0};
        s1_offset1_r <= four_bytes_w ? {y0_i[1:0], x1_i[1:0], 2'b0} :
            one_byte_w ? {y0_i[2:0], x1_i[2:0]} : {y0_i[1:0], x1_i[2:0], 1'b0};
        s1_offset2_r <= four_bytes_w ? {y1_i[1:0], x0_i[1:0], 2'b0} :
            one_byte_w ? {y1_i[2:0], x0_i[2:0]} : {y1_i[1:0], x0_i[2:0], 1'b0};
        s1_offset3_r <= four_bytes_w ? {y1_i[1:0], x1_i[1:0], 2'b0} :
            one_byte_w ? {y1_i[2:0], x1_i[2:0]} : {y1_i[1:0], x1_i[2:0], 1'b0};
    end
    wire [25:0] block0_w;
    wire [25:0] block1_w;
    wire [25:0] block2_w;
    wire [25:0] block3_w;
    wire [25:0] line0_w;
    wire [25:0] line1_w;
    wire [25:0] line2_w;
    wire [25:0] line3_w;
    assign block0_w = s1_row0_r | {12'b0, s1_column0_r};
    assign block1_w = s1_row0_r | {12'b0, s1_column1_r};
    assign block2_w = s1_row1_r | {12'b0, s1_column0_r};
    assign block3_w = s1_row1_r | {12'b0, s1_column1_r};
    assign line0_w = s1_base_r + block0_w;
    assign line1_w = s1_base_r + block1_w;
    assign line2_w = s1_base_r + block2_w;
    assign line3_w = s1_base_r + block3_w;
    reg [31:0] address0_r;
    reg [31:0] address1_r;
    reg [31:0] address2_r;
    reg [31:0] address3_r;
    always @(posedge clk_i) begin
        address0_r <= {line0_w, s1_offset0_r};
        address1_r <= {line1_w, s1_offset1_r};
        address2_r <= {line2_w, s1_offset2_r};
        address3_r <= {line3_w, s1_offset3_r};
    end
    reg [1:0] valid_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) valid_r <= 2'b0;
        else valid_r <= {valid_r[0], valid_i};
    end
    assign valid_o = valid_r[1];
    assign addresses_o = {address3_r, address2_r, address1_r, address0_r};
    wire unused_w;
    assign unused_w = ^level_base_i[5:0];
endmodule
