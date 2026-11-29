// File: edrv32_gpu2_tile_decode.v
// Spec: gpu-v2-spec 2.2 and 2.8, internal texel decode and base-format expansion.
// Description: Packed little-endian texel to unpremultiplied RGBA8.
//              Low-bit channels expand by bit replication before filtering.
// Clock domain: combinational, used in clk_gpu.
module edrv32_gpu2_tile_decode (
    // One addressed texel, aligned into the low bits by the cache read datapath.
    input wire [31:0] texel_i,
    input wire [2:0] format_i,
    input wire [2:0] base_format_i,

    // Format-expanded tap.
    output wire [31:0] rgba_o
);
    reg [31:0] decoded_w;
    always @(*) begin
        decoded_w = texel_i;
        case (format_i)
            3'd0: decoded_w = texel_i;
            3'd1: decoded_w = {8'hff, texel_i[23:0]};
            3'd2: decoded_w = {texel_i[7:0], {3{texel_i[15:8]}}};
            3'd3: decoded_w = {8'hff, {3{texel_i[7:0]}}};
            3'd4: decoded_w = {texel_i[7:0], 24'b0};
            3'd5: decoded_w = {8'hff, texel_i[4:0], texel_i[4:2],
                texel_i[10:5], texel_i[10:9], texel_i[15:11], texel_i[15:13]};
            3'd6: decoded_w = {{2{texel_i[3:0]}}, {2{texel_i[7:4]}},
                {2{texel_i[11:8]}}, {2{texel_i[15:12]}}};
            3'd7: decoded_w = {{8{texel_i[0]}}, texel_i[5:1], texel_i[5:3],
                texel_i[10:6], texel_i[10:8], texel_i[15:11], texel_i[15:13]};
            default: decoded_w = texel_i;
        endcase
    end
    reg [31:0] expanded_w;
    always @(*) begin
        expanded_w = decoded_w;
        case (base_format_i)
            3'd0: expanded_w = {decoded_w[31:24], 24'b0};
            3'd1: expanded_w = {8'hff, {3{decoded_w[7:0]}}};
            3'd2: expanded_w = {decoded_w[31:24], {3{decoded_w[7:0]}}};
            3'd3: expanded_w = {8'hff, decoded_w[23:0]};
            3'd4: expanded_w = decoded_w;
            default: expanded_w = decoded_w;
        endcase
    end
    assign rgba_o = expanded_w;
endmodule
