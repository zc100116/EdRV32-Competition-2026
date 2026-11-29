// File: tb.sv
// Spec: gpu-v2-testplan VT10, complete helper-inclusive 2x2 LOD.
// Description: Two rows per quad, general Q, bubbles and large viewport regression.
// Clock domain: simulated clk_gpu.
module tb;
    reg clk_i = 1'b0;
    always #5 clk_i = !clk_i;
    reg rst_n_i = 1'b0;
    reg pair_valid_i = 1'b0;
    reg pair_row_i;
    reg [57:0] pair_u_i;
    reg [57:0] pair_v_i;
    reg [3:0] log_width_i;
    reg [3:0] log_height_i;
    wire quad_valid_o;
    wire [19:0] quad_lambda_o;
    edrv32_gpu2_tile_lod u_dut (.*);
    reg [19:0] expected_r [0:8191];
    reg [16:0] expected_valid_r = 17'b0;
    reg [28:0] coordinates_r [0:7];
    integer fd;
    integer fields;
    integer count;
    integer sent = 0;
    integer received = 0;
    always @(posedge clk_i) begin
        if (rst_n_i) begin
            expected_valid_r = {expected_valid_r[15:0], pair_valid_i && pair_row_i};
            #1;
            if (quad_valid_o !== expected_valid_r[16]) $fatal(1, "quad LOD validity latency");
            if (quad_valid_o) begin
                if (quad_lambda_o !== expected_r[received])
                    $fatal(1, "quad LOD index=%0d got=%h expected=%h t=%0t", received,
                        quad_lambda_o, expected_r[received], $time);
                received = received+1;
            end
        end
    end
    initial begin
        repeat (3) @(negedge clk_i);
        rst_n_i = 1'b1;
        fd = $fopen("build/grt/lod_quad/vectors.txt", "r");
        if (fd == 0) $fatal(1, "missing quad LOD vectors");
        fields = $fscanf(fd, "%d", count);
        if (fields != 1) $fatal(1, "missing quad LOD count");
        for (integer k = 0; k < count; k = k+1) begin
            fields = $fscanf(fd, "%h %h %h", log_width_i, log_height_i, expected_r[sent]);
            if (fields != 3) $fatal(1, "missing quad header index=%0d", k);
            for (integer c = 0; c < 8; c = c+1) begin
                fields = $fscanf(fd, "%h", coordinates_r[c]);
                if (fields != 1) $fatal(1, "missing quad coordinate %0d/%0d", k, c);
            end
            sent = sent+1;
            pair_valid_i = 1'b1;
            pair_row_i = 1'b0;
            pair_u_i = {coordinates_r[2], coordinates_r[0]};
            pair_v_i = {coordinates_r[3], coordinates_r[1]};
            @(negedge clk_i);
            if (k % 3 == 2) begin
                pair_valid_i = 1'b0;
                @(negedge clk_i);
            end
            pair_valid_i = 1'b1;
            pair_row_i = 1'b1;
            pair_u_i = {coordinates_r[6], coordinates_r[4]};
            pair_v_i = {coordinates_r[7], coordinates_r[5]};
            @(negedge clk_i);
        end
        pair_valid_i = 1'b0;
        repeat (19) @(negedge clk_i);
        if (received != count) $fatal(1, "lost quad LOD=%0d count=%0d", received, count);
        $fclose(fd);
        $display("PASS lod_quad=%0d latency_from_bottom=17 pair_II=1", received);
        $finish;
    end
endmodule
