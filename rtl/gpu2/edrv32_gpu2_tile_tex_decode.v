// File: edrv32_gpu2_tile_tex_decode.v
// Spec: gpu-v2-spec 2.2 (texel layouts), 2.8 (base format expansion), 2.11 (R/B swap).
// Description: One packed little-endian texel to unpremultiplied RGBA8 (R in [7:0]);
//              low-bit channels expand by bit replication; base format A/L/LA/RGB/RGBA.
// Clock domain: none (combinational).
module edrv32_gpu2_tile_tex_decode (
    // Texel in the low bits; format 0 RGBA8888 .. 7 RGBA5551; swap = BGRA byte order.
    input wire [31:0] texel_i,
    input wire [2:0] format_i,
    input wire swap_i,
    input wire [2:0] base_format_i,

    output wire [31:0] rgba_o
);
    // R/B swap applies only to the 32-bit formats (2.11).
    wire [31:0] texel_w;
    assign texel_w = (swap_i && format_i[2:1] == 2'b00) ?
                     {texel_i[31:24], texel_i[7:0], texel_i[15:8], texel_i[23:16]} : texel_i;

    reg [31:0] decoded_w;
    always @(*) begin
        decoded_w = texel_w;
        case (format_i)
            3'd0: decoded_w = texel_w;
            3'd1: decoded_w = {8'hff, texel_w[23:0]};
            3'd2: decoded_w = {texel_w[7:0], {3{texel_w[15:8]}}};
            3'd3: decoded_w = {8'hff, {3{texel_w[7:0]}}};
            3'd4: decoded_w = {texel_w[7:0], 24'b0};
            3'd5: decoded_w = {8'hff, texel_w[4:0], texel_w[4:2], texel_w[10:5], texel_w[10:9],
                               texel_w[15:11], texel_w[15:13]};
            3'd6: decoded_w = {{2{texel_w[3:0]}}, {2{texel_w[7:4]}}, {2{texel_w[11:8]}},
                               {2{texel_w[15:12]}}};
            3'd7: decoded_w = {{8{texel_w[0]}}, texel_w[5:1], texel_w[5:3], texel_w[10:6],
                               texel_w[10:8], texel_w[15:11], texel_w[15:13]};
            default: decoded_w = texel_w;
        endcase
    end

    // ES 1.1.12 table 3.14: A (0,0,0,A), L (L,L,L,1), LA (L,L,L,A), RGB (R,G,B,1).
    reg [31:0] expanded_w;
    always @(*) begin
        expanded_w = decoded_w;
        case (base_format_i)
            3'd0: expanded_w = {decoded_w[31:24], 24'b0};
            3'd1: expanded_w = {8'hff, {3{decoded_w[7:0]}}};
            3'd2: expanded_w = {decoded_w[31:24], {3{decoded_w[7:0]}}};
            3'd3: expanded_w = {8'hff, decoded_w[23:0]};
            default: expanded_w = decoded_w;
        endcase
    end
    assign rgba_o = expanded_w;
endmodule
