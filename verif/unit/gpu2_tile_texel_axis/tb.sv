// File: tb.sv
// Spec: gpu-v2-testplan VT10, P18 Q8 texel axis addressing.
// Description: Directed ties, zeros, signs and random bitwise comparisons.
// Clock domain: simulated clk_gpu.
module tb;
    reg clk_i = 1'b0;
    always #5 clk_i = !clk_i;
    reg rst_n_i = 1'b0;
    reg valid_i = 1'b0;
    reg [28:0] coordinate_i;
    reg [3:0] log_size_i;
    reg clamp_i;
    reg linear_i;
    wire valid_o;
    wire [15:0] tap0_o;
    wire [15:0] tap1_o;
    wire [7:0] fraction_o;
    wire [39:0] code_o = {fraction_o, tap1_o, tap0_o};
    edrv32_gpu2_tile_texel_axis u_dut (.*);
    reg [39:0] expected_r [0:32767];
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
            if (valid_o !== expected_valid_r[3]) $fatal(1, "axis validity latency");
            if (valid_o) begin
                if (code_o !== expected_r[received])
                    $fatal(1, "texel_axis index=%0d got=%h expected=%h t=%0t", received,
                        code_o, expected_r[received], $time);
                received = received+1;
            end
        end
    end
    initial begin
        repeat (3) @(negedge clk_i);
        rst_n_i = 1'b1;
        fd = $fopen("build/grt/texel_axis/vectors.txt", "r");
        if (fd == 0) $fatal(1, "missing axis vectors");
        fields = $fscanf(fd, "%d", count);
        if (fields != 1) $fatal(1, "missing axis count");
        for (integer k = 0; k < count; k = k+1) begin
            fields = $fscanf(fd, "%h %h %h %h %h", coordinate_i, log_size_i, clamp_i, linear_i, expected_r[sent]);
            if (fields != 5) $fatal(1, "missing axis vector index=%0d", k);
            valid_i = 1'b1;
            sent = sent+1;
            @(negedge clk_i);
            if (k % 17 == 16) begin
                valid_i = 1'b0;
                @(negedge clk_i);
            end
        end
        valid_i = 1'b0;
        repeat (6) @(negedge clk_i);
        if (received != count) $fatal(1, "axis lost results %0d/%0d", received, count);
        $fclose(fd);
        $display("PASS texel_axis=%0d latency=4 II=1", received);
        $finish;
    end
endmodule
