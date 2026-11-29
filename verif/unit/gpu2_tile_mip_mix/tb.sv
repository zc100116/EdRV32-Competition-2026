// File: tb.sv
// Spec: gpu-v2-testplan VT10, two-level final mip interpolation.
// Description: Directed ties, zeros, signs and random bitwise comparisons.
// Clock domain: simulated clk_gpu.
module tb;
    reg clk_i = 1'b0;
    always #5 clk_i = !clk_i;
    reg rst_n_i = 1'b0;
    reg valid_i = 1'b0;
    reg [31:0] color0_i;
    reg [31:0] color1_i;
    reg [7:0] fraction_i;
    wire valid_o;
    wire [31:0] color_o;
    edrv32_gpu2_tile_mip_mix u_dut (.*);
    reg [31:0] expected_r [0:16383];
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
            if (valid_o !== expected_valid_r[3]) $fatal(1, "mip mixing validity latency");
            if (valid_o) begin
                if (color_o !== expected_r[received])
                    $fatal(1, "mip_mix index=%0d got=%h expected=%h t=%0t", received,
                        color_o, expected_r[received], $time);
                received = received+1;
            end
        end
    end
    initial begin
        repeat (3) @(negedge clk_i);
        rst_n_i = 1'b1;
        fd = $fopen("build/grt/mip_mix/vectors.txt", "r");
        if (fd == 0) $fatal(1, "missing mip mixing vectors");
        fields = $fscanf(fd, "%d", count);
        if (fields != 1) $fatal(1, "missing mip mixing count");
        for (integer k = 0; k < count; k = k+1) begin
            fields = $fscanf(fd, "%h %h %h %h", color0_i, color1_i, fraction_i, expected_r[sent]);
            if (fields != 4) $fatal(1, "missing mip mixing vector index=%0d", k);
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
        if (received != count) $fatal(1, "mip mixing lost results %0d/%0d", received, count);
        $fclose(fd);
        $display("PASS mip_mix=%0d latency=4 II=1", received);
        $finish;
    end
endmodule
