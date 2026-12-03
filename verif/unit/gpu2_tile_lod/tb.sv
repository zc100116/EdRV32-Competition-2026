// LOD unit test: quads of four pixels with random gaps; lambdas compared in order against
// tools/gpu/model/v2/persp.lod (saturated to 13 bits). Prints PASS or FAIL.
module tb;
    reg clk = 1'b0;
    reg rst_n = 1'b0;
    always #5 clk = !clk;

    reg valid;
    reg [1:0] index;
    reg u_sign;
    reg [17:0] u_mag;
    reg [11:0] u_exp;
    reg v_sign;
    reg [17:0] v_mag;
    reg [11:0] v_exp;
    reg [3:0] width_log2;
    reg [3:0] height_log2;
    wire lod_valid;
    wire [12:0] lod;

    edrv32_gpu2_tile_lod dut (
        .clk_i(clk),
        .rst_n_i(rst_n),
        .flush_i(1'b0),
        .valid_i(valid),
        .index_i(index),
        .u_sign_i(u_sign),
        .u_mag_i(u_mag),
        .u_exp_i(u_exp),
        .v_sign_i(v_sign),
        .v_mag_i(v_mag),
        .v_exp_i(v_exp),
        .width_log2_i(width_log2),
        .height_log2_i(height_log2),
        .lod_valid_o(lod_valid),
        .lod_o(lod)
    );

    localparam MAX = 100000;
    reg [31:0] pix [0:MAX-1][0:7];
    reg [3:0] lw [0:MAX-1];
    reg [3:0] lh [0:MAX-1];
    reg [12:0] expected [0:MAX-1];
    integer count;
    integer sent;
    integer got;
    integer file;
    integer i;
    integer p;
    integer seed;
    reg [31:0] f [0:26];
    string dir;

    initial begin
        if (!$value$plusargs("DIR=%s", dir)) dir = ".";
        if (!$value$plusargs("SEED=%d", seed)) seed = 1;
        file = $fopen({dir, "/vectors.txt"}, "r");
        if ($fscanf(file, "%d", count) != 1) $fatal(1, "FAIL bad vectors");
        for (i = 0; i < count; i = i + 1) begin
            for (p = 0; p < 27; p = p + 1) begin
                if ($fscanf(file, "%h", f[p]) != 1) $fatal(1, "FAIL bad vector %0d", i);
            end
            lw[i] = f[0][3:0];
            lh[i] = f[1][3:0];
            expected[i] = f[2][12:0];
            for (p = 0; p < 8; p = p + 1) begin
                pix[i][p] = {f[3+3*p][0], f[4+3*p][17:0], f[5+3*p][11:0]};
            end
        end
        i = $urandom(seed);
        valid = 1'b0;
        sent = 0;
        got = 0;
        repeat (3) @(posedge clk);
        rst_n = 1'b1;
        @(negedge clk);
        while (sent < count) begin
            p = 0;
            while (p < 4) begin
                if ($urandom % 5 != 0) begin
                    valid <= 1'b1;
                    index <= p[1:0];
                    {u_sign, u_mag, u_exp} <= pix[sent][2*p];
                    {v_sign, v_mag, v_exp} <= pix[sent][2*p+1];
                    width_log2 <= lw[sent];
                    height_log2 <= lh[sent];
                    p = p + 1;
                end else begin
                    valid <= 1'b0;
                end
                @(negedge clk);
            end
            sent = sent + 1;
        end
        valid <= 1'b0;
        repeat (20) @(negedge clk);
        if (got != count) $fatal(1, "FAIL got %0d of %0d", got, count);
        $display("PASS lod %0d quads", count);
        $finish;
    end

    always @(posedge clk) begin
        if (rst_n && lod_valid) begin
            if (lod !== expected[got]) begin
                $display("FAIL quad %0d at %0t: lod %h expected %h", got, $time, lod,
                         expected[got]);
                $fatal(1);
            end
            got = got + 1;
        end
    end
endmodule
