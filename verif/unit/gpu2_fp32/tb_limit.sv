// File: tb_limit.sv
// Spec: GP-C4 E7 marker/E8 normalization equivalence.
// Description: Compare RTL through E10 with the original unmarked normalization.
// Clock domain: clk_gpu.
module tb_limit;
    reg clk = 0;
    always #5 clk = ~clk;
    reg signed [9:0] base;
    reg [56:0] forward_data;
    reg [55:0] reverse_data;
    wire [31:0] product;
    wire [31:0] result;
    edrv32_gpu2_fp32_scalar u_dut (
        .clk_i(clk),
        .mul_i(1'b0),
        .a_i(32'b0),
        .b_i(32'b0),
        .c_i(32'b0),
        .product_o(product),
        .result_o(result)
    );
    integer checked = 0;
    task automatic check_case(input integer limit_value, input reg [55:0] magnitude,
                              input reg reverse_select);
        integer lz;
        integer shift_amount;
        integer exponent;
        reg [55:0] normalized;
        reg [24:0] rounded;
        reg [31:0] expected;
        reg [55:0] marker;
        begin
            @(negedge clk);
            base = 10'(limit_value-127);
            forward_data = {reverse_select, reverse_select ? ~magnitude : magnitude};
            reverse_data = reverse_select ? magnitude : ~magnitude;
            lz = 56;
            for (int bit_idx = 0; bit_idx < 56; bit_idx++)
                if (magnitude[bit_idx]) lz = 55-bit_idx;
            shift_amount = limit_value < 0 ? (limit_value < -55 ? 56 : -limit_value)
                : (lz > limit_value ? limit_value : lz);
            exponent = limit_value-126-lz;
            if (exponent < -126) exponent = -126;
            normalized = limit_value < 0 ? magnitude >> shift_amount
                : magnitude << shift_amount;
            if (limit_value < 0)
                for (int bit_idx = 0; bit_idx < shift_amount && bit_idx < 56; bit_idx++)
                    normalized[0] = normalized[0] | magnitude[bit_idx];
            rounded = {1'b0, normalized[55:32]}
                + 25'(normalized[31] && (normalized[32] || (|normalized[30:0])));
            if (rounded[24]) exponent++;
            expected = magnitude == 0 ? 32'b0
                : exponent > 127 ? 32'h7f800000
                : {1'b0, (rounded[24] || rounded[23]) ? 8'(exponent+127) : 8'b0,
                   rounded[24] ? rounded[23:1] : rounded[22:0]};
            marker = limit_value >= 0 && limit_value <= 55 ? 56'b1 << (55-limit_value) : 0;
            @(posedge clk);
            #1;
            if (u_dut.s7_limit_mark_r !== marker)
                $fatal(1, "marker limit=%0d expected=%h got=%h time=%t",
                    limit_value, marker, u_dut.s7_limit_mark_r, $time);
            @(posedge clk);
            #1;
            if (u_dut.s8_magnitude_r !== magnitude || u_dut.s8_zero_r !== (magnitude == 0)
                || u_dut.s8_shift_r !== {8{6'(shift_amount)}})
                $fatal(1, "E8 limit=%0d lz=%0d reverse=%b shift expected=%0d got=%0d time=%t",
                    limit_value, lz, reverse_select, shift_amount,
                    u_dut.s8_shift_r[5:0], $time);
            repeat (2) @(posedge clk);
            #1;
            if (result !== expected)
                $fatal(1, "E10 limit=%0d mag=%h reverse=%b expected=%h got=%h time=%t",
                    limit_value, magnitude, reverse_select, expected, result, $time);
            if (limit_value == 0 && magnitude == 56'h7fffff80000000
                && result !== 32'h00800000) $fatal(1, "minimum normal rounding");
            checked++;
        end
    endtask
    initial begin
        force u_dut.base_exp_r[6] = base;
        force u_dut.base_exp_r[7] = base;
        force u_dut.s7_forward_r = forward_data;
        force u_dut.s7_reverse_r = reverse_data;
        for (int limit_value = -130; limit_value <= 130; limit_value++) begin
            for (int direction = 0; direction < 2; direction++) begin
                check_case(limit_value, 0, 1'(direction));
                for (int lz = 0; lz < 56; lz++) begin
                    check_case(limit_value, 56'b1 << (55-lz), 1'(direction));
                    check_case(limit_value, 56'hffffffffffffff >> lz, 1'(direction));
                end
                check_case(limit_value, 56'h7fffff80000000, 1'(direction));
            end
        end
        $display("PASS GP-C4 normalization %0d cases: limits -130..130, lz 0..56, both directions",
            checked);
        $finish;
    end
endmodule
