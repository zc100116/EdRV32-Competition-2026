// File: tb.sv
// Spec: gpu-v2-testplan VT10, P18 texture coordinates to four byte addresses.
// Description: Directed ties, zeros, signs and random bitwise comparisons.
// Clock domain: simulated clk_gpu.
module tb;
    reg clk_i = 1'b0;
    always #5 clk_i = !clk_i;
    reg rst_n_i = 1'b0;
    reg valid_i = 1'b0;
    reg [28:0] u_i;
    reg [28:0] v_i;
    reg [31:0] level_base_i;
    reg [3:0] level_log_width_i;
    reg [3:0] level_log_height_i;
    reg [2:0] format_i;
    reg clamp_s_i;
    reg clamp_t_i;
    reg linear_i;
    wire valid_o;
    wire [127:0] addresses_o;
    wire [7:0] fraction_s_o;
    wire [7:0] fraction_t_o;
    wire [2:0] format_o;
    wire linear_o;
    wire [147:0] code_o = {linear_o, format_o, fraction_t_o, fraction_s_o, addresses_o};
    edrv32_gpu2_tile_texture_address u_dut (.*);
    reg [147:0] expected_r [0:16383];
    reg [5:0] expected_valid_r = 6'b0;
    integer fd;
    integer fields;
    integer count;
    integer sent = 0;
    integer received = 0;
    always @(posedge clk_i) begin
        if (rst_n_i) begin
            expected_valid_r = {expected_valid_r[4:0], valid_i};
            #1;
            if (valid_o !== expected_valid_r[5]) $fatal(1, "texture coordinates validity latency");
            if (valid_o) begin
                if (code_o !== expected_r[received])
                    $fatal(1, "texture_coordinates index=%0d got=%h expected=%h t=%0t", received,
                        code_o, expected_r[received], $time);
                received = received+1;
            end
        end
    end
    initial begin
        repeat (3) @(negedge clk_i);
        rst_n_i = 1'b1;
        fd = $fopen("build/grt/texture_coordinates/vectors.txt", "r");
        if (fd == 0) $fatal(1, "missing texture coordinates vectors");
        fields = $fscanf(fd, "%d", count);
        if (fields != 1) $fatal(1, "missing texture coordinates count");
        for (integer k = 0; k < count; k = k+1) begin
            fields = $fscanf(fd, "%h %h %h %h %h %h %h %h %h %h", u_i, v_i, level_base_i,
                level_log_width_i, level_log_height_i, format_i, clamp_s_i, clamp_t_i,
                linear_i, expected_r[sent]);
            if (fields != 10) $fatal(1, "missing texture coordinates vector index=%0d", k);
            valid_i = 1'b1;
            sent = sent+1;
            @(negedge clk_i);
            if (k % 17 == 16) begin
                valid_i = 1'b0;
                @(negedge clk_i);
            end
        end
        valid_i = 1'b0;
        repeat (8) @(negedge clk_i);
        if (received != count) $fatal(1, "texture coordinates lost results %0d/%0d", received, count);
        $fclose(fd);
        $display("PASS texture_coordinates=%0d latency=6 II=1", received);
        $finish;
    end
endmodule
