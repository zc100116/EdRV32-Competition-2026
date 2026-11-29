// File: edrv32_gpu2_tile_cache_index.v
// Spec: gpu-v2-spec 2.8, 64/128/192 KiB cache, 64-byte lines and four ways.
// Description: DDR address is the only identity; set/tag divide by 256/512/768 sets.
//              192 KiB uses exact unsigned18 divide by three through one native APM.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_cache_index #(
    parameter CACHE_KIB = 64
) (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Any byte within a texture line.
    input wire valid_i,
    input wire [31:0] address_i,

    // Zero-extended set and tag; latency 1 for 64/128, 4 for 192 KiB.
    output wire valid_o,
    output wire [9:0] set_o,
    output wire [17:0] tag_o
);
    generate
        if (CACHE_KIB == 64) begin : g_64
            reg valid_r;
            reg [9:0] set_r;
            reg [17:0] tag_r;
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) valid_r <= 1'b0;
                else valid_r <= valid_i;
            end
            always @(posedge clk_i) begin
                set_r <= {2'b0, address_i[13:6]};
                tag_r <= address_i[31:14];
            end
            assign valid_o = valid_r;
            assign set_o = set_r;
            assign tag_o = tag_r;
        end else if (CACHE_KIB == 128) begin : g_128
            reg valid_r;
            reg [9:0] set_r;
            reg [17:0] tag_r;
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) valid_r <= 1'b0;
                else valid_r <= valid_i;
            end
            always @(posedge clk_i) begin
                set_r <= {1'b0, address_i[14:6]};
                tag_r <= {1'b0, address_i[31:15]};
            end
            assign valid_o = valid_r;
            assign set_o = set_r;
            assign tag_o = tag_r;
        end else if (CACHE_KIB == 192) begin : g_192
            // For 0<=x<2^18, floor(x*ceil(2^19/3)/2^19)=floor(x/3).
            // The reciprocal error is <1/6, below the next integer even at remainder two.
            wire [35:0] product_w;
            edrv32_gpu2_tile_product18 u_divide (
                .clk_i(clk_i),
                .a_i(address_i[31:14]),
                .b_i(18'd174763),
                .product_o(product_w)
            );
            reg [9:0] lower_r [0:3];
            integer stage;
            always @(posedge clk_i) begin
                lower_r[0] <= address_i[15:6];
                for (stage = 1; stage < 4; stage = stage+1)
                    lower_r[stage] <= lower_r[stage-1];
            end
            wire [9:0] delayed_w;
            wire [1:0] three_q_w;
            wire [1:0] remainder_w;
            assign delayed_w = lower_r[3];
            assign three_q_w = product_w[20:19] + {product_w[19], 1'b0};
            assign remainder_w = delayed_w[9:8] - three_q_w;
            assign set_o = {remainder_w, delayed_w[7:0]};
            assign tag_o = {1'b0, product_w[35:19]};
            reg [3:0] valid_r;
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) valid_r <= 4'b0;
                else valid_r <= {valid_r[2:0], valid_i};
            end
            assign valid_o = valid_r[3];
            wire unused_product_w;
            assign unused_product_w = ^product_w[18:0];
        end
    endgenerate
    wire unused_w;
    assign unused_w = ^address_i[5:0];
endmodule
