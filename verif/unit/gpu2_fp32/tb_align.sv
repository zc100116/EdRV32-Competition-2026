// File: tb_align.sv
// Spec: GP-C3 product alignment equivalence, all shifts and one-hot products.
// Description: Exercise the actual E5 mask/E6 jam/E7 alignment register boundaries.
// Clock domain: clk_gpu.
module tb_align;
    reg clk = 0;
    always #5 clk = ~clk;
    reg [5:0] shift;
    reg [47:0] data;
    wire [31:0] unused_product;
    wire [31:0] unused_result;
    edrv32_gpu2_fp32_scalar u_dut (
        .clk_i(clk),
        .mul_i(1'b0),
        .a_i(32'b0),
        .b_i(32'b0),
        .c_i(32'b0),
        .product_o(unused_product),
        .result_o(unused_result)
    );
    reg [55:0] original;
    reg [55:0] expected;
    integer checked = 0;
    initial begin
        force u_dut.product_shift_r[4] = shift;
        force u_dut.s5_product_w = data;
        for (int amount = 0; amount <= 56; amount++) begin
            for (int bit_idx = -2; bit_idx < 48; bit_idx++) begin
                @(negedge clk);
                shift = 6'(amount);
                data = bit_idx == -2 ? 48'b0 : bit_idx == -1 ? 48'hffffffffffff
                    : 48'b1 << bit_idx;
                original = {1'b0, data, 7'b0};
                expected = original >> amount;
                for (int lost = 0; lost <= amount && lost < 56; lost++)
                    expected[0] = expected[0] | original[lost];
                repeat (3) @(posedge clk);
                #1;
                if (u_dut.s7_high_w[3] !== expected)
                    $fatal(1, "S=%0d product=%h expected=%h got=%h time=%t",
                        amount, data, expected, u_dut.s7_high_w[3], $time);
                checked++;
            end
        end
        $display("PASS GP-C3 alignment %0d cases, S=0..56, all 48 one-hot bits", checked);
        $finish;
    end
endmodule
