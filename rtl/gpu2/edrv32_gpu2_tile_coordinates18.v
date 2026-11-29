// File: edrv32_gpu2_tile_coordinates18.v
// Spec: gpu-v2-spec 2.6.9, N18(S*inverse(Q)), N18(T*inverse(Q)).
// Description: Two full unsigned P18 products use two native APMs in parallel.
//              Seven sampling edges, II1, no intermediate host FP32 conversion.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_coordinates18 (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // P18 S,T and reciprocal Q from the same sample and texture unit.
    input wire valid_i,
    input wire [28:0] s_i,
    input wire [28:0] t_i,
    input wire [28:0] inverse_i,

    // P18 normalized U,V; helpers take the same path as covered pixels.
    output wire valid_o,
    output wire [28:0] u_o,
    output wire [28:0] v_o
);
    reg [6:0] valid_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) valid_r <= 7'b0;
        else valid_r <= {valid_r[5:0], valid_i};
    end
    wire [57:0] coordinate_w;
    wire [57:0] result_w;
    assign coordinate_w = {t_i, s_i};
    assign u_o = result_w[28:0];
    assign v_o = result_w[57:29];
    assign valid_o = valid_r[6];
    genvar axis;
    generate
        for (axis = 0; axis < 2; axis = axis+1) begin : g_axis
            wire [28:0] value_w;
            wire [35:0] product_w;
            wire [10:0] metadata_w;
            reg [10:0] metadata_r [0:3];
            integer stage;
            assign value_w = coordinate_w[axis*29 +: 29];
            assign metadata_w = {value_w[18] ^ inverse_i[18],
                value_w[28:19] + inverse_i[28:19]};
            always @(posedge clk_i) begin
                metadata_r[0] <= metadata_w;
                for (stage = 1; stage < 4; stage = stage+1)
                    metadata_r[stage] <= metadata_r[stage-1];
            end
            edrv32_gpu2_tile_product18 u_product (
                .clk_i(clk_i),
                .a_i(value_w[17:0]),
                .b_i(inverse_i[17:0]),
                .product_o(product_w)
            );
            wire [10:0] delayed_w;
            assign delayed_w = metadata_r[3];
            edrv32_gpu_perspective_normal #(
                .WIDTH(36)
            ) u_normal (
                .clk_i(clk_i),
                .en_i(1'b1),
                .magnitude_i(product_w),
                .sign_i(delayed_w[10]),
                .exponent_i(delayed_w[9:0]),
                .normal_o(result_w[axis*29 +: 29])
            );
        end
    endgenerate
endmodule
