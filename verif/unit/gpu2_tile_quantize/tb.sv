// File: tb.sv
// Spec: gpu-v2-testplan VT10, signed62 BF to UNORM/depth and Q12 fog.
// Description: Directed ties, unit-interval boundaries and random bitwise comparisons.
// Clock domain: simulated clk_gpu.
module tb;
    reg clk_i = 1'b0;
    always #5 clk_i = !clk_i;
    reg rst_n_i = 1'b0;
    reg valid_i = 1'b0;
    reg [61:0] mantissa_i;
    reg [9:0] exponent_i;
    reg [1:0] kind_i;
    wire valid_o;
    wire [23:0] code_o;
    edrv32_gpu2_tile_quantize u_dut (.*);
    reg [23:0] expected_r [0:32767];
    reg [2:0] expected_valid_r = 3'b0;
    integer fd;
    integer fields;
    integer count;
    integer sent = 0;
    integer received = 0;
    always @(posedge clk_i) begin
        if (rst_n_i) begin
            expected_valid_r = {expected_valid_r[1:0], valid_i};
            #1;
            if (valid_o !== expected_valid_r[2]) $fatal(1, "quantization validity latency");
            if (valid_o) begin
                if (code_o !== expected_r[received])
                    $fatal(1, "quantize index=%0d got=%h expected=%h t=%0t", received,
                        code_o, expected_r[received], $time);
                received = received+1;
            end
        end
    end
    initial begin
        repeat (3) @(negedge clk_i);
        rst_n_i = 1'b1;
        fd = $fopen("build/grt/quantize/vectors.txt", "r");
        if (fd == 0) $fatal(1, "missing quantization vectors");
        fields = $fscanf(fd, "%d", count);
        if (fields != 1) $fatal(1, "missing quantization count");
        for (integer k = 0; k < count; k = k+1) begin
            fields = $fscanf(fd, "%h %h %h %h", mantissa_i, exponent_i, kind_i, expected_r[sent]);
            if (fields != 4) $fatal(1, "missing quantization vector index=%0d", k);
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
        if (received != count) $fatal(1, "quantization lost results %0d/%0d", received, count);
        $fclose(fd);
        $display("PASS quantize=%0d latency=3 II=1", received);
        $finish;
    end
endmodule
