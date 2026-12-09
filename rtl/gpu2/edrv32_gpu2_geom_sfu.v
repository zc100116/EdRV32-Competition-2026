// File: edrv32_gpu2_geom_sfu.v
// Spec: gpu-v2-spec 2.4 (RCP64/RSQ64 two Newton steps, LOG49 pair, EXP64 five-term residual,
//       tables in one DRM); design 2026-12-08-gpu2-geom-rewrite section 3.
// Description: Scalar SFU for the vertex engine and post. Integer preparation mirrors the model
//              sfu.py step by step (normalisation, table index, floor/residual), the FP32
//              steps run as a fixed micro-sequence on one FMA lane shared by eight job slots,
//              and a final power-of-two scale rounds once (subnormal/overflow as fp32.pack).
//              Ops: 0 RCP, 1 RSQ, 2 LOG2, 3 EXP2.
// Clock domain: clk_gpu.
module edrv32_gpu2_geom_sfu (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Engine requests, tag = context; never refused (one per context outstanding).
    input wire eng_valid_i,
    input wire [1:0] eng_op_i,
    input wire [31:0] eng_data_i,
    input wire [3:0] eng_tag_i,

    // Post requests.
    input wire post_valid_i,
    output wire post_ready_o,
    input wire [1:0] post_op_i,
    input wire [31:0] post_data_i,
    input wire [3:0] post_tag_i,

    // Results, at most one per clock; both users accept every result.
    output wire res_valid_o,
    output wire res_post_o,
    output wire [3:0] res_tag_o,
    output wire [31:0] res_data_o,

    // No request queued and no job in flight.
    output wire idle_o
);
    localparam [1:0] OP_RCP = 2'd0;
    localparam [1:0] OP_RSQ = 2'd1;
    localparam [1:0] OP_LOG = 2'd2;
    localparam [1:0] OP_EXP = 2'd3;
    localparam SLOTS = 8;

    // Micro-step operand selects.
    localparam [1:0] A_R0 = 2'd0;
    localparam [1:0] A_R1 = 2'd1;
    localparam [1:0] A_ROM = 2'd2;
    localparam [2:0] B_R0 = 3'd0;
    localparam [2:0] B_R1 = 3'd1;
    localparam [2:0] B_R2 = 3'd2;
    localparam [2:0] B_ROM = 3'd3;
    localparam [2:0] B_K = 3'd4;
    localparam [2:0] C_R0 = 3'd0;
    localparam [2:0] C_R1 = 3'd1;
    localparam [2:0] C_R2 = 3'd2;
    localparam [2:0] C_ROM = 3'd3;
    localparam [2:0] C_K = 3'd4;
    localparam [2:0] C_PZ = 3'd5;

    integer n;

    function [4:0] lzc24;
        input [23:0] v_i;
        integer j;
        begin
            lzc24 = 5'd24;
            for (j = 0; j < 24; j = j + 1) begin
                if (v_i[j]) lzc24 = 5'd23 - j[4:0];
            end
        end
    endfunction

    function [3:0] lzc8;
        input [7:0] v_i;
        integer j;
        begin
            lzc8 = 4'd8;
            for (j = 0; j < 8; j = j + 1) begin
                if (v_i[j]) lzc8 = 4'd7 - j[3:0];
            end
        end
    endfunction

    // ------------------------------------------------------------------
    // Request intake. Engine requests are kept per tag in LUTRAM with a pending bit.
    // ------------------------------------------------------------------
    reg eng_wr_en_r;
    reg [3:0] eng_wr_tag_r;
    reg [33:0] eng_wr_data_r;
    reg [15:0] pending_r;
    reg post_full_r;
    reg [1:0] post_op_r;
    reg [31:0] post_data_r;
    reg [3:0] post_tag_r;
    always @(posedge clk_i) begin
        eng_wr_tag_r <= eng_tag_i;
        eng_wr_data_r <= {eng_op_i, eng_data_i};
        if (post_valid_i && !post_full_r) begin
            post_op_r <= post_op_i;
            post_data_r <= post_data_i;
            post_tag_r <= post_tag_i;
        end
    end
    assign post_ready_o = !post_full_r;

    // Job slots.
    reg [SLOTS-1:0] slot_busy_r;
    reg [SLOTS-1:0] slot_ready_r;

    // ------------------------------------------------------------------
    // A0: pick a request and reserve a slot. Engine and post alternate when both wait.
    // ------------------------------------------------------------------
    wire stall_w;
    reg turn_r;
    // Round-robin over pending tags: tags above the last pick first.
    reg [15:0] pend_above_r;
    wire [15:0] pend_up_w = pending_r & pend_above_r;
    wire [15:0] pend_sel_w = (|pend_up_w) ? pend_up_w : pending_r;
    wire [15:0] pend_low_w = pend_sel_w & (~pend_sel_w + 1'b1);
    reg [15:0] pend_above_n_w;
    always @(*) begin
        pend_above_n_w = 16'd0;
        for (n = 1; n < 16; n = n + 1) begin
            pend_above_n_w[n] = |(pend_low_w & ((1 << n) - 1));
        end
    end
    wire [SLOTS-1:0] free_w = ~slot_busy_r;
    wire [SLOTS-1:0] free_low_w = free_w & (~free_w + 1'b1);
    wire can_pick_w = !stall_w && (|free_w);
    wire pick_eng_w = can_pick_w && (|pending_r) && (!post_full_r || !turn_r);
    wire pick_post_w = can_pick_w && post_full_r && !pick_eng_w;
    reg [3:0] pend_tag_w;
    reg [2:0] free_slot_w;
    always @(*) begin
        pend_tag_w = 4'd0;
        for (n = 0; n < 16; n = n + 1) begin
            if (pend_low_w[n]) pend_tag_w = pend_tag_w | n[3:0];
        end
        free_slot_w = 3'd0;
        for (n = 0; n < SLOTS; n = n + 1) begin
            if (free_low_w[n]) free_slot_w = free_slot_w | n[2:0];
        end
    end

    reg a1_valid_r;
    reg a1_post_r;
    reg [3:0] a1_tag_r;
    reg [2:0] a1_slot_r;
    reg [1:0] a1_op_r;
    reg [31:0] a1_data_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            pending_r <= 16'd0;
            eng_wr_en_r <= 1'b0;
            post_full_r <= 1'b0;
            turn_r <= 1'b0;
            pend_above_r <= 16'd0;
            a1_valid_r <= 1'b0;
        end else begin
            if (pick_eng_w) pend_above_r <= pend_above_n_w;
            eng_wr_en_r <= eng_valid_i;
            pending_r <= (pending_r & ~(pick_eng_w ? pend_low_w : 16'd0)) |
                (eng_wr_en_r ? (16'd1 << eng_wr_tag_r) : 16'd0);
            if (pick_post_w) post_full_r <= 1'b0;
            else if (post_valid_i) post_full_r <= 1'b1;
            if (pick_eng_w || pick_post_w) turn_r <= pick_eng_w;
            if (!stall_w) a1_valid_r <= pick_eng_w || pick_post_w;
        end
    end
    always @(posedge clk_i) begin
        if (!stall_w) begin
            a1_post_r <= pick_post_w;
            a1_tag_r <= pick_post_w ? post_tag_r : pend_tag_w;
            a1_slot_r <= free_slot_w;
            a1_op_r <= post_op_r;
            a1_data_r <= post_data_r;
        end
    end

    // A1: engine request row read (LUTRAM, registered read), so A2 sees the data.
    wire [63:0] eng_q_w;
    edrv32_ram_gpu2_tile_16x32 u_eng_data (
        .clk_i(clk_i),
        .wr_en_i(eng_wr_en_r),
        .wr_addr_i(eng_wr_tag_r),
        .wr_data_i(eng_wr_data_r[31:0]),
        .rd_en_i(!stall_w),
        .rd_addr_i(a1_tag_r),
        .rd_data_o(eng_q_w[31:0])
    );
    edrv32_ram_gpu2_tile_16x32 u_eng_op (
        .clk_i(clk_i),
        .wr_en_i(eng_wr_en_r),
        .wr_addr_i(eng_wr_tag_r),
        .wr_data_i({30'd0, eng_wr_data_r[33:32]}),
        .rd_en_i(!stall_w),
        .rd_addr_i(a1_tag_r),
        .rd_data_o(eng_q_w[63:32])
    );

    reg a2_valid_r;
    reg a2_post_r;
    reg [3:0] a2_tag_r;
    reg [2:0] a2_slot_r;
    reg [1:0] a2_post_op_r;
    reg [31:0] a2_post_data_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) a2_valid_r <= 1'b0;
        else if (!stall_w) a2_valid_r <= a1_valid_r;
    end
    always @(posedge clk_i) begin
        if (!stall_w) begin
            a2_post_r <= a1_post_r;
            a2_tag_r <= a1_tag_r;
            a2_slot_r <= a1_slot_r;
            a2_post_op_r <= a1_op_r;
            a2_post_data_r <= a1_data_r;
        end
    end

    // ------------------------------------------------------------------
    // A2: unpack and leading zeros (model fp32.finite / sfu.normalized).
    // ------------------------------------------------------------------
    wire [1:0] a2_op_w = a2_post_r ? a2_post_op_r : eng_q_w[33:32];
    wire [31:0] a2_x_w = a2_post_r ? a2_post_data_r : eng_q_w[31:0];
    wire [7:0] a2_exp_w = a2_x_w[30:23];
    wire [23:0] a2_mant_w = {a2_exp_w != 8'd0, a2_x_w[22:0]};
    reg a3_valid_r;
    reg a3_post_r;
    reg [3:0] a3_tag_r;
    reg [2:0] a3_slot_r;
    reg [1:0] a3_op_r;
    reg [31:0] a3_x_r;
    reg [7:0] a3_expn_r;
    reg [23:0] a3_mant_r;
    reg [4:0] a3_lz_r;
    reg [7:0] a3_sh_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) a3_valid_r <= 1'b0;
        else if (!stall_w) a3_valid_r <= a2_valid_r;
    end
    always @(posedge clk_i) begin
        if (!stall_w) begin
            a3_post_r <= a2_post_r;
            a3_tag_r <= a2_tag_r;
            a3_slot_r <= a2_slot_r;
            a3_op_r <= a2_op_w;
            a3_x_r <= a2_x_w;
            // Biased exponent with subnormals counted as 1 (fp32.finite).
            a3_expn_r <= (a2_exp_w == 8'd0) ? 8'd1 : a2_exp_w;
            a3_mant_r <= a2_mant_w;
            a3_lz_r <= lzc24(a2_mant_w);
            // EXP2: x*64 = M * 2^-(144-E'), shift of the integer part.
            a3_sh_r <= 8'd144 - ((a2_exp_w == 8'd0) ? 8'd1 : a2_exp_w);
        end
    end

    // ------------------------------------------------------------------
    // A3: normalised fraction f and exponent e (|x| = 1.f * 2^e); EXP2 floor split.
    // ------------------------------------------------------------------
    wire [23:0] a3_norm_w = a3_mant_r << a3_lz_r;
    wire [9:0] a3_e_w = {2'b00, a3_expn_r} - 10'd127 - {5'd0, a3_lz_r};
    wire a3_exp_big_w = a3_expn_r >= 8'd136;
    wire [4:0] a3_shc_w = (a3_sh_r > 8'd24) ? 5'd24 : a3_sh_r[4:0];
    wire [23:0] a3_int_w = a3_mant_r >> a3_shc_w;
    wire [23:0] a3_lowmask_w = ~(24'hffffff << a3_shc_w);
    wire [23:0] a3_low_w = a3_mant_r & a3_lowmask_w;
    reg a4_valid_r;
    reg a4_post_r;
    reg [3:0] a4_tag_r;
    reg [2:0] a4_slot_r;
    reg [1:0] a4_op_r;
    reg [31:0] a4_x_r;
    reg a4_zero_r;
    reg [22:0] a4_f_r;
    reg [9:0] a4_e_r;
    reg a4_big_r;
    reg [14:0] a4_int_r;
    reg [23:0] a4_low_r;
    reg a4_low_nz_r;
    reg [4:0] a4_sh_r;
    reg [7:0] a4_expn_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) a4_valid_r <= 1'b0;
        else if (!stall_w) a4_valid_r <= a3_valid_r;
    end
    always @(posedge clk_i) begin
        if (!stall_w) begin
            a4_post_r <= a3_post_r;
            a4_tag_r <= a3_tag_r;
            a4_slot_r <= a3_slot_r;
            a4_op_r <= a3_op_r;
            a4_x_r <= a3_x_r;
            a4_zero_r <= a3_x_r[30:0] == 31'd0;
            a4_f_r <= a3_norm_w[22:0];
            a4_e_r <= a3_e_w;
            a4_big_r <= a3_exp_big_w;
            a4_int_r <= a3_int_w[14:0];
            a4_low_r <= a3_low_w;
            a4_low_nz_r <= a3_low_w != 24'd0;
            a4_sh_r <= a3_shc_w;
            a4_expn_r <= a3_expn_r;
        end
    end

    // ------------------------------------------------------------------
    // A4: per-operation fields.
    // ------------------------------------------------------------------
    // RSQ: odd exponent doubles m; index = floor((m-1)*64/3) from the top bits.
    wire rsq_odd_w = a4_e_r[0];
    wire [7:0] rsq_t_w = rsq_odd_w ? 8'd64 + {1'b0, a4_f_r[22:16]} : {2'b00, a4_f_r[22:17]};
    wire [9:0] rsq_e2_w = a4_e_r - {9'd0, rsq_odd_w};
    // LOG2: m in [0.75, 1.5), i = RNE(m*64 - 48).
    wire log_hi_w = a4_f_r[22];
    wire log_rnd_hi_w = a4_f_r[17] && ((a4_f_r[16:0] != 17'd0) || a4_f_r[18]);
    wire log_rnd_lo_w = a4_f_r[16] && ((a4_f_r[15:0] != 16'd0) || a4_f_r[17]);
    wire [5:0] log_i_w = log_hi_w ? {2'b00, a4_f_r[21:18]} + {5'd0, log_rnd_hi_w} :
        6'd16 + {1'b0, a4_f_r[21:17]} + {5'd0, log_rnd_lo_w};
    wire [9:0] log_e_w = a4_e_r + {9'd0, log_hi_w};
    // EXP2: F = floor(x*64); e = F >> 6, i = F & 63; residual S = x - F/64.
    wire exp_neg_w = a4_x_r[31];
    wire [15:0] exp_f_w = exp_neg_w ? -({1'b0, a4_int_r} + {15'd0, a4_low_nz_r}) :
        {1'b0, a4_int_r};
    wire exp_fma_w = exp_neg_w && (exp_f_w == 16'hffff);
    wire [23:0] exp_sint_w = exp_neg_w ? (a4_low_nz_r ? (24'd1 << a4_sh_r) - a4_low_r : 24'd0) :
        a4_low_r;
    // S equals x itself when x >= 0 and F = 0.
    wire exp_s_is_x_w = !exp_neg_w && (a4_int_r == 15'd0);
    reg a5_valid_r;
    reg a5_post_r;
    reg [3:0] a5_tag_r;
    reg [2:0] a5_slot_r;
    reg [1:0] a5_op_r;
    reg [31:0] a5_x_r;
    reg a5_special_r;
    reg [31:0] a5_special_q_r;
    reg [22:0] a5_f_r;
    reg [9:0] a5_power_r;
    reg [5:0] a5_i_r;
    reg [7:0] a5_rsq_t_r;
    reg a5_rsq_odd_r;
    reg a5_log_hi_r;
    reg [9:0] a5_log_e_r;
    reg a5_exp_fma_r;
    reg a5_exp_s_is_x_r;
    reg [23:0] a5_sint_r;
    reg [4:0] a5_slz_r;
    reg [7:0] a5_expn_r;
    reg [9:0] a5_log_mag_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) a5_valid_r <= 1'b0;
        else if (!stall_w) a5_valid_r <= a4_valid_r;
    end
    always @(posedge clk_i) begin
        if (!stall_w) begin
            a5_post_r <= a4_post_r;
            a5_tag_r <= a4_tag_r;
            a5_slot_r <= a4_slot_r;
            a5_op_r <= a4_op_r;
            a5_x_r <= a4_x_r;
            a5_f_r <= a4_f_r;
            a5_i_r <= (a4_op_r == OP_LOG) ? log_i_w : (a4_big_r ? 6'd0 : exp_f_w[5:0]);
            a5_rsq_t_r <= rsq_t_w;
            a5_rsq_odd_r <= rsq_odd_w;
            a5_log_hi_r <= log_hi_w;
            a5_log_e_r <= log_e_w;
            a5_log_mag_r <= log_e_w[9] ? -log_e_w : log_e_w;
            a5_exp_fma_r <= !a4_big_r && exp_fma_w;
            a5_exp_s_is_x_r <= !a4_big_r && exp_s_is_x_w;
            a5_sint_r <= a4_big_r ? 24'd0 : exp_sint_w;
            a5_slz_r <= lzc24(exp_sint_w);
            a5_expn_r <= a4_expn_r;
            // Scale power applied to the last FMA result.
            case (a4_op_r)
                OP_RCP: a5_power_r <= -a4_e_r;
                OP_RSQ: a5_power_r <= -{rsq_e2_w[9], rsq_e2_w[9:1]};
                OP_EXP: a5_power_r <= a4_big_r ? (exp_neg_w ? 10'h2d4 : 10'd300) :
                    exp_f_w[15:6];
                default: a5_power_r <= 10'd0;
            endcase
            // Zero and -inf inputs finish without FMA steps.
            case (a4_op_r)
                OP_RCP: a5_special_r <= a4_zero_r;
                OP_RSQ: a5_special_r <= a4_zero_r;
                OP_LOG: a5_special_r <= a4_zero_r;
                default: a5_special_r <= a4_x_r == 32'hff800000;
            endcase
            case (a4_op_r)
                OP_RCP: a5_special_q_r <= {a4_x_r[31], 31'h7f800000};
                OP_RSQ: a5_special_q_r <= 32'h7f800000;
                OP_LOG: a5_special_q_r <= 32'hff800000;
                default: a5_special_q_r <= 32'd0;
            endcase
        end
    end

    // ------------------------------------------------------------------
    // A5: seed address (RCP, RSQ), LOG2 centre and float(e'), EXP2 residual as FP32.
    // ------------------------------------------------------------------
    // floor(T / 3) = (T * 171) >> 9 for T < 192 (error below 1/8).
    wire [15:0] rsq_prod_w = {8'd0, a5_rsq_t_r} * 16'd171;
    wire [5:0] rsq_index_w = rsq_prod_w[14:9];
    wire [6:0] log_c_w = 7'd48 + {1'b0, a5_i_r};
    // -centre = -(48+i)/64.
    wire [31:0] log_center_w = log_c_w[6] ? {1'b1, 8'd127, log_c_w[5:0], 17'd0} :
        {1'b1, 8'd126, log_c_w[4:0], 18'd0};
    wire [3:0] log_lz_w = lzc8(a5_log_mag_r[7:0]);
    wire [7:0] log_norm_w = a5_log_mag_r[7:0] << log_lz_w;
    // e' fits in [-148, 129]: |e'| < 256.
    wire [31:0] log_ef_w = (a5_log_e_r == 10'd0) ? 32'd0 :
        {a5_log_e_r[9], 8'd134 - {4'd0, log_lz_w}, log_norm_w[6:0], 16'd0};
    wire [23:0] exp_snorm_w = a5_sint_r << a5_slz_r;
    // S = S_int * 2^(E'-150); exponent field E' - 150 + (23 - lz) + 127 = E' - lz.
    wire [31:0] exp_s_w = a5_exp_s_is_x_r ? a5_x_r :
        a5_exp_fma_r ? a5_x_r :
        (a5_sint_r == 24'd0) ? 32'd0 :
        {1'b0, a5_expn_r - {3'd0, a5_slz_r}, exp_snorm_w[22:0]};

    reg a6_valid_r;
    reg a6_post_r;
    reg [3:0] a6_tag_r;
    reg [2:0] a6_slot_r;
    reg [1:0] a6_op_r;
    reg a6_special_r;
    reg [31:0] a6_special_q_r;
    reg [31:0] a6_r0_r;
    reg [31:0] a6_r1_r;
    reg [31:0] a6_r2_r;
    reg [9:0] a6_power_r;
    reg [5:0] a6_i_r;
    reg a6_sign_r;
    reg a6_fma_r;
    reg a6_seed_r;
    reg [6:0] rom_a_addr_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) a6_valid_r <= 1'b0;
        else if (!stall_w) a6_valid_r <= a5_valid_r;
    end
    always @(posedge clk_i) begin
        if (!stall_w) begin
            a6_post_r <= a5_post_r;
            a6_tag_r <= a5_tag_r;
            a6_slot_r <= a5_slot_r;
            a6_op_r <= a5_op_r;
            a6_special_r <= a5_special_r;
            a6_special_q_r <= a5_special_q_r;
            a6_power_r <= a5_power_r;
            a6_i_r <= a5_i_r;
            a6_sign_r <= (a5_op_r == OP_RCP) && a5_x_r[31];
            a6_fma_r <= a5_exp_fma_r;
            a6_seed_r <= (a5_op_r == OP_RCP) || (a5_op_r == OP_RSQ);
            rom_a_addr_r <= {a5_op_r == OP_RSQ, (a5_op_r == OP_RSQ) ? rsq_index_w : a5_f_r[22:17]};
            case (a5_op_r)
                OP_RCP: begin
                    // R1 = -m.
                    a6_r0_r <= 32'd0;
                    a6_r1_r <= {1'b1, 8'd127, a5_f_r};
                    a6_r2_r <= 32'd0;
                end
                OP_RSQ: begin
                    // R1 = -m/2 (m doubled for an odd exponent).
                    a6_r0_r <= 32'd0;
                    a6_r1_r <= {1'b1, a5_rsq_odd_r ? 8'd127 : 8'd126, a5_f_r};
                    a6_r2_r <= 32'd0;
                end
                OP_LOG: begin
                    a6_r0_r <= {1'b0, a5_log_hi_r ? 8'd126 : 8'd127, a5_f_r};
                    a6_r1_r <= log_ef_w;
                    a6_r2_r <= log_center_w;
                end
                default: begin
                    a6_r0_r <= exp_s_w;
                    a6_r1_r <= 32'd0;
                    a6_r2_r <= 32'd0;
                end
            endcase
        end
    end

    // Two single-read-port ROMs: seeds (RCP 0-63, RSQ 64-127) at admission, step tables
    // (LOG 0-48, INV 49-97, EXP 98-161) at issue.
    wire [31:0] rom_a_w;
    wire [31:0] rom_b_w;
    reg [7:0] rom_b_addr_r;
    edrv32_rom_gpu2_sfu_seed u_seed (
        .clk_i(clk_i),
        .rd_en_i(!stall_w),
        .rd_addr_i(rom_a_addr_r),
        .rd_data_o(rom_a_w)
    );
    edrv32_rom_gpu2_sfu_step u_step (
        .clk_i(clk_i),
        .rd_en_i(1'b1),
        .rd_addr_i(rom_b_addr_r),
        .rd_data_o(rom_b_w)
    );

    reg a7_valid_r;
    reg a7_post_r;
    reg [3:0] a7_tag_r;
    reg [2:0] a7_slot_r;
    reg [1:0] a7_op_r;
    reg a7_special_r;
    reg [31:0] a7_special_q_r;
    reg [31:0] a7_r1_r;
    reg [31:0] a7_r2_r;
    reg [31:0] a7_r0_r;
    reg [9:0] a7_power_r;
    reg [5:0] a7_i_r;
    reg a7_sign_r;
    reg a7_fma_r;
    reg a7_seed_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) a7_valid_r <= 1'b0;
        else if (!stall_w) a7_valid_r <= a6_valid_r;
    end
    always @(posedge clk_i) begin
        if (!stall_w) begin
            a7_post_r <= a6_post_r;
            a7_tag_r <= a6_tag_r;
            a7_slot_r <= a6_slot_r;
            a7_op_r <= a6_op_r;
            a7_special_r <= a6_special_r;
            a7_special_q_r <= a6_special_q_r;
            a7_r0_r <= a6_r0_r;
            a7_r1_r <= a6_r1_r;
            a7_r2_r <= a6_r2_r;
            a7_power_r <= a6_power_r;
            a7_i_r <= a6_i_r;
            a7_sign_r <= a6_sign_r;
            a7_fma_r <= a6_fma_r;
            a7_seed_r <= a6_seed_r;
        end
    end

    // ------------------------------------------------------------------
    // A7: admission write. Slot registers R0-R2 live in LUTRAM; a write-back in the same
    // clock owns the write ports, so admission waits (stall_w). A special result waits
    // while a scaled result leaves.
    // ------------------------------------------------------------------
    wire wb_write_w;
    wire out_busy_w;
    assign stall_w = a7_valid_r && (a7_special_r ? out_busy_w : wb_write_w);
    wire adm_w = a7_valid_r && !a7_special_r && !wb_write_w;
    wire adm_special_w = a7_valid_r && a7_special_r && !out_busy_w;
    wire [31:0] adm_r0_w = a7_seed_r ? rom_a_w : a7_r0_r;

    // Slot metadata (registers).
    reg [SLOTS*2-1:0] s_op_r;
    reg [SLOTS*4-1:0] s_step_r;
    reg [SLOTS*10-1:0] s_power_r;
    reg [SLOTS*6-1:0] s_i_r;
    reg [SLOTS-1:0] s_sign_r;
    reg [SLOTS-1:0] s_fma_r;
    reg [SLOTS-1:0] s_post_r;
    reg [SLOTS*4-1:0] s_tag_r;

    // ------------------------------------------------------------------
    // Issue: I0 pick a ready slot, I1 bank and table reads, I2 operands to the FMA.
    // ------------------------------------------------------------------
    wire [SLOTS-1:0] ready_low_w = slot_ready_r & (~slot_ready_r + 1'b1);
    reg [2:0] i0_slot_w;
    reg [1:0] i0_op_w;
    reg [3:0] i0_step_w;
    reg [5:0] i0_i_w;
    reg i0_fma_w;
    always @(*) begin
        i0_slot_w = 3'd0;
        i0_op_w = 2'd0;
        i0_step_w = 4'd0;
        i0_i_w = 6'd0;
        i0_fma_w = 1'b0;
        for (n = 0; n < SLOTS; n = n + 1) begin
            if (ready_low_w[n]) begin
                i0_slot_w = i0_slot_w | n[2:0];
                i0_op_w = i0_op_w | s_op_r[n*2 +: 2];
                i0_step_w = i0_step_w | s_step_r[n*4 +: 4];
                i0_i_w = i0_i_w | s_i_r[n*6 +: 6];
                i0_fma_w = i0_fma_w | s_fma_r[n];
            end
        end
    end
    wire i0_go_w = |slot_ready_r;

    // Micro-steps (model sfu.py order).
    reg [1:0] u_a_w;
    reg [2:0] u_b_w;
    reg [2:0] u_c_w;
    reg [1:0] u_dst_w;
    reg u_last_w;
    reg [31:0] u_kb_w;
    reg [31:0] u_kc_w;
    reg [7:0] u_rom_w;
    always @(*) begin
        u_a_w = A_R0;
        u_b_w = B_R0;
        u_c_w = C_PZ;
        u_dst_w = 2'd0;
        u_last_w = 1'b0;
        u_kb_w = 32'h3f800000;
        u_kc_w = 32'h3f800000;
        u_rom_w = 8'd0;
        case (i0_op_w)
            OP_RCP: begin
                // y = FMA(y, FMA(-m, y, 1), y), twice. R0 y, R1 -m, R2 t.
                if (!i0_step_w[0]) begin
                    u_a_w = A_R1;
                    u_b_w = B_R0;
                    u_c_w = C_K;
                    u_dst_w = 2'd2;
                end else begin
                    u_a_w = A_R0;
                    u_b_w = B_R2;
                    u_c_w = C_R0;
                    u_dst_w = 2'd0;
                end
                u_last_w = i0_step_w == 4'd3;
            end
            OP_RSQ: begin
                // y = MUL(y, FMA(-m/2, MUL(y, y), 1.5)), twice. R0 y, R1 -m/2, R2 t.
                case (i0_step_w)
                    4'd0, 4'd3: begin
                        u_a_w = A_R0;
                        u_b_w = B_R0;
                        u_c_w = C_PZ;
                        u_dst_w = 2'd2;
                    end
                    4'd1, 4'd4: begin
                        u_a_w = A_R1;
                        u_b_w = B_R2;
                        u_c_w = C_K;
                        u_kc_w = 32'h3fc00000;
                        u_dst_w = 2'd2;
                    end
                    default: begin
                        u_a_w = A_R0;
                        u_b_w = B_R2;
                        u_c_w = C_PZ;
                        u_dst_w = 2'd0;
                    end
                endcase
                u_last_w = i0_step_w == 4'd5;
            end
            OP_LOG: begin
                // R0 m, R1 float(e'), R2 -centre.
                case (i0_step_w)
                    4'd0: begin
                        // q = ADD(float(e'), LOG[i])
                        u_a_w = A_R1;
                        u_b_w = B_K;
                        u_c_w = C_ROM;
                        u_rom_w = {2'd0, i0_i_w};
                        u_dst_w = 2'd1;
                    end
                    4'd1: begin
                        // d = ADD(m, -centre)
                        u_a_w = A_R0;
                        u_b_w = B_K;
                        u_c_w = C_R2;
                        u_dst_w = 2'd0;
                    end
                    4'd2: begin
                        // r = MUL(d, INV[i])
                        u_a_w = A_R0;
                        u_b_w = B_ROM;
                        u_c_w = C_PZ;
                        u_rom_w = 8'd49 + {2'd0, i0_i_w};
                        u_dst_w = 2'd0;
                    end
                    4'd3: begin
                        u_a_w = A_R0;
                        u_b_w = B_K;
                        u_kb_w = 32'h3e4ccccd;
                        u_c_w = C_K;
                        u_kc_w = 32'hbe800000;
                        u_dst_w = 2'd2;
                    end
                    4'd4, 4'd5, 4'd6: begin
                        u_a_w = A_R0;
                        u_b_w = B_R2;
                        u_c_w = C_K;
                        u_kc_w = (i0_step_w == 4'd4) ? 32'h3eaaaaab :
                            (i0_step_w == 4'd5) ? 32'hbf000000 : 32'h3f800000;
                        u_dst_w = 2'd2;
                    end
                    4'd7: begin
                        // MUL(r, p)
                        u_a_w = A_R0;
                        u_b_w = B_R2;
                        u_c_w = C_PZ;
                        u_dst_w = 2'd0;
                    end
                    default: begin
                        // FMA(r*p, 1/ln2, q)
                        u_a_w = A_R0;
                        u_b_w = B_K;
                        u_kb_w = 32'h3fb8aa3b;
                        u_c_w = C_R1;
                        u_last_w = 1'b1;
                    end
                endcase
            end
            default: begin
                // EXP2: R0 S (or x on the FMA path), R1 p.
                case (i0_step_w)
                    4'd0: begin
                        // r = MUL(S, ln2), or FMA(x, ln2, ln2/64) for -1/64 <= x < 0.
                        u_a_w = A_R0;
                        u_b_w = B_K;
                        u_kb_w = 32'h3f317218;
                        u_c_w = i0_fma_w ? C_K : C_PZ;
                        u_kc_w = 32'h3c317218;
                        u_dst_w = 2'd0;
                    end
                    4'd1: begin
                        u_a_w = A_R0;
                        u_b_w = B_K;
                        u_kb_w = 32'h3c088889;
                        u_c_w = C_K;
                        u_kc_w = 32'h3d2aaaab;
                        u_dst_w = 2'd1;
                    end
                    4'd2, 4'd3, 4'd4, 4'd5: begin
                        u_a_w = A_R0;
                        u_b_w = B_R1;
                        u_c_w = C_K;
                        u_kc_w = (i0_step_w == 4'd2) ? 32'h3e2aaaab :
                            (i0_step_w == 4'd3) ? 32'h3f000000 : 32'h3f800000;
                        u_dst_w = 2'd1;
                    end
                    default: begin
                        // MUL(EXP[i], p)
                        u_a_w = A_ROM;
                        u_b_w = B_R1;
                        u_c_w = C_PZ;
                        u_rom_w = 8'd98 + {2'd0, i0_i_w};
                        u_last_w = 1'b1;
                    end
                endcase
            end
        endcase
    end

    reg i1_valid_r;
    reg [2:0] i1_slot_r;
    reg [1:0] i1_a_r;
    reg [2:0] i1_b_r;
    reg [2:0] i1_c_r;
    reg [1:0] i1_dst_r;
    reg i1_last_r;
    reg [31:0] i1_kb_r;
    reg [31:0] i1_kc_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) i1_valid_r <= 1'b0;
        else i1_valid_r <= i0_go_w;
    end
    always @(posedge clk_i) begin
        i1_slot_r <= i0_slot_w;
        i1_a_r <= u_a_w;
        i1_b_r <= u_b_w;
        i1_c_r <= u_c_w;
        i1_dst_r <= u_dst_w;
        i1_last_r <= u_last_w;
        i1_kb_r <= u_kb_w;
        i1_kc_r <= u_kc_w;
        rom_b_addr_r <= u_rom_w;
    end

    // Slot banks R0-R2 (16x32 LUTRAM, 8 rows used): admission or write-back writes.
    reg wb_en_r;
    reg [1:0] wb_dst_r;
    reg [2:0] wb_slot_r;
    reg [31:0] wb_data_r;
    reg [2:0] bank_we_w;
    reg [3:0] bank_waddr_w;
    reg [95:0] bank_wdata_w;
    always @(*) begin
        if (wb_en_r) begin
            bank_we_w = 3'b001 << wb_dst_r;
            bank_waddr_w = {1'b0, wb_slot_r};
            bank_wdata_w = {3{wb_data_r}};
        end else begin
            bank_we_w = adm_w ? 3'b111 : 3'b000;
            bank_waddr_w = {1'b0, a7_slot_r};
            bank_wdata_w = {a7_r2_r, a7_r1_r, adm_r0_w};
        end
    end
    assign wb_write_w = wb_en_r;
    wire [95:0] bank_q_w;
    genvar gb;
    generate
        for (gb = 0; gb < 3; gb = gb + 1) begin : g_bank
            edrv32_ram_gpu2_tile_16x32 u_bank (
                .clk_i(clk_i),
                .wr_en_i(bank_we_w[gb]),
                .wr_addr_i(bank_waddr_w),
                .wr_data_i(bank_wdata_w[gb*32 +: 32]),
                .rd_en_i(1'b1),
                .rd_addr_i({1'b0, i1_slot_r}),
                .rd_data_o(bank_q_w[gb*32 +: 32])
            );
        end
    endgenerate

    reg i2_valid_r;
    reg [2:0] i2_slot_r;
    reg [1:0] i2_a_r;
    reg [2:0] i2_b_r;
    reg [2:0] i2_c_r;
    reg [1:0] i2_dst_r;
    reg i2_last_r;
    reg [31:0] i2_kb_r;
    reg [31:0] i2_kc_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) i2_valid_r <= 1'b0;
        else i2_valid_r <= i1_valid_r;
    end
    always @(posedge clk_i) begin
        i2_slot_r <= i1_slot_r;
        i2_a_r <= i1_a_r;
        i2_b_r <= i1_b_r;
        i2_c_r <= i1_c_r;
        i2_dst_r <= i1_dst_r;
        i2_last_r <= i1_last_r;
        i2_kb_r <= i1_kb_r;
        i2_kc_r <= i1_kc_r;
    end

    reg [31:0] op_a_w;
    reg [31:0] op_b_w;
    reg [31:0] op_c_w;
    always @(*) begin
        case (i2_a_r)
            A_R1: op_a_w = bank_q_w[63:32];
            A_ROM: op_a_w = rom_b_w;
            default: op_a_w = bank_q_w[31:0];
        endcase
        case (i2_b_r)
            B_R1: op_b_w = bank_q_w[63:32];
            B_R2: op_b_w = bank_q_w[95:64];
            B_ROM: op_b_w = rom_b_w;
            B_K: op_b_w = i2_kb_r;
            default: op_b_w = bank_q_w[31:0];
        endcase
        case (i2_c_r)
            C_R0: op_c_w = bank_q_w[31:0];
            C_R1: op_c_w = bank_q_w[63:32];
            C_R2: op_c_w = bank_q_w[95:64];
            C_ROM: op_c_w = rom_b_w;
            C_K: op_c_w = i2_kc_r;
            default: op_c_w = {op_a_w[31] ^ op_b_w[31], 31'd0};
        endcase
    end

    wire fma_valid_w;
    wire [31:0] fma_q_w;
    edrv32_gpu2_geom_fma u_fma (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .in_valid_i(i2_valid_r),
        .in_a_i(op_a_w),
        .in_b_i(op_b_w),
        .in_c_i(op_c_w),
        .out_valid_o(fma_valid_w),
        .out_data_o(fma_q_w)
    );

    // Step information alongside the FMA: {last, dst[1:0], slot[2:0]} (no reset).
    localparam STI = 6;
    localparam ST_DELAY = 9;
    reg [STI*ST_DELAY-1:0] sti_r;
    always @(posedge clk_i) begin
        sti_r <= {sti_r[STI*(ST_DELAY-1)-1:0], i2_last_r, i2_dst_r, i2_slot_r};
    end
    wire [STI-1:0] sti_w = sti_r[STI*ST_DELAY-1 -: STI];
    wire w0_last_w = sti_w[5];
    wire [1:0] w0_dst_w = sti_w[4:3];
    wire [2:0] w0_slot_w = sti_w[2:0];

    // ------------------------------------------------------------------
    // W0: intermediate results to the slot banks; last results to the scale stage.
    // ------------------------------------------------------------------
    reg sc_valid_r;
    reg [31:0] sc_v_r;
    reg [9:0] sc_power_r;
    reg sc_sign_r;
    reg sc_log_r;
    reg sc_post_r;
    reg [3:0] sc_tag_r;
    reg [2:0] w0_slot_meta_w;
    reg [9:0] w0_power_w;
    reg w0_sign_w;
    reg [1:0] w0_op_w;
    reg w0_post_w;
    reg [3:0] w0_tag_w;
    always @(*) begin
        w0_power_w = 10'd0;
        w0_sign_w = 1'b0;
        w0_op_w = 2'd0;
        w0_post_w = 1'b0;
        w0_tag_w = 4'd0;
        w0_slot_meta_w = w0_slot_w;
        for (n = 0; n < SLOTS; n = n + 1) begin
            if (w0_slot_w == n[2:0]) begin
                w0_power_w = s_power_r[n*10 +: 10];
                w0_sign_w = s_sign_r[n];
                w0_op_w = s_op_r[n*2 +: 2];
                w0_post_w = s_post_r[n];
                w0_tag_w = s_tag_r[n*4 +: 4];
            end
        end
    end
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            wb_en_r <= 1'b0;
            sc_valid_r <= 1'b0;
        end else begin
            wb_en_r <= fma_valid_w && !w0_last_w;
            sc_valid_r <= fma_valid_w && w0_last_w;
        end
    end
    always @(posedge clk_i) begin
        wb_dst_r <= w0_dst_w;
        wb_slot_r <= w0_slot_meta_w;
        wb_data_r <= fma_q_w;
        sc_v_r <= fma_q_w;
        sc_power_r <= w0_power_w;
        sc_sign_r <= w0_sign_w;
        sc_log_r <= w0_op_w == OP_LOG;
        sc_post_r <= w0_post_w;
        sc_tag_r <= w0_tag_w;
    end

    // Slot state: admission sets ready; issue clears it; the write-back register stage
    // makes the slot ready again (its bank write lands before the next bank read).
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            slot_busy_r <= {SLOTS{1'b0}};
            slot_ready_r <= {SLOTS{1'b0}};
        end else begin
            for (n = 0; n < SLOTS; n = n + 1) begin
                if ((pick_eng_w || pick_post_w) && free_low_w[n]) slot_busy_r[n] <= 1'b1;
                else if ((adm_special_w && a7_slot_r == n[2:0]) ||
                        (fma_valid_w && w0_last_w && w0_slot_w == n[2:0])) begin
                    slot_busy_r[n] <= 1'b0;
                end
                if (adm_w && a7_slot_r == n[2:0]) slot_ready_r[n] <= 1'b1;
                else if (i0_go_w && ready_low_w[n]) slot_ready_r[n] <= 1'b0;
                else if (wb_en_r && wb_slot_r == n[2:0]) slot_ready_r[n] <= 1'b1;
            end
        end
    end
    always @(posedge clk_i) begin
        for (n = 0; n < SLOTS; n = n + 1) begin
            if (adm_w && a7_slot_r == n[2:0]) begin
                s_op_r[n*2 +: 2] <= a7_op_r;
                s_step_r[n*4 +: 4] <= 4'd0;
                s_power_r[n*10 +: 10] <= a7_power_r;
                s_i_r[n*6 +: 6] <= a7_i_r;
                s_sign_r[n] <= a7_sign_r;
                s_fma_r[n] <= a7_fma_r;
                s_post_r[n] <= a7_post_r;
                s_tag_r[n*4 +: 4] <= a7_tag_r;
            end else if (i0_go_w && ready_low_w[n]) begin
                s_step_r[n*4 +: 4] <= s_step_r[n*4 +: 4] + 4'd1;
            end
        end
    end

    // ------------------------------------------------------------------
    // Scale: v * 2^power rounded once (fp32.pack); LOG2 passes through; RCP ORs the sign.
    // ------------------------------------------------------------------
    wire [10:0] sc_exp_w = {3'd0, sc_v_r[30:23]} + {sc_power_r[9], sc_power_r};
    reg so_valid_r;
    reg so_post_r;
    reg [3:0] so_tag_r;
    reg [31:0] so_v_r;
    reg so_log_r;
    reg so_sign_r;
    reg [10:0] so_exp_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) so_valid_r <= 1'b0;
        else so_valid_r <= sc_valid_r;
    end
    always @(posedge clk_i) begin
        so_post_r <= sc_post_r;
        so_tag_r <= sc_tag_r;
        so_v_r <= sc_v_r;
        so_log_r <= sc_log_r;
        so_sign_r <= sc_sign_r;
        so_exp_r <= sc_exp_w;
    end
    // Subnormal result: shift right by 1 - exp (at most 26), round to nearest even.
    wire [10:0] so_sh_full_w = 11'd1 - so_exp_r;
    wire [4:0] so_sh_w = (so_sh_full_w > 11'd26) ? 5'd26 : so_sh_full_w[4:0];
    wire [49:0] so_wide_w = {1'b1, so_v_r[22:0], 26'd0} >> so_sh_w;
    wire so_half_w = so_wide_w[25];
    wire so_sticky_w = so_wide_w[24:0] != 25'd0;
    wire so_round_w = so_half_w && (so_sticky_w || so_wide_w[26]);
    wire [31:0] so_sub_w = {8'd0, so_wide_w[49:26]} + {31'd0, so_round_w};
    reg [31:0] so_q_w;
    always @(*) begin
        if (so_log_r) so_q_w = so_v_r;
        else if (!so_exp_r[10] && so_exp_r >= 11'd255) so_q_w = 32'h7f800000;
        else if (!so_exp_r[10] && so_exp_r != 11'd0) so_q_w = {1'b0, so_exp_r[7:0], so_v_r[22:0]};
        else so_q_w = so_sub_w;
        so_q_w[31] = so_q_w[31] | so_sign_r;
    end
    assign out_busy_w = so_valid_r;

    reg res_valid_r;
    reg res_post_r;
    reg [3:0] res_tag_r;
    reg [31:0] res_data_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) res_valid_r <= 1'b0;
        else res_valid_r <= so_valid_r || adm_special_w;
    end
    always @(posedge clk_i) begin
        res_post_r <= so_valid_r ? so_post_r : a7_post_r;
        res_tag_r <= so_valid_r ? so_tag_r : a7_tag_r;
        res_data_r <= so_valid_r ? so_q_w : a7_special_q_r;
    end
    assign res_valid_o = res_valid_r;
    assign res_post_o = res_post_r;
    assign res_tag_o = res_tag_r;
    assign res_data_o = res_data_r;

    reg idle_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) idle_r <= 1'b0;
        else idle_r <= !(|pending_r) && !post_full_r && !(|slot_busy_r) && !a1_valid_r &&
            !a2_valid_r && !a3_valid_r && !a4_valid_r && !a5_valid_r && !a6_valid_r &&
            !a7_valid_r && !eng_wr_en_r && !sc_valid_r && !so_valid_r && !res_valid_r;
    end
    assign idle_o = idle_r;

    wire unused_w = ^{eng_q_w[63:34], a4_f_r[22], a3_norm_w[23], a3_int_w[23:15],
        rsq_e2_w[0], rsq_prod_w[15], rsq_prod_w[8:0], a4_int_r, exp_f_w[15:12], a5_log_mag_r[9:8],
        log_norm_w[7], exp_snorm_w[23], a7_r0_r, a6_post_r};
endmodule
