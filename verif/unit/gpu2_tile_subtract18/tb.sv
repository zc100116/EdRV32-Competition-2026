// File: tb.sv
// Spec: gpu-v2-testplan VT10, guarded P18 subtraction.
// Description: Directed ties, zeros, signs and random bitwise comparisons.
// Clock domain: simulated clk_gpu.
module tb;
    reg clk_i = 1'b0;
    always #5 clk_i = !clk_i;
    reg rst_n_i = 1'b0;
    reg valid_i = 1'b0;
    reg [28:0] a_i;
    reg [28:0] b_i;
    wire valid_o;
    wire [28:0] difference_o;
    edrv32_gpu2_tile_subtract18 u_dut (.*);
    reg [28:0] expected_r [0:65535];
    reg [7:0] expected_valid_r = 8'b0;
    integer fd;
    integer fields;
    integer count;
    integer sent = 0;
    integer received = 0;
    always @(posedge clk_i) begin
        if (rst_n_i) begin
            expected_valid_r = {expected_valid_r[6:0], valid_i};
            #1;
            if (valid_o !== expected_valid_r[7]) $fatal(1, "P18 subtract validity latency");
            if (valid_o) begin
                if (difference_o !== expected_r[received])
                    $fatal(1, "subtract18 index=%0d got=%h expected=%h t=%0t", received,
                        difference_o, expected_r[received], $time);
                received = received+1;
            end
        end
    end
    initial begin
        repeat (3) @(negedge clk_i);
        rst_n_i = 1'b1;
        fd = $fopen("build/grt/subtract18/vectors.txt", "r");
        if (fd == 0) $fatal(1, "missing P18 subtract vectors");
        fields = $fscanf(fd, "%d", count);
        if (fields != 1) $fatal(1, "missing P18 subtract count");
        for (integer k = 0; k < count; k = k+1) begin
            fields = $fscanf(fd, "%h %h %h", a_i, b_i, expected_r[sent]);
            if (fields != 3) $fatal(1, "missing P18 subtract vector index=%0d", k);
            valid_i = 1'b1;
            sent = sent+1;
            @(negedge clk_i);
            if (k % 17 == 16) begin
                valid_i = 1'b0;
                @(negedge clk_i);
            end
        end
        valid_i = 1'b0;
        repeat (10) @(negedge clk_i);
        if (received != count) $fatal(1, "P18 subtract lost results %0d/%0d", received, count);
        $fclose(fd);
        $display("PASS subtract18=%0d latency=8 II=1", received);
        $finish;
    end
endmodule
