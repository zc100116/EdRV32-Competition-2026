// File: edrv32_gpu2_tile_rect.v
// Spec: gpu-v2-spec 2.11 (DRAW_RECT record, covered pixels, texel coordinates, one LOD per
//       rectangle), 2.6.10 (Z quantization, Q8 log2 table); rewrite microarchitecture 5.5.
// Description: Front unit for one rectangle token. Reads the 96 B record from vertex RAM
//              position 0 (beat 0 header, beats 1/2 units 0/1), intersects the covered
//              pixels with the tile, target and scissor, and writes job A (type 6: header
//              and unit 0) and, with unit 1 enabled, job B (type 7: unit 1). Per unit: s, t
//              at the pair-aligned start pixel by serial shift-add (33-bit wraparound) and
//              lambda from the largest derivative. Z by a serial rounding shift.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_rect (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,
    // Stop: drop all work (unit interfaces 4.4).
    input wire flush_i,

    // Rectangle token taken by the front; its record is in vertex slot start_slot_i.
    input wire start_i,
    input wire [1:0] start_slot_i,

    // Current tile, target, scissor and pixel state.
    input wire [4:0] tile_x_i,
    input wire [4:0] tile_y_i,
    input wire [11:0] target_w_i,
    input wire [11:0] target_h_i,
    input wire scissor_en_i,
    input wire [11:0] scissor_x_i,
    input wire [11:0] scissor_y_i,
    input wire [11:0] scissor_w_i,
    input wire [11:0] scissor_h_i,
    input wire depth24_i,
    input wire tex1_en_i,

    // Vertex RAM read of position 0 (read every clock, data one edge later).
    output wire [1:0] vram_rd_slot_o,
    output wire [1:0] vram_rd_beat_o,
    input wire [255:0] vram_rd_data_i,

    // Job entries: A [2:0] 6, [8:3] x0, [14:9] y0, [20:15] x1, [26:21] y1 (tile pixels,
    // inclusive), [50:27] Z, [82:51] PRIMARY, [95:83] fog, [96] discard; A and B (type 7):
    // [129:97] s, [162:130] t (pair-aligned start), [194:163] ds/dx, [226:195] dt/dx,
    // [258:227] ds/dy, [290:259] dt/dy, [303:291] lambda.
    output wire job_we_o,
    output wire [319:0] job_data_o,

    // Record read done (vertex slot free); busy from start to done.
    output wire done_o,
    output wire busy_o
);
    localparam [3:0] S_IDLE = 4'd0;
    localparam [3:0] S_READ = 4'd1;
    localparam [3:0] S_HEAD = 4'd2;
    localparam [3:0] S_CLIP1 = 4'd3;
    localparam [3:0] S_CLIP2 = 4'd4;
    localparam [3:0] S_DELTA = 4'd5;
    localparam [3:0] S_LOAD = 4'd6;
    localparam [3:0] S_UNIT = 4'd7;
    localparam [3:0] S_WRITE = 4'd8;
    localparam [3:0] S_FREE = 4'd9;

    reg [3:0] state_r;
    reg [1:0] slot_r;
    reg unit_r;

    // Record words of the beat read last.
    wire [31:0] word_w [0:7];
    genvar g;
    generate
        for (g = 0; g < 8; g = g + 1) begin : g_word
            assign word_w[g] = vram_rd_data_i[g*32 +: 32];
        end
    endgenerate

    // ---------------------------------------------------------------- header (beat 0)
    // First and last covered pixel: xs = ceil((x0-8)/16) = (x0+7)>>4, xe = (x1-9)>>4.
    wire [32:0] x_first_w;
    wire [32:0] y_first_w;
    wire [32:0] x_last_w;
    wire [32:0] y_last_w;
    assign x_first_w = {word_w[0][31], word_w[0]} + 33'd7;
    assign y_first_w = {word_w[1][31], word_w[1]} + 33'd7;
    assign x_last_w = {word_w[2][31], word_w[2]} - 33'd9;
    assign y_last_w = {word_w[3][31], word_w[3]} - 33'd9;
    reg [28:0] xs_r;
    reg [28:0] ys_r;
    reg [28:0] xe_r;
    reg [28:0] ye_r;
    reg [31:0] primary_r;
    reg [13:0] fog_r;

    // Tile window and its last pixel inside the target.
    wire [11:0] ox_w;
    wire [11:0] oy_w;
    assign ox_w = {1'b0, tile_x_i, 6'b0};
    assign oy_w = {1'b0, tile_y_i, 6'b0};
    wire [11:0] bx_w;
    wire [11:0] by_w;
    assign bx_w = (target_w_i - 12'd1 < ox_w + 12'd63) ? target_w_i - 12'd1 : ox_w + 12'd63;
    assign by_w = (target_h_i - 12'd1 < oy_w + 12'd63) ? target_h_i - 12'd1 : oy_w + 12'd63;

    // Clip 1: tile window; the rest fits in 12 bits.
    wire empty1_w;
    assign empty1_w = $signed(xs_r) > $signed({17'b0, bx_w}) ||
        $signed(xe_r) < $signed({17'b0, ox_w}) || $signed(ys_r) > $signed({17'b0, by_w}) ||
        $signed(ye_r) < $signed({17'b0, oy_w});
    reg empty_r;
    reg [11:0] lo_x_r;
    reg [11:0] lo_y_r;
    reg [11:0] hi_x_r;
    reg [11:0] hi_y_r;

    // Clip 2: scissor [x, x+w-1] (spec tile.inside).
    wire [12:0] sx_last_w;
    wire [12:0] sy_last_w;
    assign sx_last_w = {1'b0, scissor_x_i} + {1'b0, scissor_w_i} - 13'd1;
    assign sy_last_w = {1'b0, scissor_y_i} + {1'b0, scissor_h_i} - 13'd1;
    wire [11:0] lo_x2_w;
    wire [11:0] lo_y2_w;
    wire [12:0] hi_x2_w;
    wire [12:0] hi_y2_w;
    assign lo_x2_w = (scissor_en_i && scissor_x_i > lo_x_r) ? scissor_x_i : lo_x_r;
    assign lo_y2_w = (scissor_en_i && scissor_y_i > lo_y_r) ? scissor_y_i : lo_y_r;
    assign hi_x2_w = (scissor_en_i && $signed(sx_last_w) < $signed({1'b0, hi_x_r})) ?
        sx_last_w : {1'b0, hi_x_r};
    assign hi_y2_w = (scissor_en_i && $signed(sy_last_w) < $signed({1'b0, hi_y_r})) ?
        sy_last_w : {1'b0, hi_y_r};
    wire empty2_w;
    assign empty2_w = $signed({1'b0, lo_x2_w}) > $signed(hi_x2_w) ||
        $signed({1'b0, lo_y2_w}) > $signed(hi_y2_w);

    // Pair-aligned start offsets from the first covered pixel: dx >= -1, dy >= 0.
    wire [28:0] dx_w;
    wire [28:0] dy_w;
    assign dx_w = {17'b0, lo_x_r[11:1], 1'b0} - xs_r;
    assign dy_w = {17'b0, lo_y_r} - ys_r;
    reg [27:0] m_x_r;
    reg neg_x_r;
    reg [27:0] m_y_r;

    // ---------------------------------------------------------------- Z (2.6.10)
    // nearest(z * (2^n - 1)) clamped: P = m*2^n - m, Q = P >> (k-1) with k = 150 - e,
    // Z = (Q + 1) >> 1. Shifted 8 or 1 places per clock.
    wire [23:0] z_m_w;
    assign z_m_w = {word_w[4][30:23] != 8'd0, word_w[4][22:0]};
    wire [47:0] z_p_w;
    assign z_p_w = (depth24_i ? {z_m_w, 24'b0} : {8'b0, z_m_w, 16'b0}) - {24'b0, z_m_w};
    wire [8:0] z_kk_w;
    assign z_kk_w = 9'd149 - {1'b0, (word_w[4][30:23] == 8'd0) ? 8'd1 : word_w[4][30:23]};
    reg [47:0] z_q_r;
    reg [8:0] z_kk_r;
    reg z_zero_r;
    reg z_max_r;
    reg z_run_r;
    reg [23:0] z_r;
    wire z_ovf_w;
    assign z_ovf_w = depth24_i ? (z_q_r[47:25] != 23'd0 || &z_q_r[24:0]) :
        (z_q_r[47:17] != 31'd0 || &z_q_r[16:0]);
    wire [24:0] z_round_w;
    assign z_round_w = depth24_i ? z_q_r[24:0] + 25'd1 : {8'b0, z_q_r[16:0]} + 25'd1;
    wire [23:0] z_full_w;
    assign z_full_w = depth24_i ? 24'hffffff : 24'h00ffff;
    wire z_step_w;
    assign z_step_w = z_run_r && !z_zero_r && !z_max_r && z_kk_r != 9'd0;

    // ---------------------------------------------------------------- unit start s, t
    // s = s0 + dx*ds/dx + dy*ds/dy (t alike) modulo 2^33: pass 0 adds the dx multiples
    // (dx = -1 subtracts once), pass 1 the dy multiples, LSB first; a pass ends when the
    // remaining multiplier bits are zero.
    reg acc_pass_r;
    reg acc_done_r;
    reg acc_sub_r;
    reg [27:0] m_r;
    reg [32:0] mc_s_r;
    reg [32:0] mc_t_r;
    reg [32:0] acc_s_r;
    reg [32:0] acc_t_r;
    wire [32:0] add_s_w;
    wire [32:0] add_t_w;
    assign add_s_w = (mc_s_r ^ {33{acc_sub_r}}) & {33{m_r[0]}};
    assign add_t_w = (mc_t_r ^ {33{acc_sub_r}}) & {33{m_r[0]}};
    wire acc_last_w;
    assign acc_last_w = m_r[27:1] == 27'd0;

    // ---------------------------------------------------------------- unit lambda
    // Largest |derivative| (Q16 texels), normalized 8 or 1 places per clock; lambda =
    // (exponent-16)*256 + log8(next 8 bits), 0 for a zero span (persp.lod_span).
    // State 0 takes five clocks: |word| is registered (RAM exit, rule A2) and compared with
    // the running maximum on the next clock.
    reg [1:0] lod_state_r;
    reg [2:0] lod_idx_r;
    reg [31:0] span_r;
    reg [31:0] lod_abs_r;
    reg [4:0] lod_count_r;
    wire [31:0] lod_word_w;
    assign lod_word_w = word_w[{1'b0, lod_idx_r[1:0]} + 3'd2];
    wire [31:0] lod_abs_w;
    assign lod_abs_w = lod_word_w[31] ? 32'd0 - lod_word_w : lod_word_w;
    wire lod_done_w;
    assign lod_done_w = lod_state_r == 2'd3;
    wire [7:0] lod_fraction_w;
    edrv32_gpu2_tile_log8 u_log (
        .index_i(span_r[30:23]),
        .fraction_o(lod_fraction_w)
    );
    // Registered before the job write data leaves the module (class 6).
    reg [12:0] lod_r;
    always @(posedge clk_i) begin
        if (lod_state_r == 2'd2) begin
            lod_r <= (span_r == 32'd0) ? 13'd0 : {5'd15 - lod_count_r, lod_fraction_w};
        end
    end

    // ---------------------------------------------------------------- control
    wire unit_done_w;
    assign unit_done_w = acc_done_r && lod_done_w && (unit_r || !z_run_r);
    wire load_w;
    assign load_w = state_r == S_LOAD;

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            state_r <= S_IDLE;
        end else if (flush_i) begin
            state_r <= S_IDLE;
        end else begin
            case (state_r)
                S_IDLE: if (start_i) state_r <= S_READ;
                S_READ: state_r <= S_HEAD;
                S_HEAD: state_r <= S_CLIP1;
                S_CLIP1: state_r <= S_CLIP2;
                S_CLIP2: state_r <= (empty_r || empty2_w) ? S_FREE : S_DELTA;
                S_DELTA: state_r <= S_LOAD;
                S_LOAD: state_r <= S_UNIT;
                S_UNIT: if (unit_done_w) state_r <= S_WRITE;
                S_WRITE: state_r <= (!unit_r && tex1_en_i) ? S_LOAD : S_FREE;
                default: state_r <= S_IDLE;
            endcase
        end
    end

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            z_run_r <= 1'b0;
            acc_done_r <= 1'b0;
            lod_state_r <= 2'd0;
        end else if (flush_i) begin
            z_run_r <= 1'b0;
            acc_done_r <= 1'b0;
            lod_state_r <= 2'd0;
        end else begin
            if (state_r == S_HEAD) begin
                z_run_r <= 1'b1;
            end else if (z_run_r && !z_step_w) begin
                z_run_r <= 1'b0;
            end
            if (load_w) begin
                acc_done_r <= 1'b0;
                lod_state_r <= 2'd0;
            end else if (state_r == S_UNIT) begin
                if (!acc_done_r && acc_pass_r && acc_last_w) acc_done_r <= 1'b1;
                // 0: maximum over four words, 1: normalize, 2: table into lod_r, 3: done.
                if (lod_state_r == 2'd0 && lod_idx_r == 3'd4) lod_state_r <= 2'd1;
                if (lod_state_r == 2'd1 && (span_r == 32'd0 || span_r[31])) begin
                    lod_state_r <= 2'd2;
                end
                if (lod_state_r == 2'd2) lod_state_r <= 2'd3;
            end
        end
    end

    always @(posedge clk_i) begin
        if (start_i && state_r == S_IDLE) slot_r <= start_slot_i;
        if (state_r == S_HEAD) begin
            xs_r <= x_first_w[32:4];
            ys_r <= y_first_w[32:4];
            xe_r <= x_last_w[32:4];
            ye_r <= y_last_w[32:4];
            primary_r <= word_w[5];
            fog_r <= word_w[6][13:0];
            z_q_r <= z_p_w;
            z_kk_r <= z_kk_w;
            // Negative or zero: 0; k <= 0: saturated; k-1 > 48: below one half.
            z_zero_r <= word_w[4][31] || z_m_w == 24'd0 ||
                (!z_kk_w[8] && z_kk_w > 9'd48);
            z_max_r <= z_kk_w[8];
        end
        if (z_step_w) begin
            if (z_kk_r >= 9'd8) begin
                z_q_r <= {8'b0, z_q_r[47:8]};
                z_kk_r <= z_kk_r - 9'd8;
            end else begin
                z_q_r <= {1'b0, z_q_r[47:1]};
                z_kk_r <= z_kk_r - 9'd1;
            end
        end
        if (z_run_r && !z_step_w) begin
            z_r <= z_zero_r ? 24'd0 : (z_max_r || z_ovf_w) ? z_full_w : z_round_w[24:1];
        end
        if (state_r == S_CLIP1) begin
            empty_r <= empty1_w;
            lo_x_r <= ($signed(xs_r) > $signed({17'b0, ox_w})) ? xs_r[11:0] : ox_w;
            lo_y_r <= ($signed(ys_r) > $signed({17'b0, oy_w})) ? ys_r[11:0] : oy_w;
            hi_x_r <= ($signed(xe_r) < $signed({17'b0, bx_w})) ? xe_r[11:0] : bx_w;
            hi_y_r <= ($signed(ye_r) < $signed({17'b0, by_w})) ? ye_r[11:0] : by_w;
        end
        if (state_r == S_CLIP2) begin
            lo_x_r <= lo_x2_w;
            lo_y_r <= lo_y2_w;
            hi_x_r <= hi_x2_w[11:0];
            hi_y_r <= hi_y2_w[11:0];
        end
        if (state_r == S_DELTA) begin
            m_x_r <= dx_w[28] ? 28'd1 : dx_w[27:0];
            neg_x_r <= dx_w[28];
            m_y_r <= dy_w[27:0];
            unit_r <= 1'b0;
        end
        if (state_r == S_WRITE) unit_r <= 1'b1;
        if (load_w) begin
            acc_pass_r <= 1'b0;
            acc_sub_r <= neg_x_r;
            m_r <= m_x_r;
            mc_s_r <= {word_w[2][31], word_w[2]};
            mc_t_r <= {word_w[3][31], word_w[3]};
            acc_s_r <= {word_w[0][31], word_w[0]};
            acc_t_r <= {word_w[1][31], word_w[1]};
            lod_idx_r <= 3'd0;
            lod_count_r <= 5'd0;
        end else if (state_r == S_UNIT) begin
            if (!acc_done_r) begin
                acc_s_r <= acc_s_r + add_s_w + {32'b0, m_r[0] & acc_sub_r};
                acc_t_r <= acc_t_r + add_t_w + {32'b0, m_r[0] & acc_sub_r};
                if (acc_last_w && !acc_pass_r) begin
                    acc_pass_r <= 1'b1;
                    acc_sub_r <= 1'b0;
                    m_r <= m_y_r;
                    mc_s_r <= {word_w[4][31], word_w[4]};
                    mc_t_r <= {word_w[5][31], word_w[5]};
                end else begin
                    m_r <= {1'b0, m_r[27:1]};
                    mc_s_r <= {mc_s_r[31:0], 1'b0};
                    mc_t_r <= {mc_t_r[31:0], 1'b0};
                end
            end
            if (lod_state_r == 2'd0) begin
                lod_idx_r <= lod_idx_r + 3'd1;
                lod_abs_r <= lod_abs_w;
                if (lod_idx_r == 3'd1 || (lod_idx_r != 3'd0 && lod_abs_r > span_r)) begin
                    span_r <= lod_abs_r;
                end
            end else if (lod_state_r == 2'd1 && span_r != 32'd0 && !span_r[31]) begin
                if (span_r[31:24] == 8'd0) begin
                    span_r <= {span_r[23:0], 8'b0};
                    lod_count_r <= lod_count_r + 5'd8;
                end else begin
                    span_r <= {span_r[30:0], 1'b0};
                    lod_count_r <= lod_count_r + 5'd1;
                end
            end
        end
    end

    // Vertex RAM row (read every clock): beat 0 at S_READ, beat 1 from S_HEAD through
    // unit 0, beat 2 from the write of job A through unit 1. A steady row keeps the data.
    // unit_r still holds the previous rectangle's unit until S_DELTA, so beat 2 is chosen
    // by the unit-1 states only.
    wire read_unit1_w;
    assign read_unit1_w = state_r == S_WRITE && !unit_r && tex1_en_i;
    wire unit1_run_w;
    assign unit1_run_w = unit_r && (state_r == S_LOAD || state_r == S_UNIT || state_r == S_WRITE);
    assign vram_rd_slot_o = slot_r;
    assign vram_rd_beat_o = state_r == S_READ ? 2'd0 :
        (read_unit1_w || unit1_run_w) ? 2'd2 : 2'd1;

    // Job entries.
    wire [206:0] unit_w;
    assign unit_w = {lod_r, word_w[5], word_w[4], word_w[3], word_w[2], acc_t_r, acc_s_r};
    wire [96:0] head_w;
    assign head_w = {fog_r, primary_r, z_r, hi_y_r[5:0], hi_x_r[5:0], lo_y_r[5:0],
        lo_x_r[5:0], 3'd6};
    assign job_we_o = state_r == S_WRITE && !flush_i;
    assign job_data_o = {16'b0, unit_w, unit_r ? 97'd7 : head_w};
    assign done_o = state_r == S_FREE && !flush_i;
    assign busy_o = state_r != S_IDLE;

    wire [69:0] unused_w;
    assign unused_w = {word_w[6][31:14], word_w[7], x_first_w[3:0], y_first_w[3:0],
        x_last_w[3:0], y_last_w[3:0], dy_w[28], hi_x2_w[12], hi_y2_w[12], z_round_w[0]};
endmodule
