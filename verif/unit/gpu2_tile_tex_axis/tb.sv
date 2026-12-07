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
    wire sign, beyond, rect_sign, rect_beyond, floor_sign, floor_beyond;
    wire [21:0] value, rect_value, floor_value;
    // The pipeline stages of tex_addr, chained combinationally: mag -> shift -> offset -> wrap.
    wire mag_sign, floor_mag_sign;
    wire [31:0] magnitude, floor_magnitude;
    wire [5:0] clamped, floor_clamped;
    edrv32_gpu2_tile_tex_axis_mag mag (
        .mantissa_i(mantissa),
        .amount_i(amount),
        .floor_i(1'b0),
        .sign_o(mag_sign),
        .magnitude_o(magnitude),
        .amount_o(clamped)
    );
    edrv32_gpu2_tile_tex_axis_shift shift (
        .sign_i(mag_sign),
        .magnitude_i(magnitude),
        .amount_i(clamped),
        .floor_i(1'b0),
        .sign_o(sign),
        .value_o(value),
        .beyond_o(beyond)
    );
    // spec 2.11: rectangles take floor(m / 2^A) for amounts 8..18; the floor mode of the
    // shift half and the rectangle shift half must both give it.
    edrv32_gpu2_tile_tex_axis_mag mag_floor (
        .mantissa_i(mantissa),
        .amount_i(amount),
        .floor_i(1'b1),
        .sign_o(floor_mag_sign),
        .magnitude_o(floor_magnitude),
        .amount_o(floor_clamped)
    );
    edrv32_gpu2_tile_tex_axis_shift shift_floor (
        .sign_i(floor_mag_sign),
        .magnitude_i(floor_magnitude),
        .amount_i(floor_clamped),
        .floor_i(1'b1),
        .sign_o(floor_sign),
        .value_o(floor_value),
        .beyond_o(floor_beyond)
    );
    edrv32_gpu2_tile_tex_axis_rect rect (
        .mantissa_i(mantissa),
        .amount_i(amount[4:0]),
        .sign_o(rect_sign),
        .value_o(rect_value),
        .beyond_o(rect_beyond)
    );
    wire [11:0] position0, position1;
    wire huge, negative0, negative1;
    edrv32_gpu2_tile_tex_axis_offset offset (
        .sign_i(sign),
        .value_i(value),
        .beyond_i(beyond),
        .filter_linear_i(filtering),
        .position0_o(position0),
        .position1_o(position1),
        .huge_o(huge),
        .negative0_o(negative0),
        .negative1_o(negative1),
        .fraction_o(fraction)
    );
    edrv32_gpu2_tile_tex_axis dut (
        .position0_i(position0),
        .position1_i(position1),
        .huge_i(huge),
        .negative0_i(negative0),
        .negative1_i(negative1),
        .size_log2_i(log2),
        .linear_size_i(linear_size),
        .size_minus1_i(size_minus1),
        .wrap_i(mode),
        .index0_o(index0),
        .index1_o(index1)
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
    reg signed [32:0] q;
    reg [32:0] q_mag;
    integer rect_cases;
    initial begin
        fd = $fopen("build/gpu2rw/tex_axis/vectors.txt", "r");
        fields = $fscanf(fd, "%d", count);
        rect_cases = 0;
        for (n = 0; n < count; n++) begin
            fields = $fscanf(fd, "%h %h %h %h %h %h %h %h %h %h", v_m, v_a, v_l, v_ls, v_s,
                             v_f, v_w, e0, e1, ef);
            mantissa = v_m; amount = v_a; log2 = v_l; linear_size = v_ls;
            size_minus1 = v_s; filtering = v_f; mode = v_w;
            #1;
            if (amount >= 8 && amount <= 18) begin
                rect_cases = rect_cases + 1;
                q = $signed(mantissa) >>> amount;
                q_mag = q[32] ? -q : q;
                if ({rect_sign, rect_value, rect_beyond} !==
                    {floor_sign, floor_value, floor_beyond})
                    $fatal(1, "case %0d rect shift m=%h amount=%0d got %h floor mode %h", n,
                           mantissa, amount, {rect_sign, rect_value, rect_beyond},
                           {floor_sign, floor_value, floor_beyond});
                // beyond: T = B >> (A-1) has bits at 22 and up, i.e. |q| (|q|-1 for q < 0)
                // reaches 2^21.
                if (floor_sign !== mantissa[32] ||
                    floor_beyond !== ((q_mag - {32'd0, q[32]}) >= 33'h200000) ||
                    (!floor_beyond && floor_value !== q_mag[21:0]))
                    $fatal(1, "case %0d floor m=%h amount=%0d got %h exp q=%0d", n, mantissa,
                           amount, {floor_sign, floor_value, floor_beyond}, q);
            end
            if (index0 !== e0 || index1 !== e1 || fraction !== ef)
                $fatal(1, "case %0d m=%h amount=%h log2=%0d lin=%0d size-1=%0d filt=%0d mode=%0d got %0d %0d %h exp %0d %0d %h",
                       n, mantissa, amount, log2, linear_size, size_minus1, filtering, mode,
                       index0, index1, fraction, e0, e1, ef);
        end
        $display("PASS tex_axis cases=%0d floor_cases=%0d", count, rect_cases);
        $finish;
    end
endmodule
