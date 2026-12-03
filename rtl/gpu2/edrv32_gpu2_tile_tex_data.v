// File: edrv32_gpu2_tile_tex_data.v
// Spec: gpu-v2-spec 2.2 (block layout), 2.8 (decode, cache never changes results),
//       2.11 (linear layout, R/B swap).
// Description: Data stage of the in-order texture cache. Passes leave the pass FIFO in
//              order; a pass first writes its own fills (one 32 B beat or half segment per
//              clock), then reads one 16 B slot from each of four data banks (texel parity
//              {y[0],x[0]}), so every line it replaces was already read by older passes.
//              Read data is then reduced to one texel per bank and decoded per tap.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_tex_data (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Pass FIFO input from the tag stage.
    input wire pass_valid_i,
    output wire pass_ready_o,
    input wire [110:0] pass_data_i,

    // Texture read data (reservation in the tag stage keeps the buffer from filling).
    input wire ttex_rvalid_i,
    output wire ttex_rready_o,
    input wire [255:0] ttex_rdata_i,
    output wire beat_pop_o,

    // Output credit: a result-producing read may issue only when allowed.
    input wire issue_allow_i,
    output wire issue_out_o,

    // Decoded taps toward the filter, fixed latency after the read.
    output wire taps_valid_o,
    output wire [127:0] taps_o,
    output wire [7:0] fx_o,
    output wire [7:0] fy_o,
    output wire [12:0] info_o
);
    // ------------------------------------------------------------------
    // Pass FIFO (64 deep, distributed RAM).
    // ------------------------------------------------------------------
    wire pass_head_valid_w;
    wire pass_head_pop_w;
    wire [110:0] pass_head_w;
    wire pass_wr_en_w;
    wire [5:0] pass_wr_addr_w;
    wire [110:0] pass_wr_data_w;
    wire pass_rd_en_w;
    wire [5:0] pass_rd_addr_w;
    wire [127:0] pass_rd_data_w;

    edrv32_sync_fifo_ram #(
        .WIDTH(111),
        .DEPTH(64)
    ) u_pass_fifo (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .valid_i(pass_valid_i),
        .ready_o(pass_ready_o),
        .data_i(pass_data_i),
        .valid_o(pass_head_valid_w),
        .ready_i(pass_head_pop_w),
        .data_o(pass_head_w),
        .wr_en_o(pass_wr_en_w),
        .wr_addr_o(pass_wr_addr_w),
        .wr_data_o(pass_wr_data_w),
        .rd_en_o(pass_rd_en_w),
        .rd_addr_o(pass_rd_addr_w),
        .rd_data_i(pass_rd_data_w[110:0])
    );

    wire [16:0] unused_pass_w;
    assign unused_pass_w = pass_rd_data_w[127:111];
    edrv32_gpu2_tile_lram64x128 u_pass_ram (
        .clk_i(clk_i),
        .wr_en_i(pass_wr_en_w),
        .wr_addr_i(pass_wr_addr_w),
        .wr_data_i({17'b0, pass_wr_data_w}),
        .rd_en_i(pass_rd_en_w),
        .rd_addr_i(pass_rd_addr_w),
        .rd_data_o(pass_rd_data_w)
    );

    // ------------------------------------------------------------------
    // Fill buffer (64 beats, distributed RAM).
    // ------------------------------------------------------------------
    wire beat_valid_w;
    wire [255:0] beat_w;
    wire fill_wr_en_w;
    wire [5:0] fill_wr_addr_w;
    wire [255:0] fill_wr_data_w;
    wire fill_rd_en_w;
    wire [5:0] fill_rd_addr_w;
    wire [255:0] fill_rd_data_w;

    edrv32_sync_fifo_ram #(
        .WIDTH(256),
        .DEPTH(64)
    ) u_fill_fifo (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .valid_i(ttex_rvalid_i),
        .ready_o(ttex_rready_o),
        .data_i(ttex_rdata_i),
        .valid_o(beat_valid_w),
        .ready_i(beat_pop_o),
        .data_o(beat_w),
        .wr_en_o(fill_wr_en_w),
        .wr_addr_o(fill_wr_addr_w),
        .wr_data_o(fill_wr_data_w),
        .rd_en_o(fill_rd_en_w),
        .rd_addr_o(fill_rd_addr_w),
        .rd_data_i(fill_rd_data_w)
    );

    genvar h;
    generate
        for (h = 0; h < 2; h = h + 1) begin : g_fill_ram
            edrv32_gpu2_tile_lram64x128 u_ram (
                .clk_i(clk_i),
                .wr_en_i(fill_wr_en_w),
                .wr_addr_i(fill_wr_addr_w),
                .wr_data_i(fill_wr_data_w[h*128 +: 128]),
                .rd_en_i(fill_rd_en_w),
                .rd_addr_i(fill_rd_addr_w),
                .rd_data_o(fill_rd_data_w[h*128 +: 128])
            );
        end
    endgenerate

    // ------------------------------------------------------------------
    // D0: the pass being served.
    // ------------------------------------------------------------------
    reg d0_valid_r;
    reg [110:0] d0_r;
    reg [3:0] miss_left_r;
    reg half_r;

    // d0_r[3:0] (miss mask) is tracked in miss_left_r.
    wire [3:0] unused_d0_w;
    assign unused_d0_w = d0_r[3:0];
    wire [31:0] d0_set_w;
    wire d0_linear_w;
    wire [1:0] d0_bytes_w;
    wire [3:0] d0_rd_w;
    wire [7:0] d0_tbsel_w;
    wire [1:0] d0_mix_role_w;
    wire [1:0] d0_lane_role_w;
    assign d0_set_w = d0_r[35:4];
    assign d0_linear_w = d0_r[36];
    assign d0_bytes_w = d0_r[38:37];
    assign d0_rd_w = d0_r[42:39];
    assign d0_tbsel_w = d0_r[50:43];
    assign d0_mix_role_w = d0_r[93:92];
    assign d0_lane_role_w = d0_r[103:102];

    // Results come from passes that neither hold a trilinear level nor a split lane 0.
    wire d0_output_w;
    assign d0_output_w = d0_mix_role_w != 2'd1 && d0_lane_role_w != 2'd1;

    wire filling_w;
    assign filling_w = d0_valid_r && miss_left_r != 4'd0;
    wire [3:0] fill_bit_w;
    assign fill_bit_w = miss_left_r & (~miss_left_r + 4'd1);
    reg [1:0] fill_bank_w;
    always @(*) begin
        case (fill_bit_w)
            4'b0010: fill_bank_w = 2'd1;
            4'b0100: fill_bank_w = 2'd2;
            4'b1000: fill_bank_w = 2'd3;
            default: fill_bank_w = 2'd0;
        endcase
    end
    wire fill_write_w;
    assign fill_write_w = filling_w && beat_valid_w;
    // Blocked lines pop each beat; linear segments write two halves from one beat.
    assign beat_pop_o = fill_write_w && (!d0_linear_w || half_r);
    wire fill_done_w;
    assign fill_done_w = fill_write_w && half_r;

    wire read_w;
    assign read_w = d0_valid_r && miss_left_r == 4'd0 && (issue_allow_i || !d0_output_w);
    assign issue_out_o = read_w && d0_output_w;
    wire d0_free_w;
    assign d0_free_w = !d0_valid_r || read_w;
    assign pass_head_pop_w = d0_free_w && pass_head_valid_w;

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            d0_valid_r <= 1'b0;
            miss_left_r <= 4'd0;
            half_r <= 1'b0;
        end else begin
            if (d0_free_w) begin
                d0_valid_r <= pass_head_valid_w;
                miss_left_r <= pass_head_valid_w ? pass_head_w[3:0] : 4'd0;
            end else if (fill_done_w) begin
                miss_left_r <= miss_left_r & ~fill_bit_w;
            end
            if (fill_write_w) begin
                half_r <= !half_r;
            end
        end
    end

    always @(posedge clk_i) begin
        if (pass_head_pop_w) begin
            d0_r <= pass_head_w;
        end
    end

    // ------------------------------------------------------------------
    // Fill write data. pattern(py,px) = the 8 B a block beat gives bank (py,px):
    //   4 B texels: words py*4+px, py*4+px+2; 2 B: halfwords py*8+px+2i;
    //   1 B: bytes (py+2*y1)*8+px+2i, slot order {y1, i}.
    // A linear segment fills banks (y0,px): halves from pattern(0,px) and pattern(1,px)
    // (1 B texels interleave their 32-bit quarters).
    // ------------------------------------------------------------------
    function [63:0] pattern;
        input [255:0] beat;
        input py;
        input px;
        input [1:0] bytes;
        integer i;
        reg [2:0] j;
        begin
            pattern = 64'd0;
            case (bytes)
                2'd2: begin
                    pattern = {beat[{py, 1'b1, px}*32 +: 32], beat[{py, 1'b0, px}*32 +: 32]};
                end
                2'd1: begin
                    for (i = 0; i < 4; i = i + 1) begin
                        j = i[2:0];
                        pattern[i*16 +: 16] = beat[{py, j[1:0], px}*16 +: 16];
                    end
                end
                default: begin
                    for (i = 0; i < 8; i = i + 1) begin
                        j = i[2:0];
                        pattern[i*8 +: 8] = beat[{j[2], py, j[1:0], px}*8 +: 8];
                    end
                end
            endcase
        end
    endfunction

    reg [255:0] pattern_w;
    integer q;
    always @(*) begin
        for (q = 0; q < 4; q = q + 1) begin
            pattern_w[q*64 +: 64] = pattern(beat_w, q[1], q[0], d0_bytes_w);
        end
    end

    // Per bank {half1, half0} write data and per-half write enables.
    reg [511:0] wr_data_w;
    reg [7:0] wr_half_w;
    reg [63:0] p0;
    reg [63:0] p1;
    integer d;
    always @(*) begin
        wr_data_w = 512'd0;
        wr_half_w = 8'd0;
        for (d = 0; d < 4; d = d + 1) begin
            p0 = pattern_w[(0*2 + d%2)*64 +: 64];
            p1 = pattern_w[(1*2 + d%2)*64 +: 64];
            if (d0_linear_w) begin
                wr_data_w[d*128 +: 128] = (d0_bytes_w == 2'd0) ?
                    {p1[63:32], p0[63:32], p1[31:0], p0[31:0]} : {p1, p0};
                wr_half_w[d*2 +: 2] = (fill_write_w && fill_bank_w[1] == (d >= 2)) ?
                                      (half_r ? 2'b10 : 2'b01) : 2'b00;
            end else begin
                wr_data_w[d*128 +: 128] = {2{pattern_w[d*64 +: 64]}};
                wr_half_w[d*2 +: 2] = fill_write_w ? (half_r ? 2'b10 : 2'b01) : 2'b00;
            end
        end
    end

    // ------------------------------------------------------------------
    // Data banks: 4 x (2 halves x 2 depth chunks) of 512x72 DRM = 64 KiB.
    // Slot = {tag bank, set}; chunk = slot[9].
    // ------------------------------------------------------------------
    wire [9:0] fill_slot_w;
    assign fill_slot_w = {fill_bank_w, d0_set_w[fill_bank_w*8 +: 8]};
    wire [511:0] bank_q_w;
    genvar g;
    genvar c;
    generate
        for (g = 0; g < 4; g = g + 1) begin : g_bank
            wire [1:0] tb_w;
            wire [9:0] rd_slot_w;
            wire [287:0] chunk_q_w;
            wire [31:0] unused_q_w;
            assign tb_w = d0_tbsel_w[g*2 +: 2];
            assign rd_slot_w = {tb_w, d0_set_w[tb_w*8 +: 8]};
            for (c = 0; c < 4; c = c + 1) begin : g_ram
                // c[0] = half, c[1] = depth chunk.
                edrv32_ram_gpu2_sdp72 u_ram (
                    .clk_i(clk_i),
                    .wr_en_i(wr_half_w[g*2 + c%2] && fill_slot_w[9] == (c >= 2)),
                    .wr_addr_i(fill_slot_w[8:0]),
                    .wr_data_i({8'b0, wr_data_w[g*128 + (c%2)*64 +: 64]}),
                    .rd_en_i(read_w && d0_rd_w[g] && rd_slot_w[9] == (c >= 2)),
                    .rd_addr_i(rd_slot_w[8:0]),
                    .rd_data_o(chunk_q_w[c*72 +: 72])
                );
            end
            reg chunk_r;
            assign unused_q_w = {chunk_q_w[280 +: 8], chunk_q_w[208 +: 8], chunk_q_w[136 +: 8],
                                 chunk_q_w[64 +: 8]};
            wire [127:0] q_w;
            assign q_w = chunk_r ? {chunk_q_w[3*72 +: 64], chunk_q_w[2*72 +: 64]} :
                                         {chunk_q_w[1*72 +: 64], chunk_q_w[0*72 +: 64]};
            assign bank_q_w[g*128 +: 128] = q_w;
            always @(posedge clk_i) begin
                if (read_w && d0_rd_w[g]) begin
                    chunk_r <= rd_slot_w[9];
                end
            end
        end
    endgenerate

    // ------------------------------------------------------------------
    // R1: one texel per bank. R2: per-tap bank select and decode.
    // ------------------------------------------------------------------
    reg r1_valid_r;
    reg [1:0] r1_bytes_r;
    reg [15:0] r1_idx_r;
    reg [7:0] r1_tapdb_r;
    reg [7:0] r1_fx_r;
    reg [7:0] r1_fy_r;
    reg [12:0] r1_info_r;
    reg [6:0] r1_decode_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            r1_valid_r <= 1'b0;
        end else begin
            r1_valid_r <= read_w;
        end
    end
    always @(posedge clk_i) begin
        if (read_w) begin
            r1_bytes_r <= d0_bytes_w;
            r1_idx_r <= d0_r[66:51];
            r1_tapdb_r <= d0_r[74:67];
            r1_fx_r <= d0_r[82:75];
            r1_fy_r <= d0_r[90:83];
            r1_info_r <= d0_r[103:91];
            r1_decode_r <= d0_r[110:104];
        end
    end

    reg [127:0] r1_texel_w;
    reg [127:0] slot;
    reg [3:0] idx;
    integer e;
    always @(*) begin
        r1_texel_w = 128'd0;
        for (e = 0; e < 4; e = e + 1) begin
            slot = bank_q_w[e*128 +: 128];
            idx = r1_idx_r[e*4 +: 4];
            case (r1_bytes_r)
                2'd2: r1_texel_w[e*32 +: 32] = slot[idx[1:0]*32 +: 32];
                2'd1: r1_texel_w[e*32 +: 32] = {16'b0, slot[idx[2:0]*16 +: 16]};
                default: r1_texel_w[e*32 +: 32] = {24'b0, slot[idx*8 +: 8]};
            endcase
        end
    end

    reg r2_valid_r;
    reg [127:0] r2_texel_r;
    reg [7:0] r2_tapdb_r;
    reg [6:0] r2_decode_r;
    reg [7:0] r2_fx_r;
    reg [7:0] r2_fy_r;
    reg [12:0] r2_info_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            r2_valid_r <= 1'b0;
        end else begin
            r2_valid_r <= r1_valid_r;
        end
    end
    always @(posedge clk_i) begin
        if (r1_valid_r) begin
            r2_texel_r <= r1_texel_w;
            r2_tapdb_r <= r1_tapdb_r;
            r2_fx_r <= r1_fx_r;
            r2_fy_r <= r1_fy_r;
            r2_info_r <= r1_info_r;
            r2_decode_r <= r1_decode_r;
        end
    end

    wire [127:0] r2_tap_w;
    genvar t;
    generate
        for (t = 0; t < 4; t = t + 1) begin : g_tap
            wire [1:0] db_w;
            assign db_w = r2_tapdb_r[t*2 +: 2];
            edrv32_gpu2_tile_tex_decode u_decode (
                .texel_i(r2_texel_r[db_w*32 +: 32]),
                .format_i(r2_decode_r[6:4]),
                .swap_i(r2_decode_r[3]),
                .base_format_i(r2_decode_r[2:0]),
                .rgba_o(r2_tap_w[t*32 +: 32])
            );
        end
    endgenerate

    reg r3_valid_r;
    reg [127:0] r3_tap_r;
    reg [7:0] r3_fx_r;
    reg [7:0] r3_fy_r;
    reg [12:0] r3_info_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            r3_valid_r <= 1'b0;
        end else begin
            r3_valid_r <= r2_valid_r;
        end
    end
    always @(posedge clk_i) begin
        if (r2_valid_r) begin
            r3_tap_r <= r2_tap_w;
            r3_fx_r <= r2_fx_r;
            r3_fy_r <= r2_fy_r;
            r3_info_r <= r2_info_r;
        end
    end

    assign taps_valid_o = r3_valid_r;
    assign taps_o = r3_tap_r;
    assign fx_o = r3_fx_r;
    assign fy_o = r3_fy_r;
    assign info_o = r3_info_r;
endmodule
