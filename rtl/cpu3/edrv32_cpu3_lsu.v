// File: edrv32_cpu3_lsu.v
// Spec: cpu-v3-spec 2.2, 5.1, 5.4.2, 5.4.3, 5.5; design 2026-12-01-cpu3-microarch
// section 7.
// Description: Memory pipeline RR, AG, M1, M2 and confirm; the 16-entry store queue with
// in-order data reads, completion and drain into the D$; the 16-entry table of loads that
// wait and run again. Loads wake their users at AG; a load that cannot finish in confirm
// takes those wakeups back. Clock domain: clk_sys.
module edrv32_cpu3_lsu (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // DP: store queue entries of the stores that leave DP, fields of slot k at k. ps2
    // holds the data source. A group has at most two memory instructions.
    input wire dp_fire_i,
    input wire [2:0] dp_valid_i,
    input wire [2:0] dp_store_i,
    input wire [14:0] dp_sq_i,
    input wire [20:0] dp_rob_i,
    input wire [2:0] dp_exp_i,
    input wire [23:0] dp_ps2_i,
    input wire [2:0] dp_ps2_v_i,

    // Memory issue (edrv32_cpu3_iq RR registers) and the hold requests for it.
    input wire rrm_valid_i,
    input wire [47:0] rrm_data_i,
    input wire [2:1] rrm_mark_i,
    output wire mem_hold_o,
    output reg load_hold_o,
    output wire [7:0] sd_ps_o,
    input wire sd_busy_i,

    // Load stages for wakeup; cf_valid_o: the load in confirm finished; fail_o: it waits.
    output wire ag_valid_o,
    output wire [5:0] ag_tag_o,
    output wire m1_valid_o,
    output wire [5:0] m1_tag_o,
    output wire m2_valid_o,
    output wire [5:0] m2_tag_o,
    output wire cf_valid_o,
    output wire [5:0] cf_tag_o,
    output wire fail_o,

    // Register file ports 4 (address) and 5 (store data), and the bypass sources.
    output wire [15:0] prf_reg_o,
    input wire [63:0] prf_data_i,
    input wire [2:0] ex_valid_i,
    input wire [14:0] ex_pd_i,
    input wire [2:0] wb_valid_i,
    input wire [14:0] wb_pd_i,
    input wire [95:0] ex_res_i,
    input wire [95:0] wb_data_i,

    // Load results: M2 for the bypass, confirm for the bypass and the register file.
    output wire lm2_valid_o,
    output wire [5:0] lm2_tag_o,
    output wire [31:0] lm2_data_o,
    output wire lwb_valid_o,
    output wire [5:0] lwb_tag_o,
    output wire [31:0] lwb_data_o,
    output wire wrl_en_o,

    // Cancel: registered mispredict and the ROB walk.
    input wire redir_valid_i,
    input wire [6:0] redir_rob_i,
    input wire walk_i,

    // ROB: completions of loads and stores, faults, head and committed stores.
    output wire done2_valid_o,
    output wire [5:0] done2_rob_o,
    output wire done2_exp_o,
    output wire done3_valid_o,
    output wire [5:0] done3_rob_o,
    output wire done3_exp_o,
    output wire flt_valid_o,
    output wire [6:0] flt_rob_o,
    output wire [3:0] flt_cause_o,
    output wire [31:0] flt_addr_o,
    input wire [6:0] rob_head_i,
    input wire [4:0] sq_commit_i,

    // Rename: store queue pointers. CSR: no store is left.
    input wire [4:0] sq_tail_i,
    output reg [4:0] sq_head_o,
    output wire sq_empty_o,

    // D$ (edrv32_cpu3_dcache).
    output wire [13:3] lk_addr_o,
    input wire steal_i,
    input wire [127:0] lk_data_i,
    input wire [39:0] lk_tag_i,
    input wire lk_lru_i,
    input wire tag_we_i,
    input wire tw_foreign_i,
    output wire lru_en_o,
    output wire [8:0] lru_set_o,
    output wire lru_way_o,
    output wire alloc_o,
    output wire [31:5] alloc_line_o,
    output wire alloc_way_o,
    output wire alloc_dirty_o,
    output wire [17:0] alloc_vtag_o,
    input wire alloc_ok_i,
    input wire wb_free_i,
    input wire [1:0] mr_valid_i,
    input wire [53:0] mr_line_i,
    input wire [1:0] mr_way_i,
    input wire err_valid_i,
    input wire [31:5] err_line_i,
    output wire [8:0] dr_rd_set_o,
    input wire [39:0] dr_tag_i,
    output wire dr_wr_o,
    output wire dr_way_o,
    output wire [10:0] dr_idx_o,
    output wire [63:0] dr_data_o,
    output wire [7:0] dr_mask_o,
    output wire dr_dirty_o,
    output wire [17:0] dr_tag_o,
    output reg dev_req_o,
    output reg dev_store_o,
    output reg [31:0] dev_addr_o,
    output reg [1:0] dev_size_o,
    output reg [31:0] dev_wdata_o,
    input wire dev_done_i,
    input wire dev_err_i,
    input wire [63:0] dev_rdata_i,
    input wire maint_i,
    input wire drain_block_i,
    output wire sq_drained_o,
    output reg st_err_o,
    output reg [31:0] st_err_addr_o
);
    // Load table wait reasons.
    localparam R_NOW = 3'd0;
    localparam R_MR0 = 3'd1;
    localparam R_MR1 = 3'd2;
    localparam R_RES = 3'd3;
    localparam R_ST = 3'd4;
    localparam R_DEV = 3'd5;
    localparam R_DEVW = 3'd6;
    // Confirm outcome.
    localparam C_OK = 2'd0;
    localparam C_WAIT = 2'd1;
    localparam C_MISS = 2'd2;
    localparam C_FAULT = 2'd3;

    // ------------------------------------------------------------------
    // Helpers.
    // ------------------------------------------------------------------
    // Index of the highest and the lowest set bit of 16.
    /* verilator lint_off UNUSEDSIGNAL */
    function [3:0] hi16;
        input [15:0] v_i;
        reg [1:0] h;
        reg [3:0] n;
        begin
            h = |v_i[15:12] ? 2'd3 : |v_i[11:8] ? 2'd2 : |v_i[7:4] ? 2'd1 : 2'd0;
            case (h)
                2'd3: n = v_i[15:12];
                2'd2: n = v_i[11:8];
                2'd1: n = v_i[7:4];
                default: n = v_i[3:0];
            endcase
            hi16 = {h, n[3] ? 2'd3 : n[2] ? 2'd2 : n[1] ? 2'd1 : 2'd0};
        end
    endfunction
    function [3:0] lo16;
        input [15:0] v_i;
        reg [1:0] h;
        reg [3:0] n;
        begin
            h = |v_i[3:0] ? 2'd0 : |v_i[7:4] ? 2'd1 : |v_i[11:8] ? 2'd2 : 2'd3;
            case (h)
                2'd0: n = v_i[3:0];
                2'd1: n = v_i[7:4];
                2'd2: n = v_i[11:8];
                default: n = v_i[15:12];
            endcase
            lo16 = {h, n[0] ? 2'd0 : n[1] ? 2'd1 : n[2] ? 2'd2 : 2'd3};
        end
    endfunction
    /* verilator lint_on UNUSEDSIGNAL */
    /* verilator lint_off UNUSEDSIGNAL */
    function [31:0] load_align;
        input [63:0] line_i;
        input [2:0] off_i;
        input [2:0] f3_i;
        reg [31:0] word;
        reg [31:0] shifted;
        begin
            word = off_i[2] ? line_i[63:32] : line_i[31:0];
            shifted = word >> {off_i[1:0], 3'b0};
            case (f3_i)
                3'd0: load_align = {{24{shifted[7]}}, shifted[7:0]};
                3'd1: load_align = {{16{shifted[15]}}, shifted[15:0]};
                3'd4: load_align = {24'b0, shifted[7:0]};
                3'd5: load_align = {16'b0, shifted[15:0]};
                default: load_align = word;
            endcase
        end
    endfunction
    /* verilator lint_on UNUSEDSIGNAL */
    // Field i of 16 packed fields, as an AND-OR select.
    function [6:0] pick7;
        input [111:0] v_i;
        input [3:0] i_i;
        integer j;
        begin
            pick7 = 7'b0;
            for (j = 0; j < 16; j = j + 1)
                pick7 = pick7 | (v_i[j*7 +: 7] & {7{i_i == j[3:0]}});
        end
    endfunction
    function [3:0] pick4;
        input [63:0] v_i;
        input [3:0] i_i;
        integer j;
        begin
            pick4 = 4'b0;
            for (j = 0; j < 16; j = j + 1)
                pick4 = pick4 | (v_i[j*4 +: 4] & {4{i_i == j[3:0]}});
        end
    endfunction
    function [2:0] pop4;
        input [3:0] v_i;
        begin
            pop4 = {2'b0, v_i[0]} + {2'b0, v_i[1]} + {2'b0, v_i[2]} + {2'b0, v_i[3]};
        end
    endfunction
    function [3:0] byte_mask;
        input [1:0] size_i;
        input [1:0] off_i;
        begin
            byte_mask = (size_i == 2'd0 ? 4'b0001 : size_i == 2'd1 ? 4'b0011 : 4'b1111) <<
                off_i;
        end
    endfunction

    wire fail_w;
    // Older than the registered mispredict: not cancelled.
    function younger;
        input [6:0] rob_i;
        input [6:0] redir_i;
        begin
            younger = (rob_i[6] ^ redir_i[6]) ^ (rob_i[5:0] > redir_i[5:0]);
        end
    endfunction

    // ------------------------------------------------------------------
    // Store queue state, one generate block per entry.
    // ------------------------------------------------------------------
    reg [4:0] sd_ptr_r;
    reg sd_wr_r;
    reg [3:0] sd_wr_idx_r;
    reg [4:0] dn_ptr_r;
    reg [4:0] dr_ptr_r;
    wire [15:0] sq_alloc_w;
    wire [15:0] sq_wrap_w;
    wire [15:0] sq_addr_ok_w;
    wire [15:0] sq_data_ok_w;
    wire [15:0] sq_dev_w;
    wire [15:0] sq_dev_done_w;
    wire dp_put_w;
    // The older and the younger store of the DP group (spec 5.3.4: at most two).
    wire [2:0] dp_st_w;
    wire sa_valid_w;
    wire [4:0] sa_sq_w;
    wire [6:0] sa_rob_w;
    wire sa_exp_w;
    wire [7:0] sa_ps2_w;
    wire sa_ps2_v_w;
    wire sb_valid_w;
    wire [4:0] sb_sq_w;
    wire [6:0] sb_rob_w;
    wire sb_exp_w;
    wire [7:0] sb_ps2_w;
    wire sb_ps2_v_w;
    wire [1:0] st_a_w;
    wire [1:0] st_b_w;
    assign dp_st_w = dp_valid_i & dp_store_i;
    assign st_a_w = dp_st_w[0] ? 2'd0 : dp_st_w[1] ? 2'd1 : 2'd2;
    assign st_b_w = dp_st_w[0] && dp_st_w[1] ? 2'd1 : 2'd2;
    assign sa_valid_w = |dp_st_w;
    assign sa_sq_w = dp_sq_i[st_a_w*5 +: 5];
    assign sa_rob_w = dp_rob_i[st_a_w*7 +: 7];
    assign sa_exp_w = dp_exp_i[st_a_w];
    assign sa_ps2_w = dp_ps2_i[st_a_w*8 +: 8];
    assign sa_ps2_v_w = dp_ps2_v_i[st_a_w];
    assign sb_valid_w = (dp_st_w[0] && (dp_st_w[1] || dp_st_w[2])) ||
        (dp_st_w[1] && dp_st_w[2]);
    assign sb_sq_w = dp_sq_i[st_b_w*5 +: 5];
    assign sb_rob_w = dp_rob_i[st_b_w*7 +: 7];
    assign sb_exp_w = dp_exp_i[st_b_w];
    assign sb_ps2_w = dp_ps2_i[st_b_w*8 +: 8];
    assign sb_ps2_v_w = dp_ps2_v_i[st_b_w];
    wire [4:0] sd_dist_w;
    wire [4:0] dn_dist_w;
    wire [4:0] tail_dist_w;
    wire [31:0] st_addr_w;
    wire [31:0] d0_addr_w;
    wire [16*4-1:0] sq_mask_w;
    wire [15:0] sq_match_w;
    // Events written into the entries.
    wire ag_st_w;
    wire [3:0] ag_sq_idx_w;
    wire [31:0] ag_addr_w;
    wire [3:0] ag_mask_w;
    wire m1_st_ok_w;
    wire m1_st_dev_w;
    wire [3:0] m1_sq_idx_w;
    wire sd_go_w;
    wire dev_st_done_w;
    wire pop_w;
    wire [4:0] commit_dist_w;
    wire [15:0] ld_mask_cam_w;
    wire [3:0] m1_ldmask_w;
    reg [31:0] m1_addr_r;
    genvar k;
    generate
        for (k = 0; k < 16; k = k + 1) begin : g_sq
            reg alloc_r;
            reg wrap_r;
            reg addr_v_r;
            reg addr_ok_r;
            reg data_ok_r;
            reg dev_r;
            reg dev_done_r;
            reg [13:2] addr_r;
            reg [3:0] mask_r;
            wire a_w;
            wire b_w;
            wire [4:0] dist_w;
            wire kill_w;
            assign a_w = dp_put_w && sa_valid_w && sa_sq_w[3:0] == k;
            assign b_w = dp_put_w && sb_valid_w && sb_sq_w[3:0] == k;
            assign dist_w = {wrap_r, k[3:0]} - sq_head_o;
            // Rename moves its tail back on a cancel; entries behind it are gone.
            assign kill_w = dist_w >= tail_dist_w;
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) begin
                    alloc_r <= 1'b0;
                end else begin
                    alloc_r <= a_w || b_w || (alloc_r && !kill_w &&
                        !(pop_w && sq_head_o[3:0] == k));
                end
            end
            always @(posedge clk_i) begin
                if (a_w || b_w)
                    wrap_r <= a_w ? sa_sq_w[4] : sb_sq_w[4];
                addr_v_r <= !(a_w || b_w) && (addr_v_r || (ag_st_w && ag_sq_idx_w == k));
                addr_ok_r <= !(a_w || b_w) && (addr_ok_r || (m1_st_ok_w && m1_sq_idx_w == k));
                data_ok_r <= !(a_w || b_w) && (data_ok_r || (sd_wr_r && sd_wr_idx_r == k));
                dev_done_r <= !(a_w || b_w) && (dev_done_r ||
                    (dev_st_done_w && dn_ptr_r[3:0] == k));
                if (ag_st_w && ag_sq_idx_w == k) begin
                    addr_r <= ag_addr_w[13:2];
                    mask_r <= ag_mask_w;
                end
                if (m1_st_ok_w && m1_sq_idx_w == k)
                    dev_r <= m1_st_dev_w;
            end
            assign sq_alloc_w[k] = alloc_r;
            assign sq_wrap_w[k] = wrap_r;
            assign sq_addr_ok_w[k] = addr_ok_r;
            assign sq_data_ok_w[k] = data_ok_r;
            assign sq_dev_w[k] = dev_r;
            assign sq_dev_done_w[k] = dev_done_r;
            assign sq_mask_w[k*4 +: 4] = mask_r;
            // spec 5.5.1: the CAM compares addr[13:2] and the bytes.
            assign sq_match_w[k] = ld_mask_cam_w[k] && alloc_r && addr_v_r &&
                addr_r == m1_addr_r[13:2] && |(mask_r & m1_ldmask_w);
        end
    endgenerate
    assign commit_dist_w = sq_commit_i - sq_head_o;
    assign tail_dist_w = sq_tail_i - sq_head_o;
    assign dp_put_w = dp_fire_i && !redir_valid_i && !walk_i;
    // DP fields {ps2_v, ps2, exp, rob} in even and odd banks, so two stores of one DP
    // group write different banks. Read at the data and completion pointers.
    wire [1:0] f_we_w;
    wire [3:1] f_wa0_w;
    wire [3:1] f_wa1_w;
    wire [16:0] f_wd0_w;
    wire [16:0] f_wd1_w;
    wire [31:0] f_sd0_w;
    wire [31:0] f_sd1_w;
    wire [31:0] f_dn0_w;
    wire [31:0] f_dn1_w;
    wire [16:0] sd_f_w;
    wire [16:0] dn_f_w;
    wire a_st_w;
    wire b_st_w;
    assign a_st_w = dp_put_w && sa_valid_w;
    assign b_st_w = dp_put_w && sb_valid_w;
    assign f_we_w[0] = (a_st_w && !sa_sq_w[0]) || (b_st_w && !sb_sq_w[0]);
    assign f_we_w[1] = (a_st_w && sa_sq_w[0]) || (b_st_w && sb_sq_w[0]);
    assign f_wa0_w = a_st_w && !sa_sq_w[0] ? sa_sq_w[3:1] : sb_sq_w[3:1];
    assign f_wa1_w = a_st_w && sa_sq_w[0] ? sa_sq_w[3:1] : sb_sq_w[3:1];
    assign f_wd0_w = a_st_w && !sa_sq_w[0] ?
        {sa_ps2_v_w, sa_ps2_w, sa_exp_w, sa_rob_w} :
        {sb_ps2_v_w, sb_ps2_w, sb_exp_w, sb_rob_w};
    assign f_wd1_w = a_st_w && sa_sq_w[0] ?
        {sa_ps2_v_w, sa_ps2_w, sa_exp_w, sa_rob_w} :
        {sb_ps2_v_w, sb_ps2_w, sb_exp_w, sb_rob_w};
    edrv32_ram_cpu2_rf u_f_sd0 (
        .clk_i(clk_i),
        .wr_en_i(f_we_w[0]),
        .wr_addr_i({2'b0, f_wa0_w}),
        .wr_data_i({15'b0, f_wd0_w}),
        .rd_addr_i({2'b0, sd_ptr_r[3:1]}),
        .rd_data_o(f_sd0_w)
    );
    edrv32_ram_cpu2_rf u_f_sd1 (
        .clk_i(clk_i),
        .wr_en_i(f_we_w[1]),
        .wr_addr_i({2'b0, f_wa1_w}),
        .wr_data_i({15'b0, f_wd1_w}),
        .rd_addr_i({2'b0, sd_ptr_r[3:1]}),
        .rd_data_o(f_sd1_w)
    );
    edrv32_ram_cpu2_rf u_f_dn0 (
        .clk_i(clk_i),
        .wr_en_i(f_we_w[0]),
        .wr_addr_i({2'b0, f_wa0_w}),
        .wr_data_i({15'b0, f_wd0_w}),
        .rd_addr_i({2'b0, dn_ptr_r[3:1]}),
        .rd_data_o(f_dn0_w)
    );
    edrv32_ram_cpu2_rf u_f_dn1 (
        .clk_i(clk_i),
        .wr_en_i(f_we_w[1]),
        .wr_addr_i({2'b0, f_wa1_w}),
        .wr_data_i({15'b0, f_wd1_w}),
        .rd_addr_i({2'b0, dn_ptr_r[3:1]}),
        .rd_data_o(f_dn1_w)
    );
    assign sd_f_w = sd_ptr_r[0] ? f_sd1_w[16:0] : f_sd0_w[16:0];
    assign dn_f_w = dn_ptr_r[0] ? f_dn1_w[16:0] : f_dn0_w[16:0];
    // Full store addresses: one copy for forwarding in M2, one for the drain and the
    // device store at the queue head.
    edrv32_ram_cpu2_rf u_sq_addr_a (
        .clk_i(clk_i),
        .wr_en_i(ag_st_w),
        .wr_addr_i({1'b0, ag_sq_idx_w}),
        .wr_data_i(ag_addr_w),
        .rd_addr_i({1'b0, m2_fwd_idx_r}),
        .rd_data_o(st_addr_w)
    );
    edrv32_ram_cpu2_rf u_sq_addr_b (
        .clk_i(clk_i),
        .wr_en_i(ag_st_w),
        .wr_addr_i({1'b0, ag_sq_idx_w}),
        .wr_data_i(ag_addr_w),
        .rd_addr_i({1'b0, dr_ptr_r[3:0]}),
        .rd_data_o(d0_addr_w)
    );
    assign sq_empty_o = ~|sq_alloc_w;
    assign sq_drained_o = sq_head_o == sq_commit_i;

    // ------------------------------------------------------------------
    // Load table: flops for state, LUTRAM for the rest.
    // ------------------------------------------------------------------
    wire [15:0] lt_valid_w;
    wire [15:0] lt_ready_w;
    wire [16*7-1:0] lt_rob_w;
    wire rp_pick_w;
    wire [3:0] rp_idx_w;
    wire cf_lt_set_w;
    wire [3:0] cf_lt_idx_w;
    wire [2:0] cf_reason_w;
    wire cf_lt_free_w;
    reg cf_valid_r;
    reg cf_rp_r;
    reg [3:0] cf_idx_r;
    reg [6:0] cf_rob_r;
    reg dev_ok_r;
    reg [3:0] dev_idx_r;
    wire res_ok_w;
    reg st_ev_r;
    assign res_ok_w = alloc_ok_i && wb_free_i;
    // A store event: data written or a store left the queue.
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            st_ev_r <= 1'b0;
        else
            st_ev_r <= sd_wr_r || pop_w;
    end
    generate
        for (k = 0; k < 16; k = k + 1) begin : g_lt
            reg valid_r;
            reg fly_r;
            reg [2:0] reason_r;
            reg [6:0] rob_r;
            reg head_r;
            reg cond_w;
            wire set_w;
            wire kill_w;
            assign set_w = cf_lt_set_w && cf_lt_idx_w == k;
            assign kill_w = walk_i || (redir_valid_i && younger(rob_r, redir_rob_i));
            always @(*) begin
                case (reason_r)
                    R_NOW: cond_w = 1'b1;
                    R_MR0: cond_w = !mr_valid_i[0];
                    R_MR1: cond_w = !mr_valid_i[1];
                    R_RES: cond_w = res_ok_w;
                    R_ST: cond_w = st_ev_r;
                    R_DEV: cond_w = head_r;
                    default: cond_w = dev_ok_r && dev_idx_r == k;
                endcase
            end
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) begin
                    valid_r <= 1'b0;
                    fly_r <= 1'b0;
                end else begin
                    // A new wait comes from a live confirm, so only an older entry can
                    // be cancelled; rob_r still holds the previous load's number here.
                    valid_r <= set_w || (valid_r && !kill_w &&
                        !(cf_lt_free_w && cf_idx_r == k));
                    fly_r <= !set_w && (fly_r || (rp_pick_w && rp_idx_w == k));
                end
            end
            // st_ev_r lasts one cycle and the replay port takes one entry per cycle, so a
            // store event turns every R_ST entry into R_NOW, including one written in the
            // same cycle (its M2 saw the queue before the event).
            always @(posedge clk_i) begin
                if (set_w)
                    reason_r <= cf_reason_w == R_ST && st_ev_r ? R_NOW : cf_reason_w;
                else if (reason_r == R_ST && st_ev_r)
                    reason_r <= R_NOW;
                if (set_w && !cf_rp_r)
                    rob_r <= cf_rob_r;
                // At the ROB head one cycle late: the head stays on an unfinished load.
                head_r <= !set_w && rob_r == rob_head_i;
            end
            assign lt_valid_w[k] = valid_r;
            assign lt_ready_w[k] = valid_r && !fly_r && cond_w;
            assign lt_rob_w[k*7 +: 7] = rob_r;
        end
    endgenerate
    // spec 5.4.2: a load that can run again takes the memory slot first.
    assign rp_pick_w = |lt_ready_w;
    assign rp_idx_w = lo16(lt_ready_w);
    assign mem_hold_o = rp_pick_w;
    // Table fields, written in confirm when a new load starts to wait.
    wire [31:0] lt_addr_rd_w;
    wire [31:0] lt_info_rd_w;
    reg [3:0] rr_rp_idx_r;
    reg [31:0] cf_addr_r;
    reg [2:0] cf_f3_r;
    reg [5:0] cf_pd_r;
    reg cf_wr_r;
    reg cf_exp_r;
    reg [4:0] cf_sq_r;
    wire lt_we_w;
    assign lt_we_w = cf_lt_set_w && !cf_rp_r;
    edrv32_ram_cpu2_rf u_lt_addr (
        .clk_i(clk_i),
        .wr_en_i(lt_we_w),
        .wr_addr_i({1'b0, cf_lt_idx_w}),
        .wr_data_i(cf_addr_r),
        .rd_addr_i({1'b0, rr_rp_idx_r}),
        .rd_data_o(lt_addr_rd_w)
    );
    edrv32_ram_cpu2_rf u_lt_info (
        .clk_i(clk_i),
        .wr_en_i(lt_we_w),
        .wr_addr_i({1'b0, cf_lt_idx_w}),
        .wr_data_i({16'b0, cf_sq_r, cf_exp_r, cf_wr_r, cf_pd_r, cf_f3_r}),
        .rd_addr_i({1'b0, rr_rp_idx_r}),
        .rd_data_o(lt_info_rd_w)
    );

    // ------------------------------------------------------------------
    // RR: a new memory operation from the queue, or a load from the table.
    // ------------------------------------------------------------------
    reg rp1_valid_r;
    reg [3:0] rp1_idx_r;
    reg [6:0] rp1_rob_r;
    reg rr_rp_r;
    reg [6:0] rr_rp_rob_r;
    reg redir_q_r;
    reg [6:0] redir_q_rob_r;
    wire [6:0] rp_rob_w;
    wire rr_new_w;
    wire rr_rp_w;
    wire [31:0] rr_op_w;
    assign rp_rob_w = pick7(lt_rob_w, rp_idx_w);
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            rp1_valid_r <= 1'b0;
            rr_rp_r <= 1'b0;
            redir_q_r <= 1'b0;
        end else begin
            // A redirect in the pick cycle cancels the picked load one cycle later.
            rp1_valid_r <= rp_pick_w && !walk_i;
            rr_rp_r <= rp1_valid_r && !walk_i &&
                !(redir_valid_i && younger(rp1_rob_r, redir_rob_i)) &&
                !(redir_q_r && younger(rp1_rob_r, redir_q_rob_r));
            redir_q_r <= redir_valid_i;
        end
    end
    always @(posedge clk_i) begin
        redir_q_rob_r <= redir_rob_i;
        rp1_idx_r <= rp_idx_w;
        rp1_rob_r <= rp_rob_w;
        rr_rp_idx_r <= rp1_idx_r;
        rr_rp_rob_r <= rp1_rob_r;
    end
    assign rr_new_w = rrm_valid_i && !walk_i && !(fail_w && rrm_mark_i[2]) &&
        !(redir_valid_i && younger(rrm_data_i[39:33], redir_rob_i));
    assign rr_rp_w = rr_rp_r && !walk_i && !(redir_valid_i && younger(rr_rp_rob_r,
        redir_rob_i));
    edrv32_cpu3_bypass u_bypass (
        .ps_i(rrm_data_i[22:15]),
        .v_i(rrm_data_i[23]),
        .rf_i(prf_data_i[31:0]),
        .ex_valid_i(ex_valid_i),
        .ex_pd_i(ex_pd_i),
        .wb_valid_i(wb_valid_i),
        .wb_pd_i(wb_pd_i),
        .lm2_valid_i(lm2_valid_o),
        .lm2_tag_i(lm2_tag_o),
        .lwb_valid_i(lwb_valid_o),
        .lwb_tag_i(lwb_tag_o),
        .ex_i(ex_res_i),
        .m2_i(lm2_data_o),
        .wb_i(wb_data_i),
        .lwb_i(lwb_data_o),
        .data_o(rr_op_w)
    );

    // ------------------------------------------------------------------
    // AG: address. A store writes it into its queue entry.
    // ------------------------------------------------------------------
    reg ag_valid_r;
    reg ag_store_r;
    reg ag_rp_r;
    reg [3:0] ag_idx_r;
    reg [31:0] ag_base_r;
    reg [31:0] ag_off_r;
    reg [2:0] ag_f3_r;
    reg [5:0] ag_pd_r;
    reg ag_wr_r;
    reg [6:0] ag_rob_r;
    reg ag_exp_r;
    reg [4:0] ag_sq_r;
    reg ag_mark_r;
    wire ag_live_w;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            ag_valid_r <= 1'b0;
        else
            ag_valid_r <= rr_new_w || rr_rp_w;
    end
    always @(posedge clk_i) begin
        ag_rp_r <= rr_rp_r;
        ag_idx_r <= rr_rp_idx_r;
        ag_mark_r <= !rr_rp_r && rrm_mark_i[1];
        if (rr_rp_r) begin
            ag_store_r <= 1'b0;
            ag_base_r <= lt_addr_rd_w;
            ag_off_r <= 32'b0;
            {ag_sq_r, ag_exp_r, ag_wr_r, ag_pd_r, ag_f3_r} <= lt_info_rd_w[15:0];
            ag_rob_r <= rr_rp_rob_r;
        end else begin
            ag_store_r <= rrm_data_i[46];
            ag_base_r <= rr_op_w;
            ag_off_r <= {{20{rrm_data_i[11]}}, rrm_data_i[11:0]};
            ag_f3_r <= rrm_data_i[14:12];
            ag_pd_r <= rrm_data_i[29:24];
            ag_wr_r <= rrm_data_i[32];
            ag_rob_r <= rrm_data_i[39:33];
            ag_exp_r <= rrm_data_i[40];
            ag_sq_r <= rrm_data_i[45:41];
        end
    end
    assign ag_live_w = ag_valid_r && !walk_i && !(fail_w && ag_mark_r) &&
        !(redir_valid_i && younger(ag_rob_r, redir_rob_i));
    assign ag_addr_w = ag_base_r + ag_off_r;
    assign ag_mask_w = byte_mask(ag_f3_r[1:0], ag_addr_w[1:0]);
    assign ag_st_w = ag_live_w && ag_store_r;
    assign ag_sq_idx_w = ag_sq_r[3:0];
    assign ag_valid_o = ag_live_w && !ag_store_r && ag_wr_r;
    assign ag_tag_o = ag_pd_r;
    // Older stores of a load: allocated, and before its queue position.
    wire [15:0] ag_older_w;
    wire [15:0] ag_below_w;
    /* verilator lint_off UNUSEDSIGNAL */
    generate
        for (k = 0; k < 16; k = k + 1) begin : g_older
            wire [4:0] d_w;
            assign d_w = {sq_wrap_w[k], k[3:0]} - ag_sq_r;
            assign ag_older_w[k] = d_w[4];
            assign ag_below_w[k] = k < ag_sq_r[3:0];
        end
    endgenerate
    /* verilator lint_on UNUSEDSIGNAL */

    // ------------------------------------------------------------------
    // M1: array read, PMA, alignment, store queue CAM.
    // ------------------------------------------------------------------
    reg m1_valid_r;
    reg m1_store_r;
    reg m1_rp_r;
    reg [3:0] m1_idx_r;
    reg [2:0] m1_f3_r;
    reg [5:0] m1_pd_r;
    reg m1_wr_r;
    reg [6:0] m1_rob_r;
    reg m1_exp_r;
    reg [4:0] m1_sq_r;
    reg [15:0] m1_older_r;
    reg [15:0] m1_below_r;
    wire m1_live_w;
    wire m1_cache_w;
    wire m1_dev_w;
    wire m1_perr_w;
    wire m1_mis_w;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            m1_valid_r <= 1'b0;
        else
            m1_valid_r <= ag_live_w;
    end
    always @(posedge clk_i) begin
        m1_store_r <= ag_store_r;
        m1_rp_r <= ag_rp_r;
        m1_idx_r <= ag_idx_r;
        m1_addr_r <= ag_addr_w;
        m1_f3_r <= ag_f3_r;
        m1_pd_r <= ag_pd_r;
        m1_wr_r <= ag_wr_r;
        m1_rob_r <= ag_rob_r;
        m1_exp_r <= ag_exp_r;
        m1_sq_r <= ag_sq_r;
        m1_older_r <= ag_older_w;
        m1_below_r <= ag_below_w;
    end
    assign m1_live_w = m1_valid_r && !walk_i &&
        !(redir_valid_i && younger(m1_rob_r, redir_rob_i));
    assign m1_ldmask_w = byte_mask(m1_f3_r[1:0], m1_addr_r[1:0]);
    assign ld_mask_cam_w = m1_older_r;
    assign lk_addr_o = m1_addr_r[13:3];
    edrv32_cache_pma u_pma (
        .addr_i(m1_addr_r),
        .execute_i(1'b0),
        .store_i(m1_store_r),
        .cacheable_o(m1_cache_w),
        .device_o(m1_dev_w),
        .err_o(m1_perr_w)
    );
    assign m1_mis_w = (m1_f3_r[1:0] == 2'd1 && m1_addr_r[0]) ||
        (m1_f3_r[1:0] == 2'd2 && m1_addr_r[1:0] != 2'b00);
    assign m1_st_ok_w = m1_live_w && m1_store_r && !m1_mis_w && !m1_perr_w;
    assign m1_st_dev_w = m1_dev_w;
    assign m1_sq_idx_w = m1_sq_r[3:0];
    assign m1_valid_o = m1_live_w && !m1_store_r && m1_wr_r;
    assign m1_tag_o = m1_pd_r;
    // The nearest older overlapping store: below the load's position first.
    wire [15:0] m1_lo_w;
    wire [3:0] m1_fwd_idx_w;
    assign m1_lo_w = sq_match_w & m1_below_r;
    assign m1_fwd_idx_w = |m1_lo_w ? hi16(m1_lo_w) : hi16(sq_match_w);

    // ------------------------------------------------------------------
    // M2: hit, alignment, forwarding; the outcome is registered for confirm.
    // ------------------------------------------------------------------
    reg m2_valid_r;
    reg m2_store_r;
    reg m2_rp_r;
    reg [3:0] m2_idx_r;
    reg [31:0] m2_addr_r;
    reg [2:0] m2_f3_r;
    reg [5:0] m2_pd_r;
    reg m2_wr_r;
    reg [6:0] m2_rob_r;
    reg m2_exp_r;
    reg [4:0] m2_sq_r;
    reg m2_dev_r;
    reg m2_mis_r;
    reg m2_perr_r;
    reg m2_void_r;
    reg m2_fwd_r;
    reg [3:0] m2_fwd_idx_r;
    wire m2_live_w;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            m2_valid_r <= 1'b0;
        else
            m2_valid_r <= m1_live_w;
    end
    always @(posedge clk_i) begin
        m2_store_r <= m1_store_r;
        m2_rp_r <= m1_rp_r;
        m2_idx_r <= m1_idx_r;
        m2_addr_r <= m1_addr_r;
        m2_f3_r <= m1_f3_r;
        m2_pd_r <= m1_pd_r;
        m2_wr_r <= m1_wr_r;
        m2_rob_r <= m1_rob_r;
        m2_exp_r <= m1_exp_r;
        m2_sq_r <= m1_sq_r;
        m2_dev_r <= m1_dev_w;
        m2_mis_r <= m1_mis_w;
        m2_perr_r <= m1_perr_w;
        // The read port was taken, or a tag write shared the read edge.
        m2_void_r <= steal_i || tag_we_i;
        m2_fwd_r <= |sq_match_w;
        m2_fwd_idx_r <= m1_fwd_idx_w;
    end
    assign m2_live_w = m2_valid_r && !walk_i &&
        !(redir_valid_i && younger(m2_rob_r, redir_rob_i));
    wire [1:0] hit_w;
    wire [31:0] way0_w;
    wire [31:0] way1_w;
    wire [31:0] cache_data_w;
    wire [31:0] fwd_raw_w;
    wire [31:0] fwd_lane_w;
    wire [31:0] alt_data_w;
    wire [3:0] st_mask_w;
    wire [3:0] m2_ldmask_w;
    wire fwd_same_w;
    wire fwd_ok_w;
    wire dev_mine_w;
    wire err_line_w;
    assign hit_w[0] = lk_tag_i[19] && lk_tag_i[17:0] == m2_addr_r[31:14];
    assign hit_w[1] = lk_tag_i[39] && lk_tag_i[37:20] == m2_addr_r[31:14];
    assign way0_w = load_align(lk_data_i[63:0], m2_addr_r[2:0], m2_f3_r);
    assign way1_w = load_align(lk_data_i[127:64], m2_addr_r[2:0], m2_f3_r);
    assign cache_data_w = hit_w[1] ? way1_w : way0_w;
    assign st_mask_w = pick4(sq_mask_w, m2_fwd_idx_r);
    assign m2_ldmask_w = byte_mask(m2_f3_r[1:0], m2_addr_r[1:0]);
    assign fwd_lane_w = fwd_raw_w << {st_addr_w[1:0], 3'b0};
    // Forwarded and device data share one alignment; the cache ways have their own.
    assign alt_data_w = load_align(m2_dev_r ? dev_rdata_i : {fwd_lane_w, fwd_lane_w},
        m2_addr_r[2:0], m2_f3_r);
    // A store that left the queue after M1 is in the array read.
    wire fwd_live_w;
    assign fwd_live_w = m2_fwd_r && sq_alloc_w[m2_fwd_idx_r];
    assign fwd_same_w = st_addr_w[31:2] == m2_addr_r[31:2] && (m2_ldmask_w & ~st_mask_w) == 4'b0;
    assign fwd_ok_w = fwd_same_w && sq_data_ok_w[m2_fwd_idx_r];
    assign dev_mine_w = dev_ok_r && dev_idx_r == m2_idx_r && m2_rp_r;
    assign err_line_w = err_valid_i && err_line_i == m2_addr_r[31:5];
    assign lm2_valid_o = m2_live_w && !m2_store_r && m2_wr_r;
    assign lm2_tag_o = m2_pd_r;
    assign lm2_data_o = m2_dev_r || fwd_live_w ? alt_data_w : cache_data_w;
    assign m2_valid_o = lm2_valid_o;
    assign m2_tag_o = m2_pd_r;
    // Outcome. Store faults: misaligned 6, access 7. Load faults: 4 and 5.
    reg [1:0] m2_kind_w;
    reg [2:0] m2_reason_w;
    reg [3:0] m2_cause_w;
    always @(*) begin
        m2_kind_w = C_OK;
        m2_reason_w = R_NOW;
        m2_cause_w = m2_store_r ? 4'd7 : 4'd5;
        if (m2_mis_r) begin
            m2_kind_w = C_FAULT;
            m2_cause_w = m2_store_r ? 4'd6 : 4'd4;
        end else if (m2_perr_r) begin
            m2_kind_w = C_FAULT;
        end else if (m2_store_r) begin
            m2_kind_w = C_OK;
        end else if (m2_dev_r) begin
            m2_kind_w = dev_mine_w ? (dev_err_i ? C_FAULT : C_OK) : C_WAIT;
            m2_reason_w = R_DEV;
        end else if (err_line_w) begin
            m2_kind_w = C_FAULT;
        end else if (m2_void_r) begin
            m2_kind_w = C_WAIT;
        end else if (maint_i) begin
            m2_kind_w = C_WAIT;
            m2_reason_w = R_RES;
        end else if (fwd_live_w) begin
            m2_kind_w = fwd_ok_w ? C_OK : C_WAIT;
            m2_reason_w = R_ST;
        end else if (!(|hit_w)) begin
            m2_kind_w = C_MISS;
        end
    end

    // ------------------------------------------------------------------
    // Confirm.
    // ------------------------------------------------------------------
    reg cf_store_r;
    reg [1:0] cf_kind_r;
    reg [2:0] cf_m2_reason_r;
    reg [3:0] cf_cause_r;
    reg [31:0] cf_data_r;
    reg [39:0] cf_tag_r;
    reg cf_lru_r;
    reg cf_stale_r;
    reg cf_hit1_r;
    reg cf_cache_hit_r;
    reg cf_dev_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            cf_valid_r <= 1'b0;
        else
            cf_valid_r <= m2_live_w;
    end
    always @(posedge clk_i) begin
        cf_store_r <= m2_store_r;
        cf_rp_r <= m2_rp_r;
        cf_idx_r <= m2_idx_r;
        cf_addr_r <= m2_addr_r;
        cf_f3_r <= m2_f3_r;
        cf_pd_r <= m2_pd_r;
        cf_wr_r <= m2_wr_r;
        cf_rob_r <= m2_rob_r;
        cf_exp_r <= m2_exp_r;
        cf_sq_r <= m2_sq_r;
        cf_kind_r <= m2_kind_w;
        cf_m2_reason_r <= m2_reason_w;
        cf_cause_r <= m2_cause_w;
        cf_data_r <= lm2_data_o;
        cf_tag_r <= lk_tag_i;
        cf_lru_r <= lk_lru_i;
        // A tag write after the read: a miss must look again.
        cf_stale_r <= tag_we_i;
        cf_hit1_r <= hit_w[1];
        cf_cache_hit_r <= !m2_dev_r && !fwd_live_w && |hit_w;
        cf_dev_r <= m2_dev_r;
    end
    wire cf_live_w;
    wire cf_load_w;
    wire cf_ok_w;
    wire cf_wait_w;
    wire cf_fault_w;
    assign cf_live_w = cf_valid_r && !walk_i &&
        !(redir_valid_i && younger(cf_rob_r, redir_rob_i));
    assign cf_load_w = cf_live_w && !cf_store_r;
    assign cf_ok_w = cf_load_w && cf_kind_r == C_OK;
    assign cf_fault_w = cf_live_w && cf_kind_r == C_FAULT;
    assign cf_wait_w = cf_load_w && (cf_kind_r == C_WAIT || cf_kind_r == C_MISS);
    assign cf_valid_o = cf_ok_w && cf_wr_r;
    assign cf_tag_o = cf_pd_r;
    // fail_o leaves out the branch kill: every instruction that depends on the load is
    // younger and is killed by the same redirect, so a fail for a killed load only costs
    // the issue cycle. It keeps the ROB compare off the wakeup loop.
    assign fail_w = cf_valid_r && !walk_i && !cf_store_r && cf_wr_r &&
        (cf_kind_r == C_WAIT || cf_kind_r == C_MISS);
    assign fail_o = fail_w;
    assign lwb_valid_o = cf_valid_r && !cf_store_r && cf_wr_r;
    assign lwb_tag_o = cf_pd_r;
    assign lwb_data_o = cf_data_r;
    assign wrl_en_o = cf_valid_o;
    assign done2_valid_o = cf_ok_w;
    assign done2_rob_o = cf_rob_r[5:0];
    assign done2_exp_o = cf_exp_r;
    assign lru_en_o = cf_ok_w && cf_cache_hit_r;
    assign lru_set_o = cf_addr_r[13:5];
    assign lru_way_o = cf_hit1_r;
    // Miss: share a refill of the same line, look again after a tag write, or replace.
    wire [31:5] mr_line0_w;
    wire [31:5] mr_line1_w;
    wire [1:0] merge_w;
    wire [1:0] same_set_w;
    wire vway_w;
    wire vdirty_w;
    wire [19:0] vtag_w;
    wire ld_alloc_w;
    wire dr_alloc_w;
    wire d2_miss_raw_w;
    wire drain_empty_w;
    wire dev_ld_go_w;
    assign mr_line0_w = mr_line_i[26:0];
    assign mr_line1_w = mr_line_i[53:27];
    assign merge_w[0] = mr_valid_i[0] && mr_line0_w == cf_addr_r[31:5];
    assign merge_w[1] = mr_valid_i[1] && mr_line1_w == cf_addr_r[31:5];
    assign same_set_w[0] = mr_valid_i[0] && mr_line0_w[13:5] == cf_addr_r[13:5];
    assign same_set_w[1] = mr_valid_i[1] && mr_line1_w[13:5] == cf_addr_r[13:5];
    // spec 5.5.3: two misses in one set replace different ways.
    assign vway_w = same_set_w[0] ? !mr_way_i[0] : same_set_w[1] ? !mr_way_i[1] :
        !cf_tag_r[19] ? 1'b0 : !cf_tag_r[39] ? 1'b1 : !cf_lru_r;
    assign vtag_w = vway_w ? cf_tag_r[39:20] : cf_tag_r[19:0];
    assign vdirty_w = vtag_w[19] && vtag_w[18];
    // A store that misses in D2 replaces first.
    assign ld_alloc_w = cf_wait_w && cf_kind_r == C_MISS && !(|merge_w) && !cf_stale_r &&
        alloc_ok_i && !d2_miss_raw_w && (!vdirty_w || (wb_free_i && drain_empty_w));
    reg [2:0] cf_reason_r;
    always @(*) begin
        cf_reason_r = cf_m2_reason_r;
        if (cf_kind_r == C_MISS)
            cf_reason_r = merge_w[0] ? R_MR0 : merge_w[1] ? R_MR1 : cf_stale_r ? R_NOW :
                ld_alloc_w ? (mr_valid_i[0] ? R_MR1 : R_MR0) : R_RES;
        else if (cf_m2_reason_r == R_DEV && dev_ld_go_w)
            cf_reason_r = R_DEVW;
    end
    assign cf_reason_w = cf_reason_r;
    assign cf_lt_set_w = cf_wait_w;
    assign cf_lt_idx_w = cf_rp_r ? cf_idx_r : lo16(~lt_valid_w);
    assign cf_lt_free_w = cf_rp_r && (cf_ok_w || cf_fault_w);

    // ------------------------------------------------------------------
    // Device accesses at the ROB head: a load from confirm, a store from the queue head.
    // ------------------------------------------------------------------
    wire [3:0] head_idx_w;
    wire [3:0] head_mask_w;
    wire dev_st_go_w;
    wire dr_empty_w;
    wire [31:0] drq_data_w;
    assign head_idx_w = sq_head_o[3:0];
    assign head_mask_w = pick4(sq_mask_w, head_idx_w);
    assign dev_ld_go_w = cf_load_w && cf_kind_r == C_WAIT && cf_dev_r && !dev_req_o &&
        !dev_ok_r && cf_rob_r == rob_head_i;
    assign dev_st_go_w = !dev_req_o && !dev_ld_go_w && sq_alloc_w[head_idx_w] &&
        sq_dev_w[head_idx_w] && sq_addr_ok_w[head_idx_w] && sq_data_ok_w[head_idx_w] &&
        !sq_dev_done_w[head_idx_w] && dn_ptr_r == sq_head_o && dr_ptr_r == sq_head_o &&
        dr_empty_w && dn_f_w[6:0] == rob_head_i;
    assign dev_st_done_w = dev_done_i && dev_store_o && !dev_err_i;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            dev_req_o <= 1'b0;
            dev_ok_r <= 1'b0;
        end else begin
            dev_req_o <= dev_ld_go_w || dev_st_go_w || (dev_req_o && !dev_done_i);
            // The data waits for its load to run again, unless a walk cancels it.
            dev_ok_r <= !walk_i && ((dev_done_i && !dev_store_o) ||
                (dev_ok_r && !(cf_ok_w && cf_rp_r && cf_idx_r == dev_idx_r) &&
                !(cf_fault_w && cf_rp_r && cf_idx_r == dev_idx_r)));
        end
    end
    always @(posedge clk_i) begin
        if (dev_ld_go_w) begin
            dev_store_o <= 1'b0;
            dev_addr_o <= cf_addr_r;
            dev_size_o <= cf_f3_r[1:0];
            dev_idx_r <= cf_lt_idx_w;
        end else if (dev_st_go_w) begin
            dev_store_o <= 1'b1;
            dev_addr_o <= d0_addr_w;
            dev_size_o <= head_mask_w == 4'b1111 ? 2'd2 :
                ^head_mask_w ? 2'd0 : 2'd1;
            dev_wdata_o <= drq_data_w;
        end
    end

    // ------------------------------------------------------------------
    // Faults to the ROB: a device store error is the oldest.
    // ------------------------------------------------------------------
    wire dev_st_err_w;
    assign dev_st_err_w = dev_done_i && dev_store_o && dev_err_i;
    assign flt_valid_o = dev_st_err_w || cf_fault_w;
    assign flt_rob_o = dev_st_err_w ? rob_head_i : cf_rob_r;
    assign flt_cause_o = dev_st_err_w ? 4'd7 : cf_cause_r;
    assign flt_addr_o = dev_st_err_w ? dev_addr_o : cf_addr_r;

    // ------------------------------------------------------------------
    // Store data: read in program order from the register file.
    // ------------------------------------------------------------------
    // The value read from the register file is written into the queue one cycle later;
    // a cancelled entry that is written late stays without data_ok when reallocated.
    wire [3:0] sd_idx_w;
    wire [31:0] sd_data_w;
    reg [31:0] sd_data_r;
    assign sd_idx_w = sd_ptr_r[3:0];
    assign sd_ps_o = sd_f_w[15:8];
    assign sd_go_w = sq_alloc_w[sd_idx_w] && !sq_data_ok_w[sd_idx_w] && sd_dist_w <
        tail_dist_w && (!sd_f_w[16] || !sd_busy_i);
    assign sd_data_w = {32{sd_f_w[16]}} & prf_data_i[63:32];
    assign prf_reg_o = {sd_ps_o, rrm_data_i[22:15]};
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            sd_wr_r <= 1'b0;
        else
            sd_wr_r <= sd_go_w;
    end
    always @(posedge clk_i) begin
        sd_wr_idx_r <= sd_idx_w;
        sd_data_r <= sd_data_w;
    end
    edrv32_ram_cpu2_rf u_sq_data_a (
        .clk_i(clk_i),
        .wr_en_i(sd_wr_r),
        .wr_addr_i({1'b0, sd_wr_idx_r}),
        .wr_data_i(sd_data_r),
        .rd_addr_i({1'b0, m2_fwd_idx_r}),
        .rd_data_o(fwd_raw_w)
    );
    edrv32_ram_cpu2_rf u_sq_data_b (
        .clk_i(clk_i),
        .wr_en_i(sd_wr_r),
        .wr_addr_i({1'b0, sd_wr_idx_r}),
        .wr_data_i(sd_data_r),
        .rd_addr_i({1'b0, dr_ptr_r[3:0]}),
        .rd_data_o(drq_data_w)
    );

    // ------------------------------------------------------------------
    // Store completion in order: address and data ready, device stores answered.
    // ------------------------------------------------------------------
    wire [3:0] dn_idx_w;
    assign dn_idx_w = dn_ptr_r[3:0];
    assign done3_valid_o = sq_alloc_w[dn_idx_w] && sq_addr_ok_w[dn_idx_w] &&
        sq_data_ok_w[dn_idx_w] && (!sq_dev_w[dn_idx_w] || sq_dev_done_w[dn_idx_w]) &&
        dn_dist_w < tail_dist_w;
    assign done3_rob_o = dn_f_w[5:0];
    assign done3_exp_o = dn_f_w[7];

    // ------------------------------------------------------------------
    // Drain of committed stores: D0 reads the tag copy, D1 compares, D2 writes, D3 pops.
    // ------------------------------------------------------------------
    reg d1_valid_r;
    reg [4:0] d1_ptr_r;
    reg [31:0] d1_addr_r;
    reg [3:0] d1_mask_r;
    reg d1_dev_r;
    reg [31:0] d1_data_r;
    reg d2_valid_r;
    reg [4:0] d2_ptr_r;
    reg [31:0] d2_addr_r;
    reg [3:0] d2_mask_r;
    reg d2_dev_r;
    reg [31:0] d2_data_r;
    reg [1:0] d2_hit_r;
    reg d2_dirty_r;
    reg [39:0] d2_tag_r;
    reg d2_stale_r;
    reg d3_valid_r;
    reg dr_wait_r;
    reg [2:0] dr_reason_r;
    reg dr_rr_r;
    wire [3:0] d0_idx_w;
    wire [4:0] dr_dist_w;
    wire d0_go_w;
    wire d2_hit_w;
    wire d2_miss_w;
    wire flush_all_w;
    wire flush_d0_w;
    wire dr_resume_w;
    wire dr_drop_w;
    wire [1:0] d2_merge_w;
    wire [1:0] d2_same_w;
    wire d2_vway_w;
    wire [19:0] d2_vtag_w;
    wire d2_vdirty_w;
    assign d0_idx_w = dr_ptr_r[3:0];
    assign dr_dist_w = dr_ptr_r - sq_head_o;
    assign dr_empty_w = !d1_valid_r && !d2_valid_r && !d3_valid_r;
    assign drain_empty_w = !d1_valid_r && !d2_valid_r;
    // Tag writes of the D$ itself, and a clean replacement for a load.
    assign flush_all_w = tw_foreign_i || (ld_alloc_w && !vdirty_w);
    assign d2_miss_raw_w = d2_valid_r && !d2_dev_r && !(|d2_hit_r);
    assign d2_hit_w = d2_valid_r && !flush_all_w && (d2_dev_r || |d2_hit_r);
    assign d2_miss_w = d2_valid_r && !flush_all_w && !d2_dev_r && !(|d2_hit_r);
    // The drain's own dirty write shares the read edge of the store in D0.
    assign flush_d0_w = dr_dirty_o;
    assign d0_go_w = dr_dist_w < commit_dist_w && !dr_wait_r && !drain_block_i &&
        !(alloc_o && alloc_dirty_o) && !flush_all_w && !flush_d0_w && !d2_miss_w;
    assign dr_rd_set_o = d0_addr_w[13:5];
    assign d2_merge_w[0] = mr_valid_i[0] && mr_line0_w == d2_addr_r[31:5];
    assign d2_merge_w[1] = mr_valid_i[1] && mr_line1_w == d2_addr_r[31:5];
    assign d2_same_w[0] = mr_valid_i[0] && mr_line0_w[13:5] == d2_addr_r[13:5];
    assign d2_same_w[1] = mr_valid_i[1] && mr_line1_w[13:5] == d2_addr_r[13:5];
    assign d2_vway_w = d2_same_w[0] ? !mr_way_i[0] : d2_same_w[1] ? !mr_way_i[1] :
        !d2_tag_r[19] ? 1'b0 : !d2_tag_r[39] ? 1'b1 : dr_rr_r;
    assign d2_vtag_w = d2_vway_w ? d2_tag_r[39:20] : d2_tag_r[19:0];
    assign d2_vdirty_w = d2_vtag_w[19] && d2_vtag_w[18];
    assign dr_alloc_w = d2_miss_w && !(|d2_merge_w) && !d2_stale_r && alloc_ok_i &&
        (!d2_vdirty_w || wb_free_i);
    assign alloc_o = dr_alloc_w || ld_alloc_w;
    assign alloc_line_o = dr_alloc_w ? d2_addr_r[31:5] : cf_addr_r[31:5];
    assign alloc_way_o = dr_alloc_w ? d2_vway_w : vway_w;
    assign alloc_dirty_o = dr_alloc_w ? d2_vdirty_w : vdirty_w;
    assign alloc_vtag_o = dr_alloc_w ? d2_vtag_w[17:0] : vtag_w[17:0];
    // Data write and first dirty write.
    assign dr_wr_o = d2_hit_w && !d2_dev_r;
    assign dr_way_o = d2_hit_r[1];
    assign dr_idx_o = d2_addr_r[13:3];
    assign dr_data_o = {d2_data_r, d2_data_r};
    assign dr_mask_o = d2_addr_r[2] ? {d2_mask_r, 4'b0} : {4'b0, d2_mask_r};
    assign dr_dirty_o = dr_wr_o && !d2_dirty_r;
    assign dr_tag_o = d2_addr_r[31:14];
    // A waiting store goes on when its refill or a free miss register comes; after a
    // refill error it is dropped and reported (cpu-v2-spec 6.4).
    assign dr_resume_w = dr_wait_r && !d3_valid_r && (dr_reason_r == R_MR0 ?
        !mr_valid_i[0] : dr_reason_r == R_MR1 ? !mr_valid_i[1] : res_ok_w);
    assign dr_drop_w = dr_resume_w && err_valid_i && err_line_i == d0_addr_w[31:5];
    assign pop_w = d3_valid_r || dr_drop_w;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            d1_valid_r <= 1'b0;
            d2_valid_r <= 1'b0;
            d3_valid_r <= 1'b0;
            dr_wait_r <= 1'b0;
            dr_ptr_r <= 5'd0;
            sq_head_o <= 5'd0;
            dr_rr_r <= 1'b0;
            st_err_o <= 1'b0;
        end else begin
            d1_valid_r <= d0_go_w;
            d2_valid_r <= d1_valid_r && !flush_all_w && !d2_miss_w;
            d3_valid_r <= d2_hit_w;
            st_err_o <= dr_drop_w;
            if (dr_alloc_w)
                dr_rr_r <= !dr_rr_r;
            if (d2_miss_w)
                dr_wait_r <= 1'b1;
            else if (dr_resume_w)
                dr_wait_r <= 1'b0;
            // Restart from the oldest store that has not written.
            if (flush_all_w || d2_miss_w)
                dr_ptr_r <= d2_valid_r ? d2_ptr_r : d1_valid_r ? d1_ptr_r : dr_ptr_r;
            else if (d0_go_w || dr_drop_w)
                dr_ptr_r <= dr_ptr_r + 5'd1;
            if (pop_w)
                sq_head_o <= sq_head_o + 5'd1;
        end
    end
    always @(posedge clk_i) begin
        d1_ptr_r <= dr_ptr_r;
        d1_addr_r <= d0_addr_w;
        d1_mask_r <= pick4(sq_mask_w, d0_idx_w);
        d1_dev_r <= sq_dev_w[d0_idx_w];
        d1_data_r <= drq_data_w << {d0_addr_w[1:0], 3'b0};
        d2_ptr_r <= d1_ptr_r;
        d2_addr_r <= d1_addr_r;
        d2_mask_r <= d1_mask_r;
        d2_dev_r <= d1_dev_r;
        d2_data_r <= d1_data_r;
        d2_hit_r[0] <= dr_tag_i[19] && dr_tag_i[17:0] == d1_addr_r[31:14];
        d2_hit_r[1] <= dr_tag_i[39] && dr_tag_i[37:20] == d1_addr_r[31:14];
        d2_dirty_r <= dr_tag_i[39] && dr_tag_i[37:20] == d1_addr_r[31:14] ? dr_tag_i[38] :
            dr_tag_i[18];
        d2_tag_r <= dr_tag_i;
        // A dirty write of the store ahead changed the tags after this read.
        d2_stale_r <= dr_dirty_o;
        if (d2_miss_w)
            dr_reason_r <= |d2_merge_w ? (d2_merge_w[0] ? R_MR0 : R_MR1) :
                dr_alloc_w ? (mr_valid_i[0] ? R_MR1 : R_MR0) : R_RES;
        st_err_addr_o <= d0_addr_w;
    end

    // ------------------------------------------------------------------
    // Pointers of data reads and completion; after a cancel they stop at the tail.
    // ------------------------------------------------------------------
    assign sd_dist_w = sd_ptr_r - sq_head_o;
    assign dn_dist_w = dn_ptr_r - sq_head_o;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            sd_ptr_r <= 5'd0;
            dn_ptr_r <= 5'd0;
        end else begin
            if (sd_dist_w > tail_dist_w)
                sd_ptr_r <= sq_tail_i;
            else if (sd_go_w)
                sd_ptr_r <= sd_ptr_r + 5'd1;
            if (dn_dist_w > tail_dist_w)
                dn_ptr_r <= sq_tail_i;
            else if (done3_valid_o)
                dn_ptr_r <= dn_ptr_r + 5'd1;
        end
    end

    // ------------------------------------------------------------------
    // Room for loads: table entries plus new loads in the pipeline, with margin for the
    // two selections already under way.
    // ------------------------------------------------------------------
    wire [4:0] pipe_new_w;
    assign pipe_new_w = {4'b0, rrm_valid_i && !rrm_data_i[46]} +
        {4'b0, ag_valid_r && !ag_store_r && !ag_rp_r} +
        {4'b0, m1_valid_r && !m1_store_r && !m1_rp_r} +
        {4'b0, m2_valid_r && !m2_store_r && !m2_rp_r} +
        {4'b0, cf_valid_r && !cf_store_r && !cf_rp_r};
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            load_hold_o <= 1'b0;
        else
            load_hold_o <= {2'b0, pop4(lt_valid_w[3:0])} + {2'b0, pop4(lt_valid_w[7:4])} +
                {2'b0, pop4(lt_valid_w[11:8])} + {2'b0, pop4(lt_valid_w[15:12])} +
                pipe_new_w >= 5'd12;
    end

    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_w = ^{rrm_data_i[47], rrm_data_i[31:30], m1_cache_w, dn_f_w[16:8], dn_f_w[6],
        f_sd0_w[31:17], f_sd1_w[31:17], f_dn0_w[31:17], f_dn1_w[31:17],
        sd_f_w[7:0],
        d2_addr_r[1:0], lt_info_rd_w[31:16]};
    /* verilator lint_on UNUSEDSIGNAL */
endmodule
