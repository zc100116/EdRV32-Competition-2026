// File: edrv32_cpu3_tage.v
// Spec: cpu-v3-spec 5.2.3; design 2026-12-01-cpu3-microarch.
// Description: TAGE direction predictor: 4096x2 base and two 512x16 tagged tables with
// speculative filtered histories 12/96, which the frontend shifts in F2 and restores on a
// redirect. Prediction copies are split into word banks and read with the F0 fetch
// address; F1 compares tags and returns per-word directions for the F2 correction. Each
// table has a 1R1W training copy; an update reads in stage A, captures with bypass in B
// and writes both copies in C. Clock domain: clk_sys.
module edrv32_cpu3_tage (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Next global history, newest branch in bit 0; the folds are registered.
    input wire hist_en_i,
    input wire [95:0] hist_i,

    // F0 read with the next fetch group address.
    input wire rd_en_i,
    input wire [31:0] rd_pc_i,

    // F1 result per word. info_o holds per table t at [t*19 +: 19]:
    // {tag[9:0], index[8:1], fold bit} shared by both words of the group.
    input wire [31:0] f1_pc_i,
    output wire [1:0] dir_o,
    // Base direction straight from the RAM, without the write bypass.
    output wire [1:0] base_o,
    output wire [3:0] prov_o,
    output wire [1:0] alt_o,
    output wire [37:0] info_o,

    // Training event of a resolved conditional branch that carried an F1 token.
    input wire ev_valid_i,
    input wire [31:0] ev_pc_i,
    input wire ev_taken_i,
    input wire [37:0] ev_info_i,
    input wire [1:0] ev_prov_i,
    input wire ev_pred_i,
    input wire ev_alt_i
);
    // Row: {valid, tag[9:0], ctr[2:0], u[1:0]}.
    localparam NT = 2;

    // ------------------------------------------------------------------
    // Registered folds of the next history (flat, per table).
    // ------------------------------------------------------------------
    reg [9*NT-1:0] fold_i_r;
    reg [10*NT-1:0] fold_t_r;
    reg [9*NT-1:0] fold_s_r;
    wire [9*NT-1:0] fold_i_w;
    wire [10*NT-1:0] fold_t_w;
    wire [9*NT-1:0] fold_s_w;

    function [9:0] fold;
        input [95:0] h_i;
        input integer len_i;
        input integer width_i;
        integer k;
        begin
            fold = 10'b0;
            for (k = 0; k < 96; k = k + 1)
                if (k < len_i)
                    fold[k % width_i] = fold[k % width_i] ^ h_i[k];
        end
    endfunction

    genvar t;
    generate
        for (t = 0; t < NT; t = t + 1) begin : g_fold
            localparam integer LEN = t == 0 ? 12 : 96;
            wire [9:0] fi_w;
            wire [9:0] fs_w;
            assign fi_w = fold(hist_i, LEN, 9);
            assign fold_i_w[t*9 +: 9] = fi_w[8:0];
            assign fold_t_w[t*10 +: 10] = fold(hist_i, LEN, 10);
            // fold_9(h >> 1) of the same truncated history.
            assign fs_w = fold({1'b0, hist_i[95:1]}, LEN - 1, 9);
            assign fold_s_w[t*9 +: 9] = fs_w[8:0];
            /* verilator lint_off UNUSEDSIGNAL */
            wire unused_w = ^{fi_w[9], fs_w[9]};
            /* verilator lint_on UNUSEDSIGNAL */
        end
    endgenerate
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            fold_i_r <= {9*NT{1'b0}};
            fold_t_r <= {10*NT{1'b0}};
            fold_s_r <= {9*NT{1'b0}};
        end else if (hist_en_i) begin
            fold_i_r <= fold_i_w;
            fold_t_r <= fold_t_w;
            fold_s_r <= fold_s_w;
        end
    end

    // ------------------------------------------------------------------
    // Update pipeline registers and C-stage results.
    // ------------------------------------------------------------------
    reg b_valid_r;
    reg [11:0] b_bidx_r;
    reg b_taken_r;
    reg [9*NT-1:0] b_idx_r;
    reg [10*NT-1:0] b_tag_r;
    reg [1:0] b_prov_r;
    reg b_pred_r;
    reg b_alt_r;
    reg c_valid_r;
    reg [11:0] c_bidx_r;
    reg [1:0] c_base_r;
    reg c_taken_r;
    reg [9*NT-1:0] c_idx_r;
    reg [10*NT-1:0] c_tag_r;
    reg [1:0] c_prov_r;
    reg c_pred_r;
    reg c_alt_r;
    reg [16*NT-1:0] c_row_r;
    reg [16*NT-1:0] new_row_w;
    reg [NT-1:0] row_we_w;
    wire [1:0] new_base_w;
    // Writes performed at the previous edge, for read bypass.
    reg [NT-1:0] lw_valid_r;
    reg [9*NT-1:0] lw_idx_r;
    reg [16*NT-1:0] lw_row_r;
    reg lwb_valid_r;
    reg [11:0] lwb_idx_r;
    reg [1:0] lwb_val_r;

    // ------------------------------------------------------------------
    // Prediction copies.
    // ------------------------------------------------------------------
    reg [8*NT-1:0] f1_hi_r;
    reg [NT-1:0] f1_b0_r;
    reg [10*NT-1:0] f1_tag_r;
    wire [16*NT-1:0] pram0_w;
    wire [16*NT-1:0] pram1_w;
    wire [16*NT-1:0] prow0_w;
    wire [16*NT-1:0] prow1_w;
    wire [NT-1:0] hit0_w;
    wire [NT-1:0] hit1_w;
    wire [9*NT-1:0] f0_idx_w;
    wire [10*NT-1:0] f0_tag_w;
    wire [1:0] pbram0_w;
    wire [1:0] pbram1_w;
    wire [1:0] pbase0_w;
    wire [1:0] pbase1_w;
    generate
        for (t = 0; t < NT; t = t + 1) begin : g_pred
            wire [8:0] widx0_w;
            wire [8:0] widx1_w;
            wire [15:0] row0_w;
            wire [15:0] row1_w;
            // Group index {pc[10:3], 0}; word w uses bit 0 = w ^ fold bit.
            assign f0_idx_w[t*9 +: 9] = {rd_pc_i[10:3], 1'b0} ^ fold_i_r[t*9 +: 9];
            assign f0_tag_w[t*10 +: 10] = rd_pc_i[20:11] ^ fold_t_r[t*10 +: 10] ^
                {1'b0, fold_s_r[t*9 +: 9]};
            edrv32_ram_cpu2_tage u_bank0 (
                .clk_i(clk_i),
                .wr_en_i(row_we_w[t] && !c_idx_r[t*9]),
                .wr_addr_i(c_idx_r[t*9+1 +: 8]),
                .wr_data_i(new_row_w[t*16 +: 16]),
                .rd_en_i(rd_en_i),
                .rd_addr_i(f0_idx_w[t*9+1 +: 8]),
                .rd_data_o(pram0_w[t*16 +: 16])
            );
            edrv32_ram_cpu2_tage u_bank1 (
                .clk_i(clk_i),
                .wr_en_i(row_we_w[t] && c_idx_r[t*9]),
                .wr_addr_i(c_idx_r[t*9+1 +: 8]),
                .wr_data_i(new_row_w[t*16 +: 16]),
                .rd_en_i(rd_en_i),
                .rd_addr_i(f0_idx_w[t*9+1 +: 8]),
                .rd_data_o(pram1_w[t*16 +: 16])
            );
            // Word w uses index {hi, w ^ fold bit}, i.e. bank w ^ fold bit.
            assign widx0_w = {f1_hi_r[t*8 +: 8], f1_b0_r[t]};
            assign widx1_w = {f1_hi_r[t*8 +: 8], !f1_b0_r[t]};
            assign row0_w = f1_b0_r[t] ? pram1_w[t*16 +: 16] : pram0_w[t*16 +: 16];
            assign row1_w = f1_b0_r[t] ? pram0_w[t*16 +: 16] : pram1_w[t*16 +: 16];
            assign prow0_w[t*16 +: 16] = lw_valid_r[t] && lw_idx_r[t*9 +: 9] == widx0_w ?
                lw_row_r[t*16 +: 16] : row0_w;
            assign prow1_w[t*16 +: 16] = lw_valid_r[t] && lw_idx_r[t*9 +: 9] == widx1_w ?
                lw_row_r[t*16 +: 16] : row1_w;
            assign hit0_w[t] = prow0_w[t*16+15] &&
                prow0_w[t*16+5 +: 10] == f1_tag_r[t*10 +: 10];
            assign hit1_w[t] = prow1_w[t*16+15] &&
                prow1_w[t*16+5 +: 10] == f1_tag_r[t*10 +: 10];
            assign info_o[t*19 +: 19] = {f1_tag_r[t*10 +: 10], f1_hi_r[t*8 +: 8], f1_b0_r[t]};
        end
    endgenerate
    integer n;
    always @(posedge clk_i) begin
        if (rd_en_i) begin
            for (n = 0; n < NT; n = n + 1) begin
                f1_hi_r[n*8 +: 8] <= f0_idx_w[n*9+1 +: 8];
                f1_b0_r[n] <= f0_idx_w[n*9];
            end
            f1_tag_r <= f0_tag_w;
        end
    end
    // Base: index (pc >> 2) & 4095, bank = word.
    edrv32_ram_cpu2_base u_base0 (
        .clk_i(clk_i),
        .wr_en_i(c_valid_r && !c_bidx_r[0]),
        .wr_addr_i(c_bidx_r[11:1]),
        .wr_data_i(new_base_w),
        .rd_en_i(rd_en_i),
        .rd_addr_i(rd_pc_i[13:3]),
        .rd_data_o(pbram0_w)
    );
    edrv32_ram_cpu2_base u_base1 (
        .clk_i(clk_i),
        .wr_en_i(c_valid_r && c_bidx_r[0]),
        .wr_addr_i(c_bidx_r[11:1]),
        .wr_data_i(new_base_w),
        .rd_en_i(rd_en_i),
        .rd_addr_i(rd_pc_i[13:3]),
        .rd_data_o(pbram1_w)
    );
    assign pbase0_w = lwb_valid_r && lwb_idx_r == {f1_pc_i[13:3], 1'b0} ? lwb_val_r : pbram0_w;
    assign pbase1_w = lwb_valid_r && lwb_idx_r == {f1_pc_i[13:3], 1'b1} ? lwb_val_r : pbram1_w;

    // Longest match provides; the next shorter match (or base) is the alternate.
    function [3:0] choose;
        // Returns {prov[1:0], pred, alt}.
        input [NT-1:0] hit_i;
        input [16*NT-1:0] rows_i;
        input base_dir_i;
        integer k;
        reg pred;
        reg alt;
        reg [1:0] prov;
        begin
            pred = base_dir_i;
            alt = base_dir_i;
            prov = 2'd0;
            for (k = 0; k < NT; k = k + 1) begin
                if (hit_i[k]) begin
                    alt = pred;
                    pred = rows_i[k*16+4];
                    prov = k[1:0] + 2'd1;
                end
            end
            choose = {prov, pred, alt};
        end
    endfunction
    wire [3:0] ch0_w;
    wire [3:0] ch1_w;
    assign ch0_w = choose(hit0_w, prow0_w, pbase0_w[1]);
    assign ch1_w = choose(hit1_w, prow1_w, pbase1_w[1]);
    assign dir_o = {ch1_w[1], ch0_w[1]};
    assign base_o = {pbram1_w[1], pbram0_w[1]};
    assign alt_o = {ch1_w[0], ch0_w[0]};
    assign prov_o = {ch1_w[3:2], ch0_w[3:2]};

    // ------------------------------------------------------------------
    // Training copies and the A/B/C update pipeline.
    // ------------------------------------------------------------------
    wire [9*NT-1:0] a_idx_w;
    wire [16*NT-1:0] trow_w;
    wire [1:0] tbase_w;
    reg [16*NT-1:0] cap_row_w;
    reg [1:0] cap_base_w;
    generate
        for (t = 0; t < NT; t = t + 1) begin : g_train
            // Event index for its own word: {hi, pc[2] ^ fold bit}.
            assign a_idx_w[t*9 +: 9] = {ev_info_i[t*19+1 +: 8], ev_pc_i[2] ^ ev_info_i[t*19]};
            edrv32_ram_cpu2_tage_train u_ram (
                .clk_i(clk_i),
                .wr_en_i(row_we_w[t]),
                .wr_addr_i(c_idx_r[t*9 +: 9]),
                .wr_data_i(new_row_w[t*16 +: 16]),
                .rd_en_i(ev_valid_i),
                .rd_addr_i(a_idx_w[t*9 +: 9]),
                .rd_data_o(trow_w[t*16 +: 16])
            );
        end
    endgenerate
    edrv32_ram_cpu2_base_train u_base_train (
        .clk_i(clk_i),
        .wr_en_i(c_valid_r),
        .wr_addr_i(c_bidx_r),
        .wr_data_i(new_base_w),
        .rd_en_i(ev_valid_i),
        .rd_addr_i(ev_pc_i[13:2]),
        .rd_data_o(tbase_w)
    );

    // B: capture rows, bypassing the C write of this cycle and the last edge's write.
    integer i;
    always @(*) begin
        for (i = 0; i < NT; i = i + 1) begin
            if (row_we_w[i] && c_idx_r[i*9 +: 9] == b_idx_r[i*9 +: 9])
                cap_row_w[i*16 +: 16] = new_row_w[i*16 +: 16];
            else if (lw_valid_r[i] && lw_idx_r[i*9 +: 9] == b_idx_r[i*9 +: 9])
                cap_row_w[i*16 +: 16] = lw_row_r[i*16 +: 16];
            else
                cap_row_w[i*16 +: 16] = trow_w[i*16 +: 16];
        end
        if (c_valid_r && c_bidx_r == b_bidx_r)
            cap_base_w = new_base_w;
        else if (lwb_valid_r && lwb_idx_r == b_bidx_r)
            cap_base_w = lwb_val_r;
        else
            cap_base_w = tbase_w;
    end

    // C: provider update, usefulness, and at most one allocation in a longer table.
    assign new_base_w = c_taken_r ? (c_base_r == 2'b11 ? 2'b11 : c_base_r + 2'd1) :
        (c_base_r == 2'b00 ? 2'b00 : c_base_r - 2'd1);
    reg alloc_done_w;
    reg [15:0] row_w;
    integer j;
    always @(*) begin
        new_row_w = c_row_r;
        row_we_w = {NT{1'b0}};
        alloc_done_w = 1'b0;
        for (j = 0; j < NT; j = j + 1) begin
            row_w = c_row_r[j*16 +: 16];
            if (c_valid_r && c_prov_r == j[1:0] + 2'd1 && row_w[15] &&
                row_w[14:5] == c_tag_r[j*10 +: 10]) begin
                row_we_w[j] = 1'b1;
                if (c_taken_r)
                    row_w[4:2] = row_w[4:2] == 3'd7 ? 3'd7 : row_w[4:2] + 3'd1;
                else
                    row_w[4:2] = row_w[4:2] == 3'd0 ? 3'd0 : row_w[4:2] - 3'd1;
                if (c_pred_r != c_alt_r) begin
                    if (c_pred_r == c_taken_r)
                        row_w[1:0] = row_w[1:0] == 2'd3 ? 2'd3 : row_w[1:0] + 2'd1;
                    else
                        row_w[1:0] = row_w[1:0] == 2'd0 ? 2'd0 : row_w[1:0] - 2'd1;
                end
            end
            if (c_valid_r && c_pred_r != c_taken_r && j[1:0] >= c_prov_r && !alloc_done_w) begin
                row_we_w[j] = 1'b1;
                if (!row_w[15] || row_w[1:0] == 2'd0) begin
                    row_w = {1'b1, c_tag_r[j*10 +: 10], c_taken_r ? 3'd4 : 3'd3, 2'd0};
                    alloc_done_w = 1'b1;
                end else begin
                    row_w[1:0] = row_w[1:0] - 2'd1;
                end
            end
            new_row_w[j*16 +: 16] = row_w;
        end
    end

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            b_valid_r <= 1'b0;
            c_valid_r <= 1'b0;
            lw_valid_r <= {NT{1'b0}};
            lwb_valid_r <= 1'b0;
        end else begin
            b_valid_r <= ev_valid_i;
            c_valid_r <= b_valid_r;
            lw_valid_r <= row_we_w;
            lwb_valid_r <= c_valid_r;
        end
    end
    integer m;
    always @(posedge clk_i) begin
        b_bidx_r <= ev_pc_i[13:2];
        b_taken_r <= ev_taken_i;
        b_idx_r <= a_idx_w;
        for (m = 0; m < NT; m = m + 1)
            b_tag_r[m*10 +: 10] <= ev_info_i[m*19+9 +: 10];
        b_prov_r <= ev_prov_i;
        b_pred_r <= ev_pred_i;
        b_alt_r <= ev_alt_i;
        c_bidx_r <= b_bidx_r;
        c_base_r <= cap_base_w;
        c_taken_r <= b_taken_r;
        c_idx_r <= b_idx_r;
        c_tag_r <= b_tag_r;
        c_prov_r <= b_prov_r;
        c_pred_r <= b_pred_r;
        c_alt_r <= b_alt_r;
        c_row_r <= cap_row_w;
        lw_idx_r <= c_idx_r;
        lw_row_r <= new_row_w;
        lwb_idx_r <= c_bidx_r;
        lwb_val_r <= new_base_w;
    end

    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_w = ^{f1_pc_i[31:14], f1_pc_i[2:0], ev_pc_i[31:14], ev_pc_i[1:0],
        rd_pc_i[31:21], rd_pc_i[2:0], ev_info_i, pbase0_w[0], pbase1_w[0]};
    /* verilator lint_on UNUSEDSIGNAL */
endmodule
