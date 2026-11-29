// File: tb.sv
// Spec: gpu-v2-spec 2.8, four-way cache set/tag arithmetic.
// Description: Exhaust every address high18 value, all three specified capacities.
// Clock domain: simulated clk_gpu.
module tb;
    reg clk_i = 1'b0;
    always #5 clk_i = !clk_i;
    reg rst_n_i = 1'b0;
    reg valid_i = 1'b0;
    reg [31:0] address_i;
    wire valid64_w;
    wire [9:0] set64_w;
    wire [17:0] tag64_w;
    edrv32_gpu2_tile_cache_index #(
        .CACHE_KIB(64)
    ) u_64 (
        .clk_i(clk_i), .rst_n_i(rst_n_i), .valid_i(valid_i), .address_i(address_i),
        .valid_o(valid64_w), .set_o(set64_w), .tag_o(tag64_w)
    );
    reg [27:0] expected64_r [0:262159];
    integer received64 = 0;
    wire valid128_w;
    wire [9:0] set128_w;
    wire [17:0] tag128_w;
    edrv32_gpu2_tile_cache_index #(
        .CACHE_KIB(128)
    ) u_128 (
        .clk_i(clk_i), .rst_n_i(rst_n_i), .valid_i(valid_i), .address_i(address_i),
        .valid_o(valid128_w), .set_o(set128_w), .tag_o(tag128_w)
    );
    reg [27:0] expected128_r [0:262159];
    integer received128 = 0;
    wire valid192_w;
    wire [9:0] set192_w;
    wire [17:0] tag192_w;
    edrv32_gpu2_tile_cache_index #(
        .CACHE_KIB(192)
    ) u_192 (
        .clk_i(clk_i), .rst_n_i(rst_n_i), .valid_i(valid_i), .address_i(address_i),
        .valid_o(valid192_w), .set_o(set192_w), .tag_o(tag192_w)
    );
    reg [27:0] expected192_r [0:262159];
    integer received192 = 0;
    reg [3:0] expected_valid_r = 4'b0;
    integer fd;
    integer fields;
    integer count;
    integer sent = 0;
    always @(posedge clk_i) begin
        if (rst_n_i) begin
            expected_valid_r = {expected_valid_r[2:0], valid_i};
            #1;
            if (valid64_w !== expected_valid_r[0])
                $fatal(1, "index64 validity latency");
            if (valid64_w) begin
                if ({tag64_w,set64_w} !== expected64_r[received64])
                    $fatal(1, "index64 index=%0d got=%h/%h expected=%h t=%0t", received64,
                        tag64_w, set64_w, expected64_r[received64], $time);
                received64 = received64+1;
            end
            if (valid128_w !== expected_valid_r[0])
                $fatal(1, "index128 validity latency");
            if (valid128_w) begin
                if ({tag128_w,set128_w} !== expected128_r[received128])
                    $fatal(1, "index128 index=%0d got=%h/%h expected=%h t=%0t", received128,
                        tag128_w, set128_w, expected128_r[received128], $time);
                received128 = received128+1;
            end
            if (valid192_w !== expected_valid_r[3])
                $fatal(1, "index192 validity latency");
            if (valid192_w) begin
                if ({tag192_w,set192_w} !== expected192_r[received192])
                    $fatal(1, "index192 index=%0d got=%h/%h expected=%h t=%0t", received192,
                        tag192_w, set192_w, expected192_r[received192], $time);
                received192 = received192+1;
            end
        end
    end
    initial begin
        repeat (3) @(negedge clk_i);
        rst_n_i = 1'b1;
        fd = $fopen("build/grt/cache_index/vectors.txt", "r");
        if (fd == 0) $fatal(1, "missing cache index vectors");
        fields = $fscanf(fd, "%d", count);
        if (fields != 1) $fatal(1, "missing cache index count");
        for (integer k = 0; k < count; k = k+1) begin
            fields = $fscanf(fd, "%h %h %h %h", address_i, expected64_r[sent],
                expected128_r[sent], expected192_r[sent]);
            if (fields != 4) $fatal(1, "missing index vector index=%0d", k);
            sent = sent+1;
            valid_i = 1'b1;
            @(negedge clk_i);
            if (k % 257 == 256) begin
                valid_i = 1'b0;
                @(negedge clk_i);
            end
        end
        valid_i = 1'b0;
        repeat (6) @(negedge clk_i);
        if (received64 != count || received128 != count || received192 != count)
            $fatal(1, "lost index64/128/192=%0d/%0d/%0d count=%0d", received64,
                received128, received192, count);
        $display("PASS cache_index=%0d capacities=64/128/192KiB latency=1/1/4 II=1", count);
        $finish;
    end
endmodule
