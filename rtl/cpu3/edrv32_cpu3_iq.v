// File: edrv32_cpu3_iq.v
// Spec: cpu-v3-spec 2.2, 5.1.2, 5.4; design 2026-12-01-cpu3-microarch section 2 and
// 2026-12-02-cpu3-3wide section 6.
// Description: DP stage, the 18-entry integer queue in three banks and the 8-entry memory
// queue in two banks, with oldest-first selection for each ALU and the memory port,
// wakeup and the RR registers. Every register group has one broadcast per cycle. A
// single-cycle result is broadcast when its instruction is selected, MUL and slow Zbb two
// cycles later, and a long result when ALU1 leaves it a write slot. A load is broadcast
// from AG, before its hit is known; a failed confirm takes exactly those wakeups back.
// Clock domain: clk_sys.
module edrv32_cpu3_iq (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // DP slots from rename, fields as described there; all leave together when
    // dp_ready_o is set. dp_fire_o: they do, and at least one is valid. exp: expected
    // completion value from the ROB.
    input wire [2:0] dp_valid_i,
    input wire [95:0] dp_instr_i,
    input wire [2:0] dp_wr_i,
    input wire [23:0] dp_pd_i,
    input wire [23:0] dp_ps1_i,
    input wire [23:0] dp_ps2_i,
    input wire [23:0] dp_ps1_map_i,
    input wire [23:0] dp_ps2_map_i,
    input wire [5:0] dp_ps_v_i,
    input wire [5:0] dp_dep_i,
    input wire [5:0] dp_unit_i,
    input wire [2:0] dp_store_i,
    input wire [2:0] dp_three_i,
    input wire [2:0] dp_long_i,
    input wire [11:0] dp_class_i,
    input wire [20:0] dp_rob_i,
    input wire [2:0] dp_exp_i,
    input wire [14:0] dp_sq_i,
    input wire [14:0] dp_ftq_i,
    input wire [8:0] dp_pos_i,
    input wire [4:0] dp_ck_i,
    output wire dp_ready_o,
    output wire dp_fire_o,

    // Unissued entries of ALU0, ALU1 and ALU2, saturated at 7.
    output reg [8:0] iq_wait_o,

    // Registered mispredict of the instruction RR0 held two cycles ago, and the ROB
    // walk that cancels everything.
    input wire redir_valid_i,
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
    input wire [7:0] sd_ps_i,
    output wire sd_busy_o,

    // Destinations {ALU2, ALU1, ALU0} (register in the group) of the results in EX and
    // WB. These include the late results of ALU1, and WB writes the register file.
    output wire [2:0] ex_valid_o,
    output wire [14:0] ex_pd_o,
    output wire [2:0] wb_valid_o,
    output wire [14:0] wb_pd_o,

    // RR registers: payload as packed below, marks (bit 1: the load is in M2, bit 2: in
    // confirm).
    output reg rr0_valid_o,
    output reg [89:0] rr0_data_o,
    output reg [2:1] rr0_mark_o,
    output reg rr1_valid_o,
    output reg [71:0] rr1_data_o,
    output reg [2:1] rr1_mark_o,
    output reg rr2_valid_o,
    output reg [71:0] rr2_data_o,
    output reg [2:1] rr2_mark_o,
    output reg rrm_valid_o,
    output reg [47:0] rrm_data_o,
    output reg [2:1] rrm_mark_o,

    // Occupancy for debug_o.
    output wire [4:0] int_cnt_o,
    output wire [3:0] mem_cnt_o
);
    // Entries 0-5, 6-11 and 12-17 of the integer queue, and 0-3 and 4-7 of the memory
    // queue, are banks. Payloads, most significant field first:
    // integer {0, class, ftq, pos, ck, long, three, exp, rob, wr, pd, ps_v, ps2, ps1,
    // instr}; ALU1 and ALU2 read the part below ck ([68:0]).
    // memory {0, store, sq, exp, rob, wr, pd, ps1_v, ps1, funct3, imm}.
    localparam NI = 18;
    localparam NM = 8;
    localparam IW = 90;
    localparam LW = 72;
    localparam MW = 48;

    // Number of set bits of six.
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
    // Binary index of a one-hot vector of up to 18 entries.
    function [4:0] index18;
        input [17:0] v_i;
        integer n;
        begin
            index18 = 5'd0;
            for (n = 0; n < 18; n = n + 1)
                index18 = index18 | ({5{v_i[n]}} & n[4:0]);
        end
    endfunction

    genvar b;
    genvar k;
    genvar j;
    genvar s;
    genvar u;

    // ------------------------------------------------------------------
    // DP: choose a bank for every slot. The n-th integer slot of the group goes to the
    // n-th bank of an order kept from the previous cycle (emptiest first); one memory
    // slot goes to the emptier memory bank of the previous cycle, two to both. Room is
    // registered and counts the entries written in the previous cycle but not the ones
    // freed, so DP and rename never wait for this cycle's queue state.
    // ------------------------------------------------------------------
    wire [NI-1:0] i_valid_w;
    wire [NM-1:0] m_valid_w;
    wire [NI-1:0] i_first_w;
    wire [NM-1:0] m_first_w;
    wire [NI-1:0] i_wr_w;
    wire [NM-1:0] m_wr_w;
    reg [2:0] i_room_r;
    reg [1:0] m_room_r;
    reg m_pref_r;
    wire [8:0] i_cnt_w;
    wire [5:0] m_cnt_w;
    reg [5:0] i_order_r;
    wire [5:0] i_order_w;
    wire [2:0] int_w;
    wire [2:0] mem_w;
    // Bank of each slot: integer {bank[1:0]} per slot, memory bank per slot.
    wire [5:0] i_bank_w;
    wire [2:0] m_bank_w;
    wire int_ok_w;
    wire mem_ok_w;
    wire put_w;
    wire [2:0] i_we_w;
    wire [1:0] m_we_w;
    // Slot written into each bank.
    wire [5:0] i_slot_of_w;
    wire [3:0] m_slot_of_w;
    generate
        for (s = 0; s < 3; s = s + 1) begin : g_kind
            assign int_w[s] = dp_valid_i[s] && dp_unit_i[s*2 +: 2] != 2'd3;
            assign mem_w[s] = dp_valid_i[s] && dp_unit_i[s*2 +: 2] == 2'd3;
        end
        for (b = 0; b < 3; b = b + 1) begin : g_i_cnt
            assign i_cnt_w[b*3 +: 3] = pop6(i_valid_w[b*6 +: 6]);
        end
        for (b = 0; b < 2; b = b + 1) begin : g_m_cnt
            assign m_cnt_w[b*3 +: 3] = pop6({2'b00, m_valid_w[b*4 +: 4]});
        end
    endgenerate
    assign int_cnt_o = {2'b00, i_cnt_w[2:0]} + {2'b00, i_cnt_w[5:3]} + {2'b00, i_cnt_w[8:6]};
    assign mem_cnt_o = {1'b0, m_cnt_w[2:0]} + {1'b0, m_cnt_w[5:3]};
    // Order of the integer banks by occupancy {third, second, first}.
    function [5:0] order3;
        input [8:0] n_i;
        reg [1:0] a;
        reg [1:0] c;
        reg [1:0] d;
        reg [1:0] t;
        begin
            a = 2'd0;
            c = 2'd1;
            d = 2'd2;
            if (n_i[c*3 +: 3] < n_i[a*3 +: 3]) begin
                t = a;
                a = c;
                c = t;
            end
            if (n_i[d*3 +: 3] < n_i[c*3 +: 3]) begin
                t = c;
                c = d;
                d = t;
            end
            if (n_i[c*3 +: 3] < n_i[a*3 +: 3]) begin
                t = a;
                a = c;
                c = t;
            end
            order3 = {d, c, a};
        end
    endfunction
    assign i_order_w = order3(i_cnt_w);
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            i_order_r <= 6'b100100;
            m_pref_r <= 1'b0;
            i_room_r <= 3'b111;
            m_room_r <= 2'b11;
        end else begin
            i_order_r <= i_order_w;
            m_pref_r <= m_cnt_w[5:3] < m_cnt_w[2:0];
            i_room_r <= {!(&(i_valid_w[17:12] | i_wr_w[17:12])),
                !(&(i_valid_w[11:6] | i_wr_w[11:6])), !(&(i_valid_w[5:0] | i_wr_w[5:0]))};
            m_room_r <= {!(&(m_valid_w[7:4] | m_wr_w[7:4])),
                !(&(m_valid_w[3:0] | m_wr_w[3:0]))};
        end
    end
    generate
        for (s = 0; s < 3; s = s + 1) begin : g_steer
            wire [1:0] n_w;
            // Integer slots older than this one.
            if (s == 0) begin : g_s0
                assign n_w = 2'd0;
                assign m_bank_w[s] = m_pref_r;
            end else if (s == 1) begin : g_s1
                assign n_w = {1'b0, int_w[0]};
                assign m_bank_w[s] = m_pref_r ^ mem_w[0];
            end else begin : g_s2
                assign n_w = {1'b0, int_w[0]} + {1'b0, int_w[1]};
                assign m_bank_w[s] = m_pref_r ^ (mem_w[0] || mem_w[1]);
            end
            assign i_bank_w[s*2 +: 2] = i_order_r[n_w*2 +: 2];
        end
    endgenerate
    assign int_ok_w = &(~int_w | {i_room_r[i_bank_w[5:4]], i_room_r[i_bank_w[3:2]],
        i_room_r[i_bank_w[1:0]]});
    assign mem_ok_w = &(~mem_w | {m_room_r[m_bank_w[2]], m_room_r[m_bank_w[1]],
        m_room_r[m_bank_w[0]]});
    assign dp_ready_o = walk_i || (int_ok_w && mem_ok_w);
    assign dp_fire_o = dp_ready_o && |dp_valid_i;
    assign put_w = int_ok_w && mem_ok_w && !redir_valid_i && !walk_i;
    generate
        for (b = 0; b < 3; b = b + 1) begin : g_i_we
            wire [2:0] hit_w;
            for (s = 0; s < 3; s = s + 1) begin : g_hit
                assign hit_w[s] = int_w[s] && i_bank_w[s*2 +: 2] == b;
            end
            assign i_we_w[b] = put_w && |hit_w;
            assign i_slot_of_w[b*2 +: 2] = hit_w[0] ? 2'd0 : hit_w[1] ? 2'd1 : 2'd2;
        end
        for (b = 0; b < 2; b = b + 1) begin : g_m_we
            wire [2:0] hit_w;
            for (s = 0; s < 3; s = s + 1) begin : g_hit
                assign hit_w[s] = mem_w[s] && m_bank_w[s] == b;
            end
            assign m_we_w[b] = put_w && |hit_w;
            assign m_slot_of_w[b*2 +: 2] = hit_w[0] ? 2'd0 : hit_w[1] ? 2'd1 : 2'd2;
        end
        for (k = 0; k < NI; k = k + 1) begin : g_i_first
            localparam [5:0] BELOW = 6'h3f >> (6 - k % 6);
            assign i_first_w[k] = !i_valid_w[k] &&
                (~i_valid_w[(k/6)*6 +: 6] & BELOW) == 6'd0;
        end
        for (k = 0; k < NM; k = k + 1) begin : g_m_first
            localparam [3:0] BELOW = 4'hf >> (4 - k % 4);
            assign m_first_w[k] = !m_valid_w[k] &&
                (~m_valid_w[(k/4)*4 +: 4] & BELOW) == 4'd0;
        end
    endgenerate

    // ------------------------------------------------------------------
    // Broadcasts of the ALUs, and where their results go: RR, EX and WB. The marks move
    // with them, and a failed confirm removes a result that depends on the load.
    // ------------------------------------------------------------------
    wire [2:0] bc_valid_w;
    wire [14:0] bc_pd_w;
    wire [5:0] bc_mark_w;
    wire [2:0] s1_ok_w;
    wire [2:0] s2_ok_w;
    reg [2:0] s1_valid_r;
    reg [14:0] s1_pd_r;
    reg [5:0] s1_mark_r;
    reg [2:0] s2_valid_r;
    reg [14:0] s2_pd_r;
    reg [2:0] s2_mark_r;
    reg [2:0] s3_valid_r;
    reg [14:0] s3_pd_r;
    assign s1_ok_w = s1_valid_r & ~({3{fail_i}} & {s1_mark_r[5], s1_mark_r[3], s1_mark_r[1]});
    assign s2_ok_w = s2_valid_r & ~({3{fail_i}} & s2_mark_r);
    assign ex_valid_o = s2_valid_r;
    assign ex_pd_o = s2_pd_r;
    assign wb_valid_o = s3_valid_r;
    assign wb_pd_o = s3_pd_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            s1_valid_r <= 3'b000;
            s2_valid_r <= 3'b000;
            s3_valid_r <= 3'b000;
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
        s2_mark_r <= {s1_mark_r[4], s1_mark_r[2], s1_mark_r[0]};
        s3_pd_r <= s2_pd_r;
    end

    // ------------------------------------------------------------------
    // DP: state of the six sources. The busy bit is cleared when the value is in the
    // register file. Until then one of the last four pipeline positions of the group has
    // the register: broadcast, RR, EX and WB of an ALU, or AG, M1, M2 and confirm of a
    // load.
    // ------------------------------------------------------------------
    wire [47:0] src_ps_w;
    wire [47:0] src_real_w;
    wire [5:0] src_busy_w;
    // Per DP source, without this cycle's ALU broadcasts: wait, value can still be
    // woken (live), and marks.
    wire [5:0] pre_wait_w;
    wire [5:0] src_live_w;
    wire [17:0] pre_mark_w;
    wire clr_load_w;
    wire [5:0] clr_load_reg_w;
    // A source that depends on an older slot waits anyway, so the busy bit and the
    // wakeups are looked up with the map table value; the entry keeps the real register.
    generate
        for (s = 0; s < 3; s = s + 1) begin : g_src_reg
            assign src_ps_w[s*16 +: 16] = {dp_ps2_map_i[s*8 +: 8], dp_ps1_map_i[s*8 +: 8]};
            assign src_real_w[s*16 +: 16] = {dp_ps2_i[s*8 +: 8], dp_ps1_i[s*8 +: 8]};
        end
    endgenerate
    assign clr_load_w = init_i || cf_valid_i;
    assign clr_load_reg_w = init_i ? init_reg_i : cf_tag_i;
    edrv32_cpu3_busy u_busy (
        .clk_i(clk_i),
        .set_i({3{put_w}} & dp_valid_i & dp_wr_i),
        .set_reg_i(dp_pd_i),
        .clr_i({clr_load_w, s3_valid_r}),
        .clr_alu_reg_i(s3_pd_r),
        .clr_load_reg_i(clr_load_reg_w),
        .src_reg_i(src_ps_w),
        .src_busy_o(src_busy_w),
        .sd_reg_i(sd_ps_i),
        .sd_busy_o(sd_busy_o)
    );
    generate
        for (s = 0; s < 6; s = s + 1) begin : g_src
            wire [7:0] ps_w;
            wire [2:0] s1_w;
            wire [2:0] s2_w;
            wire [2:0] s3_w;
            wire ag_w;
            wire m1_w;
            wire m2_w;
            wire cf_w;
            assign ps_w = src_ps_w[s*8 +: 8];
            for (u = 0; u < 3; u = u + 1) begin : g_alu
                assign s1_w[u] = s1_ok_w[u] && ps_w == {u[1:0], 1'b0, s1_pd_r[u*5 +: 5]};
                assign s2_w[u] = s2_ok_w[u] && ps_w == {u[1:0], 1'b0, s2_pd_r[u*5 +: 5]};
                assign s3_w[u] = s3_valid_r[u] && ps_w == {u[1:0], 1'b0, s3_pd_r[u*5 +: 5]};
            end
            assign ag_w = ag_valid_i && ps_w == {2'b11, ag_tag_i};
            assign m1_w = m1_valid_i && ps_w == {2'b11, m1_tag_i};
            assign m2_w = m2_valid_i && ps_w == {2'b11, m2_tag_i};
            assign cf_w = cf_valid_i && ps_w == {2'b11, cf_tag_i};
            // A source that an older slot writes has no value anywhere yet.
            assign src_live_w[s] = dp_ps_v_i[s] && !dp_dep_i[s];
            assign pre_wait_w[s] = dp_ps_v_i[s] && (dp_dep_i[s] || (src_busy_w[s] &&
                !(|{s1_w, s2_w, s3_w, ag_w, m1_w, m2_w, cf_w})));
            assign pre_mark_w[s*3] = src_live_w[s] && ag_w;
            assign pre_mark_w[s*3+1] = src_live_w[s] && m1_w;
            assign pre_mark_w[s*3+2] = src_live_w[s] && (m2_w || |(s1_w & {s1_mark_r[4],
                s1_mark_r[2], s1_mark_r[0]}));
        end
    endgenerate

    // Sources of each bank: integer bank b takes both sources of its slot, memory bank b
    // the first source of its slot. new_*: index {integer banks 0-2 x 2, memory banks}.
    // The bank picks its source first and then compares it with this cycle's ALU
    // broadcasts, so the late broadcast goes through no slot select.
    wire [63:0] new_ps_w;
    wire [7:0] new_wait_w;
    wire [23:0] new_mark_w;
    generate
        for (s = 0; s < 8; s = s + 1) begin : g_new
            wire [1:0] slot_w;
            wire [2:0] src_w;
            wire [7:0] map_w;
            wire [2:0] bc_w;
            wire bc_live_w;
            if (s < 6) begin : g_int
                assign slot_w = i_slot_of_w[(s/2)*2 +: 2];
                assign src_w = {slot_w, s % 2 == 1 ? 1'b1 : 1'b0};
            end else begin : g_mem
                assign slot_w = m_slot_of_w[(s-6)*2 +: 2];
                assign src_w = {slot_w, 1'b0};
            end
            assign map_w = src_ps_w[src_w*8 +: 8];
            for (u = 0; u < 3; u = u + 1) begin : g_bc
                assign bc_w[u] = bc_valid_w[u] && map_w == {u[1:0], 1'b0, bc_pd_w[u*5 +: 5]};
            end
            assign bc_live_w = src_live_w[src_w];
            assign new_ps_w[s*8 +: 8] = src_real_w[src_w*8 +: 8];
            assign new_wait_w[s] = pre_wait_w[src_w] && !(bc_live_w && |bc_w);
            assign new_mark_w[s*3] = pre_mark_w[src_w*3];
            assign new_mark_w[s*3+1] = pre_mark_w[src_w*3+1] || (bc_live_w &&
                |(bc_w & {bc_mark_w[4], bc_mark_w[2], bc_mark_w[0]}));
            assign new_mark_w[s*3+2] = pre_mark_w[src_w*3+2] || (bc_live_w &&
                |(bc_w & {bc_mark_w[5], bc_mark_w[3], bc_mark_w[1]}));
        end
    endgenerate

    // ------------------------------------------------------------------
    // Integer queue. An instruction leaves when it has issued and no later confirm can
    // fail one of its sources.
    // ------------------------------------------------------------------
    wire [3*NI-1:0] pick_w;
    wire [NI-1:0] i_issued_w;
    wire [NI-1:0] i_kill_w;
    wire [2*NI-1:0] i_unit_w;
    wire [NI-1:0] i_long_w;
    wire [NI-1:0] i_req_w;
    wire [2*NI-1:0] i_unitn_w;
    wire [2*NI-1:0] i_slot_w;
    wire [NI-1:0] i_mark0_w;
    wire [NI-1:0] i_mark1_w;
    // Broadcast fields kept in flops: writes a register; writes it one cycle after
    // selection (ALU1 only); pd[4:0].
    wire [NI-1:0] i_bwr_w;
    wire [NI-1:0] i_bwr1_w;
    wire [NI*5-1:0] i_bpd_w;
    // Bit k*NI+j: entry j is older than entry k and uses the same ALU.
    wire [NI*NI-1:0] i_os_w;
    wire hold1_w;
    wire long_hold_w;
    wire long_set_w;
    wire rr1_three_w;
    wire rr1_long_w;
    reg long_go_r;

    // Two cycles after MUL or slow Zbb, and in the slot of a long result, ALU1 selects
    // no single-cycle instruction. Only one long instruction can be active.
    assign long_set_w = long_done_i && !rr1_three_w && !long_go_r;
    assign hold1_w = rr1_three_w || long_set_w;
    assign long_hold_w = |(pick_w[NI +: NI] & i_long_w) || rr1_long_w || long_busy_i;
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
            reg [1:0] unit_r;
            reg three_r;
            reg long_r;
            reg [1:0] slot_r;
            reg [6:0] rob_r;
            reg bwr_r;
            reg bwr1_r;
            reg [4:0] bpd_r;
            reg reqa_r;
            // Younger than the ALU0 instruction now in EX (yex_r) and than the one whose
            // mispredict arrives now (ybr_r). That instruction is the one RR0 held two
            // cycles ago (edrv32_cpu3_exec), so the compare runs on rr0_data_o.
            // An entry written now is younger than every issued instruction.
            reg yex_r;
            reg ybr_r;
            wire we_w;
            wire [1:0] sl_w;
            wire kill_w;
            wire grant_w;
            wire pick_one_w;
            wire req1_ok_w;
            wire free_w;
            wire go_w;
            wire [1:0] unit_w;
            wire three_w;
            wire long_w;
            wire wait1_w;
            wire wait2_w;
            wire [2:0] mark1_w;
            wire [2:0] mark2_w;
            wire [2:0] mark_w;
            assign we_w = i_we_w[KB] && i_first_w[k];
            assign i_wr_w[k] = we_w;
            assign sl_w = i_slot_of_w[KB*2 +: 2];
            assign unit_w = !we_w ? unit_r : dp_unit_i[sl_w*2 +: 2];
            assign three_w = !we_w ? three_r : dp_three_i[sl_w];
            assign long_w = !we_w ? long_r : dp_long_i[sl_w];
            assign mark_w = mark1_w | mark2_w;
            // An entry requests only its own ALU, so one check per entry is enough: no
            // older entry of the same ALU requests. The check starts from flops only.
            assign pick_one_w = reqa_r && !(|(i_os_w[k*NI +: NI] & i_req_w)) && !fail_i;
            for (u = 0; u < 3; u = u + 1) begin : g_pick
                assign pick_w[u*NI+k] = pick_one_w && unit_r == u;
            end
            assign grant_w = pick_one_w;
            assign req1_ok_w = !(long_w ? long_hold_w : !three_w && hold1_w);
            assign kill_w = walk_i || (redir_valid_i && ybr_r);
            assign free_w = (issued_r || grant_w) && mark_w[1:0] == 2'b00 && !fail_i;
            assign go_w = !wait1_w && !wait2_w &&
                (we_w || (valid_r && !issued_r && !grant_w && !kill_w));
            edrv32_cpu3_iq_src u_src1 (
                .clk_i(clk_i),
                .wr_i(we_w),
                .new_ps_i(new_ps_w[(KB*2)*8 +: 8]),
                .new_wait_i(new_wait_w[KB*2]),
                .new_mark_i(new_mark_w[(KB*2)*3 +: 3]),
                .bc_valid_i(bc_valid_w),
                .bc_pd_i(bc_pd_w),
                .bc_mark_i(bc_mark_w),
                .ag_valid_i(ag_valid_i),
                .ag_tag_i(ag_tag_i),
                .fail_i(fail_i),
                .wait_next_o(wait1_w),
                .mark_o(mark1_w)
            );
            edrv32_cpu3_iq_src u_src2 (
                .clk_i(clk_i),
                .wr_i(we_w),
                .new_ps_i(new_ps_w[(KB*2+1)*8 +: 8]),
                .new_wait_i(new_wait_w[KB*2+1]),
                .new_mark_i(new_mark_w[(KB*2+1)*3 +: 3]),
                .bc_valid_i(bc_valid_w),
                .bc_pd_i(bc_pd_w),
                .bc_mark_i(bc_mark_w),
                .ag_valid_i(ag_valid_i),
                .ag_tag_i(ag_tag_i),
                .fail_i(fail_i),
                .wait_next_o(wait2_w),
                .mark_o(mark2_w)
            );
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) begin
                    valid_r <= 1'b0;
                    reqa_r <= 1'b0;
                end else begin
                    valid_r <= we_w || (valid_r && !free_w && !kill_w);
                    reqa_r <= go_w && (unit_w != 2'd1 || req1_ok_w);
                end
            end
            always @(posedge clk_i) begin
                issued_r <= !we_w && (issued_r || grant_w) && !(fail_i && mark_w[2]);
                yex_r <= we_w || ((rob_r[6] ^ rr0_data_o[65]) ^
                    (rob_r[5:0] > rr0_data_o[64:59]));
                ybr_r <= we_w || yex_r;
                unit_r <= unit_w;
                three_r <= three_w;
                long_r <= long_w;
                if (we_w) begin
                    slot_r <= sl_w;
                    rob_r <= dp_rob_i[sl_w*7 +: 7];
                    bwr_r <= dp_wr_i[sl_w];
                    bwr1_r <= dp_wr_i[sl_w] && !three_w && !long_w;
                    bpd_r <= dp_pd_i[sl_w*8 +: 5];
                end
            end
            assign i_slot_w[k*2 +: 2] = slot_r;
            assign i_valid_w[k] = valid_r;
            assign i_req_w[k] = reqa_r;
            assign i_unit_w[k*2 +: 2] = unit_r;
            assign i_unitn_w[k*2 +: 2] = unit_w;
            assign i_long_w[k] = long_r;
            assign i_issued_w[k] = issued_r;
            assign i_kill_w[k] = kill_w;
            assign i_mark0_w[k] = mark_w[0];
            assign i_mark1_w[k] = mark_w[1];
            assign i_bwr_w[k] = bwr_r;
            assign i_bwr1_w[k] = bwr1_r;
            assign i_bpd_w[k*5 +: 5] = bpd_r;

            // Two bits per pair, set when either entry is written: the older one uses the
            // same ALU as the younger. An empty entry never requests. Two entries
            // written together are ordered by their slots.
            assign i_os_w[k*NI+k] = 1'b0;
            for (j = 0; j < k; j = j + 1) begin : g_older
                localparam JB = j / 6;
                reg jk_r;
                reg kj_r;
                wire other_w;
                wire older_w;
                wire same_w;
                assign other_w = i_we_w[JB] && i_first_w[j];
                // Entry j is older than entry k.
                assign older_w = we_w && (!other_w ||
                    i_slot_of_w[JB*2 +: 2] < i_slot_of_w[KB*2 +: 2]);
                assign same_w = unit_w == i_unitn_w[j*2 +: 2];
                assign i_os_w[k*NI+j] = jk_r;
                assign i_os_w[j*NI+k] = kj_r;
                always @(posedge clk_i) begin
                    if (we_w || other_w) begin
                        jk_r <= older_w && same_w;
                        kj_r <= !older_w && same_w;
                    end
                end
            end
        end
    endgenerate

    // Broadcasts, from the entry flops through the one-hot pick (the payload RAM read is
    // not on the wakeup loop). A late result of ALU1 needs no marks: every load it
    // depends on is confirmed.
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
    wire [5:0] mark_all_w;
    wire late_w;
    wire late_ok_w;
    wire [4:0] late_pd_w;
    reg three_r;
    reg three_mark_r;
    reg [4:0] three_pd_r;
    reg three_wr_r;
    reg [4:0] long_pd_r;
    reg long_wr_r;
    generate
        for (u = 0; u < 3; u = u + 1) begin : g_mark_all
            assign mark_all_w[u*2 +: 2] = {|(pick_w[u*NI +: NI] & i_mark1_w),
                |(pick_w[u*NI +: NI] & i_mark0_w)};
        end
    endgenerate
    assign rr1_three_w = rr1_valid_o && rr1_data_o[67];
    assign rr1_long_w = rr1_valid_o && rr1_data_o[68];
    assign late_w = three_r || long_go_r;
    assign late_ok_w = (three_r && three_wr_r && !(fail_i && three_mark_r)) ||
        (long_go_r && long_wr_r);
    assign late_pd_w = three_r ? three_pd_r : long_pd_r;
    assign bc_valid_w = {|(pick_w[2*NI +: NI] & i_bwr_w),
        late_ok_w || |(pick_w[NI +: NI] & i_bwr1_w), |(pick_w[0 +: NI] & i_bwr_w)};
    assign bc_pd_w = {pick_pd(pick_w[2*NI +: NI], i_bpd_w),
        late_w ? late_pd_w : pick_pd(pick_w[NI +: NI], i_bpd_w),
        pick_pd(pick_w[0 +: NI], i_bpd_w)};
    assign bc_mark_w = {mark_all_w[5:4], mark_all_w[3:2] & {2{!late_w}}, mark_all_w[1:0]};
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            three_r <= 1'b0;
        else
            three_r <= rr1_three_w && !(fail_i && rr1_mark_o[2]);
    end
    always @(posedge clk_i) begin
        three_mark_r <= rr1_mark_o[1];
        three_pd_r <= rr1_data_o[54:50];
        three_wr_r <= rr1_data_o[58];
        if (rr1_long_w) begin
            long_pd_r <= rr1_data_o[54:50];
            long_wr_r <= rr1_data_o[58];
        end
    end

    // ------------------------------------------------------------------
    // Memory queue. An unissued store blocks everything younger. It is not selected while
    // it has marks, so an issued store address is never cancelled.
    // ------------------------------------------------------------------
    wire [NM-1:0] m_block_w;
    wire [NM-1:0] m_grant_w;
    wire [NM-1:0] m_kill_w;
    wire [2*NM-1:0] m_slot_w;
    wire [NM*NM-1:0] older_w;
    wire [NM-1:0] m_mark0_w;
    wire [NM-1:0] m_mark1_w;
    generate
        for (k = 0; k < NM; k = k + 1) begin : g_mem
            localparam KB = k / 4;
            reg valid_r;
            reg issued_r;
            reg req_r;
            reg block_r;
            reg store_r;
            reg [1:0] slot_r;
            reg [6:0] rob_r;
            // As in the integer queue.
            reg yex_r;
            reg ybr_r;
            wire we_w;
            wire [1:0] sl_w;
            wire kill_w;
            wire free_w;
            wire grant_w;
            wire live_w;
            wire store_w;
            wire wait_w;
            wire mreq_w;
            wire [2:0] mark_w;
            assign we_w = m_we_w[KB] && m_first_w[k];
            assign m_wr_w[k] = we_w;
            assign sl_w = m_slot_of_w[KB*2 +: 2];
            assign store_w = we_w ? dp_store_i[sl_w] : store_r;
            assign grant_w = req_r && !(|(older_w[k*NM +: NM] & m_block_w)) && !fail_i &&
                !(store_r && mark_w[1:0] != 2'b00);
            assign kill_w = walk_i || (redir_valid_i && ybr_r);
            assign free_w = (issued_r || grant_w) && mark_w[1:0] == 2'b00 && !fail_i;
            assign live_w = we_w || (valid_r && !issued_r && !grant_w && !kill_w);
            assign mreq_w = !wait_w && live_w && !mem_hold_i &&
                (store_w || !load_hold_i);
            edrv32_cpu3_iq_src u_src (
                .clk_i(clk_i),
                .wr_i(we_w),
                .new_ps_i(new_ps_w[(6+KB)*8 +: 8]),
                .new_wait_i(new_wait_w[6+KB]),
                .new_mark_i(new_mark_w[(6+KB)*3 +: 3]),
                .bc_valid_i(bc_valid_w),
                .bc_pd_i(bc_pd_w),
                .bc_mark_i(bc_mark_w),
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
                    req_r <= mreq_w;
                    block_r <= mreq_w || (live_w && store_w);
                end
            end
            always @(posedge clk_i) begin
                issued_r <= !we_w && (issued_r || grant_w) && !(fail_i && mark_w[2]);
                yex_r <= we_w || ((rob_r[6] ^ rr0_data_o[65]) ^
                    (rob_r[5:0] > rr0_data_o[64:59]));
                ybr_r <= we_w || yex_r;
                if (we_w) begin
                    store_r <= store_w;
                    slot_r <= sl_w;
                    rob_r <= dp_rob_i[sl_w*7 +: 7];
                end
            end
            assign m_slot_w[k*2 +: 2] = slot_r;
            assign m_valid_w[k] = valid_r;
            assign m_block_w[k] = block_r;
            assign m_grant_w[k] = grant_w;
            assign m_kill_w[k] = kill_w;
            assign m_mark0_w[k] = mark_w[0];
            assign m_mark1_w[k] = mark_w[1];

            // One bit per pair: entry j is older than entry k.
            assign older_w[k*NM+k] = 1'b0;
            for (j = 0; j < k; j = j + 1) begin : g_older
                localparam JB = j / 4;
                reg older_r;
                wire other_w;
                assign other_w = m_we_w[JB] && m_first_w[j];
                assign older_w[k*NM+j] = older_r;
                assign older_w[j*NM+k] = !older_r;
                always @(posedge clk_i) begin
                    if (we_w || other_w)
                        older_r <= we_w && (!other_w ||
                            m_slot_of_w[JB*2 +: 2] < m_slot_of_w[KB*2 +: 2]);
                end
            end
        end
    endgenerate

    // ------------------------------------------------------------------
    // Payloads and RR registers. Each DP slot writes its own RAMs, so no write data needs
    // a select; the slot field of an entry tells which RAM holds its payload. Bits
    // [54:50] and 58 of an integer payload are the register in its group and wr; bits 67
    // and 68 are three and long.
    // ------------------------------------------------------------------
    wire [3*IW-1:0] int_data_w;
    wire [3*MW-1:0] mem_data_w;
    wire [3*IW-1:0] read0_w;
    wire [3*LW-1:0] read1_w;
    wire [3*LW-1:0] read2_w;
    wire [3*MW-1:0] readm_w;
    wire [14:0] i_wa_w;
    wire [14:0] m_wa_w;
    wire [2:0] i_swe_w;
    wire [2:0] m_swe_w;
    wire [14:0] ra_w;
    wire [4:0] ram_w;
    generate
        for (s = 0; s < 3; s = s + 1) begin : g_payload
            wire [31:0] in_w;
            wire [NI-1:0] i_put_w;
            wire [NM-1:0] m_put_w;
            assign in_w = dp_instr_i[s*32 +: 32];
            assign int_data_w[s*IW +: IW] = {4'b0000, dp_class_i[s*4 +: 4],
                dp_ftq_i[s*5 +: 5], dp_pos_i[s*3 +: 3], dp_ck_i, dp_long_i[s],
                dp_three_i[s], dp_exp_i[s], dp_rob_i[s*7 +: 7], dp_wr_i[s],
                dp_pd_i[s*8 +: 8], dp_ps_v_i[s*2 +: 2], dp_ps2_i[s*8 +: 8],
                dp_ps1_i[s*8 +: 8], in_w};
            assign mem_data_w[s*MW +: MW] = {1'b0, dp_store_i[s], dp_sq_i[s*5 +: 5],
                dp_exp_i[s], dp_rob_i[s*7 +: 7], dp_wr_i[s], dp_pd_i[s*8 +: 8],
                dp_ps_v_i[s*2], dp_ps1_i[s*8 +: 8], in_w[14:12], in_w[31:25],
                dp_store_i[s] ? in_w[11:7] : in_w[24:20]};
            // Entry written by this slot, if any.
            for (k = 0; k < NI; k = k + 1) begin : g_i_put
                localparam KB = k / 6;
                assign i_put_w[k] = i_first_w[k] && int_w[s] && i_bank_w[s*2 +: 2] == KB[1:0];
            end
            for (k = 0; k < NM; k = k + 1) begin : g_m_put
                localparam KB = k / 4;
                assign m_put_w[k] = m_first_w[k] && mem_w[s] && m_bank_w[s] == KB[0];
            end
            assign i_swe_w[s] = put_w && int_w[s];
            assign m_swe_w[s] = put_w && mem_w[s];
            assign i_wa_w[s*5 +: 5] = index18(i_put_w);
            assign m_wa_w[s*5 +: 5] = index18({10'd0, m_put_w});
            for (k = 0; k < IW / 6; k = k + 1) begin : g_ram0
                edrv32_ram_cpu3_word6 u_ram (
                    .clk_i(clk_i),
                    .wr_en_i(i_swe_w[s]),
                    .wr_addr_i(i_wa_w[s*5 +: 5]),
                    .wr_data_i(int_data_w[s*IW+k*6 +: 6]),
                    .rd_addr_i(ra_w[4:0]),
                    .rd_data_o(read0_w[s*IW+k*6 +: 6])
                );
            end
            for (k = 0; k < LW / 6; k = k + 1) begin : g_ram12
                edrv32_ram_cpu3_word6 u_ram1 (
                    .clk_i(clk_i),
                    .wr_en_i(i_swe_w[s]),
                    .wr_addr_i(i_wa_w[s*5 +: 5]),
                    .wr_data_i(int_data_w[s*IW+k*6 +: 6]),
                    .rd_addr_i(ra_w[9:5]),
                    .rd_data_o(read1_w[s*LW+k*6 +: 6])
                );
                edrv32_ram_cpu3_word6 u_ram2 (
                    .clk_i(clk_i),
                    .wr_en_i(i_swe_w[s]),
                    .wr_addr_i(i_wa_w[s*5 +: 5]),
                    .wr_data_i(int_data_w[s*IW+k*6 +: 6]),
                    .rd_addr_i(ra_w[14:10]),
                    .rd_data_o(read2_w[s*LW+k*6 +: 6])
                );
            end
            for (k = 0; k < MW / 6; k = k + 1) begin : g_ram_mem
                edrv32_ram_cpu3_word6 u_ram (
                    .clk_i(clk_i),
                    .wr_en_i(m_swe_w[s]),
                    .wr_addr_i(m_wa_w[s*5 +: 5]),
                    .wr_data_i(mem_data_w[s*MW+k*6 +: 6]),
                    .rd_addr_i(ram_w),
                    .rd_data_o(readm_w[s*MW+k*6 +: 6])
                );
            end
        end
        for (u = 0; u < 3; u = u + 1) begin : g_ra
            assign ra_w[u*5 +: 5] = index18(pick_w[u*NI +: NI]);
        end
    endgenerate
    assign ram_w = index18({10'd0, m_grant_w});
    // Slot of the selected entry.
    function [1:0] pick_slot;
        input [NI-1:0] pick_i;
        input [2*NI-1:0] slot_i;
        integer n;
        begin
            pick_slot = 2'd0;
            for (n = 0; n < NI; n = n + 1)
                pick_slot = pick_slot | ({2{pick_i[n]}} & slot_i[n*2 +: 2]);
        end
    endfunction
    wire [1:0] sel0_w;
    wire [1:0] sel1_w;
    wire [1:0] sel2_w;
    wire [1:0] selm_w;
    assign sel0_w = pick_slot(pick_w[0 +: NI], i_slot_w);
    assign sel1_w = pick_slot(pick_w[NI +: NI], i_slot_w);
    assign sel2_w = pick_slot(pick_w[2*NI +: NI], i_slot_w);
    assign selm_w = pick_slot({10'd0, m_grant_w}, {20'd0, m_slot_w});
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            rr0_valid_o <= 1'b0;
            rr1_valid_o <= 1'b0;
            rr2_valid_o <= 1'b0;
            rrm_valid_o <= 1'b0;
        end else begin
            rr0_valid_o <= |(pick_w[0 +: NI] & ~i_kill_w);
            rr1_valid_o <= |(pick_w[NI +: NI] & ~i_kill_w);
            rr2_valid_o <= |(pick_w[2*NI +: NI] & ~i_kill_w);
            rrm_valid_o <= |(m_grant_w & ~m_kill_w);
        end
    end
    always @(posedge clk_i) begin
        rr0_data_o <= read0_w[sel0_w*IW +: IW];
        rr1_data_o <= read1_w[sel1_w*LW +: LW];
        rr2_data_o <= read2_w[sel2_w*LW +: LW];
        rrm_data_o <= readm_w[selm_w*MW +: MW];
        rr0_mark_o <= mark_all_w[1:0];
        rr1_mark_o <= mark_all_w[3:2];
        rr2_mark_o <= mark_all_w[5:4];
        rrm_mark_o <= {|(m_grant_w & m_mark1_w), |(m_grant_w & m_mark0_w)};
    end

    // ------------------------------------------------------------------
    // ALU balance for rename. It includes what leaves DP, but not what issues, in the
    // same cycle.
    // ------------------------------------------------------------------
    generate
        for (u = 0; u < 3; u = u + 1) begin : g_wait
            wire [NI-1:0] w_w;
            wire [4:0] n_w;
            wire [1:0] put_n_w;
            for (k = 0; k < NI; k = k + 1) begin : g_w
                assign w_w[k] = i_valid_w[k] && !i_issued_w[k] && i_unit_w[k*2 +: 2] == u;
            end
            assign put_n_w = {1'b0, put_w && int_w[0] && dp_unit_i[1:0] == u} +
                {1'b0, put_w && int_w[1] && dp_unit_i[3:2] == u} +
                {1'b0, put_w && int_w[2] && dp_unit_i[5:4] == u};
            assign n_w = {2'b00, pop6(w_w[5:0])} + {2'b00, pop6(w_w[11:6])} +
                {2'b00, pop6(w_w[17:12])} + {3'b000, put_n_w};
            always @(posedge clk_i) begin
                iq_wait_o[u*3 +: 3] <= n_w > 5'd7 ? 3'd7 : n_w[2:0];
            end
        end
    endgenerate

    // Entries compare the next unit of lower-numbered entries only.
    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_w = ^i_unitn_w[2*NI-1 -: 2];
    /* verilator lint_on UNUSEDSIGNAL */
endmodule
