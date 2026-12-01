// File: edrv32_cpu2_fpu_div32.v
// Spec: fpu-spec 2.2, 5.3, 5.4; design 2026-12-01-cpu2-fpu-integration.
// Description: Single-precision radix-4 DIV/SQRT iteration. M loads the operands and a W
// commit starts it. Thirteen digits give a 26-bit result and a sticky bit, which wait here
// until arith32 takes them for rounding. Only subnormal inputs need extra steps.
// Clock domain: clk_sys.
module edrv32_cpu2_fpu_div32 (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // M stage: load_i captures the operands; W starts the operation at its commit.
    input wire load_i,
    input wire sqrt_i,
    input wire [31:0] a_i,
    input wire [31:0] b_i,
    input wire [3:0] ca_i,
    input wire [3:0] cb_i,
    input wire [2:0] rm_i,
    input wire [4:0] rd_i,
    input wire start_i,

    // Result, held until take_i.
    output wire busy_o,
    output wire done_o,
    input wire take_i,
    output wire [25:0] q_o,
    output wire sticky_o,
    output wire [8:0] exp_o,
    output wire [4:0] rd_o,
    output wire [2:0] rm_o,
    output wire sign_o,
    output wire [1:0] special_o,
    output wire [1:0] flags_o
);
    wire [7:0] ea_w;
    wire [7:0] eb_w;
    wire [23:0] ma_w;
    wire [23:0] mb_w;
    wire invalid_w;
    wire nan_w;
    wire infinite_w;
    wire zero_w;
    assign ea_w = {a_i[30:24], a_i[23] || a_i[30:23] == 8'd0};
    assign eb_w = {b_i[30:24], b_i[23] || b_i[30:23] == 8'd0};
    assign ma_w = {a_i[30:23] != 8'd0, a_i[22:0]};
    assign mb_w = {b_i[30:23] != 8'd0, b_i[22:0]};
    // Classes are {snan, nan, inf, zero}.
    assign invalid_w = ca_i[3] || (sqrt_i ? a_i[31] && !ca_i[0] && !ca_i[2] :
        cb_i[3] || (ca_i[0] && cb_i[0]) || (ca_i[1] && cb_i[1]));
    assign nan_w = invalid_w || ca_i[2] || (!sqrt_i && cb_i[2]);
    assign infinite_w = ca_i[1] || (!sqrt_i && cb_i[0]);
    assign zero_w = ca_i[0] || (!sqrt_i && cb_i[1]);

    reg run_r;
    reg done_r;
    reg sqrt_r;
    reg sign_r;
    reg [1:0] special_r;
    reg [1:0] flags_r;
    reg [2:0] rm_r;
    reg [4:0] rd_r;
    reg [3:0] count_r;
    reg signed [10:0] exp_r;
    reg [24:0] d_r;
    reg [27:0] rem_r;
    reg [25:0] q_r;

    // ------------------------------------------------------------------
    // One digit: DIV uses 4R and multiples of the divisor; SQRT uses 16R plus the next
    // radicand bits and (8Q + d)d. The third trial continues from the second.
    // ------------------------------------------------------------------
    wire norm_w;
    wire last_w;
    wire [29:0] x_w;
    wire [29:0] t1_w;
    wire [29:0] t2_w;
    wire [29:0] t3_w;
    wire [30:0] diff1_w;
    wire [30:0] diff2_w;
    wire [30:0] diff3_w;
    wire [1:0] digit_w;
    wire [29:0] next_w;
    assign norm_w = !sqrt_r && !d_r[23] && special_r == 2'd0;
    assign x_w = sqrt_r ? {rem_r[25:0], d_r[24:21]} : {2'b0, rem_r};
    assign t1_w = sqrt_r ? {1'b0, q_r, 3'b001} : {6'b0, d_r[23:0]};
    assign t2_w = sqrt_r ? {q_r, 4'b0100} : {5'b0, d_r[23:0], 1'b0};
    assign t3_w = sqrt_r ? {1'b0, q_r, 3'b101} : {6'b0, d_r[23:0]};
    assign diff1_w = {1'b0, x_w} - {1'b0, t1_w};
    assign diff2_w = {1'b0, x_w} - {1'b0, t2_w};
    assign diff3_w = diff2_w - {1'b0, t3_w};
    assign digit_w = {!diff2_w[30], diff2_w[30] ? !diff1_w[30] : !diff3_w[30]};
    assign next_w = digit_w == 2'd0 ? x_w : digit_w == 2'd1 ? diff1_w[29:0] :
        digit_w == 2'd2 ? diff2_w[29:0] : diff3_w[29:0];
    // A subnormal dividend or radicand only adds leading zero digits, each worth 2^2.
    assign last_w = count_r == 4'd12 && (|q_r[23:22] || special_r != 2'd0);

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
            sqrt_r <= sqrt_i;
            sign_r <= sqrt_i ? a_i[31] : a_i[31] ^ b_i[31];
            special_r <= nan_w ? 2'd3 : infinite_w ? 2'd2 : zero_w ? 2'd1 : 2'd0;
            flags_r <= {invalid_w, !sqrt_i && !nan_w && cb_i[0] && !ca_i[1]};
            rm_r <= rm_i;
            rd_r <= rd_i;
        end
    end
    always @(posedge clk_i) begin
        if (load_i) begin
            count_r <= 4'd0;
            q_r <= 26'b0;
            // exp_r is completed by exp_o. The first trial remainder is 2a for DIV.
            exp_r <= sqrt_i ? {4'b0, ea_w[7:1]} + {10'b0, ea_w[0]} :
                {3'b0, ea_w} - {3'b0, eb_w};
            // An even unbiased exponent (odd ea) needs no extra radicand shift.
            d_r <= !sqrt_i ? {1'b0, mb_w} : ea_w[0] ? {1'b0, ma_w} : {ma_w, 1'b0};
            rem_r <= sqrt_i ? 28'b0 : {3'b0, ma_w, 1'b0};
        end else if (run_r && norm_w) begin
            d_r <= {d_r[23:0], 1'b0};
            exp_r <= exp_r + 11'sd1;
        end else if (run_r) begin
            q_r <= {q_r[23:0], digit_w};
            rem_r <= sqrt_r ? next_w[27:0] : {next_w[25:0], 2'b0};
            if (sqrt_r)
                d_r <= {d_r[20:0], 4'b0};
            if (count_r != 4'd12)
                count_r <= count_r + 4'd1;
            else if (!last_w)
                exp_r <= exp_r - 11'sd2;
        end
    end

    // Window bit 43 holds q_r[25]. A result too small for the window is only sticky.
    wire signed [10:0] exp_w;
    assign exp_w = exp_r + (sqrt_r ? 11'sd95 : 11'sd159);
    assign exp_o = exp_w[10] ? 9'd0 : exp_w[8:0];
    assign busy_o = run_r || done_r;
    assign done_o = done_r;
    assign q_o = q_r;
    assign sticky_o = |rem_r;
    assign rd_o = rd_r;
    assign rm_o = rm_r;
    assign sign_o = sign_r;
    assign special_o = special_r;
    assign flags_o = flags_r;

    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_w = ^{exp_w[9], next_w[29:28]};
    /* verilator lint_on UNUSEDSIGNAL */
endmodule
