// File: edrv32_gpu2_geom_native.v
// Spec: gpu-v2-spec 2.4; G fixed-ready native arithmetic, approved area reduction.
// Description: Four lanes and independent DP tree; no completion queues.
// Clock domain: clk_gpu. Same 12/16-edge returns; the general FP32 wrapper retains backpressure.
module edrv32_gpu2_geom_native (
    input wire clk_i,
    input wire rst_n_i,

    input wire req_valid_i,
    output wire req_ready_o,
    input wire [1:0] req_op_i,
    input wire [127:0] req_a_i,
    input wire [127:0] req_b_i,
    input wire [127:0] req_c_i,

    output wire vec_valid_o,
    output reg [127:0] vec_data_o,
    output wire dp_valid_o,
    output reg [31:0] dp_data_o
);
    reg [11:0] vec_valid_r;
    reg [15:0] dp_valid_r;
    wire [127:0] products_w;
    wire [127:0] stage11_w;
    assign req_ready_o = 1'b1;
    assign vec_valid_o = vec_valid_r[11];
    assign dp_valid_o = dp_valid_r[15];
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            vec_valid_r <= 12'b0;
            dp_valid_r <= 16'b0;
        end else begin
            vec_valid_r <= {vec_valid_r[10:0], req_valid_i && !req_op_i[1]};
            dp_valid_r <= {dp_valid_r[14:0], req_valid_i && req_op_i[1]};
        end
    end
    genvar lane;
    generate
        for (lane = 0; lane < 4; lane = lane + 1) begin : g_lane
            wire [31:0] a_w;
            wire [31:0] b_w;
            wire [31:0] product_w;
            wire [31:0] fused_w;
            reg [31:0] stage11_r;
            // DP3 ignores lane3 even when its input bits encode NaN/Inf.
            assign a_w = lane == 3 && req_op_i == 2'd2
                ? 32'b0 : req_a_i[lane*32 +: 32];
            assign b_w = lane == 3 && req_op_i == 2'd2
                ? 32'b0 : req_b_i[lane*32 +: 32];
            edrv32_gpu2_fp32_scalar u_scalar (
                .clk_i(clk_i),
                .mul_i(req_op_i != 2'd1),
                .a_i(a_w),
                .b_i(b_w),
                .c_i(req_c_i[lane*32 +: 32]),
                .product_o(product_w),
                .result_o(fused_w)
            );
            always @(posedge clk_i) begin
                stage11_r <= fused_w;
            end
            assign products_w[lane*32 +: 32] = product_w;
            assign stage11_w[lane*32 +: 32] = stage11_r;
        end
    endgenerate
    wire [31:0] s10_pair01_w;
    wire [31:0] s10_pair23_w;
    wire [31:0] unused_pair01_rounded_w;
    wire [31:0] unused_pair23_rounded_w;
    wire [31:0] dp_rounded_w;
    wire [31:0] unused_dp_registered_w;
    // Three independent FP32 adders; no sharing with the following vec4 FMA.
    edrv32_gpu2_fp32_add u_pair01 (
        .clk_i(clk_i),
        .a_i(products_w[31:0]),
        .b_i(products_w[63:32]),
        .rounded_o(unused_pair01_rounded_w),
        .result_o(s10_pair01_w)
    );
    edrv32_gpu2_fp32_add u_pair23 (
        .clk_i(clk_i),
        .a_i(products_w[95:64]),
        .b_i(products_w[127:96]),
        .rounded_o(unused_pair23_rounded_w),
        .result_o(s10_pair23_w)
    );
    edrv32_gpu2_fp32_add u_dp (
        .clk_i(clk_i),
        .a_i(s10_pair01_w),
        .b_i(s10_pair23_w),
        .rounded_o(dp_rounded_w),
        .result_o(unused_dp_registered_w)
    );
    // Capture at the original queue-write/head-forwarding boundary.
    // Every G consumer is ready, so the head FF can directly capture the result.
    always @(posedge clk_i) begin
        vec_data_o <= stage11_w;
        dp_data_o <= dp_rounded_w;
    end
endmodule
