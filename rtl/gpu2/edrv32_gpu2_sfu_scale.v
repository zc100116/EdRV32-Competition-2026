// File: edrv32_gpu2_sfu_scale.v
// Spec: gpu-v2-spec 2.4; M-6 final two-edge SFU scaling/packing.
// Description: Exact binary scaling with RNE gradual underflow and arithmetic classification.
// Clock domain: clk_gpu. Arithmetic input is a finite normal or zero; front end owns specials.
module edrv32_gpu2_sfu_scale (
    // Clock and numerical result from an arithmetic engine.
    input wire clk_i,
    input wire [31:0] data_i,
    input wire signed [9:0] scale_i,
    input wire sign_i,
    input wire special_i,
    input wire [31:0] special_data_i,

    // Final scalar return after two sampling edges.
    output reg [31:0] data_o
);
    (* keep = "true" *) wire signed [10:0] biased_exponent_w;
    (* keep = "true" *) wire [4:0] delta_w;
    (* keep = "true" *) wire [4:0] shift_w;
    wire [9:0] unused_normal_sum_w;
    (* keep = "true" *) wire normal_w;
    assign biased_exponent_w = $signed({3'b0, data_i[30:23]})
        + $signed({scale_i[9], scale_i});
    assign delta_w = 5'd1 - biased_exponent_w[4:0];
    // For scale -256..-1, positive bias is exp+scale[7:0] >=257.
    // Its strict carry is available before an eleven-bit zero/sign reduction.
    // More negative scales always underflow; nonnegative scales are normal.
    assign unused_normal_sum_w = {2'b0, data_i[30:23]}
        + {2'b0, scale_i[7:0]} + 10'd255;
    assign normal_w = !scale_i[9] || (scale_i[8] && unused_normal_sum_w[9]);
    // Values below half the minimum subnormal round to zero independently of
    // the barrel. Keep that classification off the low-shift selection path.
    assign shift_w = normal_w ? 5'd0 : delta_w;
    // Plain shifts carry mantissa/guard; independent prefix FF preserve all
    // discarded bits before the final shift/RNE edge.
    wire [23:0] prefix_mantissa_w;
    reg [3:0] sticky_prefix_w;
    assign prefix_mantissa_w = {1'b1, data_i[22:0]};
    always @(*) begin
        sticky_prefix_w = 4'b0;
        case (delta_w[2:0])
            3'd0: sticky_prefix_w = {(|prefix_mantissa_w[22:0]), (|prefix_mantissa_w[14:0]),
                (|prefix_mantissa_w[6:0]), 1'b0};
            3'd1: sticky_prefix_w = {(|prefix_mantissa_w[23:0]), (|prefix_mantissa_w[15:0]),
                (|prefix_mantissa_w[7:0]), 1'b0};
            3'd2: sticky_prefix_w = {(|prefix_mantissa_w[23:0]), (|prefix_mantissa_w[16:0]),
                (|prefix_mantissa_w[8:0]), (|prefix_mantissa_w[0:0])};
            3'd3: sticky_prefix_w = {(|prefix_mantissa_w[23:0]), (|prefix_mantissa_w[17:0]),
                (|prefix_mantissa_w[9:0]), (|prefix_mantissa_w[1:0])};
            3'd4: sticky_prefix_w = {(|prefix_mantissa_w[23:0]), (|prefix_mantissa_w[18:0]),
                (|prefix_mantissa_w[10:0]), (|prefix_mantissa_w[2:0])};
            3'd5: sticky_prefix_w = {(|prefix_mantissa_w[23:0]), (|prefix_mantissa_w[19:0]),
                (|prefix_mantissa_w[11:0]), (|prefix_mantissa_w[3:0])};
            3'd6: sticky_prefix_w = {(|prefix_mantissa_w[23:0]), (|prefix_mantissa_w[20:0]),
                (|prefix_mantissa_w[12:0]), (|prefix_mantissa_w[4:0])};
            3'd7: sticky_prefix_w = {(|prefix_mantissa_w[23:0]), (|prefix_mantissa_w[21:0]),
                (|prefix_mantissa_w[13:0]), (|prefix_mantissa_w[5:0])};
            default: sticky_prefix_w = 4'b0;
        endcase
    end
    wire [25:1] initial_w;
    (* keep = "true" *) wire [25:1] low_pair_w;
    wire [25:1] low_shift_w;
    assign initial_w = {1'b1, data_i[22:0], 1'b0};
    genvar low_bit;
    genvar low_choice;
    generate
        for (low_bit = 1; low_bit < 26; low_bit = low_bit+1) begin : g_low
            localparam BIT = low_bit;
            wire [3:0] choices_w;
            reg selected_w;
            for (low_choice = 0; low_choice < 4; low_choice = low_choice+1) begin : g_choice
                localparam STEP = low_choice;
                if (BIT+STEP < 26) begin : g_data
                    assign choices_w[low_choice] = initial_w[BIT+STEP];
                end else begin : g_zero
                    assign choices_w[low_choice] = 1'b0;
                end
            end
            always @(*) begin
                selected_w = choices_w[0];
                case (shift_w[1:0])
                    2'd0: selected_w = choices_w[0];
                    2'd1: selected_w = choices_w[1];
                    2'd2: selected_w = choices_w[2];
                    2'd3: selected_w = choices_w[3];
                    default: selected_w = choices_w[0];
                endcase
            end
            assign low_pair_w[BIT] = selected_w;
            if (BIT+4 < 26) begin : g_high
                assign low_shift_w[BIT] = shift_w[2] ? low_pair_w[BIT+4] : low_pair_w[BIT];
            end else begin : g_high_zero
                assign low_shift_w[BIT] = !shift_w[2] && low_pair_w[BIT];
            end
        end
    endgenerate
    reg [25:1] s1_partial_r;
    (* keep = "true", syn_preserve = 1 *) reg [7:0] s1_high_shift_r;
    reg [3:0] s1_sticky_r;
    reg signed [10:0] s1_biased_exponent_r;
    reg s1_zero_r;
    reg s1_sign_r;
    reg s1_special_r;
    reg [31:0] s1_special_data_r;
    always @(posedge clk_i) begin
        s1_partial_r <= low_shift_w;
        s1_high_shift_r <= {4{shift_w[4:3]}};
        // Normal scaling has a zero guard, so its sticky bits are unused.
        // Prefix selection can bypass the normal/subnormal classification.
        s1_sticky_r <= sticky_prefix_w;
        s1_biased_exponent_r <= biased_exponent_w;
        s1_zero_r <= data_i[30:0] == 0 || biased_exponent_w < -11'sd23;
        s1_sign_r <= data_i[31] ^ sign_i;
        s1_special_r <= special_i;
        s1_special_data_r <= special_data_i;
    end
    wire [25:1] high_shift_w [0:2] /* verilator split_var */;
    assign high_shift_w[0] = s1_partial_r;
    genvar high_stage;
    genvar high_bit;
    generate
        for (high_stage = 0; high_stage < 2; high_stage = high_stage+1) begin : g_high
            localparam STEP = 8 << high_stage;
            for (high_bit = 1; high_bit < 26; high_bit = high_bit+1) begin : g_bit
                localparam CONTROL = (high_bit/7)*2 + high_stage;
                if (high_bit+STEP < 26) begin : g_data
                    assign high_shift_w[high_stage+1][high_bit] = s1_high_shift_r[CONTROL]
                        ? high_shift_w[high_stage][high_bit+STEP]
                        : high_shift_w[high_stage][high_bit];
                end else begin : g_zero
                    assign high_shift_w[high_stage+1][high_bit] = !s1_high_shift_r[CONTROL]
                        && high_shift_w[high_stage][high_bit];
                end
            end
        end
    endgenerate
    wire increment_w;
    reg sticky_w;
    always @(*) begin
        sticky_w = s1_sticky_r[0];
        case (s1_high_shift_r[1:0])
            2'd0: sticky_w = s1_sticky_r[0];
            2'd1: sticky_w = s1_sticky_r[1];
            2'd2: sticky_w = s1_sticky_r[2];
            2'd3: sticky_w = s1_sticky_r[3];
            default: sticky_w = s1_sticky_r[0];
        endcase
    end
    assign increment_w = high_shift_w[2][1] && (high_shift_w[2][2] || sticky_w);
    wire [23:0] s2_rounded_w;
    wire [7:0] s2_biased_w;
    assign s2_rounded_w = high_shift_w[2][25:2] + {23'b0, increment_w};
    assign s2_biased_w = s1_biased_exponent_r[7:0];
    always @(posedge clk_i) begin
        data_o <= s1_special_r ? s1_special_data_r
            : s1_zero_r ? {s1_sign_r, 31'b0}
            : s1_biased_exponent_r > 11'sd254 ? {s1_sign_r, 8'hff, 23'b0}
            : {s1_sign_r, s1_biased_exponent_r < 11'sd1 ? {7'b0, s2_rounded_w[23]}
                : s2_biased_w, s2_rounded_w[22:0]};
    end
endmodule
