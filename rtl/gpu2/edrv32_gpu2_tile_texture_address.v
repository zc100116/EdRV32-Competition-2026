// File: edrv32_gpu2_tile_texture_address.v
// Spec: gpu-v2-spec 2.8, normalized UV to current-level texture tap requests.
// Description: Two exact Q8 axes and a 64-byte-block address stage, six edges, II1.
//              A cycle-addressed RAM aligns variable mip bases without 128 delay FFs.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_texture_address #(
    parameter MAX_TEXTURE_SIZE = 256
) (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // One sample and the selected mip's base/dimensions.
    input wire valid_i,
    input wire [28:0] u_i,
    input wire [28:0] v_i,
    input wire [31:0] level_base_i,
    input wire [3:0] level_log_width_i,
    input wire [3:0] level_log_height_i,
    input wire [2:0] format_i,
    input wire clamp_s_i,
    input wire clamp_t_i,
    input wire linear_i,

    // Four texel byte addresses, linear weights and decoding identity.
    output wire valid_o,
    output wire [127:0] addresses_o,
    output wire [7:0] fraction_s_o,
    output wire [7:0] fraction_t_o,
    output wire [2:0] format_o,
    output wire linear_o
);
    localparam COORDINATE_BITS = $clog2(MAX_TEXTURE_SIZE);
    wire axis_valid_w;
    wire unused_axis_valid_w;
    wire [15:0] x0_w;
    wire [15:0] x1_w;
    wire [15:0] y0_w;
    wire [15:0] y1_w;
    wire [7:0] fraction_s_w;
    wire [7:0] fraction_t_w;
    edrv32_gpu2_tile_texel_axis u_s (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .valid_i(valid_i),
        .coordinate_i(u_i),
        .log_size_i(level_log_width_i),
        .clamp_i(clamp_s_i),
        .linear_i(linear_i),
        .valid_o(axis_valid_w),
        .tap0_o(x0_w),
        .tap1_o(x1_w),
        .fraction_o(fraction_s_w)
    );
    edrv32_gpu2_tile_texel_axis u_t (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .valid_i(valid_i),
        .coordinate_i(v_i),
        .log_size_i(level_log_height_i),
        .clamp_i(clamp_t_i),
        .linear_i(linear_i),
        .valid_o(unused_axis_valid_w),
        .tap0_o(y0_w),
        .tap1_o(y1_w),
        .fraction_o(fraction_t_w)
    );
    reg [3:0] position_r;
    wire [3:0] read_position_w;
    assign read_position_w = position_r - 4'd3;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) position_r <= 4'b0;
        else position_r <= position_r + 4'd1;
    end
    wire [31:0] delayed_base_w;
    edrv32_ram_gpu2_tile_16x32 u_base_delay (
        .clk_i(clk_i),
        .wr_en_i(1'b1),
        .wr_addr_i(position_r),
        .wr_data_i(level_base_i),
        .rd_en_i(1'b1),
        .rd_addr_i(read_position_w),
        .rd_data_o(delayed_base_w)
    );
    reg [7:0] metadata_r [0:3];
    integer stage;
    always @(posedge clk_i) begin
        metadata_r[0] <= {linear_i, format_i, level_log_width_i};
        for (stage = 1; stage < 4; stage = stage+1) metadata_r[stage] <= metadata_r[stage-1];
    end
    wire [7:0] metadata_w;
    assign metadata_w = metadata_r[3];
    edrv32_gpu2_tile_texel_address u_addresses (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .valid_i(axis_valid_w),
        .level_base_i(delayed_base_w),
        .level_log_width_i(metadata_w[3:0]),
        .format_i(metadata_w[6:4]),
        .x0_i({{(16-COORDINATE_BITS){1'b0}},x0_w[COORDINATE_BITS-1:0]}),
        .x1_i({{(16-COORDINATE_BITS){1'b0}},x1_w[COORDINATE_BITS-1:0]}),
        .y0_i({{(16-COORDINATE_BITS){1'b0}},y0_w[COORDINATE_BITS-1:0]}),
        .y1_i({{(16-COORDINATE_BITS){1'b0}},y1_w[COORDINATE_BITS-1:0]}),
        .valid_o(valid_o),
        .addresses_o(addresses_o)
    );
    reg [15:0] fractions_r [0:1];
    reg [3:0] format_r [0:1];
    always @(posedge clk_i) begin
        fractions_r[0] <= {fraction_t_w, fraction_s_w};
        fractions_r[1] <= fractions_r[0];
        format_r[0] <= metadata_w[7:4];
        format_r[1] <= format_r[0];
    end
    assign fraction_s_o = fractions_r[1][7:0];
    assign fraction_t_o = fractions_r[1][15:8];
    assign format_o = format_r[1][2:0];
    assign linear_o = format_r[1][3];
    wire unused_w;
    assign unused_w = ^x0_w[15:COORDINATE_BITS] ^ ^x1_w[15:COORDINATE_BITS] ^
        ^y0_w[15:COORDINATE_BITS] ^ ^y1_w[15:COORDINATE_BITS];
endmodule
