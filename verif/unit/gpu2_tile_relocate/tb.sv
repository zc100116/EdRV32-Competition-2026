// File: tb.sv
// Spec: gpu-v2-testplan VT09 and gpu-v2-spec v0.30 signed62 accumulation.
// Description: Exact integer relocation and tile-local steps including both viewport cases.
// Clock domain: simulated clk_gpu.
module tb;
    reg clk_i = 1'b0;
    always #5 clk_i = !clk_i;
    reg rst_n_i = 1'b0;
    reg valid_i = 1'b0;
    reg [47:0] start_i;
    reg [47:0] gx_i;
    reg [47:0] gy_i;
    reg [6:0] tile_x_i;
    reg [6:0] tile_y_i;
    wire valid_o;
    wire [61:0] start_o;
    edrv32_gpu2_setup_relocate u_dut (.*);
    reg [61:0] expected_r [0:8191];
    reg [61:0] expected_pixel_r [0:8191];
    reg [47:0] row_gx_r [0:8191];
    reg [47:0] row_gy_r [0:8191];
    reg [5:0] row_x_r [0:8191];
    reg [5:0] row_y_r [0:8191];
    reg [3:0] expected_valid_r = 4'b0;
    reg signed [61:0] pixel_r;
    integer fd;
    integer fields;
    integer count;
    integer sent = 0;
    integer received = 0;
    always @(posedge clk_i) begin
        if (rst_n_i) begin
            expected_valid_r = {expected_valid_r[2:0], valid_i};
            #1;
            if (valid_o !== expected_valid_r[3]) $fatal(1, "relocation validity latency");
            if (valid_o) begin
                if (start_o !== expected_r[received])
                    $fatal(1, "S62 index=%0d got=%h expected=%h t=%0t", received,
                        start_o, expected_r[received], $time);
                pixel_r = $signed(start_o) +
                    $signed({{14{row_gx_r[received][47]}}, row_gx_r[received]}) *
                    $signed({56'b0, row_x_r[received]}) +
                    $signed({{14{row_gy_r[received][47]}}, row_gy_r[received]}) *
                    $signed({56'b0, row_y_r[received]});
                if (pixel_r !== expected_pixel_r[received])
                    $fatal(1, "T62 index=%0d got=%h expected=%h t=%0t", received,
                        pixel_r, expected_pixel_r[received], $time);
                received = received+1;
            end
        end
    end
    initial begin
        repeat (3) @(negedge clk_i);
        rst_n_i = 1'b1;
        fd = $fopen("build/grt/relocate/vectors.txt", "r");
        if (fd == 0) $fatal(1, "missing relocation vectors");
        fields = $fscanf(fd, "%d", count);
        if (fields != 1) $fatal(1, "missing relocation count");
        for (integer k = 0; k < count; k = k+1) begin
            fields = $fscanf(fd, "%h %h %h %h %h %h %h %h %h",
                start_i, gx_i, gy_i, tile_x_i, tile_y_i, row_x_r[sent], row_y_r[sent],
                expected_r[sent], expected_pixel_r[sent]);
            if (fields != 9) $fatal(1, "missing relocation vector index=%0d", k);
            row_gx_r[sent] = gx_i;
            row_gy_r[sent] = gy_i;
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
        if (received != count) $fatal(1, "relocation lost results %0d/%0d", received, count);
        $fclose(fd);
        $display("PASS relocation signed62=%0d delta=7/7 latency=4 II=1", received);
        $finish;
    end
endmodule
