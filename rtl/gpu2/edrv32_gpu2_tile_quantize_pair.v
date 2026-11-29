// File: edrv32_gpu2_tile_quantize_pair.v
// Spec: gpu-v2-spec 2.6.10 and 2.9, PRIMARY/fog quantization and biased-offset depth.
// Description: Ten narrow-format pipes and two exact depth pipes accept one pair per edge.
//              Separate token pipelines permit native destination writes at actual completion.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_quantize_pair (
    input wire clk_i,
    input wire rst_n_i,
    input wire valid_i,
    input wire [6:0] token_i,
    input wire [123:0] depth_value_i,
    input wire [9:0] depth_exponent_i,
    input wire [123:0] red_value_i,
    input wire [9:0] red_exponent_i,
    input wire [123:0] green_value_i,
    input wire [9:0] green_exponent_i,
    input wire [123:0] blue_value_i,
    input wire [9:0] blue_exponent_i,
    input wire [123:0] alpha_value_i,
    input wire [9:0] alpha_exponent_i,
    input wire [123:0] fog_value_i,
    input wire [9:0] fog_exponent_i,
    input wire fog_enabled_i,
    input wire depth24_i,
    input wire [2:0] packet_mode_i,
    input wire [111:0] packet_a_i,
    input wire [23:0] packet_b_i,
    output wire primary_valid_o,
    output wire [6:0] primary_token_o,
    output wire [63:0] primary_o,
    output wire [25:0] fog_o,
    output wire depth_valid_o,
    output wire [6:0] depth_token_o,
    output wire [47:0] depth_o,
    input wire gpu_stop_i
);
    reg [2:0] primary_valid_r;
    reg [6:0] tokens_r [0:5];
    wire [1:0] depth_valid_w;
    wire [9:0] unused_valid_w;
    wire [23:0] code_w [0:9];
    integer stage;
    assign primary_valid_o = primary_valid_r[2];
    assign primary_token_o = tokens_r[2];
    assign depth_valid_o = depth_valid_w[0];
    assign depth_token_o = tokens_r[5];
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) primary_valid_r <= 3'b0;
        else if (gpu_stop_i) primary_valid_r <= 3'b0;
        else primary_valid_r <= {primary_valid_r[1:0],valid_i};
    end
    always @(posedge clk_i) begin
        tokens_r[0] <= token_i;
        for (stage = 1; stage < 6; stage = stage+1) tokens_r[stage] <= tokens_r[stage-1];
    end
    genvar lane;
    genvar component;
    generate
        for (lane = 0; lane < 2; lane = lane+1) begin : g_lane
            wire [31:0] primary_w;
            wire [12:0] fog_w;
            assign primary_w = {code_w[lane*5+3][7:0],code_w[lane*5+2][7:0],
                code_w[lane*5+1][7:0],code_w[lane*5][7:0]};
            assign fog_w = fog_enabled_i ? code_w[lane*5+4][12:0] : 13'b0;
            assign primary_o[lane*32 +: 32] = primary_w;
            assign fog_o[lane*13 +: 13] = fog_w;
            edrv32_gpu2_tile_depth u_depth (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .valid_i(valid_i),
                .mantissa_i(depth_value_i[lane*62 +: 62]),
                .exponent_i(depth_exponent_i),
                .depth24_i(depth24_i),
                .packet_mode_i(packet_mode_i),
                .packet_a_i(packet_a_i),
                .packet_b_i(packet_b_i),
                .valid_o(depth_valid_w[lane]),
                .code_o(depth_o[lane*24 +: 24]),
                .gpu_stop_i(gpu_stop_i)
            );
            for (component = 0; component < 5; component = component+1) begin : g_component
                wire [61:0] value_w;
                wire [9:0] exponent_w;
                if (component == 0) begin : g_red
                    assign value_w = red_value_i[lane*62 +: 62];
                    assign exponent_w = red_exponent_i;
                end else if (component == 1) begin : g_green
                    assign value_w = green_value_i[lane*62 +: 62];
                    assign exponent_w = green_exponent_i;
                end else if (component == 2) begin : g_blue
                    assign value_w = blue_value_i[lane*62 +: 62];
                    assign exponent_w = blue_exponent_i;
                end else if (component == 3) begin : g_alpha
                    assign value_w = alpha_value_i[lane*62 +: 62];
                    assign exponent_w = alpha_exponent_i;
                end else if (component == 4) begin : g_fog
                    assign value_w = fog_value_i[lane*62 +: 62];
                    assign exponent_w = fog_exponent_i;
                end
                edrv32_gpu2_tile_quantize u_quantize (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .valid_i(1'b1),
                    .mantissa_i(value_w),
                    .exponent_i(exponent_w),
                    .kind_i(component == 4 ? 2'd3 : 2'd0),
                    .valid_o(unused_valid_w[lane*5+component]),
                    .code_o(code_w[lane*5+component])
                );
                wire unused_w;
                if (component == 4) begin : g_unused_fog
                    assign unused_w = ^code_w[lane*5+component][23:13];
                end else begin : g_unused_color
                    assign unused_w = ^code_w[lane*5+component][23:8];
                end
            end
        end
    endgenerate
    wire unused_w;
    assign unused_w = ^unused_valid_w ^ depth_valid_w[1];
endmodule
