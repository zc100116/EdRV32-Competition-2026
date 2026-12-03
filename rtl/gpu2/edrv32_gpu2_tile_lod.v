// File: edrv32_gpu2_tile_lod.v
// Spec: gpu-v2-spec 2.6.10 (LOD per even-aligned 2x2 group, four neighbour pairs, Q8 log2),
//       model tools/gpu/model/v2/persp.py lod().
// Description: Takes the four pixels of a quad in row order (one unit, one per clock or with
//              gaps) and returns the signed Q8 lambda, saturated to 13 bits. One U/V
//              subtractor pair computes the pairs (0,1),(0,2),(2,3),(1,3) in four clocks.
//              Free-running; one result per quad, in quad order.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_lod (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,
    // Stop: drop all work in flight (unit interfaces 4.4).
    input wire flush_i,

    // Pixel index in the quad (0..3, row order) and normalized U,V (persp outputs);
    // log2 of the level-0 width and height scale the exponents.
    input wire valid_i,
    input wire [1:0] index_i,
    input wire u_sign_i,
    input wire [17:0] u_mag_i,
    input wire [11:0] u_exp_i,
    input wire v_sign_i,
    input wire [17:0] v_mag_i,
    input wire [11:0] v_exp_i,
    input wire [3:0] width_log2_i,
    input wire [3:0] height_log2_i,

    // Lambda of the quad.
    output wire lod_valid_o,
    output wire [12:0] lod_o
);
    // Edge 1: scaled coordinates (exponent + log2 size).
    reg s1_valid_r;
    reg [1:0] s1_index_r;
    reg [31:0] s1_cur_r [0:1];
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            s1_valid_r <= 1'b0;
        end else begin
            s1_valid_r <= valid_i && !flush_i;
        end
    end
    always @(posedge clk_i) begin
        s1_index_r <= index_i;
        // {sign, magnitude, exponent13}.
        s1_cur_r[0] <= cur_next_w[0];
        s1_cur_r[1] <= cur_next_w[1];
    end

    // Pixels of the quad by index. One U/V subtractor pair runs four ops per quad:
    // index 1: p1-p0, index 2: p2-p0, index 3: p3-p2, and the clock after index 3: p3-p1
    // (that clock holds at most the next quad's index 0, which has no op).
    reg [31:0] pix_r [0:3][0:1];
    integer c1;
    always @(posedge clk_i) begin
        if (s1_valid_r) begin
            for (c1 = 0; c1 < 2; c1 = c1 + 1) begin
                pix_r[s1_index_r][c1] <= s1_cur_r[c1];
            end
        end
    end
    reg pending_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            pending_r <= 1'b0;
        end else begin
            pending_r <= s1_valid_r && s1_index_r == 2'd3 && !flush_i;
        end
    end
    wire op_w;
    assign op_w = pending_r || (s1_valid_r && s1_index_r != 2'd0);
    // Operands of the next clock, registered beside s1/pix (no added latency): a = p3 on the
    // pending clock, else the current pixel; b = p1 when pending, p2 for index 3, else p0.
    wire pending_next_w;
    assign pending_next_w = s1_valid_r && s1_index_r == 2'd3;
    wire [31:0] cur_next_w [0:1];
    assign cur_next_w[0] = {u_sign_i, u_mag_i, {u_exp_i[11], u_exp_i} + {9'b0, width_log2_i}};
    assign cur_next_w[1] = {v_sign_i, v_mag_i, {v_exp_i[11], v_exp_i} + {9'b0, height_log2_i}};
    reg [31:0] op_a_r [0:1];
    reg [31:0] op_b_r [0:1];
    reg [31:0] pix_next_w [0:3][0:1];
    integer c2;
    integer p2;
    integer c3;
    always @(*) begin
        for (p2 = 0; p2 < 4; p2 = p2 + 1) begin
            for (c2 = 0; c2 < 2; c2 = c2 + 1) begin
                pix_next_w[p2][c2] = (s1_valid_r && s1_index_r == p2[1:0]) ? s1_cur_r[c2] :
                    pix_r[p2][c2];
            end
        end
    end
    always @(posedge clk_i) begin
        for (c3 = 0; c3 < 2; c3 = c3 + 1) begin
            op_a_r[c3] <= pending_next_w ? s1_cur_r[c3] : cur_next_w[c3];
            op_b_r[c3] <= pending_next_w ? pix_next_w[1][c3] :
                (index_i == 2'd3 ? pix_next_w[2][c3] : pix_next_w[0][c3]);
        end
    end

    // Deltas, three edges: g = 0 U, 1 V.
    wire [17:0] delta_mag_w [0:1];
    wire [12:0] delta_exp_w [0:1];
    genvar g;
    generate
        for (g = 0; g < 2; g = g + 1) begin : g_delta
            edrv32_gpu2_tile_lod_delta u_delta (
                .clk_i(clk_i),
                .a_sign_i(op_a_r[g][31]),
                .a_mag_i(op_a_r[g][30:13]),
                .a_exp_i(op_a_r[g][12:0]),
                .b_sign_i(op_b_r[g][31]),
                .b_mag_i(op_b_r[g][30:13]),
                .b_exp_i(op_b_r[g][12:0]),
                .mag_o(delta_mag_w[g]),
                .exp_o(delta_exp_w[g])
            );
        end
    endgenerate
    reg [3:0] op_r;
    reg [3:0] last_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            op_r <= 4'b0;
            last_r <= 4'b0;
        end else begin
            op_r <= flush_i ? 4'b0 : {op_r[2:0], op_w};
            last_r <= flush_i ? 4'b0 : {last_r[2:0], pending_r};
        end
    end

    // Edge 5: larger of this clock's |dU|, |dV| keys {nonzero, biased exponent, magnitude};
    // edge 6: running maximum over the quad.
    function [31:0] key;
        input [17:0] mag_i;
        input [12:0] exp_i;
        begin
            key = (mag_i == 18'd0) ? 32'd0 : {1'b1, !exp_i[12], exp_i[11:0], mag_i};
        end
    endfunction
    wire [31:0] key_u_w;
    wire [31:0] key_v_w;
    assign key_u_w = op_r[2] ? key(delta_mag_w[0], delta_exp_w[0]) : 32'd0;
    assign key_v_w = op_r[2] ? key(delta_mag_w[1], delta_exp_w[1]) : 32'd0;
    reg [31:0] max_r;
    always @(posedge clk_i) begin
        max_r <= (key_u_w > key_v_w) ? key_u_w : key_v_w;
    end
    reg [31:0] running_r;
    wire run_big_w;
    assign run_big_w = running_r > max_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            running_r <= 32'd0;
        end else if (last_r[3] || flush_i) begin
            running_r <= 32'd0;
        end else if (op_r[3]) begin
            running_r <= run_big_w ? running_r : max_r;
        end
    end

    // Edge 6 also registers the span fields of the quad maximum, from both candidates in
    // parallel. Span = R(m*2^k), k = e+16; exponent = 17+k+carry, index = top 8 fraction
    // bits. k < 0 rounds at bit j = -k (k < -18: zero); the integer part is k+1 (+1 when
    // the rounding carries) and saturates for k >= 15.
    // Key bits [31:18]: {nonzero, biased exponent}.
    function [13:0] span_fields;
        input [13:0] key_i;
        reg [12:0] e;
        begin
            e = {!key_i[12], key_i[11:0]};
            // {zero, round, j[4:0], (k+1)[4:0], k >= 15, k+2 >= 16}
            span_fields = {!key_i[13] || $signed(e) < -13'sd34, $signed(e) < -13'sd16,
                ~e[4:0] + 5'd17, e[4:0] + 5'd17, $signed(e) >= -13'sd1,
                $signed(e) >= -13'sd2};
        end
    endfunction
    wire [13:0] fields_run_w;
    wire [13:0] fields_max_w;
    assign fields_run_w = span_fields(running_r[31:18]);
    assign fields_max_w = span_fields(max_r[31:18]);
    reg s8_valid_r;
    reg [17:0] s8_mag_r;
    reg s8_zero_r;
    reg s8_round_r;
    reg [4:0] s8_j_r;
    reg [4:0] s8_whole1_r;
    reg s8_high1_r;
    reg s8_high2_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            s8_valid_r <= 1'b0;
        end else begin
            s8_valid_r <= last_r[3] && !flush_i;
        end
    end
    always @(posedge clk_i) begin
        s8_mag_r <= run_big_w ? running_r[17:0] : max_r[17:0];
        {s8_zero_r, s8_round_r, s8_j_r, s8_whole1_r, s8_high1_r, s8_high2_r} <=
            run_big_w ? fields_run_w : fields_max_w;
    end
    // Edge 7: rounding constants from j, the rounded magnitude, index and integer part.
    wire [18:0] half_w;
    wire [18:0] mask_w;
    assign half_w = 19'd1 << (s8_j_r - 5'd1);
    assign mask_w = 19'h7ffff << s8_j_r;
    wire [18:0] rounded_w;
    assign rounded_w = ({1'b0, s8_mag_r} + half_w) & mask_w;
    wire carry_w;
    assign carry_w = s8_round_r && rounded_w[18];
    wire [7:0] index_w;
    assign index_w = !s8_round_r ? s8_mag_r[16:9] : (rounded_w[18] ? 8'd0 : rounded_w[16:9]);
    // lambda = (exponent-16)*256 + fraction = (k+1+carry)*256 + fraction, saturated.
    // Edge 7 registers index, integer part and the zero/saturation cases; edge 8: Q8 log2.
    reg [7:0] index_r;
    reg [4:0] whole_r;
    reg zero_r;
    reg high_r;
    reg index_valid_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            index_valid_r <= 1'b0;
        end else begin
            index_valid_r <= s8_valid_r && !flush_i;
        end
    end
    always @(posedge clk_i) begin
        index_r <= index_w;
        whole_r <= s8_whole1_r + {4'b0, carry_w};
        zero_r <= s8_zero_r;
        high_r <= carry_w ? s8_high2_r : s8_high1_r;
    end
    wire [7:0] fraction_w;
    edrv32_gpu2_tile_log8 u_log (
        .index_i(index_r),
        .fraction_o(fraction_w)
    );
    reg [12:0] lod_r;
    reg lod_valid_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            lod_valid_r <= 1'b0;
        end else begin
            lod_valid_r <= index_valid_r && !flush_i;
        end
    end
    always @(posedge clk_i) begin
        if (zero_r) begin
            lod_r <= 13'd0;
        end else if (high_r) begin
            lod_r <= 13'h0fff;
        end else begin
            lod_r <= {whole_r, fraction_w};
        end
    end
    // Bit 17 of a nonzero magnitude is one; bits below the index only round.
    wire [10:0] unused_final_w;
    assign unused_final_w = {s8_mag_r[17], rounded_w[17], rounded_w[8:0]};
    assign lod_valid_o = lod_valid_r;
    assign lod_o = lod_r;
endmodule
