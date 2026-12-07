// File: edrv32_gpu2_tile_geom.v
// Spec: gpu-v2-spec 2.6.1-2 (exact Q4 area, anchor, inverse area with exponent: 64 shared RCP
//       seeds and two Newton steps), 2.7 (edge functions, top-left rule, pixel centers),
//       2.5 (bbox at pixel centers, target and scissor intersection); model setup.py,
//       raster.py.
// Description: Per-primitive, per-tile geometry: orientation, deltas, anchor offsets,
//              relocation multipliers, inverse area, clipped quad range and the three edge
//              functions at the first pixel (biased -1 on non-top-left edges) with their
//              per-pixel steps. One primitive about every 23 clocks; valid/ready on both
//              sides. Lines and points (microarchitecture 5.6) reuse the triangle path with
//              substituted deltas (line c = a + (-dy, dx), point b = a + (16, 0),
//              c = a + (0, 16)); a line's edges 0/1 are the diamond-exit band around
//              E_ab and its x+y / x-y intervals and end pixel replace edge 2; a point's
//              edges are constant and its clip window is its pixel (smooth: the pixels with
//              centers within 16 Q4 per axis, edge 2 carries the first pixel's offset).
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_geom (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,
    // Stop: drop the triangle in flight (unit interfaces 4.4).
    input wire flush_i,

    // Triangle in list order (signed32 Q4), tile origin in pixels, target size, scissor.
    input wire in_valid_i,
    output wire in_ready_o,
    input wire [31:0] ax_i,
    input wire [31:0] ay_i,
    input wire [31:0] bx_i,
    input wire [31:0] by_i,
    input wire [31:0] cx_i,
    input wire [31:0] cy_i,
    // 0 triangle, 1 line, 2 point.
    input wire [1:0] kind_i,
    // Smooth point (2.7 width1 coverage).
    input wire smooth_i,
    input wire [11:0] tile_x_i,
    input wire [11:0] tile_y_i,
    input wire [11:0] target_w_i,
    input wire [11:0] target_h_i,
    input wire scissor_en_i,
    input wire [11:0] scissor_x_i,
    input wire [11:0] scissor_y_i,
    input wire [11:0] scissor_w_i,
    input wire [11:0] scissor_h_i,

    // Results. swap: vertices b and c exchange for positive orientation. empty: no pixel of
    // the tile lies in the clipped bounding box.
    output wire out_valid_o,
    input wire out_ready_i,
    output wire out_empty_o,
    output wire out_swap_o,
    output wire [17:0] out_dx1_o,
    output wire [17:0] out_dy1_o,
    output wire [17:0] out_dx2_o,
    output wire [17:0] out_dy2_o,
    output wire [32:0] out_inv_m_o,
    output wire [11:0] out_inv_e_o,
    output wire out_ox_sign_o,
    output wire [17:0] out_ox_mag_o,
    output wire out_oy_sign_o,
    output wire [17:0] out_oy_mag_o,
    output wire [12:0] out_rx_tex_o,
    output wire [12:0] out_ry_tex_o,
    output wire [12:0] out_rx_fix_o,
    output wire [12:0] out_ry_fix_o,
    output wire [4:0] out_qx0_o,
    output wire [4:0] out_qy0_o,
    output wire [4:0] out_qx1_o,
    output wire [4:0] out_qy1_o,
    output wire [5:0] out_clip_x0_o,
    output wire [5:0] out_clip_y0_o,
    output wire [5:0] out_clip_x1_o,
    output wire [5:0] out_clip_y1_o,
    // Line: edge 2 field = {je, ke, jhi, jlo, khi, klo} (signed8, tile-local x+y / x-y).
    output wire out_line_o,
    // Smooth point: edge 2 field = {first pixel center - a: y[11:0], x[11:0]} (Q4).
    output wire out_smooth_o,
    output wire [110:0] out_edge_o,
    output wire [65:0] out_step_x_o,
    output wire [65:0] out_step_y_o
);
    localparam LAST = 5'd22;

    reg busy_r;
    reg done_r;
    reg [4:0] cycle_r;
    assign in_ready_o = !busy_r;
    assign out_valid_o = done_r;
    wire start_w;
    assign start_w = in_valid_i && !busy_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            busy_r <= 1'b0;
            done_r <= 1'b0;
            cycle_r <= 5'd0;
        end else if (flush_i) begin
            busy_r <= 1'b0;
            done_r <= 1'b0;
        end else begin
            if (start_w) begin
                busy_r <= 1'b1;
                cycle_r <= 5'd0;
            end else if (busy_r && !done_r) begin
                cycle_r <= cycle_r + 5'd1;
            end
            if (busy_r && !done_r && cycle_r == LAST) begin
                done_r <= 1'b1;
            end else if (done_r && out_ready_i) begin
                done_r <= 1'b0;
                busy_r <= 1'b0;
            end
        end
    end

    // ---------------------------------------------------------------- capture
    reg signed [31:0] ax_r;
    reg signed [31:0] ay_r;
    reg signed [31:0] bx_r;
    reg signed [31:0] by_r;
    reg signed [31:0] cx_r;
    reg signed [31:0] cy_r;
    reg [11:0] tx_r;
    reg [11:0] ty_r;
    reg [11:0] tw_r;
    reg [11:0] th_r;
    reg sc_r;
    reg [11:0] scx_r;
    reg [11:0] scy_r;
    reg [11:0] scw_r;
    reg [11:0] sch_r;
    reg line_r;
    reg point_r;
    reg smooth_r;
    // Lines and points take their missing vertices as a, so the bbox and the anchor see the
    // real vertices only; the substituted deltas are written at cycle 1.
    always @(posedge clk_i) begin
        if (start_w) begin
            line_r <= kind_i == 2'd1;
            point_r <= kind_i == 2'd2;
            smooth_r <= kind_i == 2'd2 && smooth_i;
            ax_r <= ax_i;
            ay_r <= ay_i;
            bx_r <= kind_i == 2'd2 ? ax_i : bx_i;
            by_r <= kind_i == 2'd2 ? ay_i : by_i;
            cx_r <= kind_i == 2'd0 ? cx_i : ax_i;
            cy_r <= kind_i == 2'd0 ? cy_i : ay_i;
            tx_r <= tile_x_i;
            ty_r <= tile_y_i;
            tw_r <= target_w_i;
            th_r <= target_h_i;
            sc_r <= scissor_en_i;
            scx_r <= scissor_x_i;
            scy_r <= scissor_y_i;
            scw_r <= scissor_w_i;
            sch_r <= scissor_h_i;
        end
    end

    // ---------------------------------------------------------------- cycle 0: bbox, anchor
    // Same-primitive coordinate differences fit signed18 (spec 2.1), so the edge deltas
    // d1 = b-a, d2 = c-a, d3 = c-b also order the coordinates (ties pick equal values).
    wire [17:0] dx1_w;
    wire [17:0] dy1_w;
    wire [17:0] dx2_w;
    wire [17:0] dy2_w;
    wire [17:0] dx3_w;
    wire [17:0] dy3_w;
    assign dx1_w = bx_r[17:0] - ax_r[17:0];
    assign dy1_w = by_r[17:0] - ay_r[17:0];
    assign dx2_w = cx_r[17:0] - ax_r[17:0];
    assign dy2_w = cy_r[17:0] - ay_r[17:0];
    assign dx3_w = cx_r[17:0] - bx_r[17:0];
    assign dy3_w = cy_r[17:0] - by_r[17:0];
    wire signed [31:0] min_x_w;
    wire signed [31:0] max_x_w;
    wire signed [31:0] min_y_w;
    wire signed [31:0] max_y_w;
    assign min_x_w = !dx1_w[17] ? (!dx2_w[17] ? ax_r : cx_r) : (!dx3_w[17] ? bx_r : cx_r);
    assign max_x_w = dx1_w[17] ? (dx2_w[17] ? ax_r : cx_r) : (dx3_w[17] ? bx_r : cx_r);
    assign min_y_w = !dy1_w[17] ? (!dy2_w[17] ? ay_r : cy_r) : (!dy3_w[17] ? by_r : cy_r);
    assign max_y_w = dy1_w[17] ? (dy2_w[17] ? ay_r : cy_r) : (dy3_w[17] ? by_r : cy_r);
    // Pixel-center bbox: triangle x0 = ceil((min-8)/16), x1 = floor((max-8)/16); line
    // centers lie within 8 of the segment, inclusive because the diamond perturbation takes
    // ties on pixel borders: x0 = floor((min-1)/16), x1 = floor(max/16); point: its pixel
    // floor(a/16); smooth point (q < 256 needs |16x+8-a| <= 15): x0 = floor((a-8)/16),
    // x1 = floor((a+7)/16).
    wire signed [31:0] lo_add_w;
    wire signed [31:0] hi_add_w;
    assign lo_add_w = smooth_r ? -32'sd8 : line_r ? -32'sd1 : point_r ? 32'sd0 : 32'sd7;
    assign hi_add_w = smooth_r ? 32'sd7 : (line_r || point_r) ? 32'sd0 : -32'sd8;
    wire signed [31:0] bx0_full_w;
    wire signed [31:0] bx1_full_w;
    wire signed [31:0] by0_full_w;
    wire signed [31:0] by1_full_w;
    assign bx0_full_w = (min_x_w + lo_add_w) >>> 4;
    assign bx1_full_w = (max_x_w + hi_add_w) >>> 4;
    assign by0_full_w = (min_y_w + lo_add_w) >>> 4;
    assign by1_full_w = (max_y_w + hi_add_w) >>> 4;
    // Registered at cycle 0; the clip window is taken at cycle 1.
    reg signed [27:0] bx0_r;
    reg signed [27:0] bx1_r;
    reg signed [27:0] by0_r;
    reg signed [27:0] by1_r;
    // Clip window: tile, target, scissor (inclusive pixel bounds).
    wire signed [27:0] tile_x0_w;
    wire signed [27:0] tile_y0_w;
    wire signed [27:0] tile_x1_w;
    wire signed [27:0] tile_y1_w;
    assign tile_x0_w = {16'b0, tx_r};
    assign tile_y0_w = {16'b0, ty_r};
    assign tile_x1_w = {16'b0, tx_r} + 28'sd63;
    assign tile_y1_w = {16'b0, ty_r} + 28'sd63;
    function signed [27:0] smax;
        input signed [27:0] a_i;
        input signed [27:0] b_i;
        begin
            smax = (a_i > b_i) ? a_i : b_i;
        end
    endfunction
    function signed [27:0] smin;
        input signed [27:0] a_i;
        input signed [27:0] b_i;
        begin
            smin = (a_i < b_i) ? a_i : b_i;
        end
    endfunction
    wire signed [27:0] sc_x0_w;
    wire signed [27:0] sc_y0_w;
    wire signed [27:0] sc_x1_w;
    wire signed [27:0] sc_y1_w;
    assign sc_x0_w = sc_r ? {16'b0, scx_r} : tile_x0_w;
    assign sc_y0_w = sc_r ? {16'b0, scy_r} : tile_y0_w;
    assign sc_x1_w = sc_r ? ({16'b0, scx_r} + {16'b0, scw_r} - 28'sd1) : tile_x1_w;
    assign sc_y1_w = sc_r ? ({16'b0, scy_r} + {16'b0, sch_r} - 28'sd1) : tile_y1_w;
    reg signed [27:0] clip_x0_r;
    reg signed [27:0] clip_y0_r;
    reg signed [27:0] clip_x1_r;
    reg signed [27:0] clip_y1_r;
    reg [18:0] anchor_x_r;
    reg [18:0] anchor_y_r;
    reg [17:0] dx1_r;
    reg [17:0] dy1_r;
    reg [17:0] dx2_r;
    reg [17:0] dy2_r;
    reg [17:0] dx3_r;
    reg [17:0] dy3_r;
    // Tile, target and scissor limits do not depend on the vertices: they are combined at
    // cycle 0 (registers loaded at start), so cycle 1 has one compare per clip bound.
    reg signed [27:0] lim_x0_r;
    reg signed [27:0] lim_y0_r;
    reg signed [27:0] lim_x1_r;
    reg signed [27:0] lim_y1_r;
    always @(posedge clk_i) begin
        if (busy_r && cycle_r == 5'd1) begin
            clip_x0_r <= smax(bx0_r, lim_x0_r);
            clip_y0_r <= smax(by0_r, lim_y0_r);
            clip_x1_r <= smin(bx1_r, lim_x1_r);
            clip_y1_r <= smin(by1_r, lim_y1_r);
        end
        if (busy_r && cycle_r == 5'd0) begin
            lim_x0_r <= smax(tile_x0_w, sc_x0_w);
            lim_y0_r <= smax(tile_y0_w, sc_y0_w);
            lim_x1_r <= smin(smin(tile_x1_w, {16'b0, tw_r} - 28'sd1), sc_x1_w);
            lim_y1_r <= smin(smin(tile_y1_w, {16'b0, th_r} - 28'sd1), sc_y1_w);
            bx0_r <= bx0_full_w[27:0];
            bx1_r <= bx1_full_w[27:0];
            by0_r <= by0_full_w[27:0];
            by1_r <= by1_full_w[27:0];
            // anchor*16 = floor(min/1024)*1024.
            anchor_x_r <= {min_x_w[18:10], 10'b0};
            anchor_y_r <= {min_y_w[18:10], 10'b0};
            dx1_r <= dx1_w;
            dy1_r <= dy1_w;
            dx2_r <= dx2_w;
            dy2_r <= dy2_w;
            dx3_r <= dx3_w;
            dy3_r <= dy3_w;
        end
        // Substituted vertices (dx3/dy3 serve triangle edges only).
        if (busy_r && cycle_r == 5'd1 && line_r) begin
            dx2_r <= 18'd0 - dy1_r;
            dy2_r <= dx1_r;
        end
        if (busy_r && cycle_r == 5'd1 && point_r) begin
            dx1_r <= 18'd16;
            dy1_r <= 18'd0;
            dx2_r <= 18'd0;
            dy2_r <= 18'd16;
        end
    end
    // Arithmetic shifts of signed32 Q4 leave four sign copies on top.
    wire [15:0] unused_bbox_w;
    assign unused_bbox_w = {bx0_full_w[31:28], bx1_full_w[31:28], by0_full_w[31:28],
        by1_full_w[31:28]};

    // ---------------------------------------------------------------- cycle 2: first pixel
    reg empty_r;
    reg [5:0] cx0_r;
    reg [5:0] cy0_r;
    reg [5:0] cx1_r;
    reg [5:0] cy1_r;
    reg [18:0] pxa_r;
    reg [18:0] pya_r;
    reg [18:0] pxb_r;
    reg [18:0] pyb_r;
    reg [18:0] pxc_r;
    reg [18:0] pyc_r;
    reg [12:0] rx_tex_r;
    reg [12:0] ry_tex_r;
    reg [12:0] rx_fix_r;
    reg [12:0] ry_fix_r;
    reg [18:0] ox_r;
    reg [18:0] oy_r;
    wire [27:0] cx0_w;
    wire [27:0] cy0_w;
    wire [27:0] cx1_w;
    wire [27:0] cy1_w;
    assign cx0_w = clip_x0_r - tile_x0_w;
    assign cy0_w = clip_y0_r - tile_y0_w;
    assign cx1_w = clip_x1_r - tile_x0_w;
    assign cy1_w = clip_y1_r - tile_y0_w;
    // First pixel center of the first quad (Q4).
    wire [18:0] px_w;
    wire [18:0] py_w;
    assign px_w = {3'b0, tx_r, 4'b0} + {9'b0, cx0_w[5:1], 5'b0} + 19'd8;
    assign py_w = {3'b0, ty_r, 4'b0} + {9'b0, cy0_w[5:1], 5'b0} + 19'd8;
    always @(posedge clk_i) begin
        if (busy_r && cycle_r == 5'd2) begin
            // A zero-length line has no pixels (model tile.primitive).
            empty_r <= clip_x0_r > clip_x1_r || clip_y0_r > clip_y1_r ||
                (line_r && dx1_r == 18'd0 && dy1_r == 18'd0);
            cx0_r <= cx0_w[5:0];
            cy0_r <= cy0_w[5:0];
            cx1_r <= cx1_w[5:0];
            cy1_r <= cy1_w[5:0];
            pxa_r <= px_w[18:0] - ax_r[18:0];
            pya_r <= py_w[18:0] - ay_r[18:0];
            pxb_r <= px_w[18:0] - bx_r[18:0];
            pyb_r <= py_w[18:0] - by_r[18:0];
            pxc_r <= px_w[18:0] - cx_r[18:0];
            pyc_r <= py_w[18:0] - cy_r[18:0];
            // Relocation multipliers in pixels: first pixel or tile origin minus anchor.
            rx_tex_r <= px_w[16:4] - anchor_x_r[16:4];
            ry_tex_r <= py_w[16:4] - anchor_y_r[16:4];
            rx_fix_r <= {1'b0, tx_r} - anchor_x_r[16:4];
            ry_fix_r <= {1'b0, ty_r} - anchor_y_r[16:4];
            // Anchor offsets 16*a+8-v0.
            ox_r <= anchor_x_r[18:0] + 19'd8 - ax_r[18:0];
            oy_r <= anchor_y_r[18:0] + 19'd8 - ay_r[18:0];
        end
    end
    wire [43:0] unused_clip_w;
    assign unused_clip_w = {cx0_w[27:6], cy1_w[27:6]} ^ {cy0_w[27:6], cx1_w[27:6]};

    // ---------------------------------------------------------------- cycles 2-5: products
    // Pairs: area (dx1*dy2, dy1*dx2), then E_ab, E_bc, E_ca as (wx-vx)(py-vy), (wy-vy)(px-vx);
    // E_ca = (px-cx)*dy2 - (py-cy)*dx2.
    reg [18:0] pa_x_w;
    reg [17:0] pa_y_w;
    reg [18:0] pb_x_w;
    reg [17:0] pb_y_w;
    always @(*) begin
        case (cycle_r[1:0])
            2'd2: begin
                pa_x_w = {dy2_r[17], dy2_r};
                pa_y_w = dx1_r;
                pb_x_w = {dx2_r[17], dx2_r};
                pb_y_w = dy1_r;
            end
            2'd3: begin
                pa_x_w = pya_r;
                pa_y_w = dx1_r;
                pb_x_w = pxa_r;
                pb_y_w = dy1_r;
            end
            2'd0: begin
                pa_x_w = pyb_r;
                pa_y_w = dx3_r;
                pb_x_w = pxb_r;
                pb_y_w = dy3_r;
            end
            default: begin
                pa_x_w = pxc_r;
                pa_y_w = dy2_r;
                pb_x_w = pyc_r;
                pb_y_w = dx2_r;
            end
        endcase
    end
    wire [42:0] pa_w;
    wire [42:0] pb_w;
    edrv32_apm_gpu2_tile_s25xs18 u_pa (
        .clk_i(clk_i),
        .enable_i(1'b1),
        .a_i({{6{pa_x_w[18]}}, pa_x_w}),
        .b_i(pa_y_w),
        .product_o(pa_w)
    );
    edrv32_apm_gpu2_tile_s25xs18 u_pb (
        .clk_i(clk_i),
        .enable_i(1'b1),
        .a_i({{6{pb_x_w[18]}}, pb_x_w}),
        .b_i(pb_y_w),
        .product_o(pb_w)
    );
    // Products of cycle c are visible in cycle c+2.
    wire [37:0] pdiff_w;
    assign pdiff_w = pa_w[37:0] - pb_w[37:0];
    wire [9:0] unused_p_w;
    assign unused_p_w = {pa_w[42:38], pb_w[42:38]};
    reg [37:0] area_r;
    reg [37:0] eab_r;
    reg [37:0] ebc_r;
    reg [37:0] eca_r;
    always @(posedge clk_i) begin
        if (busy_r && cycle_r == 5'd4) area_r <= pdiff_w;
        if (busy_r && cycle_r == 5'd5) eab_r <= pdiff_w;
        if (busy_r && cycle_r == 5'd6) ebc_r <= pdiff_w;
        if (busy_r && cycle_r == 5'd7) eca_r <= pdiff_w;
    end

    // ---------------------------------------------------------------- cycles 5-7: inverse seed
    wire swap_w;
    assign swap_w = area_r[37];
    wire [37:0] abs_area_w;
    assign abs_area_w = swap_w ? (38'd0 - area_r) : area_r;
    // k = index of the most significant one (tree), 0 for zero.
    wire [6:0] k_index_w;
    wire [1:0] unused_k_w;
    edrv32_gpu2_tile_msb u_msb (
        .value_i({90'b0, abs_area_w}),
        .nonzero_o(unused_k_w[0]),
        .index_o(k_index_w)
    );
    wire [5:0] k_w;
    assign k_w = k_index_w[5:0];
    assign unused_k_w[1] = k_index_w[6];
    // |A| and k at cycle 5; m and the final k at cycle 6.
    reg [37:0] abs_area_r;
    reg [5:0] k0_r;
    always @(posedge clk_i) begin
        if (busy_r && cycle_r == 5'd5) begin
            abs_area_r <= abs_area_w;
            k0_r <= k_w;
        end
    end
    // m = R(|A| * 2^(31-k)) in [2^31, 2^32]; window with the leading one at bit 32.
    wire [69:0] window_w;
    assign window_w = {abs_area_r, 32'b0} >> k0_r;
    wire [32:0] m_round_w;
    assign m_round_w = {1'b0, window_w[32:1]} + {32'b0, window_w[0]};
    wire [36:0] unused_window_w;
    assign unused_window_w = window_w[69:33];
    reg [31:0] m_r;
    reg [5:0] k_r;
    always @(posedge clk_i) begin
        if (busy_r && cycle_r == 5'd6) begin
            m_r <= m_round_w[32] ? 32'h80000000 : m_round_w[31:0];
            k_r <= k0_r + {5'b0, m_round_w[32]};
        end
    end
    reg [30:0] seed_w;
    always @(*) begin
        case (m_r[30:25])
            6'd0: seed_w = 31'd2130836480;
            6'd1: seed_w = 31'd2098304640;
            6'd2: seed_w = 31'd2066751232;
            6'd3: seed_w = 31'd2036132608;
            6'd4: seed_w = 31'd2006408064;
            6'd5: seed_w = 31'd1977538944;
            6'd6: seed_w = 31'd1949488640;
            6'd7: seed_w = 31'd1922223104;
            6'd8: seed_w = 31'd1895709696;
            6'd9: seed_w = 31'd1869917696;
            6'd10: seed_w = 31'd1844818176;
            6'd11: seed_w = 31'd1820383488;
            6'd12: seed_w = 31'd1796587648;
            6'd13: seed_w = 31'd1773405824;
            6'd14: seed_w = 31'd1750814720;
            6'd15: seed_w = 31'd1728791808;
            6'd16: seed_w = 31'd1707316224;
            6'd17: seed_w = 31'd1686367488;
            6'd18: seed_w = 31'd1665926656;
            6'd19: seed_w = 31'd1645975552;
            6'd20: seed_w = 31'd1626496512;
            6'd21: seed_w = 31'd1607473152;
            6'd22: seed_w = 31'd1588889600;
            6'd23: seed_w = 31'd1570730880;
            6'd24: seed_w = 31'd1552982528;
            6'd25: seed_w = 31'd1535630720;
            6'd26: seed_w = 31'd1518662528;
            6'd27: seed_w = 31'd1502065024;
            6'd28: seed_w = 31'd1485826560;
            6'd29: seed_w = 31'd1469935360;
            6'd30: seed_w = 31'd1454380416;
            6'd31: seed_w = 31'd1439151360;
            6'd32: seed_w = 31'd1424237824;
            6'd33: seed_w = 31'd1409630336;
            6'd34: seed_w = 31'd1395319296;
            6'd35: seed_w = 31'd1381296000;
            6'd36: seed_w = 31'd1367551744;
            6'd37: seed_w = 31'd1354078336;
            6'd38: seed_w = 31'd1340867840;
            6'd39: seed_w = 31'd1327912576;
            6'd40: seed_w = 31'd1315205248;
            6'd41: seed_w = 31'd1302738944;
            6'd42: seed_w = 31'd1290506624;
            6'd43: seed_w = 31'd1278501888;
            6'd44: seed_w = 31'd1266718464;
            6'd45: seed_w = 31'd1255150208;
            6'd46: seed_w = 31'd1243791488;
            6'd47: seed_w = 31'd1232636416;
            6'd48: seed_w = 31'd1221679616;
            6'd49: seed_w = 31'd1210915840;
            6'd50: seed_w = 31'd1200340224;
            6'd51: seed_w = 31'd1189947648;
            6'd52: seed_w = 31'd1179733504;
            6'd53: seed_w = 31'd1169693184;
            6'd54: seed_w = 31'd1159822336;
            6'd55: seed_w = 31'd1150116736;
            6'd56: seed_w = 31'd1140572288;
            6'd57: seed_w = 31'd1131184768;
            6'd58: seed_w = 31'd1121950592;
            6'd59: seed_w = 31'd1112866048;
            6'd60: seed_w = 31'd1103927296;
            6'd61: seed_w = 31'd1095131136;
            6'd62: seed_w = 31'd1086473984;
            default: seed_w = 31'd1077952640;
        endcase
    end

    // ---------------------------------------------------------------- cycles 7-22: Newton
    // Two steps y = R(y*(2^32 - R(m*y/2^31))/2^31): multiply at 9, 12, 15, 18 (three-clock
    // turns: two APM edges plus the rounding register).
    reg [30:0] y_r;
    reg [31:0] t_r;
    wire newton_mul_w;
    assign newton_mul_w = cycle_r == 5'd9 || cycle_r == 5'd15;
    wire [31:0] mul_b_w;
    assign mul_b_w = newton_mul_w ? m_r : t_r;
    wire [42:0] n_ll_w;
    wire [42:0] n_lh_w;
    wire [42:0] n_hl_w;
    wire [42:0] n_hh_w;
    edrv32_apm_gpu2_tile_s25xs18 u_n_ll (
        .clk_i(clk_i),
        .enable_i(1'b1),
        .a_i({1'b0, y_r[23:0]}),
        .b_i({1'b0, mul_b_w[16:0]}),
        .product_o(n_ll_w)
    );
    edrv32_apm_gpu2_tile_s25xs18 u_n_lh (
        .clk_i(clk_i),
        .enable_i(1'b1),
        .a_i({1'b0, y_r[23:0]}),
        .b_i({3'b0, mul_b_w[31:17]}),
        .product_o(n_lh_w)
    );
    edrv32_apm_gpu2_tile_s25xs18 u_n_hl (
        .clk_i(clk_i),
        .enable_i(1'b1),
        .a_i({18'b0, y_r[30:24]}),
        .b_i({1'b0, mul_b_w[16:0]}),
        .product_o(n_hl_w)
    );
    edrv32_apm_gpu2_tile_s25xs18 u_n_hh (
        .clk_i(clk_i),
        .enable_i(1'b1),
        .a_i({18'b0, y_r[30:24]}),
        .b_i({3'b0, mul_b_w[31:17]}),
        .product_o(n_hh_w)
    );
    wire [63:0] n_prod_w;
    assign n_prod_w = {23'b0, n_ll_w[40:0]} + {8'b0, n_lh_w[38:0], 17'b0} +
        {9'b0, n_hl_w[30:0], 24'b0} + {1'b0, n_hh_w[21:0], 41'b0};
    // Partial products of y < 2^31 and an operand < 2^32 fit the slices used.
    wire [39:0] unused_n_w;
    assign unused_n_w = {n_ll_w[42:41], n_lh_w[42:39], n_hl_w[42:31], n_hh_w[42:22],
        n_prod_w[63]};
    // R(x/2^31).
    wire [32:0] n_round_w;
    assign n_round_w = n_prod_w[62:31] + {31'b0, n_prod_w[30]};
    wire [29:0] unused_round_w;
    assign unused_round_w = n_prod_w[29:0];
    always @(posedge clk_i) begin
        if (busy_r && cycle_r == 5'd7) y_r <= seed_w;
        // m*y products appear at 11 and 17: t = 2^32 - R(m*y/2^31).
        if (busy_r && (cycle_r == 5'd11 || cycle_r == 5'd17)) t_r <= 32'd0 - n_round_w[31:0];
        // y*t products appear at 14 and 20.
        if (busy_r && (cycle_r == 5'd14 || cycle_r == 5'd20)) y_r <= n_round_w[30:0];
    end
    wire [1:0] unused_n_round_w;
    assign unused_n_round_w = n_round_w[32:31];

    // ---------------------------------------------------------------- cycles 1-5: line terms
    // Microarchitecture 5.6 (model raster.diamond): u = X+Y, v = X-Y; covered pixels have
    // 16(x+y)+16 in [min(ua,ub)-8, max(ua,ub)+8), 16(x-y) in [min(va,vb)-8, max(va,vb)+8),
    // are not the end pixel, and (when du, dv != 0) c1 - sE >= 0 and c2 + sE >= 0 with
    // E = E_ab, c = 8*max(|dx|,|dy|) - 1 + T, s = sign(du)*sign(dv).
    reg signed [20:0] ln_ua_r;
    reg signed [20:0] ln_ub_r;
    reg signed [20:0] ln_va_r;
    reg signed [20:0] ln_vb_r;
    reg signed [13:0] ln_tsum_r;
    reg signed [13:0] ln_tdiff_r;
    reg [17:0] ln_adx_r;
    reg [17:0] ln_ady_r;
    reg ln_band_r;
    always @(posedge clk_i) begin
        if (busy_r && cycle_r == 5'd1) begin
            ln_ua_r <= {ax_r[19], ax_r[19:0]} + {ay_r[19], ay_r[19:0]};
            ln_ub_r <= {bx_r[19], bx_r[19:0]} + {by_r[19], by_r[19:0]};
            ln_va_r <= {ax_r[19], ax_r[19:0]} - {ay_r[19], ay_r[19:0]};
            ln_vb_r <= {bx_r[19], bx_r[19:0]} - {by_r[19], by_r[19:0]};
            ln_tsum_r <= {2'b0, tx_r} + {2'b0, ty_r};
            ln_tdiff_r <= {2'b0, tx_r} - {2'b0, ty_r};
            ln_adx_r <= dx1_r[17] ? 18'd0 - dx1_r : dx1_r;
            ln_ady_r <= dy1_r[17] ? 18'd0 - dy1_r : dy1_r;
            // sign(du) for du = dx+dy != 0: the sign of the larger magnitude; dv likewise.
            ln_band_r <= dx1_r != (18'd0 - dy1_r) && dx1_r != dy1_r;
        end
    end
    wire ln_dx_big_w;
    assign ln_dx_big_w = ln_adx_r > ln_ady_r;
    reg signed [20:0] ln_umin_r;
    reg signed [20:0] ln_umax_r;
    reg signed [20:0] ln_vmin_r;
    reg signed [20:0] ln_vmax_r;
    reg [21:0] ln_w_r;
    reg ln_t1_r;
    reg ln_t2_r;
    reg ln_s_r;
    // |du| vs |dv| (= |dx+dy| vs |dx-dy|): greater when dx, dy are nonzero with one sign.
    wire ln_dx0_w;
    wire ln_dy0_w;
    assign ln_dx0_w = dx1_r == 18'd0;
    assign ln_dy0_w = dy1_r == 18'd0;
    wire ln_du_gt_w;
    wire ln_du_eq_w;
    assign ln_du_eq_w = ln_dx0_w || ln_dy0_w;
    assign ln_du_gt_w = !ln_du_eq_w && dx1_r[17] == dy1_r[17];
    // Signs of du, dv (negative): the operand of larger magnitude decides.
    wire ln_su_neg_w;
    wire ln_sv_neg_w;
    assign ln_su_neg_w = ln_dx_big_w ? dx1_r[17] : dy1_r[17];
    assign ln_sv_neg_w = ln_dx_big_w ? dx1_r[17] : !dy1_r[17] && !ln_dy0_w;
    always @(posedge clk_i) begin
        if (busy_r && cycle_r == 5'd2) begin
            ln_umin_r <= ln_ua_r < ln_ub_r ? ln_ua_r : ln_ub_r;
            ln_umax_r <= ln_ua_r < ln_ub_r ? ln_ub_r : ln_ua_r;
            ln_vmin_r <= ln_va_r < ln_vb_r ? ln_va_r : ln_vb_r;
            ln_vmax_r <= ln_va_r < ln_vb_r ? ln_vb_r : ln_va_r;
            ln_w_r <= {ln_dx_big_w ? ln_adx_r : ln_ady_r, 3'b0} - 22'd1;
            ln_s_r <= ln_su_neg_w != ln_sv_neg_w;
            // T1/T2 by the signs of du, dv and |du| vs |dv| (Du, Dv).
            case ({ln_su_neg_w, ln_sv_neg_w})
                2'b00: begin
                    ln_t1_r <= !ln_du_gt_w && !ln_du_eq_w ? 1'b0 : 1'b1;
                    ln_t2_r <= !ln_du_gt_w && !ln_du_eq_w;
                end
                2'b01: begin
                    ln_t1_r <= 1'b0;
                    ln_t2_r <= 1'b1;
                end
                2'b10: begin
                    ln_t1_r <= 1'b1;
                    ln_t2_r <= 1'b0;
                end
                default: begin
                    ln_t1_r <= !ln_du_gt_w && !ln_du_eq_w;
                    ln_t2_r <= ln_du_gt_w || ln_du_eq_w;
                end
            endcase
        end
    end
    // Bounds: klo = ceil((Umin-24)/16), khi = ceil((Umax-8)/16)-1, jlo = ceil((Vmin-8)/16),
    // jhi = ceil((Vmax+8)/16)-1, ke = ceil((ub-24)/16), je = ceil((vb-8)/16); then minus
    // the tile's x+y / x-y and saturated to signed8 (local x+y in [0,126], x-y in [-63,63]).
    // (no wire array with a loop index: PDS DRC-0006)
    wire signed [20:0] ln_q0_w;
    wire signed [20:0] ln_q1_w;
    wire signed [20:0] ln_q2_w;
    wire signed [20:0] ln_q3_w;
    wire signed [20:0] ln_q4_w;
    wire signed [20:0] ln_q5_w;
    assign ln_q0_w = (ln_umin_r - 21'sd9) >>> 4;
    assign ln_q1_w = (ln_umax_r - 21'sd9) >>> 4;
    assign ln_q2_w = (ln_vmin_r + 21'sd7) >>> 4;
    assign ln_q3_w = (ln_vmax_r + 21'sd7) >>> 4;
    assign ln_q4_w = (ln_ub_r - 21'sd9) >>> 4;
    assign ln_q5_w = (ln_vb_r + 21'sd7) >>> 4;
    wire [23:0] unused_ln_q_w;
    assign unused_ln_q_w = {ln_q0_w[20:17], ln_q1_w[20:17], ln_q2_w[20:17], ln_q3_w[20:17],
        ln_q4_w[20:17], ln_q5_w[20:17]};
    reg signed [16:0] ln_k_r [0:5];
    always @(posedge clk_i) begin
        if (busy_r && cycle_r == 5'd3) begin
            ln_k_r[0] <= ln_q0_w[16:0];
            ln_k_r[1] <= ln_q1_w[16:0];
            ln_k_r[2] <= ln_q2_w[16:0];
            ln_k_r[3] <= ln_q3_w[16:0];
            ln_k_r[4] <= ln_q4_w[16:0];
            ln_k_r[5] <= ln_q5_w[16:0];
        end
        if (busy_r && cycle_r == 5'd4) begin
            ln_k_r[0] <= ln_k_r[0] - {{3{ln_tsum_r[13]}}, ln_tsum_r};
            ln_k_r[1] <= ln_k_r[1] - {{3{ln_tsum_r[13]}}, ln_tsum_r};
            ln_k_r[2] <= ln_k_r[2] - {{3{ln_tdiff_r[13]}}, ln_tdiff_r};
            ln_k_r[3] <= ln_k_r[3] - {{3{ln_tdiff_r[13]}}, ln_tdiff_r};
            ln_k_r[4] <= ln_k_r[4] - {{3{ln_tsum_r[13]}}, ln_tsum_r};
            ln_k_r[5] <= ln_k_r[5] - {{3{ln_tdiff_r[13]}}, ln_tdiff_r};
        end
    end
    function [7:0] sat8;
        input signed [16:0] v_i;
        begin
            sat8 = (v_i > 17'sd127) ? 8'd127 : (v_i < -17'sd128) ? 8'h80 : v_i[7:0];
        end
    endfunction
    reg [47:0] ln_bounds_r;
    always @(posedge clk_i) begin
        if (busy_r && cycle_r == 5'd5) begin
            ln_bounds_r <= {sat8(ln_k_r[5]), sat8(ln_k_r[4]), sat8(ln_k_r[3]), sat8(ln_k_r[2]),
                sat8(ln_k_r[1]), sat8(ln_k_r[0])};
        end
    end

    // ---------------------------------------------------------------- cycle 8: edges
    // Positive order: (a,b,c) or (a,c,b) when the area is negative; then the edges are
    // a->c = -E_ca, c->b = -E_bc, b->a = -E_ab. Edge v->w with delta D = w-v is top-left when
    // Dy < 0 or (Dy = 0 and Dx > 0); its steps are x -16*Dy, y 16*Dx.
    //   edge 0: D = d1 (swap: d2); edge 1: D = d3 (swap: -d3); edge 2: D = -d2 (swap: -d1).
    function top_left;
        input [17:0] dx_i;
        input [17:0] dy_i;
        input neg_i;
        begin
            if (dy_i == 18'd0) begin
                top_left = dx_i != 18'd0 && (dx_i[17] == neg_i);
            end else begin
                top_left = dy_i[17] != neg_i;
            end
        end
    endfunction
    wire [17:0] ex0_w;
    wire [17:0] ey0_w;
    wire [17:0] ex2_w;
    wire [17:0] ey2_w;
    assign ex0_w = swap_w ? dx2_r : dx1_r;
    assign ey0_w = swap_w ? dy2_r : dy1_r;
    assign ex2_w = swap_w ? dx1_r : dx2_r;
    assign ey2_w = swap_w ? dy1_r : dy2_r;
    wire tl0_w;
    wire tl1_w;
    wire tl2_w;
    assign tl0_w = top_left(ex0_w, ey0_w, 1'b0);
    assign tl1_w = top_left(dx3_r, dy3_r, swap_w);
    assign tl2_w = top_left(ex2_w, ey2_w, 1'b1);
    // E - !tl, or -E - !tl = ~E + tl under swap.
    wire [36:0] e0_w;
    wire [36:0] e1_w;
    wire [36:0] e2_w;
    assign e0_w = swap_w ? (~eca_r[36:0] + {36'b0, tl0_w}) : (eab_r[36:0] + {37{!tl0_w}});
    assign e1_w = swap_w ? (~ebc_r[36:0] + {36'b0, tl1_w}) : (ebc_r[36:0] + {37{!tl1_w}});
    assign e2_w = swap_w ? (~eab_r[36:0] + {36'b0, tl2_w}) : (eca_r[36:0] + {37{!tl2_w}});
    wire [2:0] unused_edge_w;
    assign unused_edge_w = {eab_r[37], ebc_r[37], eca_r[37]};
    wire [21:0] dx3_neg_w;
    wire [21:0] dy3_neg_w;
    assign dx3_neg_w = 22'd0 - {dx3_r, 4'b0};
    assign dy3_neg_w = 22'd0 - {dy3_r, 4'b0};
    // Line band edges: e0 = c1 - sE, e1 = c2 + sE (s = -1 when ln_s_r); their steps are
    // -s and +s times the E_ab steps (x -16dy, y 16dx). Without a band (45-degree lines)
    // and for points the edges are 0 with no steps.
    wire [36:0] ln_c1_w;
    wire [36:0] ln_c2_w;
    assign ln_c1_w = {15'd0, ln_w_r} + {36'd0, ln_t1_r};
    assign ln_c2_w = {15'd0, ln_w_r} + {36'd0, ln_t2_r};
    wire [36:0] ln_e0_w;
    wire [36:0] ln_e1_w;
    assign ln_e0_w = ln_s_r ? ln_c1_w + eab_r[36:0] : ln_c1_w - eab_r[36:0];
    assign ln_e1_w = ln_s_r ? ln_c2_w - eab_r[36:0] : ln_c2_w + eab_r[36:0];
    wire [21:0] ln_ex_w;
    wire [21:0] ln_ey_w;
    assign ln_ex_w = 22'd0 - {dy1_r, 4'b0};
    assign ln_ey_w = {dx1_r, 4'b0};
    wire [21:0] ln_nex_w;
    wire [21:0] ln_ney_w;
    assign ln_nex_w = {dy1_r, 4'b0};
    assign ln_ney_w = 22'd0 - {dx1_r, 4'b0};
    reg [110:0] edge_r;
    reg [65:0] step_x_r;
    reg [65:0] step_y_r;
    reg swap_r;
    reg out_line_r;
    reg out_smooth_r;
    always @(posedge clk_i) begin
        if (busy_r && cycle_r == 5'd8) begin
            out_line_r <= line_r;
            out_smooth_r <= smooth_r;
            if (line_r) begin
                // Edge 2 carries the bounds: value field {jhi, jlo, khi, klo}, x step {je, ke}.
                edge_r <= {5'd0, ln_bounds_r[31:0], ln_band_r ? ln_e1_w : 37'd0,
                    ln_band_r ? ln_e0_w : 37'd0};
                step_x_r <= {6'd0, ln_bounds_r[47:32], !ln_band_r ? 22'd0 :
                    ln_s_r ? ln_nex_w : ln_ex_w, !ln_band_r ? 22'd0 :
                    ln_s_r ? ln_ex_w : ln_nex_w};
                step_y_r <= {22'd0, !ln_band_r ? 22'd0 : ln_s_r ? ln_ney_w : ln_ey_w,
                    !ln_band_r ? 22'd0 : ln_s_r ? ln_ey_w : ln_ney_w};
            end else if (point_r) begin
                edge_r <= {13'd0, pya_r[11:0], pxa_r[11:0], 74'd0};
                step_x_r <= 66'd0;
                step_y_r <= 66'd0;
            end else begin
                edge_r <= {e2_w, e1_w, e0_w};
                step_x_r <= {ey2_w, 4'b0, swap_w ? {dy3_r, 4'b0} : dy3_neg_w,
                    22'd0 - {ey0_w, 4'b0}};
                step_y_r <= {22'd0 - {ex2_w, 4'b0}, swap_w ? dx3_neg_w : {dx3_r, 4'b0}, ex0_w,
                    4'b0};
            end
            swap_r <= swap_w;
        end
    end

    assign out_empty_o = empty_r;
    assign out_swap_o = swap_r;
    assign out_dx1_o = swap_r ? dx2_r : dx1_r;
    assign out_dy1_o = swap_r ? dy2_r : dy1_r;
    assign out_dx2_o = swap_r ? dx1_r : dx2_r;
    assign out_dy2_o = swap_r ? dy1_r : dy2_r;
    assign out_inv_m_o = {2'b0, y_r};
    assign out_inv_e_o = 12'hfe1 - {6'b0, k_r};
    assign out_ox_sign_o = ox_r[18];
    assign out_ox_mag_o = ox_r[18] ? (18'd0 - ox_r[17:0]) : ox_r[17:0];
    assign out_oy_sign_o = oy_r[18];
    assign out_oy_mag_o = oy_r[18] ? (18'd0 - oy_r[17:0]) : oy_r[17:0];
    assign out_rx_tex_o = rx_tex_r;
    assign out_ry_tex_o = ry_tex_r;
    assign out_rx_fix_o = rx_fix_r;
    assign out_ry_fix_o = ry_fix_r;
    assign out_qx0_o = cx0_r[5:1];
    assign out_qy0_o = cy0_r[5:1];
    assign out_qx1_o = cx1_r[5:1];
    assign out_qy1_o = cy1_r[5:1];
    assign out_clip_x0_o = cx0_r;
    assign out_clip_y0_o = cy0_r;
    assign out_clip_x1_o = cx1_r;
    assign out_clip_y1_o = cy1_r;
    assign out_line_o = out_line_r;
    assign out_smooth_o = out_smooth_r;
    assign out_edge_o = edge_r;
    assign out_step_x_o = step_x_r;
    assign out_step_y_o = step_y_r;
endmodule
