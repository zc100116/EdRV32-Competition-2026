// File: edrv32_gpu2_tile_mip.v
// Spec: gpu-v2-spec 2.8, MIN/MAG threshold and mip-nearest midpoint rule.
// Description: Select one or two mip levels from unclamped signed Q8 lambda.
//              Exact half levels choose the lower mip; disabled mip uses level zero.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_mip (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // One texture unit's LOD and immutable state.
    input wire valid_i,
    input wire [19:0] lambda_i,
    input wire [2:0] min_filter_i,
    input wire mag_filter_i,
    input wire [3:0] last_level_i,

    // Sampling plan; blend's second level equals first at the last mip.
    output wire valid_o,
    output wire linear_o,
    output wire blend_o,
    output wire [3:0] level0_o,
    output wire [3:0] level1_o,
    output wire [7:0] fraction_o
);
    wire [19:0] threshold_w;
    wire magnify_w;
    wire [11:0] maximum_w;
    reg [11:0] clamped_w;
    wire [12:0] nearest_w;
    reg linear_w;
    reg blend_w;
    reg [3:0] level0_w;
    reg [3:0] level1_w;
    reg [7:0] fraction_w;
    assign threshold_w = mag_filter_i &&
        (min_filter_i == 3'd2 || min_filter_i == 3'd4) ? 20'd128 : 20'b0;
    assign magnify_w = $signed(lambda_i) <= $signed(threshold_w);
    assign maximum_w = {last_level_i, 8'b0};
    assign nearest_w = {1'b0, clamped_w} + 13'd127;
    always @(*) begin
        clamped_w = lambda_i[11:0];
        if (lambda_i[19]) clamped_w = 12'b0;
        else if (lambda_i > {8'b0, maximum_w}) clamped_w = maximum_w;
    end
    always @(*) begin
        linear_w = min_filter_i[0];
        blend_w = 1'b0;
        level0_w = 4'b0;
        level1_w = 4'b0;
        fraction_w = 8'b0;
        if (magnify_w) linear_w = mag_filter_i;
        else if (min_filter_i == 3'd2 || min_filter_i == 3'd3) begin
            level0_w = nearest_w[11:8];
            level1_w = nearest_w[11:8];
        end else if (min_filter_i == 3'd4 || min_filter_i == 3'd5) begin
            blend_w = 1'b1;
            level0_w = clamped_w[11:8];
            level1_w = clamped_w[11:8] == last_level_i ?
                last_level_i : clamped_w[11:8] + 4'd1;
            fraction_w = clamped_w[7:0];
        end
    end
    reg valid_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) valid_r <= 1'b0;
        else valid_r <= valid_i;
    end
    reg linear_r;
    reg blend_r;
    reg [3:0] level0_r;
    reg [3:0] level1_r;
    reg [7:0] fraction_r;
    always @(posedge clk_i) begin
        linear_r <= linear_w;
        blend_r <= blend_w;
        level0_r <= level0_w;
        level1_r <= level1_w;
        fraction_r <= fraction_w;
    end
    assign valid_o = valid_r;
    assign linear_o = linear_r;
    assign blend_o = blend_r;
    assign level0_o = level0_r;
    assign level1_o = level1_r;
    assign fraction_o = fraction_r;
    wire unused_w;
    assign unused_w = nearest_w[12] ^ ^nearest_w[7:0];
endmodule
