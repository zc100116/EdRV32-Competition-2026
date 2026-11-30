// File: edrv32_gpu2_fp32_scalar.v
// Spec: gpu-v2-spec 2.4; architecture M-6 arithmetic reservation.
// Description: II1, ten-edge FP32 RNE MUL/FMA, exact 48-bit two-APM product.
// Clock domain: clk_gpu. Free-running data; caller owns validity and retirement.
module edrv32_gpu2_fp32_scalar (
    // Clock. No reset is required for data registers.
    input wire clk_i,

    // MUL selects signed zero as the addend, preserving the product zero sign.
    input wire mul_i,
    input wire [31:0] a_i,
    input wire [31:0] b_i,
    input wire [31:0] c_i,

    // Ten edges for FMA/MUL; the separately rounded DP product tap takes eight edges.
    output reg [31:0] product_o,
    output reg [31:0] result_o
);
    wire [31:0] c_w;
    wire product_sign_w;
    assign product_sign_w = a_i[31] ^ b_i[31];
    assign c_w = mul_i ? {product_sign_w, 31'b0} : c_i;
    wire [23:0] a_mantissa_w;
    wire [23:0] b_mantissa_w;
    wire [23:0] c_mantissa_w;
    assign a_mantissa_w = {|a_i[30:23], a_i[22:0]};
    assign b_mantissa_w = {|b_i[30:23], b_i[22:0]};
    assign c_mantissa_w = {|c_w[30:23], c_w[22:0]};
    wire [6:0] a_lz_w;
    wire [6:0] b_lz_w;
    wire [6:0] c_lz_w;
    wire [5:0] unused_lz_high_w;
    assign unused_lz_high_w = {a_lz_w[6:5], b_lz_w[6:5], c_lz_w[6:5]};
    edrv32_gpu2_fp32_lz24 u_lz_a (
        .data_i(a_mantissa_w),
        .count_o(a_lz_w)
    );
    edrv32_gpu2_fp32_lz24 u_lz_b (
        .data_i(b_mantissa_w),
        .count_o(b_lz_w)
    );
    edrv32_gpu2_fp32_lz24 u_lz_c (
        .data_i(c_mantissa_w),
        .count_o(c_lz_w)
    );
    reg [23:0] s1_a_r;
    reg [23:0] s1_b_r;
    reg [23:0] s1_c_r;
    reg [4:0] s1_a_lz_r;
    reg [4:0] s1_b_lz_r;
    reg [4:0] s1_c_lz_r;
    reg signed [9:0] s1_a_exp_r;
    reg signed [9:0] s1_b_exp_r;
    reg signed [9:0] s1_c_exp_r;
    wire a_inf_w;
    wire b_inf_w;
    wire c_inf_w;
    wire a_nan_w;
    wire b_nan_w;
    wire c_nan_w;
    wire nan_w;
    wire classified_product_inf_w;
    reg [5:0] classes_r;
    wire product_zero_w;
    assign a_inf_w = (&a_i[30:23]) && !(|a_i[22:0]);
    assign b_inf_w = (&b_i[30:23]) && !(|b_i[22:0]);
    assign c_inf_w = !mul_i && (&c_i[30:23]) && !(|c_i[22:0]);
    assign a_nan_w = (&a_i[30:23]) && (|a_i[22:0]);
    assign b_nan_w = (&b_i[30:23]) && (|b_i[22:0]);
    assign c_nan_w = !mul_i && (&c_i[30:23]) && (|c_i[22:0]);
    assign product_zero_w = !(|a_i[30:0]) || !(|b_i[30:0]);
    assign classified_product_inf_w = classes_r[0] || classes_r[1];
    // Each metadata array has one writer; data are never reset.
    reg [31:0] special_data_r [1:8];
    reg special_r [1:8];
    reg product_sign_r [0:6];
    reg addend_sign_r [0:6];
    reg product_zero_r [0:5];
    reg addend_zero_r [0:1];
    assign nan_w = (|classes_r[5:3])
        || (classified_product_inf_w && product_zero_r[0])
        || (classified_product_inf_w && classes_r[2]
            && (product_sign_r[0] != addend_sign_r[0]));
    integer metadata_idx;
    always @(posedge clk_i) begin
        s1_a_r <= a_mantissa_w;
        s1_b_r <= b_mantissa_w;
        s1_c_r <= c_mantissa_w;
        s1_a_lz_r <= a_lz_w[4:0];
        s1_b_lz_r <= b_lz_w[4:0];
        s1_c_lz_r <= c_lz_w[4:0];
        // Capture raw exponents beside LZ. Subtract the normalization distance
        // at E2, keeping input selection -> LZ -> exponent carry off one edge.
        s1_a_exp_r <= a_i[30:23] == 0 ? -10'sd126
            : $signed({2'b0, a_i[30:23]}) - 10'sd127;
        s1_b_exp_r <= b_i[30:23] == 0 ? -10'sd126
            : $signed({2'b0, b_i[30:23]}) - 10'sd127;
        s1_c_exp_r <= c_w[30:23] == 0 ? -10'sd126
            : $signed({2'b0, c_w[30:23]}) - 10'sd127;
        // Classify each input at E1, then combine special cases at E2. The
        // canonical special-data pipeline and arithmetic return edge stay fixed.
        classes_r <= {c_nan_w, b_nan_w, a_nan_w, c_inf_w, b_inf_w, a_inf_w};
        special_r[1] <= nan_w || classified_product_inf_w || classes_r[2];
        special_data_r[1] <= nan_w ? 32'h7fc00000
            : {classified_product_inf_w ? product_sign_r[0] : addend_sign_r[0],
                8'hff, 23'b0};
        for (metadata_idx = 2; metadata_idx < 9; metadata_idx = metadata_idx + 1) begin
            special_r[metadata_idx] <= special_r[metadata_idx-1];
            special_data_r[metadata_idx] <= special_data_r[metadata_idx-1];
        end
        product_sign_r[0] <= product_sign_w;
        addend_sign_r[0] <= c_w[31];
        for (metadata_idx = 1; metadata_idx < 7; metadata_idx = metadata_idx + 1) begin
            product_sign_r[metadata_idx] <= product_sign_r[metadata_idx-1];
            addend_sign_r[metadata_idx] <= addend_sign_r[metadata_idx-1];
        end
        product_zero_r[0] <= product_zero_w;
        for (metadata_idx = 1; metadata_idx < 6; metadata_idx = metadata_idx + 1)
            product_zero_r[metadata_idx] <= product_zero_r[metadata_idx-1];
        addend_zero_r[0] <= !(|c_w[30:0]);
        addend_zero_r[1] <= addend_zero_r[0];
    end
    wire [23:0] s2_a_w;
    wire [23:0] s2_b_w;
    wire [23:0] s2_c_w;
    wire signed [9:0] s2_product_exp_w;
    wire [5:0] s2_lz_sum_w;
    wire signed [9:0] s2_c_exp_w;
    assign s2_a_w = s1_a_r << s1_a_lz_r;
    assign s2_b_w = s1_b_r << s1_b_lz_r;
    assign s2_c_w = s1_c_r << s1_c_lz_r;
    assign s2_lz_sum_w = {1'b0, s1_a_lz_r} + {1'b0, s1_b_lz_r};
    assign s2_product_exp_w = s1_a_exp_r + s1_b_exp_r
        - $signed({4'b0, s2_lz_sum_w});
    assign s2_c_exp_w = s1_c_exp_r - $signed({5'b0, s1_c_lz_r});
    wire [47:0] s5_product_w;
    edrv32_apm_gpu2_u24xu24 u_product (
        .clk_i(clk_i),
        .enable_i(6'b111111),
        .a_i(s2_a_w),
        .b_i(s2_b_w),
        .product_o(s5_product_w)
    );
    // Keep all 48 product bits plus seven low guard positions when cancellation is possible.
    // E6 captures low alignment; E7 combines high alignment and carry; E10 completes RNE/pack.
    // This replaces the 77-bit alignment without changing the ten-edge arithmetic contract.
    reg signed [9:0] s2_product_exp_r;
    reg signed [9:0] s2_c_exp_r;
    reg signed [9:0] s2_c_exp_m1_r;
    reg s2_product_zero_r;
    reg s2_c_zero_r;
    always @(posedge clk_i) begin
        s2_product_exp_r <= s2_product_exp_w;
        s2_c_exp_r <= s2_c_exp_w;
        s2_c_exp_m1_r <= s2_c_exp_w - 10'sd1;
        s2_product_zero_r <= product_zero_r[0];
        s2_c_zero_r <= addend_zero_r[0];
    end
    wire signed [9:0] s3_product_top_w;
    wire signed [9:0] s3_base_w;
    wire signed [10:0] s3_d_w;
    wire signed [10:0] unused_s3_n_w;
    wire [5:0] s3_d_shift_w;
    wire [5:0] s3_n_shift_w;
    // Parallel differences keep base selection off the E3 alignment-control path.
    assign s3_d_w = $signed({s2_product_exp_r[9], s2_product_exp_r})
        - $signed({s2_c_exp_m1_r[9], s2_c_exp_m1_r});
    assign unused_s3_n_w = $signed({s2_c_exp_m1_r[9], s2_c_exp_m1_r})
        - $signed({s2_product_exp_r[9], s2_product_exp_r});
    assign s3_d_shift_w = (|s3_d_w[9:6]) || (&s3_d_w[5:3]) ? 6'd56 : s3_d_w[5:0];
    assign s3_n_shift_w = (|unused_s3_n_w[9:6]) || (&unused_s3_n_w[5:3])
        ? 6'd56 : unused_s3_n_w[5:0];
    assign s3_product_top_w = s2_product_exp_r + 10'sd1;
    assign s3_base_w = s2_product_zero_r ? s2_c_exp_r
        : s2_c_zero_r || !s3_d_w[10]
            ? s3_product_top_w : s2_c_exp_r;
    reg [23:0] s2_c_r;
    reg [23:0] s3_c_mantissa_r;
    (* keep = "true", syn_preserve = 1 *) reg [47:0] s3_c_shift_r;
    reg [5:0] product_shift_r [3:4];
    (* keep = "true", syn_preserve = 1 *) reg [47:0] s5_product_shift_r;
    reg [47:0] s5_sticky_mask_r;
    wire [47:0] s5_sticky_mask_w;
    reg signed [9:0] base_exp_r [3:7];
    integer align_idx;
    always @(posedge clk_i) begin
        s2_c_r <= s2_c_w;
        s3_c_mantissa_r <= s2_c_r;
        s3_c_shift_r <= {8{s2_product_zero_r || s3_d_w[10] ? 6'd0 : s3_d_shift_w}};
        product_shift_r[3] <= s2_product_zero_r ? 6'd56
            : s2_c_zero_r || !s3_d_w[10] ? 6'd0 : s3_n_shift_w;
        base_exp_r[3] <= s3_base_w;
        s5_product_shift_r <= {8{product_shift_r[4]}};
        s5_sticky_mask_r <= s5_sticky_mask_w;
        for (align_idx = 4; align_idx < 5; align_idx = align_idx + 1)
            product_shift_r[align_idx] <= product_shift_r[align_idx-1];
        for (align_idx = 4; align_idx < 8; align_idx = align_idx + 1)
            base_exp_r[align_idx] <= base_exp_r[align_idx-1];
    end
    // E5: each threshold depends only on the existing E4 six-bit shift register.
    genvar sticky_bit;
    generate
        for (sticky_bit = 0; sticky_bit < 48; sticky_bit = sticky_bit+1) begin : g_sticky_mask
            localparam [5:0] THRESHOLD = sticky_bit + 7;
            assign s5_sticky_mask_w[sticky_bit] = product_shift_r[4] >= THRESHOLD;
        end
    endgenerate
    wire [55:0] s4_c_input_w;
    assign s4_c_input_w = {1'b0, s3_c_mantissa_r, 31'b0};
    wire [55:0] c_low_w [0:3] /* verilator split_var */;
    wire [55:0] c_high_w [0:3] /* verilator split_var */;
    assign c_low_w[0] = s4_c_input_w;
    reg [55:0] s4_c_r;
    (* keep = "true", syn_preserve = 1 *) reg [23:0] s4_c_high_r;
    reg [55:0] s5_c_r;
    reg [55:0] s6_c_r;
    assign c_high_w[0] = s4_c_r;
    genvar c_stage;
    genvar c_bit;
    generate
        for (c_stage = 0; c_stage < 3; c_stage = c_stage+1) begin : g_c_shift
            localparam LOW_STEP = 1 << c_stage;
            localparam HIGH_STEP = 8 << c_stage;
            for (c_bit = 0; c_bit < 56; c_bit = c_bit+1) begin : g_bit
                localparam LOW_CONTROL = (c_bit/7)*6 + c_stage;
                localparam HIGH_CONTROL = (c_bit/7)*3 + c_stage;
                if (c_bit+LOW_STEP < 56) begin : g_low
                    assign c_low_w[c_stage+1][c_bit] = s3_c_shift_r[LOW_CONTROL]
                        ? c_low_w[c_stage][c_bit+LOW_STEP] : c_low_w[c_stage][c_bit];
                end else begin : g_low_zero
                    assign c_low_w[c_stage+1][c_bit] = !s3_c_shift_r[LOW_CONTROL]
                        && c_low_w[c_stage][c_bit];
                end
                if (c_bit == 0) begin : g_jam
                    assign c_high_w[c_stage+1][c_bit] = s4_c_high_r[HIGH_CONTROL]
                        ? (|c_high_w[c_stage][HIGH_STEP:0]) : c_high_w[c_stage][0];
                end else if (c_bit+HIGH_STEP < 56) begin : g_high
                    assign c_high_w[c_stage+1][c_bit] = s4_c_high_r[HIGH_CONTROL]
                        ? c_high_w[c_stage][c_bit+HIGH_STEP] : c_high_w[c_stage][c_bit];
                end else begin : g_high_zero
                    assign c_high_w[c_stage+1][c_bit] = !s4_c_high_r[HIGH_CONTROL]
                        && c_high_w[c_stage][c_bit];
                end
            end
        end
    endgenerate
    always @(posedge clk_i) begin
        s4_c_r <= c_low_w[3];
        s4_c_high_r <= {s3_c_shift_r[47:45], s3_c_shift_r[41:39], s3_c_shift_r[35:33],
            s3_c_shift_r[29:27], s3_c_shift_r[23:21], s3_c_shift_r[17:15],
            s3_c_shift_r[11:9], s3_c_shift_r[5:3]};
        s5_c_r <= c_high_w[3];
        s6_c_r <= s5_c_r;
    end
    wire [55:0] s6_product_input_w;
    assign s6_product_input_w = {1'b0, s5_product_w, 7'b0};
    wire [55:0] s6_low_w [0:3] /* verilator split_var */;
    assign s6_low_w[0] = s6_product_input_w;
    reg [55:0] s6_product_partial_r;
    reg [2:0] s6_sticky_groups_r;
    // E6 reduces 16 three-term AND-OR leaves into 6/6/4 groups; E7 finishes the OR.
    wire [15:0] s6_jam_groups_w;
    genvar sticky_group;
    generate
        for (sticky_group = 0; sticky_group < 16; sticky_group = sticky_group+1)
            begin : g_sticky_reduce
            assign s6_jam_groups_w[sticky_group] =
                |(s5_product_w[sticky_group*3 +: 3] & s5_sticky_mask_r[sticky_group*3 +: 3]);
        end
    endgenerate
    (* keep = "true", syn_preserve = 1 *) reg [23:0] s6_product_high_r;
    // E6 consumes only three muxes after the APM. The input has seven exact low zeros.
    genvar product_stage;
    genvar product_bit;
    generate
        for (product_stage = 0; product_stage < 3; product_stage = product_stage+1)
            begin : g_product_low
            localparam STEP = 1 << product_stage;
            for (product_bit = 0; product_bit < 56; product_bit = product_bit+1) begin : g_bit
                localparam CONTROL = (product_bit/7)*6 + product_stage;
                if (product_bit+STEP < 56) begin : g_data
                    assign s6_low_w[product_stage+1][product_bit] = s5_product_shift_r[CONTROL]
                        ? s6_low_w[product_stage][product_bit+STEP]
                        : s6_low_w[product_stage][product_bit];
                end else begin : g_zero
                    assign s6_low_w[product_stage+1][product_bit] = !s5_product_shift_r[CONTROL]
                        && s6_low_w[product_stage][product_bit];
                end
            end
        end
    endgenerate
    always @(posedge clk_i) begin
        s6_product_partial_r <= s6_low_w[3];
        s6_sticky_groups_r <= {|s6_jam_groups_w[15:12], |s6_jam_groups_w[11:6],
            |s6_jam_groups_w[5:0]};
        s6_product_high_r <= {s5_product_shift_r[47:45], s5_product_shift_r[41:39],
            s5_product_shift_r[35:33], s5_product_shift_r[29:27], s5_product_shift_r[23:21],
            s5_product_shift_r[17:15], s5_product_shift_r[11:9], s5_product_shift_r[5:3]};
    end
    // Card112 E7 carry segment had +1.772ns: absorb the three high alignment muxes here.
    wire [55:0] s7_high_w [0:3] /* verilator split_var */;
    // A flat observation name preserves the alignment probe when Verilator splits stages.
    wire [55:0] s7_aligned_w;
    assign s7_aligned_w = s7_high_w[3];
    assign s7_high_w[0] = s6_product_partial_r;
    genvar high_stage;
    genvar high_bit;
    generate
        for (high_stage = 0; high_stage < 3; high_stage = high_stage+1) begin : g_product_high
            localparam STEP = 8 << high_stage;
            for (high_bit = 0; high_bit < 56; high_bit = high_bit+1) begin : g_bit
                localparam CONTROL = (high_bit/7)*3 + high_stage;
                if (high_bit == 0) begin : g_jam
                    assign s7_high_w[high_stage+1][high_bit] = |s6_sticky_groups_r;
                end else if (high_bit+STEP < 56) begin : g_data
                    assign s7_high_w[high_stage+1][high_bit] = s6_product_high_r[CONTROL]
                        ? s7_high_w[high_stage][high_bit+STEP] : s7_high_w[high_stage][high_bit];
                end else begin : g_zero
                    assign s7_high_w[high_stage+1][high_bit] = !s6_product_high_r[CONTROL]
                        && s7_high_w[high_stage][high_bit];
                end
            end
        end
    endgenerate
    wire opposite_w;
    assign opposite_w = product_sign_r[5] != addend_sign_r[5];
    reg [56:0] s7_forward_r;
    reg [55:0] s7_reverse_r;
    always @(posedge clk_i) begin
        s7_forward_r <= opposite_w ? {1'b0, s7_aligned_w} - {1'b0, s6_c_r}
            : {1'b0, s7_aligned_w} + {1'b0, s6_c_r};
        s7_reverse_r <= s6_c_r - s7_aligned_w;
    end
    wire [55:0] s8_magnitude_w;
    wire [6:0] s8_lz_w;
    wire [55:0] s8_marked_w;
    wire signed [9:0] s7_limit_w;
    wire [55:0] s7_limit_mark_w;
    reg [55:0] s7_limit_mark_r;
    reg s7_right_r;
    reg [5:0] s7_right_shift_r;
    assign s7_limit_w = base_exp_r[6] + 10'sd127;
    genvar mark_bit;
    generate
        for (mark_bit = 0; mark_bit < 56; mark_bit = mark_bit+1) begin : g_limit_mark
            // limit == 55-bit is base_exp == -72-bit; avoid the shared sum here.
            localparam signed [9:0] BASE_EXP = -72-mark_bit;
            assign s7_limit_mark_w[mark_bit] = base_exp_r[6] == BASE_EXP;
            // Four inputs per bit: fold the marker into the magnitude selection.
            assign s8_marked_w[mark_bit] = s7_limit_mark_r[mark_bit]
                | (s7_forward_r[56] && s7_reverse_r[mark_bit])
                | (!s7_forward_r[56] && s7_forward_r[mark_bit]);
        end
    endgenerate
    assign s8_magnitude_w = s7_forward_r[56] ? s7_reverse_r : s7_forward_r[55:0];
    edrv32_gpu2_fp32_lz56 u_lz_sum (
        .data_i(s8_marked_w),
        .count_o(s8_lz_w)
    );
    wire signed [9:0] s8_exp_w;
    always @(posedge clk_i) begin
        s7_limit_mark_r <= s7_limit_mark_w;
        s7_right_r <= s7_limit_w < 0;
        s7_right_shift_r <= s7_limit_w < -10'sd55 ? 6'd56 : -s7_limit_w[5:0];
    end
    assign s8_exp_w = base_exp_r[7] + 10'sd1 - $signed({3'b0, s8_lz_w});
    reg [55:0] s8_magnitude_r;
    reg signed [9:0] s8_exp_r;
    // Eight same-edge leaves: each shift bit drives <=14 data muxes plus one jam mux.
    (* keep = "true", syn_preserve = 1 *) reg [47:0] s8_shift_r;
    (* keep = "true", syn_preserve = 1 *) reg [4:0] s8_right_r;
    wire [5:0] s8_shift_control_w;
    assign s8_shift_control_w = s7_right_r ? s7_right_shift_r : s8_lz_w[5:0];
    reg s8_sign_r;
    reg s8_zero_r;
    reg s8_lower_sticky_r;
    always @(posedge clk_i) begin
        s8_magnitude_r <= s8_magnitude_w;
        s8_exp_r <= s8_exp_w;
        s8_right_r <= {5{s7_right_r}};
        s8_shift_r <= {8{s8_shift_control_w}};
        s8_zero_r <= !(|s8_magnitude_w);
        s8_lower_sticky_r <= |s8_magnitude_w[30:0];
        s8_sign_r <= !(|s8_magnitude_w)
            ? product_sign_r[6] && addend_sign_r[6]
            : s7_forward_r[56] ? addend_sign_r[6] : product_sign_r[6];
    end
    wire [23:0] s9_shift_w;
    (* keep = "true" *) wire [223:0] s9_left_w;
    (* keep = "true" *) wire [223:0] s9_right_w;
    assign s9_left_w[55:0] = s8_magnitude_r;
    assign s9_right_w[55:0] = s8_magnitude_r;
    genvar shift_stage;
    genvar shift_bit;
    genvar shift_choice;
    generate
        // One four-way selector per two shift bits: six data/control inputs
        // fit one LUT. Retain each pair's output before the following pair.
        for (shift_stage = 0; shift_stage < 3; shift_stage = shift_stage+1) begin : g_shift
            localparam BASE = shift_stage * 56;
            for (shift_bit = 0; shift_bit < 56; shift_bit = shift_bit+1) begin : g_bit
                localparam CONTROL = (shift_bit / 7)*6 + shift_stage*2;
                wire [3:0] left_choice_w;
                wire [3:0] right_choice_w;
                reg left_w;
                reg right_w;
                for (shift_choice = 0; shift_choice < 4;
                    shift_choice = shift_choice+1) begin : g_choice
                    localparam STEP = shift_choice << (shift_stage*2);
                    if (shift_bit >= STEP) begin : g_left_data
                        assign left_choice_w[shift_choice] = s9_left_w[BASE+shift_bit-STEP];
                    end else begin : g_left_zero
                        assign left_choice_w[shift_choice] = 1'b0;
                    end
                    if (shift_bit+STEP < 56) begin : g_right_data
                        assign right_choice_w[shift_choice] = s9_right_w[BASE+shift_bit+STEP];
                    end else begin : g_right_zero
                        assign right_choice_w[shift_choice] = 1'b0;
                    end
                end
                always @(*) begin
                    left_w = left_choice_w[0];
                    right_w = right_choice_w[0];
                    case (s8_shift_r[CONTROL +: 2])
                        2'd0: begin
                            left_w = left_choice_w[0];
                            right_w = right_choice_w[0];
                        end
                        2'd1: begin
                            left_w = left_choice_w[1];
                            right_w = right_choice_w[1];
                        end
                        2'd2: begin
                            left_w = left_choice_w[2];
                            right_w = right_choice_w[2];
                        end
                        2'd3: begin
                            left_w = left_choice_w[3];
                            right_w = right_choice_w[3];
                        end
                        default: begin
                            left_w = left_choice_w[0];
                            right_w = right_choice_w[0];
                        end
                    endcase
                end
                assign s9_left_w[BASE+56+shift_bit] = left_w;
                assign s9_right_w[BASE+56+shift_bit] = right_w;
            end
        end
        for (shift_bit = 32; shift_bit < 56; shift_bit = shift_bit+1) begin : g_shift_direction
            assign s9_shift_w[shift_bit-32] = s8_right_r[(shift_bit-28)/7]
                ? s9_right_w[168+shift_bit] : s9_left_w[168+shift_bit];
        end
    endgenerate
    reg [23:0] s9_mantissa_r;
    reg s9_increment_r;
    wire s9_left_increment_w;
    wire s9_right_increment_w;
    assign s9_left_increment_w = s9_left_w[199]
        && (s9_left_w[200] || (|s9_left_w[198:168]));
    // Every right shift that can round has shift<=24. The discarded bits
    // are consequently in the original low31 prefix captured at E8.
    assign s9_right_increment_w = s9_right_w[199]
        && (s9_right_w[200] || (|s9_right_w[198:168]) || s8_lower_sticky_r);
    wire [23:0] s10_mantissa_w;
    wire s10_increment_w;
    reg [7:0] s9_biased_r;
    reg s9_overflow_r;
    reg s9_max_exp_r;
    reg s9_sign_r;
    reg s9_zero_r;
    always @(posedge clk_i) begin
        // Complete normalization here; the final edge only rounds and packs.
        s9_mantissa_r <= s9_shift_w;
        s9_increment_r <= s8_right_r[4] ? s9_right_increment_w : s9_left_increment_w;
        // Bias and classify before rounding. E10 then has one eight-bit
        // carry increment rather than serial signed increment/bias/compare.
        s9_biased_r <= s8_exp_r < -10'sd126 ? 8'd1 : s8_exp_r[7:0] + 8'd127;
        s9_overflow_r <= s8_exp_r > 10'sd127;
        s9_max_exp_r <= s8_exp_r == 10'sd127;
        s9_sign_r <= s8_sign_r;
        s9_zero_r <= s8_zero_r;
    end
    assign s10_mantissa_w = s9_mantissa_r;
    assign s10_increment_w = s9_increment_r;
    wire [24:0] s10_rounded_w;
    wire [7:0] s10_biased_w;
    assign s10_rounded_w = {1'b0, s10_mantissa_w} + {24'b0, s10_increment_w};
    assign s10_biased_w = s9_biased_r + {7'b0, s10_rounded_w[24]};
    always @(posedge clk_i) begin
        result_o <= special_r[8] ? special_data_r[8]
            : s9_zero_r ? {s9_sign_r, 31'b0}
            : s9_overflow_r || (s9_max_exp_r && s10_rounded_w[24])
                ? {s9_sign_r, 8'hff, 23'b0}
            : {s9_sign_r, s10_rounded_w[24] ? s10_biased_w
                : s10_rounded_w[23] ? s10_biased_w : 8'b0,
                s10_rounded_w[24] ? s10_rounded_w[23:1] : s10_rounded_w[22:0]};
    end
    reg tap_special_r [1:6];
    reg [31:0] tap_special_data_r [1:6];
    wire tap_nan_w;
    assign tap_nan_w = classes_r[3] || classes_r[4]
        || (classified_product_inf_w && product_zero_r[0]);
    integer tap_idx;
    always @(posedge clk_i) begin
        tap_special_r[1] <= tap_nan_w || classified_product_inf_w;
        tap_special_data_r[1] <= tap_nan_w ? 32'h7fc00000
            : {product_sign_r[0], 8'hff, 23'b0};
        for (tap_idx = 2; tap_idx < 7; tap_idx = tap_idx + 1) begin
            tap_special_r[tap_idx] <= tap_special_r[tap_idx-1];
            tap_special_data_r[tap_idx] <= tap_special_data_r[tap_idx-1];
        end
    end
    reg signed [9:0] product_exp_r [2:5];
    integer exponent_idx;
    always @(posedge clk_i) begin
        product_exp_r[2] <= s2_product_exp_w;
        for (exponent_idx = 3; exponent_idx < 6; exponent_idx = exponent_idx + 1)
            product_exp_r[exponent_idx] <= product_exp_r[exponent_idx-1];
    end
    // APM output used to feed a 77-bit LZ/variable-shift/GRS chain (15 PDS levels).
    // Exponent-only underflow control is computed while the two APMs run.
    (* syn_preserve = 1 *) reg [35:0] tap_shift_r [3:5];
    reg tap_normal_r [3:5];
    reg signed [9:0] tap_high_exp_r [3:5];
    reg signed [9:0] tap_exp_r [3:5];
    integer tap_control_idx;
    wire signed [9:0] tap_limit_w;
    wire [5:0] tap_shift_control_w;
    assign tap_shift_control_w = tap_limit_w < -10'sd47 ? 6'd48
        : tap_limit_w < 0 ? -tap_limit_w[5:0] : 6'd0;
    assign tap_limit_w = product_exp_r[2] + 10'sd127;
    always @(posedge clk_i) begin
        tap_shift_r[3] <= {6{tap_shift_control_w}};
        tap_normal_r[3] <= product_exp_r[2] >= -10'sd126;
        tap_exp_r[3] <= product_exp_r[2] < -10'sd126 ? -10'sd126 : product_exp_r[2];
        tap_high_exp_r[3] <= product_exp_r[2] < -10'sd126 ? -10'sd126
            : product_exp_r[2] + 10'sd1;
        for (tap_control_idx = 4; tap_control_idx < 6; tap_control_idx = tap_control_idx+1) begin
            tap_shift_r[tap_control_idx] <= tap_shift_r[tap_control_idx-1];
            tap_normal_r[tap_control_idx] <= tap_normal_r[tap_control_idx-1];
            tap_high_exp_r[tap_control_idx] <= tap_high_exp_r[tap_control_idx-1];
            tap_exp_r[tap_control_idx] <= tap_exp_r[tap_control_idx-1];
        end
    end
    wire [47:0] tap_low_w [0:3] /* verilator split_var */;
    assign tap_low_w[0] = s5_product_w;
    reg [47:0] tap_partial_r;
    (* syn_preserve = 1 *) reg [17:0] tap_high_r;
    (* syn_preserve = 1 *) reg [5:0] tap_left_r;
    reg signed [9:0] tap_normal_exp_r;
    always @(posedge clk_i) begin
        tap_partial_r <= tap_low_w[3];
        tap_high_r <= {tap_shift_r[5][35:33], tap_shift_r[5][29:27],
            tap_shift_r[5][23:21], tap_shift_r[5][17:15],
            tap_shift_r[5][11:9], tap_shift_r[5][5:3]};
        tap_left_r <= {6{tap_normal_r[5] && !s5_product_w[47]}};
        tap_normal_exp_r <= s5_product_w[47] ? tap_high_exp_r[5] : tap_exp_r[5];
    end
    wire [47:0] tap_high_w [0:3] /* verilator split_var */;
    wire [47:0] tap_normal_w;
    assign tap_high_w[0] = tap_partial_r;
    genvar tap_stage;
    genvar tap_bit;
    generate
        for (tap_stage = 0; tap_stage < 3; tap_stage = tap_stage+1) begin : g_tap_shift
            localparam LOW_STEP = 1 << tap_stage;
            localparam HIGH_STEP = 8 << tap_stage;
            for (tap_bit = 0; tap_bit < 48; tap_bit = tap_bit+1) begin : g_bit
                localparam LOW_CONTROL = (tap_bit/8)*6 + tap_stage;
                localparam HIGH_CONTROL = (tap_bit/8)*3 + tap_stage;
                if (tap_bit == 0) begin : g_jam
                    assign tap_low_w[tap_stage+1][tap_bit] = tap_shift_r[5][LOW_CONTROL]
                        ? (|tap_low_w[tap_stage][LOW_STEP:0]) : tap_low_w[tap_stage][0];
                    assign tap_high_w[tap_stage+1][tap_bit] = tap_high_r[HIGH_CONTROL]
                        ? (|tap_high_w[tap_stage][HIGH_STEP:0]) : tap_high_w[tap_stage][0];
                end else begin : g_data
                    localparam LOW_EXISTS = tap_bit+LOW_STEP < 48;
                    if (LOW_EXISTS) begin : g_low
                        assign tap_low_w[tap_stage+1][tap_bit] = tap_shift_r[5][LOW_CONTROL]
                            ? tap_low_w[tap_stage][tap_bit+LOW_STEP]
                            : tap_low_w[tap_stage][tap_bit];
                    end else begin : g_low_zero
                        assign tap_low_w[tap_stage+1][tap_bit] = !tap_shift_r[5][LOW_CONTROL]
                            && tap_low_w[tap_stage][tap_bit];
                    end
                    if (tap_bit+HIGH_STEP < 48) begin : g_high
                        assign tap_high_w[tap_stage+1][tap_bit] = tap_high_r[HIGH_CONTROL]
                            ? tap_high_w[tap_stage][tap_bit+HIGH_STEP]
                            : tap_high_w[tap_stage][tap_bit];
                    end else begin : g_high_zero
                        assign tap_high_w[tap_stage+1][tap_bit] = !tap_high_r[HIGH_CONTROL]
                            && tap_high_w[tap_stage][tap_bit];
                    end
                end
            end
        end
        for (tap_bit = 0; tap_bit < 48; tap_bit = tap_bit+1) begin : g_tap_left
            localparam BIT = tap_bit;
            if (BIT == 0) begin : g_zero
                assign tap_normal_w[tap_bit] = !tap_left_r[0] && tap_high_w[3][0];
            end else begin : g_data
                assign tap_normal_w[tap_bit] = tap_left_r[tap_bit/8]
                    ? tap_high_w[3][tap_bit-1] : tap_high_w[3][tap_bit];
            end
        end
    endgenerate
    reg [23:0] tap_s6_mantissa_r;
    reg tap_s6_increment_r;
    reg [7:0] tap_s6_biased_r;
    reg tap_s6_overflow_r;
    reg tap_s6_max_exp_r;
    always @(posedge clk_i) begin
        tap_s6_mantissa_r <= tap_normal_w[47:24];
        tap_s6_increment_r <= tap_normal_w[23]
            && (tap_normal_w[24] || (|tap_normal_w[22:0]));
        tap_s6_biased_r <= tap_normal_exp_r[7:0] + 8'd127;
        tap_s6_overflow_r <= tap_normal_exp_r > 10'sd127;
        tap_s6_max_exp_r <= tap_normal_exp_r == 10'sd127;
    end
    reg tap_product_sign_r;
    reg tap_product_zero_r;
    always @(posedge clk_i) begin
        tap_product_sign_r <= product_sign_r[5];
        tap_product_zero_r <= product_zero_r[5];
    end
    wire [24:0] tap_s7_rounded_w;
    wire [7:0] tap_s7_biased_w;
    assign tap_s7_rounded_w = {1'b0, tap_s6_mantissa_r} + {24'b0, tap_s6_increment_r};
    assign tap_s7_biased_w = tap_s6_biased_r + {7'b0, tap_s7_rounded_w[24]};
    always @(posedge clk_i) begin
        product_o <= tap_special_r[6] ? tap_special_data_r[6]
            : tap_product_zero_r ? {tap_product_sign_r, 31'b0}
            : tap_s6_overflow_r || (tap_s6_max_exp_r && tap_s7_rounded_w[24])
                ? {tap_product_sign_r, 8'hff, 23'b0}
            : {tap_product_sign_r, tap_s7_rounded_w[24] ? tap_s7_biased_w
                : tap_s7_rounded_w[23] ? tap_s7_biased_w : 8'b0,
                tap_s7_rounded_w[24] ? tap_s7_rounded_w[23:1] : tap_s7_rounded_w[22:0]};
    end
endmodule
