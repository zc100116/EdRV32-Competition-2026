// File: edrv32_gpu2_tile_product18.v
// Spec: gpu-v2-spec 2.6.9, exact P18 products before rounding.
// Description: One signed-native APM multiplies the unsigned low 17 bits of Y.
//              The explicit high-bit term restores the full unsigned 18x18 product.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_product18 (
    // Clock; arithmetic advances every cycle.
    input wire clk_i,

    // Unsigned factors.
    input wire [17:0] a_i,
    input wire [17:0] b_i,

    // Full product, four sampling edges from the factors.
    output wire [35:0] product_o
);
    wire [47:0] unused_product_w;
    wire [47:0] unused_cascade_w;
    edrv32_apm_gpu2_head u_low (
        .clk_i(clk_i),
        .enable_i(1'b1),
        .x_i({7'b0, a_i}),
        .y_i({1'b0, b_i[16:0]}),
        .unused_cpi_i(48'b0),
        .cpo_o(unused_cascade_w),
        .p_o(unused_product_w)
    );
    // Three APM boundaries require three matching high-term boundaries.
    reg [17:0] high0_r;
    reg [17:0] high1_r;
    reg [17:0] high2_r;
    reg [35:0] product_r;
    always @(posedge clk_i) begin
        high0_r <= b_i[17] ? a_i : 18'b0;
        high1_r <= high0_r;
        high2_r <= high1_r;
        product_r <= unused_product_w[35:0] + {1'b0, high2_r, 17'b0};
    end
    assign product_o = product_r;
endmodule
