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
        s1_cur_r[0] <= {u_sign_i, u_mag_i, {u_exp_i[11], u_exp_i} + {9'b0, width_log2_i}};
        s1_cur_r[1] <= {v_sign_i, v_mag_i, {v_exp_i[11], v_exp_i} + {9'b0, height_log2_i}};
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
    wire [31:0] op_a_w [0:1];
    wire [31:0] op_b_w [0:1];
    genvar g;
    generate
        for (g = 0; g < 2; g = g + 1) begin : g_operand
            assign op_a_w[g] = pending_r ? pix_r[3][g] : s1_cur_r[g];
            assign op_b_w[g] = pending_r ? pix_r[1][g] :
                (s1_index_r == 2'd3 ? pix_r[2][g] : pix_r[0][g]);
        end
    endgenerate

    // Operand registers: pending_r selects 128 operand bits, too far from the subtractors.
    reg [31:0] op_a_r [0:1];
    reg [31:0] op_b_r [0:1];
    integer c2;
    always @(posedge clk_i) begin
        for (c2 = 0; c2 < 2; c2 = c2 + 1) begin
            op_a_r[c2] <= op_a_w[c2];
            op_b_r[c2] <= op_b_w[c2];
        end
    end

    // Deltas, three edges: g = 0 U, 1 V.
    wire [17:0] delta_mag_w [0:1];
    wire [12:0] delta_exp_w [0:1];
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
    reg [4:0] op_r;
    reg [4:0] last_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            op_r <= 5'b0;
            last_r <= 5'b0;
        end else begin
            op_r <= flush_i ? 5'b0 : {op_r[3:0], op_w};
            last_r <= flush_i ? 5'b0 : {last_r[3:0], pending_r};
        end
    end

    // Edge 6: larger of this clock's |dU|, |dV| keys {nonzero, biased exponent, magnitude};
    // edge 7: running maximum over the quad.
    function [31:0] key;
        input [17:0] mag_i;
        input [12:0] exp_i;
        begin
            key = (mag_i == 18'd0) ? 32'd0 : {1'b1, !exp_i[12], exp_i[11:0], mag_i};
        end
    endfunction
    wire [31:0] key_u_w;
    wire [31:0] key_v_w;
    assign key_u_w = op_r[3] ? key(delta_mag_w[0], delta_exp_w[0]) : 32'd0;
    assign key_v_w = op_r[3] ? key(delta_mag_w[1], delta_exp_w[1]) : 32'd0;
    reg [31:0] max_r;
    always @(posedge clk_i) begin
        max_r <= (key_u_w > key_v_w) ? key_u_w : key_v_w;
    end
    reg [31:0] running_r;
    reg [31:0] final_r;
    reg final_valid_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            final_valid_r <= 1'b0;
        end else begin
            final_valid_r <= last_r[4] && !flush_i;
        end
    end
    wire [31:0] merged_w;
    assign merged_w = (running_r > max_r) ? running_r : max_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            running_r <= 32'd0;
        end else if (last_r[4] || flush_i) begin
            running_r <= 32'd0;
        end else if (op_r[4]) begin
            running_r <= merged_w;
        end
    end
    always @(posedge clk_i) begin
        final_r <= merged_w;
    end

    // Edge 8: span = R(m*2^k), k = e+16; exponent = 17+k+carry, index = top 8 fraction bits.
    // Rounding at bit j = -k (1..18 when k < 0): add 2^(j-1), clear the low j bits; bit 18 is
    // the carry. Edge 8 registers k's cases, the rounding constants and both integer parts.
    wire final_zero_w;
    assign final_zero_w = !final_r[31];
    wire [12:0] final_exp_w;
    assign final_exp_w = {!final_r[30], final_r[29:18]};
    wire [13:0] k_w;
    assign k_w = {final_exp_w[12], final_exp_w} + 14'd16;
    wire [13:0] j_w;
    assign j_w = 14'd0 - k_w;
    wire [13:0] whole1_w;
    wire [13:0] whole2_w;
    assign whole1_w = k_w + 14'd1;
    assign whole2_w = k_w + 14'd2;
    reg s8_valid_r;
    reg [17:0] s8_mag_r;
    reg s8_round_r;
    reg s8_zero_r;
    reg [18:0] s8_half_r;
    reg [18:0] s8_mask_r;
    reg [4:0] s8_whole1_r;
    reg [4:0] s8_whole2_r;
    reg s8_high1_r;
    reg s8_high2_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            s8_valid_r <= 1'b0;
        end else begin
            s8_valid_r <= final_valid_r && !flush_i;
        end
    end
    always @(posedge clk_i) begin
        s8_mag_r <= final_r[17:0];
        s8_round_r <= k_w[13];
        s8_zero_r <= final_zero_w || (k_w[13] && j_w > 14'd18);
        s8_half_r <= 19'd1 << (j_w[4:0] - 5'd1);
        s8_mask_r <= 19'h7ffff << j_w[4:0];
        s8_whole1_r <= whole1_w[4:0];
        s8_whole2_r <= whole2_w[4:0];
        s8_high1_r <= !whole1_w[13] && whole1_w >= 14'd16;
        s8_high2_r <= !whole2_w[13] && whole2_w >= 14'd16;
    end
    wire [18:0] rounded_w;
    assign rounded_w = ({1'b0, s8_mag_r} + s8_half_r) & s8_mask_r;
    wire carry_w;
    assign carry_w = s8_round_r && rounded_w[18];
    wire [7:0] index_w;
    assign index_w = !s8_round_r ? s8_mag_r[16:9] : (rounded_w[18] ? 8'd0 : rounded_w[16:9]);
    // lambda = (exponent-16)*256 + fraction = (k+1+carry)*256 + fraction, saturated.
    // Edge 9: index, integer part and the zero/saturation cases; edge 10: Q8 log2 table.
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
        whole_r <= carry_w ? s8_whole2_r : s8_whole1_r;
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
    wire [37:0] unused_final_w;
    assign unused_final_w = {s8_mag_r[17], j_w[13:5], whole1_w[13:5], whole2_w[13:5],
        rounded_w[17], rounded_w[8:0]};
    assign lod_valid_o = lod_valid_r;
    assign lod_o = lod_r;
endmodule
