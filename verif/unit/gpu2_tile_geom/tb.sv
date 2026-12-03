// Triangle geometry test: one triangle at a time with random output backpressure; every
// output compared against the model context and raster parameters. Prints PASS or FAIL.
module tb;
    reg clk = 1'b0;
    reg rst_n = 1'b0;
    always #5 clk = !clk;

    reg in_valid = 1'b0;
    wire in_ready;
    reg [31:0] v [0:5];
    reg [11:0] f [0:8];
    reg out_ready = 1'b0;
    wire out_valid;
    wire out_empty;
    wire out_swap;
    wire [17:0] dx1;
    wire [17:0] dy1;
    wire [17:0] dx2;
    wire [17:0] dy2;
    wire [32:0] inv_m;
    wire [11:0] inv_e;
    wire ox_sign;
    wire [17:0] ox_mag;
    wire oy_sign;
    wire [17:0] oy_mag;
    wire [12:0] rx_tex;
    wire [12:0] ry_tex;
    wire [12:0] rx_fix;
    wire [12:0] ry_fix;
    wire [4:0] qx0;
    wire [4:0] qy0;
    wire [4:0] qx1;
    wire [4:0] qy1;
    wire [5:0] cx0;
    wire [5:0] cy0;
    wire [5:0] cx1;
    wire [5:0] cy1;
    wire [110:0] edges;
    wire [65:0] step_x;
    wire [65:0] step_y;

    edrv32_gpu2_tile_geom dut (
        .clk_i(clk),
        .rst_n_i(rst_n),
        .flush_i(1'b0),
        .in_valid_i(in_valid),
        .in_ready_o(in_ready),
        .ax_i(v[0]),
        .ay_i(v[1]),
        .bx_i(v[2]),
        .by_i(v[3]),
        .cx_i(v[4]),
        .cy_i(v[5]),
        .kind_i(2'd0),
        .tile_x_i(f[0]),
        .tile_y_i(f[1]),
        .target_w_i(f[2]),
        .target_h_i(f[3]),
        .scissor_en_i(f[4][0]),
        .scissor_x_i(f[5]),
        .scissor_y_i(f[6]),
        .scissor_w_i(f[7]),
        .scissor_h_i(f[8]),
        .out_valid_o(out_valid),
        .out_ready_i(out_ready),
        .out_empty_o(out_empty),
        .out_swap_o(out_swap),
        .out_line_o(),
        .out_dx1_o(dx1),
        .out_dy1_o(dy1),
        .out_dx2_o(dx2),
        .out_dy2_o(dy2),
        .out_inv_m_o(inv_m),
        .out_inv_e_o(inv_e),
        .out_ox_sign_o(ox_sign),
        .out_ox_mag_o(ox_mag),
        .out_oy_sign_o(oy_sign),
        .out_oy_mag_o(oy_mag),
        .out_rx_tex_o(rx_tex),
        .out_ry_tex_o(ry_tex),
        .out_rx_fix_o(rx_fix),
        .out_ry_fix_o(ry_fix),
        .out_qx0_o(qx0),
        .out_qy0_o(qy0),
        .out_qx1_o(qx1),
        .out_qy1_o(qy1),
        .out_clip_x0_o(cx0),
        .out_clip_y0_o(cy0),
        .out_clip_x1_o(cx1),
        .out_clip_y1_o(cy1),
        .out_edge_o(edges),
        .out_step_x_o(step_x),
        .out_step_y_o(step_y)
    );

    integer file;
    integer count;
    integer i;
    integer k;
    integer seed;
    integer nonempty;
    reg [63:0] w [0:47];
    reg [255:0] got_ctx;
    reg [255:0] exp_ctx;
    string dir;

    initial begin
        if (!$value$plusargs("DIR=%s", dir)) dir = ".";
        if (!$value$plusargs("SEED=%d", seed)) seed = 1;
        file = $fopen({dir, "/vectors.txt"}, "r");
        if ($fscanf(file, "%d", count) != 1) $fatal(1, "FAIL bad vectors");
        k = $urandom(seed);
        nonempty = 0;
        repeat (3) @(posedge clk);
        rst_n = 1'b1;
        @(negedge clk);
        for (i = 0; i < count; i = i + 1) begin
            for (k = 0; k < 16; k = k + 1) begin
                if ($fscanf(file, "%h", w[k]) != 1) $fatal(1, "FAIL bad vector %0d", i);
            end
            if (w[15] == 0) begin
                for (k = 16; k < 48; k = k + 1) begin
                    if ($fscanf(file, "%h", w[k]) != 1) $fatal(1, "FAIL bad vector %0d", i);
                end
            end
            for (k = 0; k < 6; k = k + 1) v[k] = w[k][31:0];
            for (k = 0; k < 9; k = k + 1) f[k] = w[6+k][11:0];
            // The unit is idle here (previous result consumed), so the next edge takes it.
            if (!in_ready) $fatal(1, "FAIL busy before triangle %0d", i);
            in_valid <= 1'b1;
            @(negedge clk);
            in_valid <= 1'b0;
            while (!out_valid) @(negedge clk);
            repeat ($urandom % 3) @(negedge clk);
            if (out_empty !== w[15][0]) $fatal(1, "FAIL %0d empty %b exp %h", i, out_empty, w[15]);
            if (!out_empty) begin
                nonempty = nonempty + 1;
                got_ctx = {out_swap, dx1, dy1, dx2, dy2, inv_m, inv_e, ox_sign, ox_mag, oy_sign,
                           oy_mag, rx_tex, ry_tex, rx_fix, ry_fix, qx0, qy0, qx1, qy1, cx0, cy0,
                           cx1, cy1};
                exp_ctx = {w[16][0], w[17][17:0], w[18][17:0], w[19][17:0], w[20][17:0],
                           w[21][32:0], w[22][11:0], w[23][0], w[24][17:0], w[25][0],
                           w[26][17:0], w[27][12:0], w[28][12:0], w[29][12:0], w[30][12:0],
                           w[31][4:0], w[32][4:0], w[33][4:0], w[34][4:0], w[35][5:0],
                           w[36][5:0], w[37][5:0], w[38][5:0]};
                if (got_ctx !== exp_ctx) begin
                    $display("FAIL %0d context\n got %h\n exp %h", i, got_ctx, exp_ctx);
                    $fatal(1);
                end
                for (k = 0; k < 3; k = k + 1) begin
                    if (edges[k*37 +: 37] !== w[39+3*k][36:0] ||
                        step_x[k*22 +: 22] !== w[40+3*k][21:0] ||
                        step_y[k*22 +: 22] !== w[41+3*k][21:0]) begin
                        $display("FAIL %0d edge %0d: %h %h %h exp %h %h %h", i, k,
                                 edges[k*37 +: 37], step_x[k*22 +: 22], step_y[k*22 +: 22],
                                 w[39+3*k], w[40+3*k], w[41+3*k]);
                        $fatal(1);
                    end
                end
            end
            out_ready <= 1'b1;
            @(negedge clk);
            out_ready <= 1'b0;
        end
        $display("PASS geom %0d triangles (%0d nonempty)", count, nonempty);
        $finish;
    end
endmodule
