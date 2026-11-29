// File: tb.sv
// Spec: gpu-v2-testplan VT11, triangle edge datapath.
// Description: Compare every even-aligned pair against Python coverage.
// Clock domain: simulated clk_gpu.
module tb;
    reg clk_i = 1'b0;
    always #5 clk_i = !clk_i;
    reg rst_n_i = 1'b0;
    reg triangle_valid_i = 1'b0;
    wire triangle_ready_o;
    reg [66:0] edge0_i;
    reg [66:0] edge1_i;
    reg [66:0] edge2_i;
    reg [36:0] step_x0_i;
    reg [36:0] step_x1_i;
    reg [36:0] step_x2_i;
    reg [36:0] step_y0_i;
    reg [36:0] step_y1_i;
    reg [36:0] step_y2_i;
    reg [2:0] top_left_i;
    reg [4:0] tile_x_i;
    reg [4:0] tile_y_i;
    reg [11:0] target_w_i;
    reg [11:0] target_h_i;
    reg scissor_enable_i;
    reg [11:0] scissor_x_i;
    reg [11:0] scissor_y_i;
    reg [11:0] scissor_w_i;
    reg [11:0] scissor_h_i;
    wire pair_valid_o;
    reg pair_ready_i = 1'b0;
    wire [5:0] pair_x_o;
    wire [5:0] pair_y_o;
    wire [1:0] pair_covered_o;
    wire pair_last_o;
    reg gpu_stop_i = 1'b0;
    edrv32_gpu2_tile_raster u_dut (.*);
    integer fd;
    integer scanned;
    integer cases;
    integer expected;
    integer accepted;
    integer elapsed;
    integer first;
    reg [31:0] random_r = 32'h175493ab;
    reg [14:0] held_r;
    reg held_valid_r;

    initial begin
        fd = $fopen("build/grt/raster/vectors.txt", "r");
        if (fd == 0) $fatal(1, "missing raster vectors");
        scanned = $fscanf(fd, "%d", cases);
        if (scanned != 1) $fatal(1, "missing case count");
        repeat (3) @(negedge clk_i);
        rst_n_i = 1'b1;
        for (integer c = 0; c < cases; c = c+1) begin
            scanned = $fscanf(fd,
                "%h %h %h %h %h %h %h %h %h %h %h %h %h %h %h %h %h %h %h",
                edge0_i, edge1_i, edge2_i, step_x0_i, step_x1_i, step_x2_i,
                step_y0_i, step_y1_i, step_y2_i, top_left_i, tile_x_i, tile_y_i,
                target_w_i, target_h_i, scissor_enable_i,
                scissor_x_i, scissor_y_i, scissor_w_i, scissor_h_i);
            if (scanned != 19) $fatal(1, "missing header case=%0d", c);
            while (!triangle_ready_o) @(negedge clk_i);
            triangle_valid_i = 1'b1;
            @(negedge clk_i);
            triangle_valid_i = 1'b0;
            accepted = 0;
            elapsed = 0;
            first = -1;
            held_valid_r = 1'b0;
            while (accepted < 2048) begin
                random_r = {random_r[30:0], random_r[31] ^ random_r[21] ^
                    random_r[1] ^ random_r[0]};
                pair_ready_i = c < 2 ? 1'b1 : random_r[0] | random_r[2];
                @(posedge clk_i);
                if (held_valid_r && {pair_x_o, pair_y_o, pair_covered_o, pair_last_o}
                    !== held_r) $fatal(1, "changed while stalled case=%0d", c);
                held_valid_r = pair_valid_o && !pair_ready_i;
                held_r = {pair_x_o, pair_y_o, pair_covered_o, pair_last_o};
                if (pair_valid_o && pair_ready_i) begin
                    if (first < 0) first = elapsed;
                    scanned = $fscanf(fd, "%h", expected);
                    if (scanned != 1) $fatal(1, "missing expected pair case=%0d", c);
                    if (pair_x_o !== 6'(((accepted / 2) % 32)*2) ||
                        pair_y_o !== 6'((accepted / 64)*2 + accepted % 2) ||
                        pair_covered_o !== expected[1:0] ||
                        pair_last_o !== (accepted == 2047)) begin
                        $fatal(1, "case=%0d pair=%0d xy=%0d,%0d mask=%h expected=%h t=%0t",
                            c, accepted, pair_x_o, pair_y_o, pair_covered_o,
                            expected[1:0], $time);
                    end
                    accepted = accepted+1;
                end
                elapsed = elapsed+1;
                if (elapsed > 10000) $fatal(1, "pair timeout case=%0d", c);
                @(negedge clk_i);
            end
            if (c < 2 && elapsed-first != 2048)
                $fatal(1, "unexpected II elapsed=%0d first=%0d", elapsed, first);
            $display("raster case=%0d pairs=%0d cycles=%0d first=%0d", c,
                accepted, elapsed, first);
        end
        // Stop both an occupied output slot and an active traversal.
        pair_ready_i = 1'b0;
        while (!triangle_ready_o) @(negedge clk_i);
        triangle_valid_i = 1'b1;
        @(negedge clk_i);
        triangle_valid_i = 1'b0;
        repeat (4) @(negedge clk_i);
        gpu_stop_i = 1'b1;
        @(negedge clk_i);
        if (pair_valid_o || !triangle_ready_o) $fatal(1, "stop failed");
        $fclose(fd);
        $display("PASS raster cases=%0d", cases);
        $finish;
    end
endmodule
