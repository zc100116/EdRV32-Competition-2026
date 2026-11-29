// File: edrv32_gpu2_tile_lod.v
// Spec: gpu-v2-spec 2.6.9, 2x2 helper-inclusive LOD, and 7 throughput.
// Description: Top/bottom pairs in quad order issue four horizontal then four vertical
//              derivatives through four pipelines; lambda follows bottom input by 17 edges.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_lod (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // P18 helper coordinates, lane0 low, two successive rows of the same quad.
    input wire pair_valid_i,
    input wire pair_row_i,
    input wire [57:0] pair_u_i,
    input wire [57:0] pair_v_i,
    input wire [3:0] log_width_i,
    input wire [3:0] log_height_i,

    // One unclamped Q8 lambda for the four helper pixels.
    output wire quad_valid_o,
    output wire [19:0] quad_lambda_o
);
    reg [57:0] top_u_r;
    reg [57:0] top_v_r;
    reg [57:0] bottom_u_r;
    reg [57:0] bottom_v_r;
    reg [3:0] log_width_r;
    reg [3:0] log_height_r;
    always @(posedge clk_i) begin
        if (pair_valid_i && !pair_row_i) begin
            top_u_r <= pair_u_i;
            top_v_r <= pair_v_i;
            log_width_r <= log_width_i;
            log_height_r <= log_height_i;
        end
        if (pair_valid_i && pair_row_i) begin
            bottom_u_r <= pair_u_i;
            bottom_v_r <= pair_v_i;
        end
    end
    reg vertical_r;
    wire issue_w;
    assign issue_w = vertical_r || (pair_valid_i && pair_row_i);
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) vertical_r <= 1'b0;
        else vertical_r <= pair_valid_i && pair_row_i;
    end
    wire [115:0] differences_w;
    genvar axis;
    genvar pair;
    generate
        for (pair = 0; pair < 2; pair = pair+1) begin : g_pair
            localparam PAIR = pair;
            for (axis = 0; axis < 2; axis = axis+1) begin : g_axis
                localparam SLOT = PAIR*2+axis;
                wire [57:0] top_w;
                wire [57:0] bottom_w;
                wire [28:0] a_w;
                wire [28:0] b_w;
                wire [3:0] size_w;
                wire [9:0] a_exponent_w;
                wire [9:0] b_exponent_w;
                wire unused_valid_w;
                assign top_w = axis == 0 ? top_u_r : top_v_r;
                assign bottom_w = axis == 0 ?
                    (vertical_r ? bottom_u_r : pair_u_i) :
                    (vertical_r ? bottom_v_r : pair_v_i);
                assign a_w = vertical_r ? bottom_w[PAIR*29 +: 29] :
                    PAIR == 0 ? top_w[57:29] : bottom_w[57:29];
                assign b_w = vertical_r ? top_w[PAIR*29 +: 29] :
                    PAIR == 0 ? top_w[28:0] : bottom_w[28:0];
                assign size_w = axis == 0 ? log_width_r : log_height_r;
                assign a_exponent_w = a_w[28:19] + {6'b0, size_w};
                assign b_exponent_w = b_w[28:19] + {6'b0, size_w};
                edrv32_gpu2_tile_subtract18 u_difference (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .valid_i(issue_w),
                    .a_i({a_exponent_w, a_w[18:0]}),
                    .b_i({b_exponent_w, b_w[18:0]}),
                    .valid_o(unused_valid_w),
                    .difference_o(differences_w[SLOT*29 +: 29])
                );
            end
        end
    endgenerate
    wire [28:0] maximum0_w;
    wire [28:0] maximum1_w;
    wire [28:0] maximum_w;
    edrv32_gpu2_tile_maximum18 u_maximum0 (
        .clk_i(clk_i),
        .a_i(differences_w[28:0]),
        .b_i(differences_w[57:29]),
        .maximum_o(maximum0_w)
    );
    edrv32_gpu2_tile_maximum18 u_maximum1 (
        .clk_i(clk_i),
        .a_i(differences_w[86:58]),
        .b_i(differences_w[115:87]),
        .maximum_o(maximum1_w)
    );
    edrv32_gpu2_tile_maximum18 u_maximum2 (
        .clk_i(clk_i),
        .a_i(maximum0_w),
        .b_i(maximum1_w),
        .maximum_o(maximum_w)
    );
    reg [9:0] valid_r;
    reg [9:0] phase_r;
    reg span_valid_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            valid_r <= 10'b0;
            phase_r <= 10'b0;
            span_valid_r <= 1'b0;
        end else begin
            valid_r <= {valid_r[8:0], issue_w};
            phase_r <= {phase_r[8:0], vertical_r};
            span_valid_r <= valid_r[9] && phase_r[9];
        end
    end
    reg [28:0] horizontal_maximum_r;
    always @(posedge clk_i) begin
        if (valid_r[9] && !phase_r[9]) horizontal_maximum_r <= maximum_w;
    end
    wire [28:0] quad_maximum_w;
    edrv32_gpu2_tile_maximum18 u_quad_maximum (
        .clk_i(clk_i),
        .a_i(horizontal_maximum_r),
        .b_i(maximum_w),
        .maximum_o(quad_maximum_w)
    );
    edrv32_gpu2_tile_lod_log u_log (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .valid_i(span_valid_r),
        .mantissa_i(quad_maximum_w[17:0]),
        .exponent_i(quad_maximum_w[28:19]),
        .valid_o(quad_valid_o),
        .lambda_o(quad_lambda_o)
    );
    wire unused_w;
    assign unused_w = quad_maximum_w[18];
endmodule
