// File: tb.sv
// Spec: gpu-v2-testplan VT10, P18 reciprocal/normalization.
// Description: All P18 significands/signs; unsigned product bit-boundary checks.
// Clock domain: simulated clk_gpu.
module tb;
    reg clk_i = 1'b0;
    always #5 clk_i = !clk_i;
    reg rst_n_i = 1'b0;
    reg valid_i = 1'b0;
    reg [28:0] normal_i;
    wire valid_o;
    wire [28:0] inverse_o;
    reg [28:0] normal1_i;
    wire [28:0] inverse1_o;
    edrv32_gpu2_tile_inverse18_pair u_dut (
        .clk_i(clk_i), .rst_n_i(rst_n_i), .valid_i(valid_i), .valid_o(valid_o),
        .normal0_i(normal_i), .normal1_i(normal1_i),
        .inverse0_o(inverse_o), .inverse1_o(inverse1_o)
    );
    reg [17:0] a_i;
    reg [17:0] b_i;
    wire [35:0] product_o;
    edrv32_gpu2_tile_product18 u_product (.*);
    reg [28:0] expected_inverse_r [0:262144];
    reg [28:0] expected_inverse1_r [0:262144];
    reg [35:0] expected_product_r [0:262144];
    reg [13:0] expected_valid_r = 14'b0;
    integer fd;
    integer fields;
    integer count;
    integer sent = 0;
    integer received = 0;
    integer products = 0;
    always @(posedge clk_i) begin
        if (rst_n_i) begin
            expected_valid_r = {expected_valid_r[12:0], valid_i};
            #1;
            if (valid_o !== expected_valid_r[13]) $fatal(1, "inverse validity latency");
            if (expected_valid_r[3]) begin
                if (product_o !== expected_product_r[products])
                    $fatal(1, "product index=%0d got=%h expected=%h t=%0t", products,
                        product_o, expected_product_r[products], $time);
                products = products+1;
            end
            if (valid_o) begin
                if (inverse_o !== expected_inverse_r[received])
                    $fatal(1, "inverse index=%0d got=%h expected=%h t=%0t", received,
                        inverse_o, expected_inverse_r[received], $time);
                if (inverse1_o !== expected_inverse1_r[received])
                    $fatal(1, "inverse lane1 index=%0d got=%h expected=%h t=%0t", received,
                        inverse1_o, expected_inverse1_r[received], $time);
                received = received+1;
            end
        end
    end
    initial begin
        repeat (3) @(negedge clk_i);
        rst_n_i = 1'b1;
        fd = $fopen("build/grt/inverse18/vectors.txt", "r");
        if (fd == 0) $fatal(1, "missing inverse vectors");
        fields = $fscanf(fd, "%d", count);
        if (fields != 1) $fatal(1, "missing inverse count");
        for (integer k = 0; k < count; k = k+1) begin
            fields = $fscanf(fd, "%h %h %h %h %h %h %h", normal_i, expected_inverse_r[sent],
                a_i, b_i, expected_product_r[sent], normal1_i, expected_inverse1_r[sent]);
            if (fields != 7) $fatal(1, "missing inverse vector index=%0d", k);
            valid_i = 1'b1;
            sent = sent+1;
            @(negedge clk_i);
            if (k % 17 == 16) begin
                valid_i = 1'b0;
                @(negedge clk_i);
            end
        end
        valid_i = 1'b0;
        repeat (16) @(negedge clk_i);
        if (received != count || products != count)
            $fatal(1, "lost inverse/products=%0d/%0d count=%0d", received, products, count);
        $fclose(fd);
        $display("PASS inverse18_pairs=%0d product18=%0d latency=14/4 II=1", received, products);
        $finish;
    end
endmodule
