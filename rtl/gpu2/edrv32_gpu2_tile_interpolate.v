// File: edrv32_gpu2_tile_interpolate.v
// Spec: gpu-v2-spec 2.6.7 and 2.6.10, integer signed62 pixel relocation.
// Description: Twelve independent source planes follow the raster quad-pair order.
//              Row/current accumulators retain exact sums; lane one adds one gx.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_interpolate (
    input wire clk_i,
    input wire load_valid_i,
    input wire [3:0] load_attribute_i,
    input wire [61:0] load_start_i,
    input wire [47:0] load_gx_i,
    input wire [47:0] load_gy_i,
    input wire [9:0] load_exponent_i,
    input wire advance_i,
    input wire [5:0] pair_x_i,
    input wire [5:0] pair_y_i,
    output wire [123:0] depth_value_o,
    output wire [9:0] depth_exponent_o,
    output wire [123:0] texture0_s_value_o,
    output wire [9:0] texture0_s_exponent_o,
    output wire [123:0] texture0_t_value_o,
    output wire [9:0] texture0_t_exponent_o,
    output wire [123:0] texture0_q_value_o,
    output wire [9:0] texture0_q_exponent_o,
    output wire [123:0] texture1_s_value_o,
    output wire [9:0] texture1_s_exponent_o,
    output wire [123:0] texture1_t_value_o,
    output wire [9:0] texture1_t_exponent_o,
    output wire [123:0] texture1_q_value_o,
    output wire [9:0] texture1_q_exponent_o,
    output wire [123:0] red_value_o,
    output wire [9:0] red_exponent_o,
    output wire [123:0] green_value_o,
    output wire [9:0] green_exponent_o,
    output wire [123:0] blue_value_o,
    output wire [9:0] blue_exponent_o,
    output wire [123:0] alpha_value_o,
    output wire [9:0] alpha_exponent_o,
    output wire [123:0] fog_value_o,
    output wire [9:0] fog_exponent_o
);
    genvar attribute;
    generate
        for (attribute = 0; attribute < 12; attribute = attribute+1) begin : g_attribute
            localparam [3:0] WORD = attribute == 0 ? 4'd2 :
                attribute+3;
            reg [61:0] current_r;
            reg [61:0] row_r;
            reg [47:0] gx_r;
            reg [47:0] gy_r;
            reg [49:0] next_top_r;
            reg [9:0] exponent_r;
            wire row_end_w;
            wire [61:0] advance_a_w;
            wire [61:0] advance_b_w;
            wire [61:0] advanced_w;
            wire [61:0] lane1_w;
            wire [123:0] values_w;
            assign row_end_w = pair_y_i[0] && pair_x_i == 6'd62;
            assign advance_a_w = row_end_w ? row_r : current_r;
            assign advance_b_w = !pair_y_i[0] ? {{14{gy_r[47]}},gy_r} :
                row_end_w ? {{13{gy_r[47]}},gy_r,1'b0} :
                {{12{next_top_r[49]}},next_top_r};
            assign advanced_w = advance_a_w + advance_b_w;
            assign lane1_w = current_r + {{14{gx_r[47]}},gx_r};
            assign values_w = {lane1_w,current_r};
            always @(posedge clk_i) begin
                if (load_valid_i && load_attribute_i == WORD) begin
                    current_r <= load_start_i;
                    row_r <= load_start_i;
                    gx_r <= load_gx_i;
                    gy_r <= load_gy_i;
                    exponent_r <= load_exponent_i;
                    next_top_r <= {load_gx_i[47],load_gx_i,1'b0} -
                        {{2{load_gy_i[47]}},load_gy_i};
                end else if (advance_i) begin
                    current_r <= advanced_w;
                    if (row_end_w) row_r <= advanced_w;
                end
            end
            if (attribute == 0) begin : g_depth
                assign depth_value_o = values_w;
                assign depth_exponent_o = exponent_r;
            end else if (attribute == 1) begin : g_texture0_s
                assign texture0_s_value_o = values_w;
                assign texture0_s_exponent_o = exponent_r;
            end else if (attribute == 2) begin : g_texture0_t
                assign texture0_t_value_o = values_w;
                assign texture0_t_exponent_o = exponent_r;
            end else if (attribute == 3) begin : g_texture0_q
                assign texture0_q_value_o = values_w;
                assign texture0_q_exponent_o = exponent_r;
            end else if (attribute == 4) begin : g_texture1_s
                assign texture1_s_value_o = values_w;
                assign texture1_s_exponent_o = exponent_r;
            end else if (attribute == 5) begin : g_texture1_t
                assign texture1_t_value_o = values_w;
                assign texture1_t_exponent_o = exponent_r;
            end else if (attribute == 6) begin : g_texture1_q
                assign texture1_q_value_o = values_w;
                assign texture1_q_exponent_o = exponent_r;
            end else if (attribute == 7) begin : g_red
                assign red_value_o = values_w;
                assign red_exponent_o = exponent_r;
            end else if (attribute == 8) begin : g_green
                assign green_value_o = values_w;
                assign green_exponent_o = exponent_r;
            end else if (attribute == 9) begin : g_blue
                assign blue_value_o = values_w;
                assign blue_exponent_o = exponent_r;
            end else if (attribute == 10) begin : g_alpha
                assign alpha_value_o = values_w;
                assign alpha_exponent_o = exponent_r;
            end else if (attribute == 11) begin : g_fog
                assign fog_value_o = values_w;
                assign fog_exponent_o = exponent_r;
            end
        end
    endgenerate
    wire unused_w;
    assign unused_w = pair_x_i[0] ^ ^pair_y_i[5:1];
endmodule
