// File: edrv32_cpu3_iq.v
// Spec: cpu-v3-spec 2.2, 5.1.2, 5.4; design 2026-12-01-cpu3-microarch section 2.
// Description: DP stage, the 12-entry integer queue and the 10-entry memory queue, each
// in two banks, with oldest-first selection, wakeup and the RR registers. Every register
// group has one broadcast per cycle. A single-cycle result is broadcast when its
// instruction is selected, MUL and slow Zbb two cycles later, and a long result when
// ALU1 leaves it a write slot. A load is broadcast from AG, before its hit is known; a
// failed confirm takes exactly those wakeups back. Clock domain: clk_sys.
module edrv32_cpu3_iq (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // DP slots from rename. Both leave together when dp_ready_o is set; dp_fire_o: they
    // do, and at least one is valid. exp: expected completion value from the ROB.
    input wire dp_a_valid_i,
    input wire [31:0] dp_a_instr_i,
    input wire dp_a_wr_i,
    input wire [6:0] dp_a_pd_i,
    input wire [6:0] dp_a_ps1_i,
    input wire [6:0] dp_a_ps2_i,
    input wire [1:0] dp_a_ps_v_i,
    input wire [1:0] dp_a_unit_i,
    input wire dp_a_store_i,
    input wire dp_a_three_i,
    input wire dp_a_long_i,
    input wire [3:0] dp_a_class_i,
    input wire [6:0] dp_a_rob_i,
    input wire dp_a_exp_i,
    input wire [4:0] dp_a_sq_i,
    input wire [4:0] dp_a_ftq_i,
    input wire [1:0] dp_a_pos_i,
    input wire dp_b_valid_i,
    input wire [31:0] dp_b_instr_i,
    input wire dp_b_wr_i,
    input wire [6:0] dp_b_pd_i,
    input wire [6:0] dp_b_ps1_i,
    input wire [6:0] dp_b_ps2_i,
    input wire [6:0] dp_b_ps1_map_i,
    input wire [6:0] dp_b_ps2_map_i,
    input wire [1:0] dp_b_ps_v_i,
    input wire [1:0] dp_b_dep_i,
    input wire [1:0] dp_b_unit_i,
    input wire dp_b_store_i,
    input wire dp_b_three_i,
    input wire dp_b_long_i,
    input wire [3:0] dp_b_class_i,
    input wire [6:0] dp_b_rob_i,
    input wire dp_b_exp_i,
    input wire [4:0] dp_b_sq_i,
    input wire [4:0] dp_b_ftq_i,
    input wire [1:0] dp_b_pos_i,
    input wire [4:0] dp_ck_i,
    output wire dp_ready_o,
    output wire dp_fire_o,

    // Unissued ALU0 entries minus ALU1 entries, saturated.
    output reg signed [2:0] iq_diff_o,

    // Registered mispredict, and the ROB walk that cancels everything.
    input wire redir_valid_i,
    input wire [6:0] redir_rob_i,
    input wire walk_i,

    // Loads that write a register, by stage; cancelled loads are not valid. cf_valid_i:
    // the load in confirm hit. fail_i: it did not; nothing is selected in this cycle.
    input wire ag_valid_i,
    input wire [5:0] ag_tag_i,
    input wire m1_valid_i,
    input wire [5:0] m1_tag_i,
    input wire m2_valid_i,
    input wire [5:0] m2_tag_i,
    input wire cf_valid_i,
    input wire [5:0] cf_tag_i,
    input wire fail_i,

    // The next selection cycle has no memory slot, or no room for a load.
    input wire mem_hold_i,
    input wire load_hold_i,

    // Long operations of ALU1. long_busy_i: one is in EX or later. long_done_i: its
    // result waits for the write port. long_go_o: the result takes the slot of an
    // instruction selected in this cycle.
    input wire long_busy_i,
    input wire long_done_i,
    output wire long_go_o,

    // Busy bit reset of the load registers. sd_busy_o: the store data register has no
    // value yet.
    input wire init_i,
    input wire [5:0] init_reg_i,
    input wire [6:0] sd_ps_i,
    output wire sd_busy_o,

    // Destinations {ALU1, ALU0} of the results in EX and WB. These include the late
    // results of ALU1, and WB writes the register file.
    output wire [1:0] ex_valid_o,
    output wire [9:0] ex_pd_o,
    output wire [1:0] wb_valid_o,
    output wire [9:0] wb_pd_o,

    // RR registers: payload as packed below, marks (bit 1: the load is in M2, bit 2: in
    // confirm).
    output reg rr0_valid_o,
    output reg [83:0] rr0_data_o,
    output reg [2:1] rr0_mark_o,
    output reg rr1_valid_o,
    output reg [65:0] rr1_data_o,
    output reg [2:1] rr1_mark_o,
    output reg rrm_valid_o,
    output reg [47:0] rrm_data_o,
    output reg [2:1] rrm_mark_o,

    // Occupancy for debug_o.
    output wire [3:0] int_cnt_o,
    output wire [3:0] mem_cnt_o
);
    // Entries 0-5 and 6-11 of the integer queue, and 0-4 and 5-9 of the memory queue,
    // are banks 0 and 1. Payloads, most significant field first:
    // integer {0, class, ftq, pos, ck, long, three, exp, rob, wr, pd, ps_v, ps2, ps1,
    // instr}; ALU1 reads the part below ck.
    // memory {0, store, sq, exp, rob, wr, pd, ps1_v, ps1, funct3, imm}.
    localparam NI = 12;
    localparam NM = 10;
    localparam IW = 84;
    localparam LW = 66;
    localparam MW = 48;

    // Number of set bits.
    function [2:0] pop6;
        input [5:0] v_i;
        reg [1:0] x;
        reg [1:0] y;
        begin
            x = {(v_i[0] && v_i[1]) || (v_i[2] && (v_i[0] || v_i[1])), v_i[0] ^ v_i[1] ^ v_i[2]};
            y = {(v_i[3] && v_i[4]) || (v_i[5] && (v_i[3] || v_i[4])), v_i[3] ^ v_i[4] ^ v_i[5]};
            pop6[0] = x[0] ^ y[0];
            pop6[1] = x[1] ^ y[1] ^ (x[0] && y[0]);
            pop6[2] = (x[1] && y[1]) || (x[0] && y[0] && (x[1] || y[1]));
        end
    endfunction

    wire [IW-1:0] sel0_w;
    wire [LW-1:0] sel1_w;
    wire rr1_three_w;
    wire rr1_long_w;
    genvar b;
    genvar k;
    genvar j;
    genvar s;

    // ------------------------------------------------------------------
    // DP: choose a bank and an entry. One instruction goes to the emptier bank, two for
    // the same queue go to different banks.
    // ------------------------------------------------------------------
    wire [NI-1:0] i_valid_w;
    wire [NM-1:0] m_valid_w;
    wire [NI-1:0] i_first_w;
    wire [NM-1:0] m_first_w;
    wire [1:0] i_room_w;
    wire [1:0] m_room_w;
    wire [2:0] i_cnt0_w;
    wire [2:0] i_cnt1_w;
    wire [2:0] m_cnt0_w;
    wire [2:0] m_cnt1_w;
    wire i_pref_w;
    wire m_pref_w;
    wire a_int_w;
    wire b_int_w;
    wire a_mem_w;
    wire b_mem_w;
    wire int_ok_w;
    wire mem_ok_w;
    wire put_w;
    wire [1:0] i_take_a_w;
    wire [1:0] m_take_a_w;
    wire [1:0] i_we_w;
    wire [1:0] m_we_w;
    assign i_room_w = {!(&i_valid_w[11:6]), !(&i_valid_w[5:0])};
    assign m_room_w = {!(&m_valid_w[9:5]), !(&m_valid_w[4:0])};
    assign i_cnt0_w = pop6(i_valid_w[5:0]);
    assign i_cnt1_w = pop6(i_valid_w[11:6]);
    assign m_cnt0_w = pop6({1'b0, m_valid_w[4:0]});
    assign m_cnt1_w = pop6({1'b0, m_valid_w[9:5]});
    assign int_cnt_o = {1'b0, i_cnt0_w} + {1'b0, i_cnt1_w};
    assign mem_cnt_o = {1'b0, m_cnt0_w} + {1'b0, m_cnt1_w};
    assign i_pref_w = i_cnt1_w < i_cnt0_w;
    assign m_pref_w = m_cnt1_w < m_cnt0_w;
    assign a_int_w = dp_a_valid_i && !dp_a_unit_i[1];
    assign b_int_w = dp_b_valid_i && !dp_b_unit_i[1];
    assign a_mem_w = dp_a_valid_i && dp_a_unit_i[1];
    assign b_mem_w = dp_b_valid_i && dp_b_unit_i[1];
    assign int_ok_w = a_int_w && b_int_w ? &i_room_w : !(a_int_w || b_int_w) || |i_room_w;
    assign mem_ok_w = a_mem_w && b_mem_w ? &m_room_w : !(a_mem_w || b_mem_w) || |m_room_w;
    assign dp_ready_o = walk_i || (int_ok_w && mem_ok_w);
    assign dp_fire_o = dp_ready_o && (dp_a_valid_i || dp_b_valid_i);
    assign put_w = int_ok_w && mem_ok_w && !redir_valid_i && !walk_i;
    generate
        for (b = 0; b < 2; b = b + 1) begin : g_steer
            assign i_take_a_w[b] = a_int_w && i_pref_w == b;
            assign i_we_w[b] = put_w && (i_take_a_w[b] ||
                (b_int_w && (a_int_w || i_pref_w == b)));
            assign m_take_a_w[b] = a_mem_w && m_pref_w == b;
            assign m_we_w[b] = put_w && (m_take_a_w[b] ||
                (b_mem_w && (a_mem_w || m_pref_w == b)));
        end
        for (k = 0; k < NI; k = k + 1) begin : g_i_first
            localparam [5:0] BELOW = 6'h3f >> (6 - k % 6);
            assign i_first_w[k] = !i_valid_w[k] &&
                (~i_valid_w[(k/6)*6 +: 6] & BELOW) == 6'd0;
        end
        for (k = 0; k < NM; k = k + 1) begin : g_m_first
            localparam [4:0] BELOW = 5'h1f >> (5 - k % 5);
            assign m_first_w[k] = !m_valid_w[k] &&
                (~m_valid_w[(k/5)*5 +: 5] & BELOW) == 5'd0;
        end
    endgenerate

    // ------------------------------------------------------------------
    // Broadcasts of ALU0 and ALU1, and where their results go: RR, EX and WB. The marks
    // move with them, and a failed confirm removes a result that depends on the load.
    // ------------------------------------------------------------------
    wire [1:0] bc_valid_w;
    wire [9:0] bc_pd_w;
    wire [3:0] bc_mark_w;
    wire [1:0] s1_ok_w;
    wire [1:0] s2_ok_w;
    reg [1:0] s1_valid_r;
    reg [9:0] s1_pd_r;
    reg [3:0] s1_mark_r;
    reg [1:0] s2_valid_r;
    reg [9:0] s2_pd_r;
    reg [1:0] s2_mark_r;
    reg [1:0] s3_valid_r;
    reg [9:0] s3_pd_r;
    assign s1_ok_w = s1_valid_r & ~({2{fail_i}} & {s1_mark_r[3], s1_mark_r[1]});
    assign s2_ok_w = s2_valid_r & ~({2{fail_i}} & s2_mark_r);
    assign ex_valid_o = s2_valid_r;
    assign ex_pd_o = s2_pd_r;
    assign wb_valid_o = s3_valid_r;
    assign wb_pd_o = s3_pd_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            s1_valid_r <= 2'b00;
            s2_valid_r <= 2'b00;
            s3_valid_r <= 2'b00;
        end else begin
            s1_valid_r <= bc_valid_w;
            s2_valid_r <= s1_ok_w;
            s3_valid_r <= s2_ok_w;
        end
    end
    always @(posedge clk_i) begin
        s1_pd_r <= bc_pd_w;
        s1_mark_r <= bc_mark_w;
        s2_pd_r <= s1_pd_r;
        s2_mark_r <= {s1_mark_r[2], s1_mark_r[0]};
        s3_pd_r <= s2_pd_r;
    end

    // ------------------------------------------------------------------
    // DP: state of the four sources A1, A2, B1 and B2. The busy bit is cleared when the
    // value is in the register file. Until then one of the last four pipeline positions
    // of the group has the register: broadcast, RR, EX and WB of an ALU, or AG, M1, M2
    // and confirm of a load.
    // ------------------------------------------------------------------
    wire [27:0] src_ps_w;
    wire [27:0] src_real_w;
    wire [3:0] src_v_w;
    wire [3:0] src_dep_w;
    wire [3:0] src_busy_w;
    wire [27:0] dp_ps_w;
    wire [3:0] dp_wait_w;
    wire [11:0] dp_mark_w;
    wire clr2_w;
    wire [5:0] clr2_reg_w;
    // A source that depends on slot A waits anyway, so the busy bit and the wakeups are
    // looked up with the map table value; the entry keeps the real register.
    assign src_ps_w = {dp_b_ps2_map_i, dp_b_ps1_map_i, dp_a_ps2_i, dp_a_ps1_i};
    assign src_real_w = {dp_b_ps2_i, dp_b_ps1_i, dp_a_ps2_i, dp_a_ps1_i};
    assign src_v_w = {dp_b_ps_v_i, dp_a_ps_v_i};
    assign src_dep_w = {dp_b_dep_i, 2'b00};
    assign clr2_w = init_i || cf_valid_i;
    assign clr2_reg_w = init_i ? init_reg_i : cf_tag_i;
    edrv32_cpu3_busy u_busy (
        .clk_i(clk_i),
        .set_i({put_w && dp_b_valid_i && dp_b_wr_i, put_w && dp_a_valid_i && dp_a_wr_i}),
        .set0_reg_i(dp_a_pd_i),
        .set1_reg_i(dp_b_pd_i),
        .clr_i({clr2_w, s3_valid_r}),
        .clr0_reg_i(s3_pd_r[4:0]),
        .clr1_reg_i(s3_pd_r[9:5]),
        .clr2_reg_i(clr2_reg_w),
        .src_reg_i(src_ps_w),
        .src_busy_o(src_busy_w),
        .sd_reg_i(sd_ps_i),
        .sd_busy_o(sd_busy_o)
    );
    generate
        for (s = 0; s < 4; s = s + 1) begin : g_src
            wire [6:0] ps_w;
            wire [1:0] bc_w;
            wire [1:0] s1_w;
            wire [1:0] s2_w;
            wire [1:0] s3_w;
            wire ag_w;
            wire m1_w;
            wire m2_w;
            wire cf_w;
            wire live_w;
            assign ps_w = src_ps_w[s*7 +: 7];
            assign bc_w = {bc_valid_w[1] && ps_w == {2'b01, bc_pd_w[9:5]},
                bc_valid_w[0] && ps_w == {2'b00, bc_pd_w[4:0]}};
            assign s1_w = {s1_ok_w[1] && ps_w == {2'b01, s1_pd_r[9:5]},
                s1_ok_w[0] && ps_w == {2'b00, s1_pd_r[4:0]}};
            assign s2_w = {s2_ok_w[1] && ps_w == {2'b01, s2_pd_r[9:5]},
                s2_ok_w[0] && ps_w == {2'b00, s2_pd_r[4:0]}};
            assign s3_w = {s3_valid_r[1] && ps_w == {2'b01, s3_pd_r[9:5]},
                s3_valid_r[0] && ps_w == {2'b00, s3_pd_r[4:0]}};
            assign ag_w = ag_valid_i && ps_w == {1'b1, ag_tag_i};
            assign m1_w = m1_valid_i && ps_w == {1'b1, m1_tag_i};
            assign m2_w = m2_valid_i && ps_w == {1'b1, m2_tag_i};
            assign cf_w = cf_valid_i && ps_w == {1'b1, cf_tag_i};
            // A source that slot A writes has no value anywhere yet.
            assign live_w = src_v_w[s] && !src_dep_w[s];
            assign dp_ps_w[s*7 +: 7] = src_real_w[s*7 +: 7];
            assign dp_wait_w[s] = src_v_w[s] && (src_dep_w[s] || (src_busy_w[s] &&
                !(|{bc_w, s1_w, s2_w, s3_w, ag_w, m1_w, m2_w, cf_w})));
            assign dp_mark_w[s*3] = live_w && ag_w;
            assign dp_mark_w[s*3+1] = live_w && (m1_w || (bc_w[0] && bc_mark_w[0]) ||
                (bc_w[1] && bc_mark_w[2]));
            assign dp_mark_w[s*3+2] = live_w && (m2_w || (bc_w[0] && bc_mark_w[1]) ||
                (bc_w[1] && bc_mark_w[3]) || (s1_w[0] && s1_mark_r[0]) ||
                (s1_w[1] && s1_mark_r[2]));
        end
    endgenerate

    // Select the slot for the sources of integer bank 0 and 1 (two each) and of memory
    // bank 0 and 1 (one each).
    wire [41:0] new_ps_w;
    wire [5:0] new_wait_w;
    wire [17:0] new_mark_w;
    generate
        for (s = 0; s < 6; s = s + 1) begin : g_new
            localparam SA = s < 4 ? s % 2 : 0;
            localparam SB = SA + 2;
            wire from_a_w;
            assign from_a_w = s < 4 ? i_take_a_w[(s/2)%2] : m_take_a_w[s%2];
            assign new_ps_w[s*7 +: 7] = from_a_w ? dp_ps_w[SA*7 +: 7] :
                dp_ps_w[SB*7 +: 7];
            assign new_wait_w[s] = from_a_w ? dp_wait_w[SA] : dp_wait_w[SB];
            assign new_mark_w[s*3 +: 3] = from_a_w ? dp_mark_w[SA*3 +: 3] :
                dp_mark_w[SB*3 +: 3];
        end
    endgenerate

    // ------------------------------------------------------------------
    // Integer queue. An instruction leaves when it has issued and no later confirm can
    // fail one of its sources.
    // ------------------------------------------------------------------
    wire [NI-1:0] req0_w;
    wire [NI-1:0] req1_w;
    wire [NI-1:0] pick0_w;
    wire [NI-1:0] pick1_w;
    wire [NI-1:0] i_alu1_w;
    wire [NI-1:0] i_long_w;
    wire [NI-1:0] i_issued_w;
    wire [NI-1:0] i_kill_w;
    wire [NI-1:0] i_put_w;
    wire [NI-1:0] i_slot_w;
    wire [NI-1:0] i_mark0_w;
    wire [NI-1:0] i_mark1_w;
    // Broadcast fields kept in flops: write on ALU0, one-cycle write on ALU1, pd[4:0].
    wire [NI-1:0] i_bwr0_w;
    wire [NI-1:0] i_bwr1_w;
    wire [NI*5-1:0] i_bpd_w;
    wire [NI*NI-1:0] i_older_w;
    wire hold1_w;
    wire long_hold_w;
    wire long_set_w;
    reg long_go_r;

    // Two cycles after MUL or slow Zbb, and in the slot of a long result, ALU1 selects
    // no single-cycle instruction. Only one long instruction can be active.
    assign long_set_w = long_done_i && !rr1_three_w && !long_go_r;
    assign hold1_w = rr1_three_w || long_set_w;
    assign long_hold_w = |(pick1_w & i_long_w) || rr1_long_w || long_busy_i;
    assign long_go_o = long_go_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            long_go_r <= 1'b0;
        else
            long_go_r <= long_set_w;
    end

    generate
        for (k = 0; k < NI; k = k + 1) begin : g_int
            localparam KB = k / 6;
            reg valid_r;
            reg issued_r;
            reg req0_r;
            reg req1_r;
            reg alu1_r;
            reg three_r;
            reg long_r;
            reg slot_r;
            reg [6:0] rob_r;
            reg bwr0_r;
            reg bwr1_r;
            reg [4:0] bpd_r;
            wire we_w;
            wire kill_w;
            wire grant_w;
            wire free_w;
            wire go_w;
            wire alu1_w;
            wire three_w;
            wire long_w;
            wire wait1_w;
            wire wait2_w;
            wire [2:0] mark1_w;
            wire [2:0] mark2_w;
            wire [2:0] mark_w;
            assign we_w = i_we_w[KB] && i_first_w[k];
            assign alu1_w = !we_w ? alu1_r :
                i_take_a_w[KB] ? dp_a_unit_i[0] : dp_b_unit_i[0];
            assign three_w = !we_w ? three_r : i_take_a_w[KB] ? dp_a_three_i : dp_b_three_i;
            assign long_w = !we_w ? long_r : i_take_a_w[KB] ? dp_a_long_i : dp_b_long_i;
            assign mark_w = mark1_w | mark2_w;

            assign pick0_w[k] = req0_r && !(|(i_older_w[k*NI +: NI] & req0_w)) && !fail_i;
            assign pick1_w[k] = req1_r && !(|(i_older_w[k*NI +: NI] & req1_w)) && !fail_i;
            assign grant_w = pick0_w[k] || pick1_w[k];
            assign kill_w = walk_i || (redir_valid_i &&
                ((rob_r[6] ^ redir_rob_i[6]) ^ (rob_r[5:0] > redir_rob_i[5:0])));
            assign free_w = (issued_r || grant_w) && mark_w[1:0] == 2'b00 && !fail_i;
            assign go_w = !wait1_w && !wait2_w &&
                (we_w || (valid_r && !issued_r && !grant_w && !kill_w));
            edrv32_cpu3_iq_src u_src1 (
                .clk_i(clk_i),
                .wr_i(we_w),
                .new_ps_i(new_ps_w[(KB*2)*7 +: 7]),
                .new_wait_i(new_wait_w[KB*2]),
                .new_mark_i(new_mark_w[(KB*2)*3 +: 3]),
                .bc0_valid_i(bc_valid_w[0]),
                .bc0_pd_i(bc_pd_w[4:0]),
                .bc0_mark_i(bc_mark_w[1:0]),
                .bc1_valid_i(bc_valid_w[1]),
                .bc1_pd_i(bc_pd_w[9:5]),
                .bc1_mark_i(bc_mark_w[3:2]),
                .ag_valid_i(ag_valid_i),
                .ag_tag_i(ag_tag_i),
                .fail_i(fail_i),
                .wait_next_o(wait1_w),
                .mark_o(mark1_w)
            );
            edrv32_cpu3_iq_src u_src2 (
                .clk_i(clk_i),
                .wr_i(we_w),
                .new_ps_i(new_ps_w[(KB*2+1)*7 +: 7]),
                .new_wait_i(new_wait_w[KB*2+1]),
                .new_mark_i(new_mark_w[(KB*2+1)*3 +: 3]),
                .bc0_valid_i(bc_valid_w[0]),
                .bc0_pd_i(bc_pd_w[4:0]),
                .bc0_mark_i(bc_mark_w[1:0]),
                .bc1_valid_i(bc_valid_w[1]),
                .bc1_pd_i(bc_pd_w[9:5]),
                .bc1_mark_i(bc_mark_w[3:2]),
                .ag_valid_i(ag_valid_i),
                .ag_tag_i(ag_tag_i),
                .fail_i(fail_i),
                .wait_next_o(wait2_w),
                .mark_o(mark2_w)
            );
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) begin
                    valid_r <= 1'b0;
                    req0_r <= 1'b0;
                    req1_r <= 1'b0;
                end else begin
                    valid_r <= we_w || (valid_r && !free_w && !kill_w);
                    req0_r <= go_w && !alu1_w;
                    req1_r <= go_w && alu1_w && !(long_w ? long_hold_w : !three_w && hold1_w);
                end
            end
            always @(posedge clk_i) begin
                issued_r <= !we_w && (issued_r || grant_w) && !(fail_i && mark_w[2]);
                alu1_r <= alu1_w;
                three_r <= three_w;
                long_r <= long_w;
                if (we_w) begin
                    slot_r <= !i_take_a_w[KB];
                    rob_r <= i_take_a_w[KB] ? dp_a_rob_i : dp_b_rob_i;
                    bwr0_r <= i_take_a_w[KB] ? dp_a_wr_i : dp_b_wr_i;
                    bwr1_r <= (i_take_a_w[KB] ? dp_a_wr_i : dp_b_wr_i) && !three_w && !long_w;
                    bpd_r <= i_take_a_w[KB] ? dp_a_pd_i[4:0] : dp_b_pd_i[4:0];
                end
            end
            assign i_put_w[k] = we_w;
            assign i_slot_w[k] = slot_r;
            assign i_valid_w[k] = valid_r;
            assign req0_w[k] = req0_r;
            assign req1_w[k] = req1_r;
            assign i_alu1_w[k] = alu1_r;
            assign i_long_w[k] = long_r;
            assign i_issued_w[k] = issued_r;
            assign i_kill_w[k] = kill_w;
            assign i_mark0_w[k] = mark_w[0];
            assign i_mark1_w[k] = mark_w[1];
            assign i_bwr0_w[k] = bwr0_r;
            assign i_bwr1_w[k] = bwr1_r;
            assign i_bpd_w[k*5 +: 5] = bpd_r;

            // One bit per pair: entry j is older than entry k. An empty entry never
            // requests.
            assign i_older_w[k*NI+k] = 1'b0;
            for (j = 0; j < k; j = j + 1) begin : g_older
                localparam JB = j / 6;
                reg older_r;
                assign i_older_w[k*NI+j] = older_r;
                assign i_older_w[j*NI+k] = !older_r;
                always @(posedge clk_i) begin
                    if (we_w || i_put_w[j])
                        older_r <= we_w && (!i_put_w[j] || i_take_a_w[JB]);
                end
            end
        end
    endgenerate

    // Broadcast of ALU0 and ALU1, from the entry flops through the one-hot pick (the
    // payload RAM read is not on the wakeup loop). A late result of ALU1 needs no marks:
    // every load it depends on is confirmed.
    function [4:0] pick_pd;
        input [NI-1:0] pick_i;
        input [NI*5-1:0] pd_i;
        integer n;
        begin
            pick_pd = 5'd0;
            for (n = 0; n < NI; n = n + 1)
                pick_pd = pick_pd | ({5{pick_i[n]}} & pd_i[n*5 +: 5]);
        end
    endfunction
    wire [1:0] mark0_all_w;
    wire [1:0] mark1_all_w;
    wire late_w;
    wire late_ok_w;
    wire [4:0] late_pd_w;
    reg three_r;
    reg three_mark_r;
    reg [4:0] three_pd_r;
    reg three_wr_r;
    reg [4:0] long_pd_r;
    reg long_wr_r;
    assign mark0_all_w = {|(pick0_w & i_mark1_w), |(pick0_w & i_mark0_w)};
    assign mark1_all_w = {|(pick1_w & i_mark1_w), |(pick1_w & i_mark0_w)};
    assign rr1_three_w = rr1_valid_o && rr1_data_o[64];
    assign rr1_long_w = rr1_valid_o && rr1_data_o[65];
    assign late_w = three_r || long_go_r;
    assign late_ok_w = (three_r && three_wr_r && !(fail_i && three_mark_r)) ||
        (long_go_r && long_wr_r);
    assign late_pd_w = three_r ? three_pd_r : long_pd_r;
    assign bc_valid_w[0] = |(pick0_w & i_bwr0_w);
    assign bc_valid_w[1] = late_ok_w || |(pick1_w & i_bwr1_w);
    assign bc_pd_w = {late_w ? late_pd_w : pick_pd(pick1_w, i_bpd_w),
        pick_pd(pick0_w, i_bpd_w)};
    assign bc_mark_w = {mark1_all_w & {2{!late_w}}, mark0_all_w};
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            three_r <= 1'b0;
        else
            three_r <= rr1_three_w && !(fail_i && rr1_mark_o[2]);
    end
    always @(posedge clk_i) begin
        three_mark_r <= rr1_mark_o[1];
        three_pd_r <= rr1_data_o[52:48];
        three_wr_r <= rr1_data_o[55];
        if (rr1_long_w) begin
            long_pd_r <= rr1_data_o[52:48];
            long_wr_r <= rr1_data_o[55];
        end
    end

    // ------------------------------------------------------------------
    // Memory queue. An unissued store blocks everything younger. It is not selected while
    // it has marks, so an issued store address is never cancelled.
    // ------------------------------------------------------------------
    wire [NM-1:0] m_block_w;
    wire [NM-1:0] m_grant_w;
    wire [NM-1:0] m_kill_w;
    wire [NM-1:0] m_slot_w;
    wire [NM*NM-1:0] older_w;
    wire [NM-1:0] m_mark0_w;
    wire [NM-1:0] m_mark1_w;
    generate
        for (k = 0; k < NM; k = k + 1) begin : g_mem
            localparam KB = k / 5;
            reg valid_r;
            reg issued_r;
            reg req_r;
            reg block_r;
            reg store_r;
            reg slot_r;
            reg [6:0] rob_r;
            wire we_w;
            wire kill_w;
            wire free_w;
            wire grant_w;
            wire live_w;
            wire store_w;
            wire wait_w;
            wire req_w;
            wire [2:0] mark_w;
            assign we_w = m_we_w[KB] && m_first_w[k];
            assign store_w = we_w ? (m_take_a_w[KB] ? dp_a_store_i : dp_b_store_i) : store_r;
            assign grant_w = req_r && !(|(older_w[k*NM +: NM] & m_block_w)) && !fail_i &&
                !(store_r && mark_w[1:0] != 2'b00);
            assign kill_w = walk_i || (redir_valid_i &&
                ((rob_r[6] ^ redir_rob_i[6]) ^ (rob_r[5:0] > redir_rob_i[5:0])));
            assign free_w = (issued_r || grant_w) && mark_w[1:0] == 2'b00 && !fail_i;
            assign live_w = we_w || (valid_r && !issued_r && !grant_w && !kill_w);
            assign req_w = !wait_w && live_w && !mem_hold_i &&
                (store_w || !load_hold_i);
            edrv32_cpu3_iq_src u_src (
                .clk_i(clk_i),
                .wr_i(we_w),
                .new_ps_i(new_ps_w[(4+KB)*7 +: 7]),
                .new_wait_i(new_wait_w[4+KB]),
                .new_mark_i(new_mark_w[(4+KB)*3 +: 3]),
                .bc0_valid_i(bc_valid_w[0]),
                .bc0_pd_i(bc_pd_w[4:0]),
                .bc0_mark_i(bc_mark_w[1:0]),
                .bc1_valid_i(bc_valid_w[1]),
                .bc1_pd_i(bc_pd_w[9:5]),
                .bc1_mark_i(bc_mark_w[3:2]),
                .ag_valid_i(ag_valid_i),
                .ag_tag_i(ag_tag_i),
                .fail_i(fail_i),
                .wait_next_o(wait_w),
                .mark_o(mark_w)
            );
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) begin
                    valid_r <= 1'b0;
                    req_r <= 1'b0;
                    block_r <= 1'b0;
                end else begin
                    valid_r <= we_w || (valid_r && !free_w && !kill_w);
                    req_r <= req_w;
                    block_r <= req_w || (live_w && store_w);
                end
            end
            always @(posedge clk_i) begin
                issued_r <= !we_w && (issued_r || grant_w) && !(fail_i && mark_w[2]);
                if (we_w) begin
                    store_r <= store_w;
                    slot_r <= !m_take_a_w[KB];
                    rob_r <= m_take_a_w[KB] ? dp_a_rob_i : dp_b_rob_i;
                end
            end
            assign m_slot_w[k] = slot_r;
            assign m_valid_w[k] = valid_r;
            assign m_block_w[k] = block_r;
            assign m_grant_w[k] = grant_w;
            assign m_kill_w[k] = kill_w;
            assign m_mark0_w[k] = mark_w[0];
            assign m_mark1_w[k] = mark_w[1];

            // One bit per pair: entry j is older than entry k.
            assign older_w[k*NM+k] = 1'b0;
            for (j = 0; j < k; j = j + 1) begin : g_older
                localparam JB = j / 5;
                reg older_r;
                wire other_w;
                assign other_w = m_we_w[JB] && m_first_w[j];
                assign older_w[k*NM+j] = older_r;
                assign older_w[j*NM+k] = !older_r;
                always @(posedge clk_i) begin
                    if (we_w || other_w)
                        older_r <= we_w && (!other_w || m_take_a_w[JB]);
                end
            end
        end
    endgenerate

    // ------------------------------------------------------------------
    // Payloads and RR registers. Bits 52:48 and 55 of an integer payload are the
    // register in its group and wr; bits 64 and 65 are three and long.
    // ------------------------------------------------------------------
    wire [IW-1:0] a_int_data_w;
    wire [IW-1:0] b_int_data_w;
    wire [MW-1:0] a_mem_data_w;
    wire [MW-1:0] b_mem_data_w;
    wire [2*IW-1:0] i_read0_w;
    wire [2*LW-1:0] i_read1_w;
    wire [2*MW-1:0] m_read_w;
    assign a_int_data_w = {2'b00, dp_a_class_i, dp_a_ftq_i, dp_a_pos_i, dp_ck_i, dp_a_long_i,
        dp_a_three_i, dp_a_exp_i, dp_a_rob_i, dp_a_wr_i, dp_a_pd_i, dp_a_ps_v_i, dp_a_ps2_i,
        dp_a_ps1_i, dp_a_instr_i};
    assign b_int_data_w = {2'b00, dp_b_class_i, dp_b_ftq_i, dp_b_pos_i, dp_ck_i, dp_b_long_i,
        dp_b_three_i, dp_b_exp_i, dp_b_rob_i, dp_b_wr_i, dp_b_pd_i, dp_b_ps_v_i, dp_b_ps2_i,
        dp_b_ps1_i, dp_b_instr_i};
    assign a_mem_data_w = {3'b000, dp_a_store_i, dp_a_sq_i, dp_a_exp_i, dp_a_rob_i, dp_a_wr_i,
        dp_a_pd_i, dp_a_ps_v_i[0], dp_a_ps1_i, dp_a_instr_i[14:12], dp_a_instr_i[31:25],
        dp_a_store_i ? dp_a_instr_i[11:7] : dp_a_instr_i[24:20]};
    assign b_mem_data_w = {3'b000, dp_b_store_i, dp_b_sq_i, dp_b_exp_i, dp_b_rob_i, dp_b_wr_i,
        dp_b_pd_i, dp_b_ps_v_i[0], dp_b_ps1_i, dp_b_instr_i[14:12], dp_b_instr_i[31:25],
        dp_b_store_i ? dp_b_instr_i[11:7] : dp_b_instr_i[24:20]};
    // Slot A and slot B write separate RAMs, so no write data needs a select. The slot
    // bit of an entry tells which RAM holds its payload.
    wire [4:0] i_wa_a_w;
    wire [4:0] i_wa_b_w;
    wire [4:0] m_wa_a_w;
    wire [4:0] m_wa_b_w;
    wire [4:0] ra0_w;
    wire [4:0] ra1_w;
    wire [4:0] ram_w;
    wire [NI-1:0] i_put_a_w;
    wire [NI-1:0] i_put_b_w;
    wire [NM-1:0] m_put_a_w;
    wire [NM-1:0] m_put_b_w;
    wire i_we_a_w;
    wire i_we_b_w;
    wire m_we_a_w;
    wire m_we_b_w;
    assign i_we_a_w = put_w && a_int_w;
    assign i_we_b_w = put_w && b_int_w;
    assign m_we_a_w = put_w && a_mem_w;
    assign m_we_b_w = put_w && b_mem_w;
    assign i_put_a_w = i_first_w & {{6{i_take_a_w[1]}}, {6{i_take_a_w[0]}}};
    assign i_put_b_w = i_first_w & {{6{i_pref_w ^ a_int_w}}, {6{!i_pref_w ^ a_int_w}}};
    assign m_put_a_w = m_first_w & {{5{m_take_a_w[1]}}, {5{m_take_a_w[0]}}};
    assign m_put_b_w = m_first_w & {{5{m_pref_w ^ a_mem_w}}, {5{!m_pref_w ^ a_mem_w}}};
    assign i_wa_a_w = {1'b0, |i_put_a_w[11:8], |i_put_a_w[7:4],
        |{i_put_a_w[11:10], i_put_a_w[7:6], i_put_a_w[3:2]},
        |{i_put_a_w[11], i_put_a_w[9], i_put_a_w[7], i_put_a_w[5], i_put_a_w[3],
        i_put_a_w[1]}};
    assign i_wa_b_w = {1'b0, |i_put_b_w[11:8], |i_put_b_w[7:4],
        |{i_put_b_w[11:10], i_put_b_w[7:6], i_put_b_w[3:2]},
        |{i_put_b_w[11], i_put_b_w[9], i_put_b_w[7], i_put_b_w[5], i_put_b_w[3],
        i_put_b_w[1]}};
    assign m_wa_a_w = {1'b0, |m_put_a_w[9:8], |m_put_a_w[7:4],
        |{m_put_a_w[7:6], m_put_a_w[3:2]},
        |{m_put_a_w[9], m_put_a_w[7], m_put_a_w[5], m_put_a_w[3], m_put_a_w[1]}};
    assign m_wa_b_w = {1'b0, |m_put_b_w[9:8], |m_put_b_w[7:4],
        |{m_put_b_w[7:6], m_put_b_w[3:2]},
        |{m_put_b_w[9], m_put_b_w[7], m_put_b_w[5], m_put_b_w[3], m_put_b_w[1]}};
    assign ra0_w = {1'b0, |pick0_w[11:8], |pick0_w[7:4],
        |{pick0_w[11:10], pick0_w[7:6], pick0_w[3:2]},
        |{pick0_w[11], pick0_w[9], pick0_w[7], pick0_w[5], pick0_w[3], pick0_w[1]}};
    assign ra1_w = {1'b0, |pick1_w[11:8], |pick1_w[7:4],
        |{pick1_w[11:10], pick1_w[7:6], pick1_w[3:2]},
        |{pick1_w[11], pick1_w[9], pick1_w[7], pick1_w[5], pick1_w[3], pick1_w[1]}};
    assign ram_w = {1'b0, |m_grant_w[9:8], |m_grant_w[7:4],
        |{m_grant_w[7:6], m_grant_w[3:2]},
        |{m_grant_w[9], m_grant_w[7], m_grant_w[5], m_grant_w[3], m_grant_w[1]}};
    generate
        for (k = 0; k < IW / 6; k = k + 1) begin : g_ram0
            edrv32_ram_cpu3_word6 u_a (
                .clk_i(clk_i),
                .wr_en_i(i_we_a_w),
                .wr_addr_i(i_wa_a_w),
                .wr_data_i(a_int_data_w[k*6 +: 6]),
                .rd_addr_i(ra0_w),
                .rd_data_o(i_read0_w[k*6 +: 6])
            );
            edrv32_ram_cpu3_word6 u_b (
                .clk_i(clk_i),
                .wr_en_i(i_we_b_w),
                .wr_addr_i(i_wa_b_w),
                .wr_data_i(b_int_data_w[k*6 +: 6]),
                .rd_addr_i(ra0_w),
                .rd_data_o(i_read0_w[IW+k*6 +: 6])
            );
        end
        for (k = 0; k < LW / 6; k = k + 1) begin : g_ram1
            edrv32_ram_cpu3_word6 u_a (
                .clk_i(clk_i),
                .wr_en_i(i_we_a_w),
                .wr_addr_i(i_wa_a_w),
                .wr_data_i(a_int_data_w[k*6 +: 6]),
                .rd_addr_i(ra1_w),
                .rd_data_o(i_read1_w[k*6 +: 6])
            );
            edrv32_ram_cpu3_word6 u_b (
                .clk_i(clk_i),
                .wr_en_i(i_we_b_w),
                .wr_addr_i(i_wa_b_w),
                .wr_data_i(b_int_data_w[k*6 +: 6]),
                .rd_addr_i(ra1_w),
                .rd_data_o(i_read1_w[LW+k*6 +: 6])
            );
        end
        for (k = 0; k < MW / 6; k = k + 1) begin : g_ram_mem
            edrv32_ram_cpu3_word6 u_a (
                .clk_i(clk_i),
                .wr_en_i(m_we_a_w),
                .wr_addr_i(m_wa_a_w),
                .wr_data_i(a_mem_data_w[k*6 +: 6]),
                .rd_addr_i(ram_w),
                .rd_data_o(m_read_w[k*6 +: 6])
            );
            edrv32_ram_cpu3_word6 u_b (
                .clk_i(clk_i),
                .wr_en_i(m_we_b_w),
                .wr_addr_i(m_wa_b_w),
                .wr_data_i(b_mem_data_w[k*6 +: 6]),
                .rd_addr_i(ram_w),
                .rd_data_o(m_read_w[MW+k*6 +: 6])
            );
        end
    endgenerate
    assign sel0_w = |(pick0_w & i_slot_w) ? i_read0_w[IW +: IW] : i_read0_w[0 +: IW];
    assign sel1_w = |(pick1_w & i_slot_w) ? i_read1_w[LW +: LW] : i_read1_w[0 +: LW];
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            rr0_valid_o <= 1'b0;
            rr1_valid_o <= 1'b0;
            rrm_valid_o <= 1'b0;
        end else begin
            rr0_valid_o <= |(pick0_w & ~i_kill_w);
            rr1_valid_o <= |(pick1_w & ~i_kill_w);
            rrm_valid_o <= |(m_grant_w & ~m_kill_w);
        end
    end
    always @(posedge clk_i) begin
        rr0_data_o <= sel0_w;
        rr1_data_o <= sel1_w;
        rrm_data_o <= |(m_grant_w & m_slot_w) ? m_read_w[MW +: MW] : m_read_w[0 +: MW];
        rr0_mark_o <= mark0_all_w;
        rr1_mark_o <= mark1_all_w;
        rrm_mark_o <= {|(m_grant_w & m_mark1_w), |(m_grant_w & m_mark0_w)};
    end

    // ------------------------------------------------------------------
    // ALU balance for rename. It includes what leaves DP, but not what issues, in the
    // same cycle.
    // ------------------------------------------------------------------
    wire [NI-1:0] wait0_w;
    wire [NI-1:0] wait1_w;
    wire signed [4:0] diff_w;
    assign wait0_w = i_valid_w & ~i_issued_w & ~i_alu1_w;
    assign wait1_w = i_valid_w & ~i_issued_w & i_alu1_w;
    assign diff_w = {2'b00, pop6(wait0_w[5:0])} + {2'b00, pop6(wait0_w[11:6])} -
        {2'b00, pop6(wait1_w[5:0])} - {2'b00, pop6(wait1_w[11:6])} +
        {4'b0, put_w && a_int_w && !dp_a_unit_i[0]} +
        {4'b0, put_w && b_int_w && !dp_b_unit_i[0]} -
        {4'b0, put_w && a_int_w && dp_a_unit_i[0]} -
        {4'b0, put_w && b_int_w && dp_b_unit_i[0]};
    always @(posedge clk_i) begin
        iq_diff_o <= diff_w > 5'sd3 ? 3'sd3 : diff_w < -5'sd3 ? -3'sd3 : diff_w[2:0];
    end

    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_w = ^{i_put_w[NI-1], i_put_a_w[0], i_put_b_w[0],
        m_put_a_w[0], m_put_b_w[0]};
    /* verilator lint_on UNUSEDSIGNAL */
endmodule
