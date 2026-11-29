// File: tb.sv
// Spec: gpu-v2-testplan VT10, normalized perspective coordinate products.
// Description: General signed Q, independent S/T exponents, ties and zero.
// Clock domain: simulated clk_gpu.
module tb;
    reg clk_i = 1'b0;
    always #5 clk_i = !clk_i;
    reg rst_n_i = 1'b0;
    reg valid_i = 1'b0;
    reg [28:0] s_i;
    reg [28:0] t_i;
    reg [28:0] inverse_i;
    wire valid_o;
    wire [28:0] u_o;
    wire [28:0] v_o;
    edrv32_gpu2_tile_coordinates18 u_dut (.*);
    reg [28:0] expected_u_r [0:8191];
    reg [28:0] expected_v_r [0:8191];
    reg [6:0] expected_valid_r = 7'b0;
    integer fd;
    integer fields;
    integer count;
    integer sent = 0;
    integer received = 0;
    always @(posedge clk_i) begin
        if (rst_n_i) begin
            expected_valid_r = {expected_valid_r[5:0], valid_i};
            #1;
            if (valid_o !== expected_valid_r[6]) $fatal(1, "coordinate validity latency");
            if (valid_o) begin
                if ({v_o,u_o} !== {expected_v_r[received],expected_u_r[received]})
                    $fatal(1, "coordinate index=%0d got=%h/%h expected=%h/%h t=%0t", received,
                        u_o, v_o, expected_u_r[received], expected_v_r[received], $time);
                received = received+1;
            end
        end
    end
    initial begin
        repeat (3) @(negedge clk_i);
        rst_n_i = 1'b1;
        fd = $fopen("build/grt/coordinates18/vectors.txt", "r");
        if (fd == 0) $fatal(1, "missing coordinate vectors");
        fields = $fscanf(fd, "%d", count);
        if (fields != 1) $fatal(1, "missing coordinate count");
        for (integer k = 0; k < count; k = k+1) begin
            fields = $fscanf(fd, "%h %h %h %h %h", s_i, t_i, inverse_i,
                expected_u_r[sent], expected_v_r[sent]);
            if (fields != 5) $fatal(1, "missing coordinate vector index=%0d", k);
            valid_i = 1'b1;
            sent = sent+1;
            @(negedge clk_i);
            if (k % 17 == 16) begin
                valid_i = 1'b0;
                @(negedge clk_i);
            end
        end
        valid_i = 1'b0;
        repeat (9) @(negedge clk_i);
        if (received != count) $fatal(1, "lost coordinates=%0d count=%0d", received, count);
        $fclose(fd);
        $display("PASS coordinates18=%0d latency=7 II=1", received);
        $finish;
    end
endmodule
