// FP32 FMA lane test: one operation per clock from a vector file, results compared in
// order against the model after the fixed latency. Prints PASS or FAIL.
module tb;
    reg clk = 1'b0;
    reg rst_n = 1'b0;
    always #5 clk = !clk;

    reg in_valid = 1'b0;
    reg [31:0] in_a = 32'd0;
    reg [31:0] in_b = 32'd0;
    reg [31:0] in_c = 32'd0;
    wire out_valid;
    wire [31:0] out_data;

    edrv32_gpu2_geom_fma dut (
        .clk_i(clk),
        .rst_n_i(rst_n),
        .in_valid_i(in_valid),
        .in_a_i(in_a),
        .in_b_i(in_b),
        .in_c_i(in_c),
        .out_valid_o(out_valid),
        .out_data_o(out_data)
    );

    integer vf;
    integer fields;
    integer total;
    integer sent = 0;
    integer seen = 0;
    reg [31:0] qa [0:262143];
    reg [31:0] qb [0:262143];
    reg [31:0] qc [0:262143];
    reg [31:0] qe [0:262143];
    string dir;
    reg [31:0] a;
    reg [31:0] b;
    reg [31:0] c;
    reg [31:0] e;
    integer i;

    initial begin
        if (!$value$plusargs("DIR=%s", dir)) dir = "build/gpu2rw/geom_fma";
        vf = $fopen({dir, "/vectors.txt"}, "r");
        fields = $fscanf(vf, "%d", total);
        for (i = 0; i < total; i = i + 1) begin
            fields = $fscanf(vf, "%h %h %h %h", a, b, c, e);
            qa[i] = a;
            qb[i] = b;
            qc[i] = c;
            qe[i] = e;
        end
        repeat (3) @(posedge clk);
        rst_n <= 1'b1;
        @(posedge clk);
        while (sent < total) begin
            // Random idle clocks between operations.
            if (($random & 7) != 0) begin
                in_valid <= 1'b1;
                in_a <= qa[sent];
                in_b <= qb[sent];
                in_c <= qc[sent];
                sent = sent + 1;
            end else begin
                in_valid <= 1'b0;
                in_a <= $random;
                in_b <= $random;
                in_c <= $random;
            end
            @(posedge clk);
        end
        in_valid <= 1'b0;
        repeat (20) @(posedge clk);
        if (seen != total) begin
            $display("FAIL fma results=%0d expected=%0d", seen, total);
            $fatal(1);
        end
        $display("PASS fma operations=%0d", total);
        $finish;
    end

    always @(posedge clk) begin
        if (out_valid) begin
            if (out_data !== qe[seen]) begin
                $display("FAIL fma index=%0d a=%08x b=%08x c=%08x expect=%08x got=%08x",
                    seen, qa[seen], qb[seen], qc[seen], qe[seen], out_data);
                $fatal(1);
            end
            seen = seen + 1;
        end
    end
endmodule
