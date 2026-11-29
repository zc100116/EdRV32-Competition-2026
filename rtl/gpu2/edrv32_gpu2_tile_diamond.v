// File: edrv32_gpu2_tile_diamond.v
// Spec: gpu-v2-spec 2.7 and appendix A, width-one aliased line coverage.
// Description: Integer separating axes of the model's open u/v diamond slabs.
//              The (-epsilon,+epsilon^2) perturbation sets ties and excludes B's diamond.
// Clock domain: combinational clk_gpu datapath; edge values come from the integer DDA.
module edrv32_gpu2_tile_diamond (
    // Tile-relative endpoint A and exact Q4 segment delta.
    input wire signed [17:0] a_x_i,
    input wire signed [17:0] a_y_i,
    input wire signed [17:0] delta_x_i,
    input wire signed [17:0] delta_y_i,

    // Even-aligned 2x1 pixel pair and its two exact signed edge values.
    input wire [5:0] pixel_x_i,
    input wire [5:0] pixel_y_i,
    input wire [73:0] edge_i,
    output wire [1:0] covered_o
);
    wire signed [18:0] b_x_w;
    wire signed [18:0] b_y_w;
    wire signed [19:0] a_u_w;
    wire signed [19:0] a_v_w;
    wire signed [19:0] b_u_w;
    wire signed [19:0] b_v_w;
    wire signed [19:0] min_u_w;
    wire signed [19:0] max_u_w;
    wire signed [19:0] min_v_w;
    wire signed [19:0] max_v_w;
    wire [18:0] abs_x_w;
    wire [18:0] abs_y_w;
    wire [18:0] major_w;
    wire signed [36:0] radius_w;
    wire signed [36:0] negative_radius_w;
    wire positive_tie_w;
    wire negative_tie_w;
    assign b_x_w = {a_x_i[17],a_x_i} + {delta_x_i[17],delta_x_i};
    assign b_y_w = {a_y_i[17],a_y_i} + {delta_y_i[17],delta_y_i};
    assign a_u_w = {{2{a_x_i[17]}},a_x_i} + {{2{a_y_i[17]}},a_y_i};
    assign a_v_w = {{2{a_x_i[17]}},a_x_i} - {{2{a_y_i[17]}},a_y_i};
    assign b_u_w = {b_x_w[18],b_x_w} + {b_y_w[18],b_y_w};
    assign b_v_w = {b_x_w[18],b_x_w} - {b_y_w[18],b_y_w};
    assign min_u_w = a_u_w < b_u_w ? a_u_w : b_u_w;
    assign max_u_w = a_u_w > b_u_w ? a_u_w : b_u_w;
    assign min_v_w = a_v_w < b_v_w ? a_v_w : b_v_w;
    assign max_v_w = a_v_w > b_v_w ? a_v_w : b_v_w;
    assign abs_x_w = delta_x_i[17] ? -{delta_x_i[17],delta_x_i} : {1'b0,delta_x_i};
    assign abs_y_w = delta_y_i[17] ? -{delta_y_i[17],delta_y_i} : {1'b0,delta_y_i};
    assign major_w = abs_x_w > abs_y_w ? abs_x_w : abs_y_w;
    assign radius_w = {15'b0,major_w,3'b0};
    assign negative_radius_w = -radius_w;
    // E(center+epsilon,center-epsilon^2) has tail (-dy,-dx).
    assign positive_tie_w = delta_y_i > 18'sd0 ||
        (delta_y_i == 18'sd0 && delta_x_i > 18'sd0);
    assign negative_tie_w = delta_y_i < 18'sd0 ||
        (delta_y_i == 18'sd0 && delta_x_i < 18'sd0);
    genvar lane;
    generate
        for (lane = 0; lane < 2; lane = lane+1) begin : g_lane
            localparam signed [19:0] OFFSET = lane*16;
            wire signed [19:0] px_w;
            wire signed [19:0] py_w;
            wire signed [19:0] center_u_w;
            wire signed [19:0] center_v_w;
            wire signed [19:0] low_u_w;
            wire signed [19:0] high_u_w;
            wire signed [19:0] low_v_w;
            wire signed [19:0] high_v_w;
            wire signed [36:0] edge_w;
            wire ranges_w;
            wire end_inside_w;
            wire line_low_w;
            wire line_high_w;
            assign px_w = {10'b0,pixel_x_i,4'b1000} + OFFSET;
            assign py_w = {10'b0,pixel_y_i,4'b1000};
            assign center_u_w = px_w + py_w;
            assign center_v_w = px_w - py_w;
            assign low_u_w = center_u_w - 20'sd8;
            assign high_u_w = center_u_w + 20'sd8;
            assign low_v_w = center_v_w - 20'sd8;
            assign high_v_w = center_v_w + 20'sd8;
            assign edge_w = edge_i[lane*37 +: 37];
            // Both transformed bounds have +epsilon: low is strict, high inclusive.
            assign ranges_w = min_u_w <= high_u_w && max_u_w > low_u_w &&
                min_v_w <= high_v_w && max_v_w > low_v_w;
            assign end_inside_w = b_u_w > low_u_w && b_u_w <= high_u_w &&
                b_v_w > low_v_w && b_v_w <= high_v_w;
            assign line_low_w = edge_w > negative_radius_w ||
                (edge_w == negative_radius_w && negative_tie_w);
            assign line_high_w = edge_w < radius_w ||
                (edge_w == radius_w && positive_tie_w);
            assign covered_o[lane] = ranges_w && !end_inside_w && line_low_w && line_high_w;
        end
    endgenerate
endmodule
