// File: edrv32_gpu2_geom_area.v
// Spec: gpu-v2-spec v0.28 2.1/2.5/2.7, bounded viewport and exact signed area.
// Description: Two parallel signed18 products followed by a signed37 subtraction.
// Clock domain: clk_gpu. Public CCW is negative internal area because viewport flips Y.
module edrv32_gpu2_geom_area (
    input wire clk_i,
    input wire rst_n_i,
    input wire req_valid_i,
    output wire req_ready_o,
    input wire [31:0] req_x0_i,
    input wire [31:0] req_y0_i,
    input wire [31:0] req_x1_i,
    input wire [31:0] req_y1_i,
    input wire [31:0] req_x2_i,
    input wire [31:0] req_y2_i,
    input wire req_cull_enable_i,
    input wire [1:0] req_cull_face_i,
    input wire req_front_cw_i,
    output reg resp_valid_o,
    input wire resp_ready_i,
    output wire signed [36:0] resp_area_o,
    output wire resp_discard_o
);
    wire signed [17:0] dx1_w;
    wire signed [17:0] dy1_w;
    wire signed [17:0] dx2_w;
    wire signed [17:0] dy2_w;
    wire signed [35:0] product0_w;
    wire signed [35:0] product1_w;
    reg signed [36:0] area_r;
    reg cull_enable_r;
    reg [1:0] cull_face_r;
    reg front_cw_r;
    reg busy_r;
    reg [1:0] valid_r;
    wire accept_w;
    wire front_w;
    wire unused_coordinate_high_w;
    assign unused_coordinate_high_w = ^{req_x0_i[31:18], req_y0_i[31:18],
        req_x1_i[31:18], req_y1_i[31:18], req_x2_i[31:18], req_y2_i[31:18]};
    // v0.28 permits truncating only the differences; modular subtraction commutes here.
    assign dx1_w = req_x1_i[17:0] - req_x0_i[17:0];
    assign dy1_w = req_y1_i[17:0] - req_y0_i[17:0];
    assign dx2_w = req_x2_i[17:0] - req_x0_i[17:0];
    assign dy2_w = req_y2_i[17:0] - req_y0_i[17:0];
    assign req_ready_o = !busy_r;
    assign accept_w = req_valid_i && req_ready_o;
    assign resp_area_o = area_r;
    assign front_w = front_cw_r ? !area_r[36] : area_r[36];
    assign resp_discard_o = area_r == 0
        || (cull_enable_r && (front_w ? cull_face_r[0] : cull_face_r[1]));
    edrv32_apm_gpu2_geom_s18xs18 u_product0 (
        .clk_i(clk_i),
        .enable_i(1'b1),
        .a_i(dx1_w),
        .b_i(dy2_w),
        .product_o(product0_w)
    );
    edrv32_apm_gpu2_geom_s18xs18 u_product1 (
        .clk_i(clk_i),
        .enable_i(1'b1),
        .a_i(dy1_w),
        .b_i(dx2_w),
        .product_o(product1_w)
    );
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            busy_r <= 1'b0;
            valid_r <= 2'b0;
            resp_valid_o <= 1'b0;
        end else begin
            valid_r <= {valid_r[0], accept_w};
            if (accept_w) busy_r <= 1'b1;
            if (valid_r[1]) resp_valid_o <= 1'b1;
            if (resp_valid_o && resp_ready_i) begin
                resp_valid_o <= 1'b0;
                busy_r <= 1'b0;
            end
        end
    end
    always @(posedge clk_i) begin
        if (accept_w) begin
            cull_enable_r <= req_cull_enable_i;
            cull_face_r <= req_cull_face_i;
            front_cw_r <= req_front_cw_i;
        end
        if (valid_r[1]) area_r <= {product0_w[35], product0_w}
            - {product1_w[35], product1_w};
    end
endmodule
