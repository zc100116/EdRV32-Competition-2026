// File: edrv32_gpu2_tile_persp.v
// Spec: gpu-v2-spec 2.6.9 (18-bit normalization, inverse with 1024 seeds and one Newton step,
//       s*w and t*w), model tools/gpu/model/v2/persp.py coordinates().
// Description: Per-pixel projective texture coordinates U=N18(s)*inv(N18(q)),
//              V=N18(t)*inv(N18(q)) from signed62 plane values with per-plane exponents.
//              Free-running, one input per clock, fixed latency LATENCY (no stall).
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_persp (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,
    // Stop: drop all work in flight (unit interfaces 4.4).
    input wire flush_i,

    // Plane values T and exponents e (value T*2^e), from the caller's registers.
    input wire valid_i,
    input wire [61:0] s_i,
    input wire [9:0] s_exp_i,
    input wire [61:0] t_i,
    input wire [9:0] t_exp_i,
    input wire [61:0] q_i,
    input wire [9:0] q_exp_i,

    // Coordinates in sign/magnitude: magnitude 0 or in [2^17, 2^18), exponent signed12;
    // zero has exponent 0 (model BF(0)).
    output wire valid_o,
    output wire u_sign_o,
    output wire [17:0] u_mag_o,
    output wire [11:0] u_exp_o,
    output wire v_sign_o,
    output wire [17:0] v_mag_o,
    output wire [11:0] v_exp_o
);
    // Input to output in clock edges.
    localparam LATENCY = 14;

    reg [LATENCY-1:0] valid_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            valid_r <= {LATENCY{1'b0}};
        end else begin
            valid_r <= flush_i ? {LATENCY{1'b0}} : {valid_r[LATENCY-2:0], valid_i};
        end
    end
    assign valid_o = valid_r[LATENCY-1];

    // Edge 1: magnitudes. |T| < 2^61 (spec 2.6.6), so 62 bits hold every magnitude.
    reg [61:0] s1_mag_r [0:2];
    reg [2:0] s1_sign_r;
    reg [9:0] s1_exp_r [0:2];
    always @(posedge clk_i) begin
        s1_mag_r[0] <= s_i[61] ? (~s_i + 62'd1) : s_i;
        s1_mag_r[1] <= t_i[61] ? (~t_i + 62'd1) : t_i;
        s1_mag_r[2] <= q_i[61] ? (~q_i + 62'd1) : q_i;
        s1_sign_r <= {q_i[61], t_i[61], s_i[61]};
        s1_exp_r[0] <= s_exp_i;
        s1_exp_r[1] <= t_exp_i;
        s1_exp_r[2] <= q_exp_i;
    end

    // Edge 2: eight byte encoders in parallel per lane, then select the highest byte.
    // This keeps the same register boundary without a 62-input serial priority chain.
    function [3:0] length8;
        input [7:0] value_i;
        begin
            casez (value_i)
                8'b1???????: length8 = 4'd8;
                8'b01??????: length8 = 4'd7;
                8'b001?????: length8 = 4'd6;
                8'b0001????: length8 = 4'd5;
                8'b00001???: length8 = 4'd4;
                8'b000001??: length8 = 4'd3;
                8'b0000001?: length8 = 4'd2;
                8'b00000001: length8 = 4'd1;
                default: length8 = 4'd0;
            endcase
        end
    endfunction
    wire [5:0] length_w [0:2];
    genvar lc;
    genvar lb;
    generate
        for (lc = 0; lc < 3; lc = lc + 1) begin : g_length
            wire [63:0] magnitude_w;
            assign magnitude_w = {2'b0, s1_mag_r[lc]};
            wire [7:0] nonzero_w;
            wire [31:0] lengths_w;
            for (lb = 0; lb < 8; lb = lb + 1) begin : g_byte
                assign nonzero_w[lb] = |magnitude_w[lb*8 +: 8];
                assign lengths_w[lb*4 +: 4] = length8(magnitude_w[lb*8 +: 8]);
            end
            reg [5:0] selected_w;
            always @(*) begin
                selected_w = 6'd0;
                casez (nonzero_w)
                    8'b1???????: selected_w = 6'd56 + {2'b0, lengths_w[31:28]};
                    8'b01??????: selected_w = 6'd48 + {2'b0, lengths_w[27:24]};
                    8'b001?????: selected_w = 6'd40 + {2'b0, lengths_w[23:20]};
                    8'b0001????: selected_w = 6'd32 + {2'b0, lengths_w[19:16]};
                    8'b00001???: selected_w = 6'd24 + {2'b0, lengths_w[15:12]};
                    8'b000001??: selected_w = 6'd16 + {2'b0, lengths_w[11:8]};
                    8'b0000001?: selected_w = 6'd8 + {2'b0, lengths_w[7:4]};
                    default: selected_w = {2'b0, lengths_w[3:0]};
                endcase
            end
            assign length_w[lc] = selected_w;
        end
    endgenerate
    reg [61:0] s2_mag_r [0:2];
    reg [5:0] s2_length_r [0:2];
    reg [2:0] s2_sign_r;
    reg [9:0] s2_exp_r [0:2];
    integer k2;
    always @(posedge clk_i) begin
        for (k2 = 0; k2 < 3; k2 = k2 + 1) begin
            s2_mag_r[k2] <= s1_mag_r[k2];
            s2_length_r[k2] <= length_w[k2];
            s2_exp_r[k2] <= s1_exp_r[k2];
        end
        s2_sign_r <= s1_sign_r;
    end

    // Edge 3: N18. t = floor(|T|*2^(19-L)) has its leading one at bit 18; rounding half
    // away from zero on the magnitude is (t+1)>>1; 2^18 renormalizes to 2^17 (model normal).
    reg [17:0] normal_mag_w [0:2];
    reg [10:0] normal_exp_w [0:2];
    reg [61:0] aligned_w;
    reg [18:0] rounded_w;
    integer k3;
    always @(*) begin
        for (k3 = 0; k3 < 3; k3 = k3 + 1) begin
            aligned_w = s2_mag_r[k3] << (6'd62 - s2_length_r[k3]);
            rounded_w = {1'b0, aligned_w[61:44]} + {18'b0, aligned_w[43]};
            if (s2_length_r[k3] == 6'd0) begin
                normal_mag_w[k3] = 18'd0;
                normal_exp_w[k3] = 11'd0;
            end else if (rounded_w[18]) begin
                normal_mag_w[k3] = 18'h20000;
                normal_exp_w[k3] = {s2_exp_r[k3][9], s2_exp_r[k3]} +
                    {5'b0, s2_length_r[k3]} - 11'd17;
            end else begin
                normal_mag_w[k3] = rounded_w[17:0];
                normal_exp_w[k3] = {s2_exp_r[k3][9], s2_exp_r[k3]} +
                    {5'b0, s2_length_r[k3]} - 11'd18;
            end
        end
    end
    reg [17:0] s3_q_mag_r;
    reg [10:0] s3_q_exp_r;
    reg s3_q_sign_r;
    reg [59:0] s3_st_r;
    always @(posedge clk_i) begin
        s3_q_mag_r <= normal_mag_w[2];
        s3_q_exp_r <= normal_exp_w[2];
        s3_q_sign_r <= s2_sign_r[2];
        // s/t pack for the delay line: {t exp, t sign, t mag, s exp, s sign, s mag}.
        s3_st_r <= {normal_exp_w[1], s2_sign_r[1], normal_mag_w[1],
                    normal_exp_w[0], s2_sign_r[0], normal_mag_w[0]};
    end
    // The aligned window bits below the rounding bit are dropped by definition.
    wire [43:0] unused_aligned_w;
    assign unused_aligned_w = aligned_w[43:0] | {43'b0, rounded_w[0]};

    // s/t wait seven edges (3 -> 10) in a LUTRAM delay line read one edge early.
    reg [3:0] delay_wr_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            delay_wr_r <= 4'd0;
        end else begin
            delay_wr_r <= delay_wr_r + 4'd1;
        end
    end
    wire [3:0] delay_rd_w;
    assign delay_rd_w = delay_wr_r - 4'd6;
    wire [63:0] st_delayed_w;
    edrv32_ram_gpu2_tile_16x32 u_delay_lo (
        .clk_i(clk_i),
        .wr_en_i(1'b1),
        .wr_addr_i(delay_wr_r),
        .wr_data_i(s3_st_r[31:0]),
        .rd_en_i(1'b1),
        .rd_addr_i(delay_rd_w),
        .rd_data_o(st_delayed_w[31:0])
    );
    edrv32_ram_gpu2_tile_16x32 u_delay_hi (
        .clk_i(clk_i),
        .wr_en_i(1'b1),
        .wr_addr_i(delay_wr_r),
        .wr_data_i({4'b0, s3_st_r[59:32]}),
        .rd_en_i(1'b1),
        .rd_addr_i(delay_rd_w),
        .rd_data_o(st_delayed_w[63:32])
    );

    // Edge 4: seed for index (m-2^17)>>7; q waits beside it.
    wire [17:0] seed_w;
    wire [17:0] unused_seed_w;
    edrv32_rom_gpu2_tile_p18 u_seed (
        .clk_i(clk_i),
        .a_en_i(1'b1),
        .a_addr_i(s3_q_mag_r[16:7]),
        .a_data_o(seed_w),
        .b_en_i(1'b0),
        .b_addr_i(10'd0),
        .b_data_o(unused_seed_w)
    );
    reg [17:0] s4_q_mag_r;
    reg [10:0] q_exp_r [4:9];
    reg [9:4] q_zero_r;
    reg [9:4] q_sign_r;
    integer k4;
    always @(posedge clk_i) begin
        s4_q_mag_r <= s3_q_mag_r;
        q_exp_r[4] <= s3_q_exp_r;
        q_zero_r[4] <= s3_q_mag_r == 18'd0;
        q_sign_r[4] <= s3_q_sign_r;
        for (k4 = 5; k4 < 10; k4 = k4 + 1) begin
            q_exp_r[k4] <= q_exp_r[k4-1];
        end
        q_zero_r[9:5] <= q_zero_r[8:4];
        q_sign_r[9:5] <= q_sign_r[8:4];
    end

    // Edges 5-6: m*seed. Seeds are below 2^17 (positive signed18).
    wire [42:0] first_w;
    edrv32_apm_gpu2_tile_s25xs18 u_first (
        .clk_i(clk_i),
        .enable_i(1'b1),
        .a_i({7'b0, s4_q_mag_r}),
        .b_i(seed_w),
        .product_o(first_w)
    );
    reg [17:0] seed_r [5:6];
    always @(posedge clk_i) begin
        seed_r[5] <= seed_w;
        seed_r[6] <= seed_r[5];
    end

    // Edge 7: term = 2^18 - R(m*seed/2^17) (in [131009, 131136] over all m).
    wire [25:0] first_rounded_w;
    assign first_rounded_w = first_w[42:17] + {25'b0, first_w[16]};
    reg [17:0] s7_term_r;
    reg [17:0] s7_seed_r;
    always @(posedge clk_i) begin
        s7_term_r <= 18'd0 - first_rounded_w[17:0];
        s7_seed_r <= seed_r[6];
    end
    // m*seed < 2^36: rounded bits above 18 are zero; the low 16 bits only round.
    wire [23:0] unused_first_w;
    assign unused_first_w = {first_rounded_w[25:18], first_w[15:0]};

    // Edges 8-9: seed*term; edge 10: r = R(seed*term/2^17) in [2^16, 2^17], then N18.
    wire [42:0] second_w;
    edrv32_apm_gpu2_tile_s25xs18 u_second (
        .clk_i(clk_i),
        .enable_i(1'b1),
        .a_i({7'b0, s7_term_r}),
        .b_i(s7_seed_r),
        .product_o(second_w)
    );
    wire [25:0] result_w;
    assign result_w = second_w[42:17] + {25'b0, second_w[16]};
    // r is at least 2^16, so bit 16 is one whenever r < 2^17.
    wire [24:0] unused_second_w;
    assign unused_second_w = {result_w[25:18], result_w[16], second_w[15:0]};
    reg [16:0] s10_w_low_r;
    reg [11:0] s10_w_exp_r;
    reg s10_w_zero_r;
    reg s10_w_sign_r;
    always @(posedge clk_i) begin
        // w = r (r = 2^17) or 2r (r < 2^17); only the bits below 2^17 are kept.
        s10_w_low_r <= result_w[17] ? 17'd0 : {result_w[15:0], 1'b0};
        s10_w_exp_r <= 12'hfde - {q_exp_r[9][10], q_exp_r[9]} - {11'b0, !result_w[17]};
        s10_w_zero_r <= q_zero_r[9];
        s10_w_sign_r <= q_sign_r[9];
    end

    // Edge 10 also reads s/t back from the delay line.
    wire [17:0] s_mag_w;
    wire s_sign_w;
    wire [10:0] s_exp_w;
    wire [17:0] t_mag_w;
    wire t_sign_w;
    wire [10:0] t_exp_w;
    assign {t_exp_w, t_sign_w, t_mag_w, s_exp_w, s_sign_w, s_mag_w} = st_delayed_w[59:0];
    wire [3:0] unused_delay_w;
    assign unused_delay_w = st_delayed_w[63:60];

    // Edges 11-12: |a|*(w-2^17); edge 13 adds |a|*2^17 (|a|, w in [2^17, 2^18) or zero).
    wire [42:0] s_product_w;
    wire [42:0] t_product_w;
    edrv32_apm_gpu2_tile_s25xs18 u_s (
        .clk_i(clk_i),
        .enable_i(1'b1),
        .a_i({7'b0, s_mag_w}),
        .b_i({1'b0, s10_w_low_r}),
        .product_o(s_product_w)
    );
    edrv32_apm_gpu2_tile_s25xs18 u_t (
        .clk_i(clk_i),
        .enable_i(1'b1),
        .a_i({7'b0, t_mag_w}),
        .b_i({1'b0, s10_w_low_r}),
        .product_o(t_product_w)
    );
    reg [17:0] s11_mag_r [0:1];
    reg [17:0] s12_mag_r [0:1];
    reg [11:0] s11_exp_r [0:1];
    reg [11:0] s12_exp_r [0:1];
    reg [1:0] s11_sign_r;
    reg [1:0] s12_sign_r;
    reg s11_w_zero_r;
    reg s12_w_zero_r;
    always @(posedge clk_i) begin
        s11_mag_r[0] <= s_mag_w;
        s11_mag_r[1] <= t_mag_w;
        s12_mag_r[0] <= s11_mag_r[0];
        s12_mag_r[1] <= s11_mag_r[1];
        // Product exponent before N18: a.e + w.e.
        s11_exp_r[0] <= {s_exp_w[10], s_exp_w} + s10_w_exp_r;
        s11_exp_r[1] <= {t_exp_w[10], t_exp_w} + s10_w_exp_r;
        s12_exp_r[0] <= s11_exp_r[0];
        s12_exp_r[1] <= s11_exp_r[1];
        s11_sign_r <= {t_sign_w ^ s10_w_sign_r, s_sign_w ^ s10_w_sign_r};
        s12_sign_r <= s11_sign_r;
        s11_w_zero_r <= s10_w_zero_r;
        s12_w_zero_r <= s11_w_zero_r;
    end
    reg [35:0] s13_product_r [0:1];
    reg [11:0] s13_exp_r [0:1];
    reg [1:0] s13_sign_r;
    reg [1:0] s13_zero_r;
    always @(posedge clk_i) begin
        s13_product_r[0] <= s_product_w[35:0] + {1'b0, s12_mag_r[0], 17'b0};
        s13_product_r[1] <= t_product_w[35:0] + {1'b0, s12_mag_r[1], 17'b0};
        s13_exp_r[0] <= s12_exp_r[0];
        s13_exp_r[1] <= s12_exp_r[1];
        s13_sign_r <= s12_sign_r;
        s13_zero_r[0] <= s12_w_zero_r || s12_mag_r[0] == 18'd0;
        s13_zero_r[1] <= s12_w_zero_r || s12_mag_r[1] == 18'd0;
    end
    wire [13:0] unused_products_w;
    assign unused_products_w = {s_product_w[42:36], t_product_w[42:36]};

    // Edge 14: N18 of a product in [2^34, 2^36): shift 17 or 18, then renormalize 2^18.
    reg [17:0] out_mag_r [0:1];
    reg [11:0] out_exp_r [0:1];
    reg [1:0] out_sign_r;
    reg [18:0] product_round_w [0:1];
    reg [11:0] product_exp_w [0:1];
    integer k14;
    always @(*) begin
        for (k14 = 0; k14 < 2; k14 = k14 + 1) begin
            if (s13_product_r[k14][35]) begin
                product_round_w[k14] = {1'b0, s13_product_r[k14][35:18]} +
                    {18'b0, s13_product_r[k14][17]};
                product_exp_w[k14] = s13_exp_r[k14] + 12'd18;
            end else begin
                product_round_w[k14] = {1'b0, s13_product_r[k14][34:17]} +
                    {18'b0, s13_product_r[k14][16]};
                product_exp_w[k14] = s13_exp_r[k14] + 12'd17;
            end
        end
    end
    integer k15;
    always @(posedge clk_i) begin
        for (k15 = 0; k15 < 2; k15 = k15 + 1) begin
            if (s13_zero_r[k15]) begin
                out_mag_r[k15] <= 18'd0;
                out_exp_r[k15] <= 12'd0;
            end else if (product_round_w[k15][18]) begin
                out_mag_r[k15] <= 18'h20000;
                out_exp_r[k15] <= product_exp_w[k15] + 12'd1;
            end else begin
                out_mag_r[k15] <= product_round_w[k15][17:0];
                out_exp_r[k15] <= product_exp_w[k15];
            end
        end
        out_sign_r <= s13_sign_r & ~s13_zero_r;
    end
    // Bits below the product rounding positions only round.
    wire [16:0] unused_low_w;
    assign unused_low_w = s13_product_r[0][16:0] ^ s13_product_r[1][16:0];

    assign u_sign_o = out_sign_r[0];
    assign u_mag_o = out_mag_r[0];
    assign u_exp_o = out_exp_r[0];
    assign v_sign_o = out_sign_r[1];
    assign v_mag_o = out_mag_r[1];
    assign v_exp_o = out_exp_r[1];
endmodule
