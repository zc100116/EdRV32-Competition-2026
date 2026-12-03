// N48 normalization: exact reference fields and fixed two-edge latency, back to back.
module tb;
    reg clk = 1'b0;
    always #5 clk = !clk;
    reg sign_i;
    reg [80:0] mag_i;
    reg [11:0] exp_i;
    wire sign_o;
    wire [46:0] mag_o;
    wire [11:0] exp_o;
    edrv32_gpu2_tile_norm48 dut (
        .clk_i(clk),
        .sign_i(sign_i),
        .mag_i(mag_i),
        .exp_i(exp_i),
        .sign_o(sign_o),
        .mag_o(mag_o),
        .exp_o(exp_o)
    );
    reg [59:0] expected [0:599];
    reg ref_sign;
    reg [46:0] ref_mag;
    reg [11:0] ref_exp;
    integer count;
    integer file;
    integer n;
    string dir;
    initial begin
        if (!$value$plusargs("DIR=%s", dir)) $fatal(1, "FAIL missing DIR");
        file = $fopen({dir, "/vectors.txt"}, "r");
        if ($fscanf(file, "%d", count) != 1) $fatal(1, "FAIL vector count");
        @(negedge clk);
        for (n = 0; n < count + 1; n = n + 1) begin
            if (n < count) begin
                if ($fscanf(file, "%h %h %h %h %h %h", sign_i, mag_i, exp_i,
                    ref_sign, ref_mag, ref_exp) != 6) $fatal(1, "FAIL vector %0d", n);
                expected[n] = {ref_sign, ref_mag, ref_exp};
            end
            @(negedge clk);
            if (n >= 1 && {sign_o, mag_o, exp_o} !== expected[n-1])
                $fatal(1, "FAIL vector=%0d t=%0t got=%h expected=%h", n-1, $time,
                    {sign_o, mag_o, exp_o}, expected[n-1]);
        end
        $display("PASS norm48 %0d vectors", count);
        $finish;
    end
endmodule
