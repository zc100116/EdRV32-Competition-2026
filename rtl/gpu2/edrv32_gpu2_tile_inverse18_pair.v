// File: edrv32_gpu2_tile_inverse18_pair.v
// Spec: gpu-v2-spec 2.6.9 and 7, two-lane perspective reciprocal throughput.
// Description: Two II1 Newton pipelines share one dual-read 1024x18 seed DRM.
//              Independent general signed Q per lane, fourteen sampling edges.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_inverse18_pair (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Simultaneous P18 denominators of one even-aligned 2x1 pair.
    input wire valid_i,
    input wire [28:0] normal0_i,
    input wire [28:0] normal1_i,

    // Simultaneous P18 reciprocals.
    output wire valid_o,
    output wire [28:0] inverse0_o,
    output wire [28:0] inverse1_o
);
    wire [17:0] seed0_w;
    wire [17:0] seed1_w;
    edrv32_rom_gpu2_tile_p18 u_seed (
        .clk_i(clk_i),
        .a_en_i(1'b1),
        .a_addr_i(normal0_i[16:7]),
        .a_data_o(seed0_w),
        .b_en_i(1'b1),
        .b_addr_i(normal1_i[16:7]),
        .b_data_o(seed1_w)
    );
    edrv32_gpu2_tile_inverse18 u_lane0 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .valid_i(valid_i),
        .normal_i(normal0_i),
        .seed_i(seed0_w),
        .valid_o(valid_o),
        .inverse_o(inverse0_o)
    );
    wire unused_valid_w;
    edrv32_gpu2_tile_inverse18 u_lane1 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .valid_i(valid_i),
        .normal_i(normal1_i),
        .seed_i(seed1_w),
        .valid_o(unused_valid_w),
        .inverse_o(inverse1_o)
    );
endmodule
