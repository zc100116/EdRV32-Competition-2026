// File: edrv32_gpu2_tile_rect_gen.v
// Spec: gpu-v2-spec 2.11 (rectangle pixels, s/t per pixel, discard), 2.8 (sample requests);
//       rewrite microarchitecture 5.5 (shade pair generator).
// Description: Runs one rectangle from its job entries (type 6 header and unit 0, type 7
//              unit 1): x-even pixel pairs in row order. G1 steps the per-unit lane-0 s/t
//              (pair +2 ds/dx, row +ds/dy) and forms the lane mask (pixel range, discard on
//              unit 0); G2 is a two-slot buffer that writes one payload pair entry and one
//              pair request per enabled unit (lane 1 = lane 0 + ds/dx). G1 advances on the
//              registered slot count only.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_rect_gen (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,
    input wire flush_i,

    // Job queue head; start_i: head is type 6 and the shade pipeline is drained.
    input wire start_i,
    input wire job_valid_i,
    input wire [2:0] job_type_i,
    input wire [303:0] job_i,
    output wire job_pop_o,

    // Pixel state: unit enables, fog, unit 0 level-0 size for the discard test.
    input wire [1:0] tex_en_i,
    input wire fog_en_i,
    input wire [10:0] disc_w_i,
    input wire [10:0] disc_h_i,

    // Pair sample requests (amount 8, not normalized).
    output wire req_valid_o,
    input wire req_ready_i,
    output wire req_unit_o,
    output wire [32:0] req_s0_o,
    output wire [32:0] req_t0_o,
    output wire [32:0] req_s1_o,
    output wire [32:0] req_t1_o,
    output wire [12:0] req_lod_o,

    // Payload pair entries: [1:0] 0, [6:2] x/2, [11:7] y/2, [15:12] mask (lanes 0/1),
    // [17:16] units, pixels 0 and 1 at [18 +: 69] and [87 +: 69] = {fog, PRIMARY, Z},
    // [294] pair, [295] y[0].
    input wire pay_ok_i,
    output wire pay_we_o,
    output wire [319:0] pay_data_o,

    // A rectangle is loaded or in flight; sel_o: registered copies of the same state for the
    // wide request/payload selects in shade (no state decode at those select nets).
    output wire busy_o,
    output wire [3:0] sel_o
);
    localparam [1:0] S_IDLE = 2'd0;
    localparam [1:0] S_UNIT1 = 2'd1;
    localparam [1:0] S_RUN = 2'd2;

    reg [1:0] state_r;
    reg g1_active_r;
    reg [1:0] count_r;

    // ---------------------------------------------------------------- loaded rectangle
    reg [5:0] x0_r;
    reg [5:0] x1_r;
    reg [5:0] y1_r;
    reg [68:0] pixel_r;
    reg discard_r;
    // Per unit: ds/dx, dt/dx, ds/dy, dt/dy and lambda.
    reg [31:0] dsx_r [0:1];
    reg [31:0] dtx_r [0:1];
    reg [31:0] dsy_r [0:1];
    reg [31:0] dty_r [0:1];
    reg [12:0] lod_r [0:1];
    // Discard bounds of lane 1 (lane 0 + d/dx): lo = -d/dx, hi = W*2^16 - d/dx.
    reg [33:0] s_lo1_r;
    reg [33:0] s_hi1_r;
    reg [33:0] t_lo1_r;
    reg [33:0] t_hi1_r;

    wire load0_w;
    assign load0_w = start_i && state_r == S_IDLE && !flush_i;
    wire load1_w;
    assign load1_w = state_r == S_UNIT1 && job_valid_i && job_type_i == 3'd7 && !flush_i;
    assign job_pop_o = load0_w || load1_w;

    // ---------------------------------------------------------------- G1: pair stepper
    // Lane 0 of the current pair per unit u and axis (s, t): a (current), r (row start).
    reg [32:0] a_s_r [0:1];
    reg [32:0] a_t_r [0:1];
    reg [32:0] r_s_r [0:1];
    reg [32:0] r_t_r [0:1];
    reg [4:0] xp_r;
    reg [5:0] y_r;
    wire row_end_w;
    assign row_end_w = xp_r == x1_r[5:1];
    wire g1_last_w;
    assign g1_last_w = row_end_w && y_r == y1_r;
    wire g1_step_w;
    assign g1_step_w = g1_active_r && count_r != 2'd2 && !flush_i;

    // Lane mask: pixel range, then the unit 0 discard test on s and t.
    wire [32:0] s0_w;
    wire [32:0] t0_w;
    assign s0_w = a_s_r[0];
    assign t0_w = a_t_r[0];
    wire in0_w;
    assign in0_w = !s0_w[32] && s0_w[31:16] < {5'b0, disc_w_i} && !t0_w[32] &&
        t0_w[31:16] < {5'b0, disc_h_i};
    wire in1_w;
    assign in1_w = $signed({s0_w[32], s0_w}) >= $signed(s_lo1_r) &&
        $signed({s0_w[32], s0_w}) < $signed(s_hi1_r) &&
        $signed({t0_w[32], t0_w}) >= $signed(t_lo1_r) &&
        $signed({t0_w[32], t0_w}) < $signed(t_hi1_r);
    wire [1:0] mask_w;
    assign mask_w = {{xp_r, 1'b1} <= x1_r && (!discard_r || in1_w),
        {xp_r, 1'b0} >= x0_r && (!discard_r || in0_w)};

    // ---------------------------------------------------------------- G2: two slots
    // Slot: {mask, x/2, y, s0 t0 of unit 0, s0 t0 of unit 1}.
    localparam SLOT = 2 + 5 + 6 + 4 * 33;
    reg [SLOT-1:0] slot0_r;
    reg [SLOT-1:0] slot1_r;
    reg wp_r;
    reg rp_r;
    reg phase_r;
    wire [SLOT-1:0] head_w;
    assign head_w = rp_r ? slot1_r : slot0_r;
    wire [1:0] head_mask_w;
    assign head_mask_w = head_w[SLOT-1 -: 2];
    wire [4:0] head_xp_w;
    assign head_xp_w = head_w[SLOT-3 -: 5];
    wire [5:0] head_y_w;
    assign head_y_w = head_w[SLOT-8 -: 6];
    // Units in issue order: the first enabled unit, then unit 1 when both are on.
    wire head_valid_w;
    assign head_valid_w = count_r != 2'd0;
    wire dual_w;
    assign dual_w = tex_en_i == 2'b11;
    wire unit_w;
    assign unit_w = phase_r || tex_en_i == 2'b10;
    wire empty_w;
    assign empty_w = head_mask_w == 2'b00;
    wire textured_w;
    assign textured_w = tex_en_i != 2'b00;
    // The payload is written once per slot from registered terms only (A3: the texture
    // ready does not reach the payload RAM write); requests follow from the same clock on.
    // Phase 0 issues the first unit, phase 1 unit 1.
    reg pay_done_r;
    wire pay_w;
    assign pay_w = head_valid_w && !empty_w && !pay_done_r && pay_ok_i && !flush_i;
    assign req_valid_o = head_valid_w && !empty_w && textured_w && (pay_done_r || pay_ok_i) &&
        !flush_i;
    wire issue_w;
    assign issue_w = textured_w ? (req_valid_o && req_ready_i) : pay_w;
    wire slot_done_w;
    assign slot_done_w = head_valid_w && !flush_i &&
        (empty_w || (issue_w && (phase_r || !dual_w)));

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            state_r <= S_IDLE;
            g1_active_r <= 1'b0;
            count_r <= 2'd0;
            wp_r <= 1'b0;
            rp_r <= 1'b0;
            phase_r <= 1'b0;
            pay_done_r <= 1'b0;
        end else if (flush_i) begin
            state_r <= S_IDLE;
            g1_active_r <= 1'b0;
            count_r <= 2'd0;
            wp_r <= 1'b0;
            rp_r <= 1'b0;
            phase_r <= 1'b0;
            pay_done_r <= 1'b0;
        end else begin
            case (state_r)
                S_IDLE: begin
                    if (load0_w) begin
                        state_r <= tex_en_i[1] ? S_UNIT1 : S_RUN;
                        g1_active_r <= !tex_en_i[1];
                    end
                end
                S_UNIT1: begin
                    if (load1_w) begin
                        state_r <= S_RUN;
                        g1_active_r <= 1'b1;
                    end
                end
                default: begin
                    if (!g1_active_r && count_r == 2'd0) state_r <= S_IDLE;
                end
            endcase
            if (g1_step_w && g1_last_w) begin
                g1_active_r <= 1'b0;
            end
            count_r <= count_r + {1'b0, g1_step_w} - {1'b0, slot_done_w};
            if (g1_step_w) wp_r <= !wp_r;
            if (slot_done_w) rp_r <= !rp_r;
            if (slot_done_w) begin
                phase_r <= 1'b0;
                pay_done_r <= 1'b0;
            end else begin
                if (issue_w && dual_w) phase_r <= 1'b1;
                if (pay_w) pay_done_r <= 1'b1;
            end
        end
    end

    // Loads, steps and slot writes.
    integer u;
    always @(posedge clk_i) begin
        if (load0_w) begin
            x0_r <= job_i[8:3];
            y1_r <= job_i[26:21];
            x1_r <= job_i[20:15];
            xp_r <= job_i[8:4];
            y_r <= job_i[14:9];
            pixel_r <= {fog_en_i ? job_i[95:83] : 13'd0, job_i[82:51], job_i[50:27]};
            discard_r <= job_i[96];
            s_lo1_r <= 34'd0 - {{2{job_i[194]}}, job_i[194:163]};
            t_lo1_r <= 34'd0 - {{2{job_i[226]}}, job_i[226:195]};
            s_hi1_r <= {7'b0, disc_w_i, 16'b0} - {{2{job_i[194]}}, job_i[194:163]};
            t_hi1_r <= {7'b0, disc_h_i, 16'b0} - {{2{job_i[226]}}, job_i[226:195]};
        end
        for (u = 0; u < 2; u = u + 1) begin
            if ((u == 0 && load0_w) || (u == 1 && load1_w)) begin
                a_s_r[u] <= job_i[129:97];
                a_t_r[u] <= job_i[162:130];
                r_s_r[u] <= job_i[129:97];
                r_t_r[u] <= job_i[162:130];
                dsx_r[u] <= job_i[194:163];
                dtx_r[u] <= job_i[226:195];
                dsy_r[u] <= job_i[258:227];
                dty_r[u] <= job_i[290:259];
                lod_r[u] <= job_i[303:291];
            end else if (g1_step_w) begin
                // Row end: r + d/dy into both; otherwise a + 2 d/dx.
                if (row_end_w) begin
                    a_s_r[u] <= r_s_r[u] + {dsy_r[u][31], dsy_r[u]};
                    a_t_r[u] <= r_t_r[u] + {dty_r[u][31], dty_r[u]};
                    r_s_r[u] <= r_s_r[u] + {dsy_r[u][31], dsy_r[u]};
                    r_t_r[u] <= r_t_r[u] + {dty_r[u][31], dty_r[u]};
                end else begin
                    a_s_r[u] <= a_s_r[u] + {dsx_r[u], 1'b0};
                    a_t_r[u] <= a_t_r[u] + {dtx_r[u], 1'b0};
                end
            end
        end
        if (g1_step_w) begin
            if (row_end_w) begin
                xp_r <= x0_r[5:1];
                y_r <= y_r + 6'd1;
            end else begin
                xp_r <= xp_r + 5'd1;
            end
            if (wp_r) begin
                slot1_r <= {mask_w, xp_r, y_r, a_t_r[1], a_s_r[1], a_t_r[0], a_s_r[0]};
            end else begin
                slot0_r <= {mask_w, xp_r, y_r, a_t_r[1], a_s_r[1], a_t_r[0], a_s_r[0]};
            end
        end
    end

    // Requests: lane 0 from the slot, lane 1 = lane 0 + d/dx (33-bit wraparound).
    wire [32:0] head_s_w;
    wire [32:0] head_t_w;
    assign head_s_w = unit_w ? head_w[98:66] : head_w[32:0];
    assign head_t_w = unit_w ? head_w[131:99] : head_w[65:33];
    wire [31:0] dsx_w;
    wire [31:0] dtx_w;
    assign dsx_w = unit_w ? dsx_r[1] : dsx_r[0];
    assign dtx_w = unit_w ? dtx_r[1] : dtx_r[0];
    assign req_unit_o = unit_w;
    assign req_s0_o = head_s_w;
    assign req_t0_o = head_t_w;
    assign req_s1_o = head_s_w + {dsx_w[31], dsx_w};
    assign req_t1_o = head_t_w + {dtx_w[31], dtx_w};
    assign req_lod_o = unit_w ? lod_r[1] : lod_r[0];

    assign pay_we_o = pay_w;
    assign pay_data_o = {24'b0, head_y_w[0], 1'b1, 138'b0, pixel_r, pixel_r, tex_en_i,
        2'b00, head_mask_w, head_y_w[5:1], head_xp_w, 2'b00};
    assign busy_o = state_r != S_IDLE;
    // Busy on the next clock: S_IDLE leaves on load0; S_RUN returns once the last slot is
    // done (the state update above).
    wire busy_next_w;
    assign busy_next_w = !flush_i && (state_r == S_IDLE ? load0_w :
        !(state_r != S_UNIT1 && !g1_active_r && count_r == 2'd0));
    (* keep = "true", syn_preserve = 1 *) reg [3:0] sel_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            sel_r <= 4'd0;
        end else begin
            sel_r <= {4{busy_next_w}};
        end
    end
    assign sel_o = sel_r;
    // The job type is decoded by the shade.
    wire [2:0] unused_w;
    assign unused_w = job_i[2:0];
endmodule
