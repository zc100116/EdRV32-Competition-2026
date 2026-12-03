// File: edrv32_gpu2_tile_raster.v
// Spec: gpu-v2-spec 2.7 (edge functions, top-left rule, pixel centers), 2.6.7 (incremental
//       stepping equals direct evaluation).
// Description: Triangle quad traversal over the tile-clipped bounding box, one 2x2 quad per
//              clock in row-major order, empty quads included so the attribute stepper can
//              follow in lockstep. Edges arrive pre-biased (-1 on non-top-left edges) at the
//              center of the first pixel; a pixel is covered when all three are >= 0 and it
//              lies inside the clip rectangle (tile ∩ target ∩ scissor). Lines
//              (microarchitecture 5.6): edges 0/1 are the diamond-exit band, edge 2 carries
//              the tile-local x+y / x-y intervals and the excluded end pixel.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_raster (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,
    // Stop: drop all work in flight (unit interfaces 4.4).
    input wire flush_i,

    // Primitive: quad range in the tile, clip rectangle in pixels (inclusive), edges at
    // the first pixel and per-pixel steps (signed37 / signed22).
    input wire prim_valid_i,
    output wire prim_ready_o,
    input wire prim_line_i,
    input wire [4:0] prim_qx0_i,
    input wire [4:0] prim_qy0_i,
    input wire [4:0] prim_qx1_i,
    input wire [4:0] prim_qy1_i,
    input wire [5:0] prim_clip_x0_i,
    input wire [5:0] prim_clip_y0_i,
    input wire [5:0] prim_clip_x1_i,
    input wire [5:0] prim_clip_y1_i,
    input wire [110:0] prim_edge_i,
    input wire [65:0] prim_step_x_i,
    input wire [65:0] prim_step_y_i,

    // Quads: position, coverage {x1y1, x0y1, x1y0, x0y0}, first quad of a later row,
    // last quad of the primitive.
    output wire quad_valid_o,
    input wire quad_ready_i,
    output wire [4:0] quad_x_o,
    output wire [4:0] quad_y_o,
    output wire [3:0] quad_mask_o,
    output wire quad_row_o,
    output wire quad_last_o
);
    reg active_r;
    reg [4:0] qx_r;
    reg [4:0] qy_r;
    reg [4:0] qx0_r;
    reg [4:0] qx1_r;
    reg [4:0] qy1_r;
    reg [5:0] clip_x0_r;
    reg [5:0] clip_y0_r;
    reg [5:0] clip_x1_r;
    reg [5:0] clip_y1_r;
    reg [110:0] row_e_r;
    reg [110:0] cur_e_r;
    reg [65:0] sx_r;
    reg [65:0] sy_r;
    reg row_start_r;
    // Line bounds (signed8): x+y in [klo, khi], x-y in [jlo, jhi], end pixel (ke, je).
    reg line_r;
    reg [7:0] klo_r;
    reg [7:0] khi_r;
    reg [7:0] jlo_r;
    reg [7:0] jhi_r;
    reg [7:0] ke_r;
    reg [7:0] je_r;

    reg out_valid_r;
    reg [4:0] out_x_r;
    reg [4:0] out_y_r;
    reg [3:0] out_mask_r;
    reg out_row_r;
    reg out_last_r;

    wire out_free_w;
    assign out_free_w = !out_valid_r || quad_ready_i;
    wire step_w;
    assign step_w = active_r && out_free_w;
    wire row_end_w;
    assign row_end_w = qx_r == qx1_r;
    wire last_w;
    assign last_w = row_end_w && qy_r == qy1_r;
    wire load_w;
    assign load_w = prim_valid_i && (!active_r || (step_w && last_w));
    assign prim_ready_o = !active_r || (step_w && last_w);

    // Coverage of the four pixels: edge values at +0, +sx, +sy, +sx+sy.
    reg [3:0] edge_mask_w;
    reg [36:0] e_w;
    reg [21:0] sx_w;
    reg [21:0] sy_w;
    reg [36:0] e10_w;
    reg [36:0] e01_w;
    reg [36:0] e11_w;
    integer k;
    always @(*) begin
        edge_mask_w = 4'b1111;
        for (k = 0; k < 3; k = k + 1) begin
            e_w = cur_e_r[k*37 +: 37];
            sx_w = sx_r[k*22 +: 22];
            sy_w = sy_r[k*22 +: 22];
            e10_w = e_w + {{15{sx_w[21]}}, sx_w};
            e01_w = e_w + {{15{sy_w[21]}}, sy_w};
            e11_w = e01_w + {{15{sx_w[21]}}, sx_w};
            if (k != 2 || !line_r) begin
                edge_mask_w = edge_mask_w & {!e11_w[36], !e01_w[36], !e10_w[36], !e_w[36]};
            end
        end
    end
    // Only the signs of the +sx and +sx+sy sums decide coverage.
    wire [71:0] unused_sum_w;
    assign unused_sum_w = {e10_w[35:0], e11_w[35:0]};
    wire [5:0] px0_w;
    wire [5:0] py0_w;
    assign px0_w = {qx_r, 1'b0};
    assign py0_w = {qy_r, 1'b0};
    wire [1:0] col_in_w;
    wire [1:0] row_in_w;
    wire [5:0] px1_w;
    wire [5:0] py1_w;
    assign px1_w = px0_w + 6'd1;
    assign py1_w = py0_w + 6'd1;
    assign col_in_w = {px1_w >= clip_x0_r && px1_w <= clip_x1_r,
        px0_w >= clip_x0_r && px0_w <= clip_x1_r};
    assign row_in_w = {py1_w >= clip_y0_r && py1_w <= clip_y1_r,
        py0_w >= clip_y0_r && py0_w <= clip_y1_r};
    // Line intervals per pixel: k = x+y, j = x-y (tile-local; signed8 compares).
    function line_in;
        input [7:0] k_i;
        input [7:0] j_i;
        input [7:0] klo_i;
        input [7:0] khi_i;
        input [7:0] jlo_i;
        input [7:0] jhi_i;
        input [7:0] ke_i;
        input [7:0] je_i;
        begin
            line_in = $signed(k_i) >= $signed(klo_i) && $signed(k_i) <= $signed(khi_i) &&
                $signed(j_i) >= $signed(jlo_i) && $signed(j_i) <= $signed(jhi_i) &&
                !(k_i == ke_i && j_i == je_i);
        end
    endfunction
    wire [7:0] k00_w;
    wire [7:0] j00_w;
    assign k00_w = {2'b0, px0_w} + {2'b0, py0_w};
    assign j00_w = {2'b0, px0_w} - {2'b0, py0_w};
    wire [3:0] line_mask_w;
    assign line_mask_w = {
        line_in(k00_w + 8'd2, j00_w, klo_r, khi_r, jlo_r, jhi_r, ke_r, je_r),
        line_in(k00_w + 8'd1, j00_w - 8'd1, klo_r, khi_r, jlo_r, jhi_r, ke_r, je_r),
        line_in(k00_w + 8'd1, j00_w + 8'd1, klo_r, khi_r, jlo_r, jhi_r, ke_r, je_r),
        line_in(k00_w, j00_w, klo_r, khi_r, jlo_r, jhi_r, ke_r, je_r)};
    wire [3:0] mask_w;
    assign mask_w = edge_mask_w & (line_r ? line_mask_w : 4'b1111) &
        {col_in_w[1] & row_in_w[1], col_in_w[0] & row_in_w[1],
        col_in_w[1] & row_in_w[0], col_in_w[0] & row_in_w[0]};

    // Next quad: +2*sx along the row; next row restarts from row start +2*sy.
    reg [110:0] next_cur_w;
    reg [110:0] next_row_w;
    integer n;
    always @(*) begin
        for (n = 0; n < 3; n = n + 1) begin
            next_row_w[n*37 +: 37] = row_e_r[n*37 +: 37] +
                {{14{sy_r[n*22+21]}}, sy_r[n*22 +: 22], 1'b0};
            next_cur_w[n*37 +: 37] = row_end_w ? next_row_w[n*37 +: 37] :
                cur_e_r[n*37 +: 37] + {{14{sx_r[n*22+21]}}, sx_r[n*22 +: 22], 1'b0};
        end
    end

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            active_r <= 1'b0;
            out_valid_r <= 1'b0;
        end else if (flush_i) begin
            active_r <= 1'b0;
            out_valid_r <= 1'b0;
        end else begin
            if (load_w) begin
                active_r <= 1'b1;
            end else if (step_w && last_w) begin
                active_r <= 1'b0;
            end
            if (out_free_w) begin
                out_valid_r <= active_r;
            end
        end
    end

    always @(posedge clk_i) begin
        if (load_w) begin
            qx_r <= prim_qx0_i;
            qy_r <= prim_qy0_i;
            qx0_r <= prim_qx0_i;
            qx1_r <= prim_qx1_i;
            qy1_r <= prim_qy1_i;
            clip_x0_r <= prim_clip_x0_i;
            clip_y0_r <= prim_clip_y0_i;
            clip_x1_r <= prim_clip_x1_i;
            clip_y1_r <= prim_clip_y1_i;
            row_e_r <= prim_edge_i;
            cur_e_r <= prim_edge_i;
            sx_r <= prim_step_x_i;
            sy_r <= prim_step_y_i;
            row_start_r <= 1'b0;
            line_r <= prim_line_i;
            {jhi_r, jlo_r, khi_r, klo_r} <= prim_edge_i[105:74];
            {je_r, ke_r} <= prim_step_x_i[59:44];
        end else if (step_w) begin
            if (row_end_w) begin
                qx_r <= qx0_r;
                qy_r <= qy_r + 5'd1;
                row_e_r <= next_row_w;
            end else begin
                qx_r <= qx_r + 5'd1;
            end
            cur_e_r <= next_cur_w;
            row_start_r <= row_end_w;
        end
        if (step_w) begin
            out_x_r <= qx_r;
            out_y_r <= qy_r;
            out_mask_r <= mask_w;
            out_row_r <= row_start_r;
            out_last_r <= last_w;
        end
    end

    assign quad_valid_o = out_valid_r;
    assign quad_x_o = out_x_r;
    assign quad_y_o = out_y_r;
    assign quad_mask_o = out_mask_r;
    assign quad_row_o = out_row_r;
    assign quad_last_o = out_last_r;
endmodule
