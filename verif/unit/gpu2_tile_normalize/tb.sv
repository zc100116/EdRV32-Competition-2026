// File: tb.sv
// Spec: gpu-v2-testplan VT10, signed60 to P18 normalization.
// Description: Directed ties, zeros, signs and random bitwise comparisons.
// Clock domain: simulated clk_gpu.
module tb;
    reg clk_i = 1'b0;
    always #5 clk_i = !clk_i;
    reg rst_n_i = 1'b0;
    reg valid_i = 1'b0;
    reg [59:0] mantissa_i;
    reg [9:0] exponent_i;
    wire valid_o;
    wire [28:0] normal_o;
    edrv32_gpu2_tile_normalize u_dut (.*);
    reg [28:0] expected_r [0:8191];
    reg [3:0] expected_valid_r = 4'b0;
    integer fd;
    integer fields;
    integer count;
    integer sent = 0;
    integer received = 0;
    always @(posedge clk_i) begin
        if (rst_n_i) begin
            expected_valid_r = {expected_valid_r[2:0], valid_i};
            #1;
            if (valid_o !== expected_valid_r[3]) $fatal(1, "normalization validity latency");
            if (valid_o) begin
                if (normal_o !== expected_r[received])
                    $fatal(1, "N18 index=%0d got=%h expected=%h t=%0t", received,
                        normal_o, expected_r[received], $time);
                received = received+1;
            end
        end
    end
    initial begin
        repeat (3) @(negedge clk_i);
        rst_n_i = 1'b1;
        fd = $fopen("build/grt/normalize/vectors.txt", "r");
        if (fd == 0) $fatal(1, "missing normalization vectors");
        fields = $fscanf(fd, "%d", count);
        if (fields != 1) $fatal(1, "missing normalization count");
        for (integer k = 0; k < count; k = k+1) begin
            fields = $fscanf(fd, "%h %h %h", mantissa_i, exponent_i, expected_r[sent]);
            if (fields != 3) $fatal(1, "missing normalization vector index=%0d", k);
            valid_i = 1'b1;
            sent = sent+1;
            @(negedge clk_i);
            if (k % 17 == 16) begin
                valid_i = 1'b0;
                @(negedge clk_i);
            end
        end
        valid_i = 1'b0;
        repeat (5) @(negedge clk_i);
        if (received != count) $fatal(1, "normalization lost results %0d/%0d", received, count);
        $fclose(fd);
        $display("PASS N18=%0d latency=4 II=1", received);
        $finish;
    end
endmodule
