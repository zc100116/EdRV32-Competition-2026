module tb;
    reg [32:0] mantissa;
    reg [10:0] amount;
    reg [3:0] log2;
    reg linear_size;
    reg [9:0] size_minus1;
    reg filtering;
    reg [1:0] mode;
    wire [9:0] index0;
    wire [9:0] index1;
    wire [7:0] fraction;
    wire sign, beyond, rect_sign, rect_beyond;
    wire [21:0] value, rect_value;
    edrv32_gpu2_tile_tex_axis_shift shift (
        .mantissa_i(mantissa),
        .amount_i(amount),
        .sign_o(sign),
        .value_o(value),
        .beyond_o(beyond)
    );
    // The rectangle shift half must agree for amounts 8..18.
    edrv32_gpu2_tile_tex_axis_rect rect (
        .mantissa_i(mantissa),
        .amount_i(amount[4:0]),
        .sign_o(rect_sign),
        .value_o(rect_value),
        .beyond_o(rect_beyond)
    );
    edrv32_gpu2_tile_tex_axis dut (
        .sign_i(sign),
        .value_i(value),
        .beyond_i(beyond),
        .size_log2_i(log2),
        .linear_size_i(linear_size),
        .size_minus1_i(size_minus1),
        .filter_linear_i(filtering),
        .wrap_i(mode),
        .index0_o(index0),
        .index1_o(index1),
        .fraction_o(fraction)
    );
    integer fd, count, n, fields;
    reg [9:0] e0, e1;
    reg [7:0] ef;
    reg [32:0] v_m;
    reg [10:0] v_a;
    reg [3:0] v_l;
    reg v_ls;
    reg [9:0] v_s;
    reg v_f;
    reg [1:0] v_w;
    initial begin
        fd = $fopen("build/gpu2rw/tex_axis/vectors.txt", "r");
        fields = $fscanf(fd, "%d", count);
        for (n = 0; n < count; n++) begin
            fields = $fscanf(fd, "%h %h %h %h %h %h %h %h %h %h", v_m, v_a, v_l, v_ls, v_s,
                             v_f, v_w, e0, e1, ef);
            mantissa = v_m; amount = v_a; log2 = v_l; linear_size = v_ls;
            size_minus1 = v_s; filtering = v_f; mode = v_w;
            #1;
            if (amount >= 8 && amount <= 18 &&
                {rect_sign, rect_value, rect_beyond} !== {sign, value, beyond})
                $fatal(1, "case %0d rect shift m=%h amount=%0d got %h exp %h", n, mantissa,
                       amount, {rect_sign, rect_value, rect_beyond}, {sign, value, beyond});
            if (index0 !== e0 || index1 !== e1 || fraction !== ef)
                $fatal(1, "case %0d m=%h amount=%h log2=%0d lin=%0d size-1=%0d filt=%0d mode=%0d got %0d %0d %h exp %0d %0d %h",
                       n, mantissa, amount, log2, linear_size, size_minus1, filtering, mode,
                       index0, index1, fraction, e0, e1, ef);
        end
        $display("PASS tex_axis cases=%0d", count);
        $finish;
    end
endmodule
