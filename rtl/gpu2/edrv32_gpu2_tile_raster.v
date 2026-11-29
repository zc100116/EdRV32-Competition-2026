// File: edrv32_gpu2_tile_raster.v
// Spec: gpu-v2-spec 2.6.7 and 2.7; unit-interfaces 4.3.
// Description: Exact triangle edge stepping over even-aligned 2x1 pairs.
//              Each 2x2 quad emits its top pair then bottom pair, for helper reuse.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_raster (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // v0.28: signed18 relative coordinates give signed37 edges and signed22 steps.
    input wire triangle_valid_i,
    output wire triangle_ready_o,
    input wire [36:0] edge0_i,
    input wire [36:0] edge1_i,
    input wire [36:0] edge2_i,
    input wire [21:0] step_x0_i,
    input wire [21:0] step_x1_i,
    input wire [21:0] step_x2_i,
    input wire [21:0] step_y0_i,
    input wire [21:0] step_y1_i,
    input wire [21:0] step_y2_i,
    input wire [2:0] top_left_i,
    input wire [4:0] tile_x_i,
    input wire [4:0] tile_y_i,
    input wire [11:0] target_w_i,
    input wire [11:0] target_h_i,
    input wire scissor_enable_i,
    input wire [11:0] scissor_x_i,
    input wire [11:0] scissor_y_i,
    input wire [11:0] scissor_w_i,
    input wire [11:0] scissor_h_i,

    // Every pair, including uncovered pairs; last marks completion of traversal.
    output wire pair_valid_o,
    input wire pair_ready_i,
    output wire [5:0] pair_x_o,
    output wire [5:0] pair_y_o,
    output wire [1:0] pair_covered_o,
    output wire pair_last_o,

    // Stop discards unaccepted work; this unit has no memory transactions.
    input wire gpu_stop_i
);
    reg active_r;
    reg pair_valid_r;
    reg [4:0] column_r;
    reg [5:0] row_r;
    reg [36:0] edge0_r;
    reg [36:0] edge1_r;
    reg [36:0] edge2_r;
    reg [36:0] row_edge0_r;
    reg [36:0] row_edge1_r;
    reg [36:0] row_edge2_r;
    reg [21:0] step_x0_r;
    reg [21:0] step_x1_r;
    reg [21:0] step_x2_r;
    reg [21:0] step_y0_r;
    reg [21:0] step_y1_r;
    reg [21:0] step_y2_r;
    reg [23:0] next_quad0_r;
    reg [23:0] next_quad1_r;
    reg [23:0] next_quad2_r;
    reg [2:0] top_left_r;
    reg [4:0] tile_x_r;
    reg [4:0] tile_y_r;
    reg [11:0] target_w_r;
    reg [11:0] target_h_r;
    reg scissor_enable_r;
    reg [11:0] scissor_x_r;
    reg [11:0] scissor_y_r;
    reg [12:0] scissor_end_x_r;
    reg [12:0] scissor_end_y_r;
    reg [5:0] pair_x_r;
    reg [5:0] pair_y_r;
    reg [1:0] pair_covered_r;
    reg pair_last_r;

    wire accept_w;
    wire advance_w;
    wire final_w;
    assign triangle_ready_o = !active_r && !pair_valid_r;
    assign accept_w = triangle_valid_i && triangle_ready_o && !gpu_stop_i;
    assign advance_w = active_r && (!pair_valid_r || pair_ready_i) && !gpu_stop_i;
    assign final_w = column_r == 5'd31 && row_r == 6'd63;

    // Three lane-one edge adders; lane zero uses the accumulated edge directly.
    wire [36:0] lane1_edge0_w;
    wire [36:0] lane1_edge1_w;
    wire [36:0] lane1_edge2_w;
    assign lane1_edge0_w = edge0_r + {{15{step_x0_r[21]}}, step_x0_r};
    assign lane1_edge1_w = edge1_r + {{15{step_x1_r[21]}}, step_x1_r};
    assign lane1_edge2_w = edge2_r + {{15{step_x2_r[21]}}, step_x2_r};
    wire lane0_inside_w;
    wire lane1_inside_w;
    assign lane0_inside_w =
        !edge0_r[36] && (edge0_r != 37'b0 || top_left_r[0]) &&
        !edge1_r[36] && (edge1_r != 37'b0 || top_left_r[1]) &&
        !edge2_r[36] && (edge2_r != 37'b0 || top_left_r[2]);
    assign lane1_inside_w =
        !lane1_edge0_w[36] && (lane1_edge0_w != 37'b0 || top_left_r[0]) &&
        !lane1_edge1_w[36] && (lane1_edge1_w != 37'b0 || top_left_r[1]) &&
        !lane1_edge2_w[36] && (lane1_edge2_w != 37'b0 || top_left_r[2]);

    wire [11:0] global_x0_w;
    wire [11:0] global_x1_w;
    wire [11:0] global_y_w;
    wire row_visible_w;
    wire lane0_visible_w;
    wire lane1_visible_w;
    assign global_x0_w = {1'b0, tile_x_r, column_r, 1'b0};
    assign global_x1_w = {1'b0, tile_x_r, column_r, 1'b1};
    assign global_y_w = {1'b0, tile_y_r, row_r};
    assign row_visible_w = global_y_w < target_h_r && (!scissor_enable_r ||
        (global_y_w >= scissor_y_r && {1'b0, global_y_w} < scissor_end_y_r));
    assign lane0_visible_w = global_x0_w < target_w_r && (!scissor_enable_r ||
        (global_x0_w >= scissor_x_r && {1'b0, global_x0_w} < scissor_end_x_r));
    assign lane1_visible_w = global_x1_w < target_w_r && (!scissor_enable_r ||
        (global_x1_w >= scissor_x_r && {1'b0, global_x1_w} < scissor_end_x_r));

    wire next_row_w;
    wire [36:0] base0_w;
    wire [36:0] base1_w;
    wire [36:0] base2_w;
    wire [36:0] delta0_w;
    wire [36:0] delta1_w;
    wire [36:0] delta2_w;
    wire [36:0] next_edge0_w;
    wire [36:0] next_edge1_w;
    wire [36:0] next_edge2_w;
    assign next_row_w = row_r[0] && column_r == 5'd31;
    assign base0_w = next_row_w ? row_edge0_r : edge0_r;
    assign base1_w = next_row_w ? row_edge1_r : edge1_r;
    assign base2_w = next_row_w ? row_edge2_r : edge2_r;
    assign delta0_w = !row_r[0] ? {{15{step_y0_r[21]}}, step_y0_r} :
        next_row_w ? {{14{step_y0_r[21]}}, step_y0_r, 1'b0} :
        {{13{next_quad0_r[23]}}, next_quad0_r};
    assign delta1_w = !row_r[0] ? {{15{step_y1_r[21]}}, step_y1_r} :
        next_row_w ? {{14{step_y1_r[21]}}, step_y1_r, 1'b0} :
        {{13{next_quad1_r[23]}}, next_quad1_r};
    assign delta2_w = !row_r[0] ? {{15{step_y2_r[21]}}, step_y2_r} :
        next_row_w ? {{14{step_y2_r[21]}}, step_y2_r, 1'b0} :
        {{13{next_quad2_r[23]}}, next_quad2_r};
    assign next_edge0_w = base0_w + delta0_w;
    assign next_edge1_w = base1_w + delta1_w;
    assign next_edge2_w = base2_w + delta2_w;

    // Control reset only. Payload remains stable throughout downstream backpressure.
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            active_r <= 1'b0;
            pair_valid_r <= 1'b0;
            column_r <= 5'b0;
            row_r <= 6'b0;
        end else if (gpu_stop_i) begin
            active_r <= 1'b0;
            pair_valid_r <= 1'b0;
        end else begin
            if (pair_ready_i) pair_valid_r <= 1'b0;
            if (accept_w) begin
                active_r <= 1'b1;
                column_r <= 5'b0;
                row_r <= 6'b0;
            end
            if (advance_w) begin
                pair_valid_r <= 1'b1;
                if (!row_r[0]) row_r <= row_r + 6'd1;
                else if (column_r == 5'd31) begin
                    column_r <= 5'b0;
                    row_r <= row_r + 6'd1;
                end else begin
                    column_r <= column_r + 5'd1;
                    row_r <= row_r - 6'd1;
                end
                if (final_w) active_r <= 1'b0;
            end
        end
    end

    // Quad transition is 2*step_x-step_y; row-pair transition is 2*step_y.
    // Three shared step adders also supply row starts; no duplicate row-start arithmetic.
    always @(posedge clk_i) begin
        if (accept_w) begin
            edge0_r <= edge0_i;
            edge1_r <= edge1_i;
            edge2_r <= edge2_i;
            row_edge0_r <= edge0_i;
            row_edge1_r <= edge1_i;
            row_edge2_r <= edge2_i;
            step_x0_r <= step_x0_i;
            step_x1_r <= step_x1_i;
            step_x2_r <= step_x2_i;
            step_y0_r <= step_y0_i;
            step_y1_r <= step_y1_i;
            step_y2_r <= step_y2_i;
            next_quad0_r <= {step_x0_i[21], step_x0_i, 1'b0} -
                {{2{step_y0_i[21]}}, step_y0_i};
            next_quad1_r <= {step_x1_i[21], step_x1_i, 1'b0} -
                {{2{step_y1_i[21]}}, step_y1_i};
            next_quad2_r <= {step_x2_i[21], step_x2_i, 1'b0} -
                {{2{step_y2_i[21]}}, step_y2_i};
            top_left_r <= top_left_i;
            tile_x_r <= tile_x_i;
            tile_y_r <= tile_y_i;
            target_w_r <= target_w_i;
            target_h_r <= target_h_i;
            scissor_enable_r <= scissor_enable_i;
            scissor_x_r <= scissor_x_i;
            scissor_y_r <= scissor_y_i;
            scissor_end_x_r <= {1'b0, scissor_x_i} + {1'b0, scissor_w_i};
            scissor_end_y_r <= {1'b0, scissor_y_i} + {1'b0, scissor_h_i};
        end else if (advance_w) begin
            edge0_r <= next_edge0_w;
            edge1_r <= next_edge1_w;
            edge2_r <= next_edge2_w;
            if (next_row_w) begin
                row_edge0_r <= next_edge0_w;
                row_edge1_r <= next_edge1_w;
                row_edge2_r <= next_edge2_w;
            end
        end
        if (advance_w) begin
            pair_x_r <= {column_r, 1'b0};
            pair_y_r <= row_r;
            pair_covered_r <= {lane1_inside_w && lane1_visible_w && row_visible_w,
                lane0_inside_w && lane0_visible_w && row_visible_w};
            pair_last_r <= final_w;
        end
    end
    assign pair_valid_o = pair_valid_r;
    assign pair_x_o = pair_x_r;
    assign pair_y_o = pair_y_r;
    assign pair_covered_o = pair_covered_r;
    assign pair_last_o = pair_last_r;
endmodule
