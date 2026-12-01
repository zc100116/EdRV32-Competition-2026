// File: edrv32_cpu2_fpu_div64.v
// Spec: fpu-spec 2.2, 5.3, 5.4; design 2026-12-01-cpu2-fpu-fd.
// Description: Radix-4 DIV/SQRT iteration shared by S and D; FD uses it instead of div32.
// S operands are left-aligned and take 13 digits (a 26-bit result), D takes 28 digits
// (56 bits). The result waits here until arith32 or arith64 takes it for rounding. Only
// subnormal inputs need extra steps.
// Clock domain: clk_sys.
module edrv32_cpu2_fpu_div64 (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // M stage: load_i captures the operands (S in the low word) with the classes of that
    // format; W starts the operation at its commit.
    input wire load_i,
    input wire double_i,
    input wire sqrt_i,
    input wire [63:0] a_i,
    input wire [63:0] b_i,
    input wire [3:0] ca_i,
    input wire [3:0] cb_i,
    input wire [2:0] rm_i,
    input wire [4:0] rd_i,
    input wire start_i,

    // Result, held until take_i. S uses q_o[25:0] and exp_o[8:0].
    output wire busy_o,
    output wire done_o,
    output wire double_o,
    input wire take_i,
    output wire [55:0] q_o,
    output wire sticky_o,
    output wire [11:0] exp_o,
    output wire [4:0] rd_o,
    output wire [2:0] rm_o,
    output wire sign_o,
    output wire [1:0] special_o,
    output wire [1:0] flags_o
);
    wire [10:0] fa_w;
    wire [10:0] fb_w;
    wire [10:0] ea_w;
    wire [10:0] eb_w;
    wire [52:0] ma_w;
    wire [52:0] mb_w;
    wire a_sign_w;
    wire b_sign_w;
    wire invalid_w;
    wire nan_w;
    wire infinite_w;
    wire zero_w;
    assign fa_w = double_i ? a_i[62:52] : {3'b0, a_i[30:23]};
    assign fb_w = double_i ? b_i[62:52] : {3'b0, b_i[30:23]};
    assign ea_w = {fa_w[10:1], fa_w[0] || fa_w == 11'd0};
    assign eb_w = {fb_w[10:1], fb_w[0] || fb_w == 11'd0};
    assign ma_w = {fa_w != 11'd0, double_i ? a_i[51:0] : {a_i[22:0], 29'b0}};
    assign mb_w = {fb_w != 11'd0, double_i ? b_i[51:0] : {b_i[22:0], 29'b0}};
    assign a_sign_w = double_i ? a_i[63] : a_i[31];
    assign b_sign_w = double_i ? b_i[63] : b_i[31];
    // Classes are {snan, nan, inf, zero}.
    assign invalid_w = ca_i[3] || (sqrt_i ? a_sign_w && !ca_i[0] && !ca_i[2] :
        cb_i[3] || (ca_i[0] && cb_i[0]) || (ca_i[1] && cb_i[1]));
    assign nan_w = invalid_w || ca_i[2] || (!sqrt_i && cb_i[2]);
    assign infinite_w = ca_i[1] || (!sqrt_i && cb_i[0]);
    assign zero_w = ca_i[0] || (!sqrt_i && cb_i[1]);

    reg run_r;
    reg done_r;
    reg double_r;
    reg sqrt_r;
    reg sign_r;
    reg [1:0] special_r;
    reg [1:0] flags_r;
    reg [2:0] rm_r;
    reg [4:0] rd_r;
    reg [4:0] count_r;
    reg signed [12:0] exp_r;
    reg [53:0] d_r;
    reg [57:0] rem_r;
    reg [55:0] q_r;

    // ------------------------------------------------------------------
    // One digit: DIV uses 4R and multiples of the divisor; SQRT uses 16R plus the next
    // radicand bits and (8Q + d)d. The third trial continues from the second.
    // ------------------------------------------------------------------
    wire norm_w;
    wire end_w;
    wire last_w;
    wire [59:0] x_w;
    wire [59:0] t1_w;
    wire [59:0] t2_w;
    wire [59:0] t3_w;
    wire [60:0] diff1_w;
    wire [60:0] diff2_w;
    wire [60:0] diff3_w;
    wire [1:0] digit_w;
    wire [59:0] next_w;
    assign norm_w = !sqrt_r && !d_r[52] && special_r == 2'd0;
    assign x_w = sqrt_r ? {rem_r[55:0], d_r[53:50]} : {2'b0, rem_r};
    assign t1_w = sqrt_r ? {1'b0, q_r, 3'b001} : {7'b0, d_r[52:0]};
    assign t2_w = sqrt_r ? {q_r, 4'b0100} : {6'b0, d_r[52:0], 1'b0};
    assign t3_w = sqrt_r ? {1'b0, q_r, 3'b101} : {7'b0, d_r[52:0]};
    assign diff1_w = {1'b0, x_w} - {1'b0, t1_w};
    assign diff2_w = {1'b0, x_w} - {1'b0, t2_w};
    assign diff3_w = diff2_w - {1'b0, t3_w};
    assign digit_w = {!diff2_w[60], diff2_w[60] ? !diff1_w[60] : !diff3_w[60]};
    assign next_w = digit_w == 2'd0 ? x_w : digit_w == 2'd1 ? diff1_w[59:0] :
        digit_w == 2'd2 ? diff2_w[59:0] : diff3_w[59:0];
    // A subnormal dividend or radicand only adds leading zero digits, each worth 2^2.
    assign end_w = count_r == (double_r ? 5'd27 : 5'd12);
    assign last_w = end_w && (special_r != 2'd0 || (double_r ? |q_r[53:52] : |q_r[23:22]));

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            run_r <= 1'b0;
            done_r <= 1'b0;
        end else begin
            if (start_i)
                run_r <= 1'b1;
            else if (run_r && !norm_w && last_w)
                run_r <= 1'b0;
            done_r <= !take_i && (done_r || (run_r && !norm_w && last_w));
        end
    end
    always @(posedge clk_i) begin
        if (load_i) begin
            double_r <= double_i;
            sqrt_r <= sqrt_i;
            sign_r <= sqrt_i ? a_sign_w : a_sign_w ^ b_sign_w;
            special_r <= nan_w ? 2'd3 : infinite_w ? 2'd2 : zero_w ? 2'd1 : 2'd0;
            flags_r <= {invalid_w, !sqrt_i && !nan_w && cb_i[0] && !ca_i[1]};
            rm_r <= rm_i;
            rd_r <= rd_i;
        end
    end
    always @(posedge clk_i) begin
        if (load_i) begin
            count_r <= 5'd0;
            q_r <= 56'b0;
            // exp_r is completed by exp_o. The first trial remainder is 2a for DIV.
            exp_r <= sqrt_i ? {3'b0, ea_w[10:1]} + {12'b0, ea_w[0]} :
                {2'b0, ea_w} - {2'b0, eb_w};
            // An even unbiased exponent (odd ea) needs no extra radicand shift.
            d_r <= !sqrt_i ? {1'b0, mb_w} : ea_w[0] ? {1'b0, ma_w} : {ma_w, 1'b0};
            rem_r <= sqrt_i ? 58'b0 : {4'b0, ma_w, 1'b0};
        end else if (run_r && norm_w) begin
            d_r <= {d_r[52:0], 1'b0};
            exp_r <= exp_r + 13'sd1;
        end else if (run_r) begin
            q_r <= {q_r[53:0], digit_w};
            rem_r <= sqrt_r ? next_w[57:0] : {next_w[55:0], 2'b0};
            if (sqrt_r)
                d_r <= {d_r[49:0], 4'b0};
            if (!end_w)
                count_r <= count_r + 5'd1;
            else if (!last_w)
                exp_r <= exp_r - 13'sd2;
        end
    end

    // Window bit 43 holds q_r[25] of S, window bit 107 holds q_r[55] of D. A result too
    // small for the window is only sticky.
    wire signed [12:0] exp_w;
    assign exp_w = exp_r + (double_r ? (sqrt_r ? 13'sd566 : 13'sd1078) :
        (sqrt_r ? 13'sd95 : 13'sd159));
    assign exp_o = exp_w[12] ? 12'd0 : exp_w[11:0];
    assign busy_o = run_r || done_r;
    assign done_o = done_r;
    assign double_o = double_r;
    assign q_o = q_r;
    assign sticky_o = |rem_r;
    assign rd_o = rd_r;
    assign rm_o = rm_r;
    assign sign_o = sign_r;
    assign special_o = special_r;
    assign flags_o = flags_r;

    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_w = ^{next_w[59:58]};
    /* verilator lint_on UNUSEDSIGNAL */
endmodule
