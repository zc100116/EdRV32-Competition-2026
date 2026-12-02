// File: edrv32_cpu3_top.v
// Spec: cpu-v3-spec 3; cpu-v2-spec 3.9.
// Description: CPU v3 IP top: out-of-order RV32IMC core with Zba/Zbb, I$, non-blocking
// D$ and cache control. Connects the modules of spec 3.4 and selects the fetch redirect.
// Clock domain: clk_sys.
module edrv32_cpu3_top (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // I$ AXI64 read master, ID 0.
    output wire [3:0] ic_axi_arid_o,
    output wire [31:0] ic_axi_araddr_o,
    output wire [7:0] ic_axi_arlen_o,
    output wire [2:0] ic_axi_arsize_o,
    output wire [1:0] ic_axi_arburst_o,
    output wire ic_axi_arvalid_o,
    input wire ic_axi_arready_i,
    input wire [3:0] ic_axi_rid_i,
    input wire [63:0] ic_axi_rdata_i,
    input wire [1:0] ic_axi_rresp_i,
    input wire ic_axi_rlast_i,
    input wire ic_axi_rvalid_i,
    output wire ic_axi_rready_o,

    // D$ AXI64 master, ID 0.
    output wire [3:0] dc_axi_arid_o,
    output wire [31:0] dc_axi_araddr_o,
    output wire [7:0] dc_axi_arlen_o,
    output wire [2:0] dc_axi_arsize_o,
    output wire [1:0] dc_axi_arburst_o,
    output wire dc_axi_arvalid_o,
    input wire dc_axi_arready_i,
    input wire [3:0] dc_axi_rid_i,
    input wire [63:0] dc_axi_rdata_i,
    input wire [1:0] dc_axi_rresp_i,
    input wire dc_axi_rlast_i,
    input wire dc_axi_rvalid_i,
    output wire dc_axi_rready_o,
    output wire [3:0] dc_axi_awid_o,
    output wire [31:0] dc_axi_awaddr_o,
    output wire [7:0] dc_axi_awlen_o,
    output wire [2:0] dc_axi_awsize_o,
    output wire [1:0] dc_axi_awburst_o,
    output wire dc_axi_awvalid_o,
    input wire dc_axi_awready_i,
    output wire [63:0] dc_axi_wdata_o,
    output wire [7:0] dc_axi_wstrb_o,
    output wire dc_axi_wlast_o,
    output wire dc_axi_wvalid_o,
    input wire dc_axi_wready_i,
    input wire [3:0] dc_axi_bid_i,
    input wire [1:0] dc_axi_bresp_i,
    input wire dc_axi_bvalid_i,
    output wire dc_axi_bready_o,

    // Cache control APB slot and its interrupt.
    input wire [11:0] apb_paddr_i,
    input wire apb_psel_i,
    input wire apb_penable_i,
    input wire apb_pwrite_i,
    input wire [31:0] apb_pwdata_i,
    input wire [3:0] apb_pstrb_i,
    output wire apb_pready_o,
    output wire [31:0] apb_prdata_o,
    output wire apb_pslverr_o,
    output wire cache_irq_o,

    // Interrupts, time and observation (spec 4.3).
    input wire irq_meip_i,
    input wire irq_msip_i,
    input wire irq_mtip_i,
    input wire [63:0] mtime_i,
    output wire [63:0] debug_o
);
    // ------------------------------------------------------------------
    // Wires, by producing module.
    // ------------------------------------------------------------------
    // Fetch.
    wire [31:3] f_rr_pc_w;
    wire f_rr_taken_w;
    wire [1:0] f_rr_pos_w;
    wire [31:1] f_rr_target_w;
    wire f_grp_valid_w;
    wire [31:3] f_grp_pc_w;
    wire [63:0] f_grp_data_w;
    wire [1:0] f_grp_first_w;
    wire [1:0] f_grp_last_w;
    wire f_grp_taken_w;
    wire f_grp_err_w;
    wire [4:0] f_grp_ftq_w;
    // I$.
    wire ic_ready_w;
    wire ic_rd_en_w;
    wire [31:0] ic_rd_addr_w;
    wire [31:0] ic_f1_addr_w;
    wire ic_f1_use_w;
    wire ic_hit_w;
    wire [63:0] ic_data_w;
    wire ic_miss_req_w;
    wire [31:0] ic_miss_addr_w;
    wire ic_miss_cacheable_w;
    wire ic_miss_accept_w;
    wire ic_miss_done_w;
    wire ic_miss_err_w;
    wire [63:0] ic_miss_data_w;
    wire ic_miss_event_w;
    wire ic_inv_req_w;
    wire ic_inv_done_w;
    // Align.
    wire [3:0] al_fb_cnt_w;
    wire al_a_valid_w;
    wire [31:0] al_a_instr_w;
    wire [31:1] al_a_pc_w;
    wire [4:0] al_a_ftq_w;
    wire [1:0] al_a_pos_w;
    wire [4:0] al_a_class_w;
    wire al_a_taken_w;
    wire al_a_bad_w;
    wire al_a_err_w;
    wire al_a_err_hi_w;
    wire al_b_valid_w;
    wire [31:0] al_b_instr_w;
    wire [4:0] al_b_ftq_w;
    wire [1:0] al_b_pos_w;
    wire [3:0] al_b_class_w;
    // Rename.
    wire rn_a_take_w;
    wire rn_b_take_w;
    wire rn_ser_valid_w;
    wire rn_ser_illegal_w;
    wire rn_fix_valid_w;
    wire rn_fix_bad_w;
    wire rn_fix_call_w;
    wire [31:1] rn_fix_pc_w;
    wire [4:0] rn_fix_ftq_w;
    wire [1:0] rn_fix_pos_w;
    wire [4:0] rn_sq_tail_w;
    wire rn_init_w;
    wire [5:0] rn_init_reg_w;
    wire dp_a_valid_w;
    wire [31:0] dp_a_instr_w;
    wire dp_a_wr_w;
    wire [4:0] dp_a_rd_w;
    wire [6:0] dp_a_pd_w;
    wire [6:0] dp_a_old_w;
    wire [6:0] dp_a_ps1_w;
    wire [6:0] dp_a_ps2_w;
    wire [1:0] dp_a_ps_v_w;
    wire [1:0] dp_a_unit_w;
    wire dp_a_store_w;
    wire dp_a_three_w;
    wire dp_a_long_w;
    wire dp_a_illegal_w;
    wire [3:0] dp_a_class_w;
    wire [6:0] dp_a_rob_w;
    wire [4:0] dp_a_sq_w;
    wire [4:0] dp_a_ftq_w;
    wire [1:0] dp_a_pos_w;
    wire dp_b_valid_w;
    wire [31:0] dp_b_instr_w;
    wire dp_b_wr_w;
    wire [4:0] dp_b_rd_w;
    wire [6:0] dp_b_pd_w;
    wire [6:0] dp_b_old_w;
    wire [6:0] dp_b_ps1_w;
    wire [6:0] dp_b_ps2_w;
    wire [6:0] dp_b_ps1_map_w;
    wire [6:0] dp_b_ps2_map_w;
    wire [1:0] dp_b_ps_v_w;
    wire [1:0] dp_b_dep_w;
    wire [1:0] dp_b_unit_w;
    wire dp_b_store_w;
    wire dp_b_three_w;
    wire dp_b_long_w;
    wire dp_b_illegal_w;
    wire [3:0] dp_b_class_w;
    wire [6:0] dp_b_rob_w;
    wire [4:0] dp_b_sq_w;
    wire [4:0] dp_b_ftq_w;
    wire [1:0] dp_b_pos_w;
    wire [4:0] dp_ck_w;
    // ROB.
    wire rob_a_exp_w;
    wire rob_b_exp_w;
    wire rob_walk_w;
    wire [1:0] rob_walk_cnt_w;
    wire rob_walk0_wr_w;
    wire [4:0] rob_walk0_rd_w;
    wire [6:0] rob_walk0_old_w;
    wire [1:0] rob_walk0_grp_w;
    wire rob_walk1_wr_w;
    wire [4:0] rob_walk1_rd_w;
    wire [6:0] rob_walk1_old_w;
    wire [1:0] rob_walk1_grp_w;
    wire rob_rec_valid_w;
    wire [1:0] rob_rec_kind_w;
    wire [3:0] rob_rec_cause_w;
    wire [31:0] rob_rec_tval_w;
    wire [4:0] rob_rec_ftq_w;
    wire [1:0] rob_rec_pos_w;
    wire rob_rec_long_w;
    wire rob_rec_call_w;
    wire [6:0] rob_head_w;
    wire [1:0] rob_cm_cnt_w;
    wire rob_free0_valid_w;
    wire [6:0] rob_free0_w;
    wire rob_free1_valid_w;
    wire [6:0] rob_free1_w;
    wire [4:0] rob_head_ftq_w;
    wire [4:0] rob_sq_commit_w;
    wire [6:0] rob_cnt_w;
    // Issue queues.
    wire iq_dp_ready_w;
    wire iq_dp_fire_w;
    wire [2:0] iq_diff_w;
    wire iq_long_go_w;
    wire iq_sd_busy_w;
    wire [1:0] iq_ex_valid_w;
    wire [9:0] iq_ex_pd_w;
    wire [1:0] iq_wb_valid_w;
    wire [9:0] iq_wb_pd_w;
    wire iq_rr0_valid_w;
    wire [83:0] iq_rr0_data_w;
    wire [2:1] iq_rr0_mark_w;
    wire iq_rr1_valid_w;
    wire [65:0] iq_rr1_data_w;
    wire [2:1] iq_rr1_mark_w;
    wire iq_rrm_valid_w;
    wire [47:0] iq_rrm_data_w;
    wire [2:1] iq_rrm_mark_w;
    wire [3:0] iq_int_cnt_w;
    wire [3:0] iq_mem_cnt_w;
    // Register file.
    wire [191:0] prf_rd_data_w;
    // Execute.
    wire [27:0] ex_prf_reg_w;
    wire [4:0] ex_ftq_w;
    wire [31:1] ex_rec_pc_w;
    wire [31:0] ex_ex0_res_w;
    wire [31:0] ex_ex1_res_w;
    wire [31:0] ex_wb0_data_w;
    wire [31:0] ex_wb1_data_w;
    wire ex_done0_valid_w;
    wire [5:0] ex_done0_rob_w;
    wire ex_done0_exp_w;
    wire ex_done1_valid_w;
    wire [5:0] ex_done1_rob_w;
    wire ex_done1_exp_w;
    wire ex_br_valid_w;
    wire [31:1] ex_br_pc_w;
    wire [6:0] ex_br_rob_w;
    wire [4:0] ex_br_ck_w;
    wire ex_trn_valid_w;
    wire [4:0] ex_trn_ftq_w;
    wire [1:0] ex_trn_pos_w;
    wire ex_trn_cond_w;
    wire ex_trn_jalr_w;
    wire ex_trn_call_w;
    wire ex_trn_ret_w;
    wire ex_trn_taken_w;
    wire ex_trn_mispredict_w;
    wire [31:1] ex_trn_target_w;
    wire ex_ck_done_w;
    wire [3:0] ex_ck_done_id_w;
    wire ex_jal_valid_w;
    wire [6:0] ex_jal_rob_w;
    wire [31:1] ex_jal_target_w;
    wire ex_long_busy_w;
    wire ex_long_done_w;
    wire ex_csr_valid_w;
    wire [31:0] ex_csr_instr_w;
    wire [31:0] ex_csr_src_w;
    // CSR and serial control.
    wire csr_ser_go_w;
    wire csr_ser_drop_w;
    wire csr_solo_set_w;
    wire csr_hold_w;
    wire csr_dc_clean_req_w;
    wire csr_ic_inv_req_w;
    wire [31:0] csr_rdata_w;
    wire csr_redir_valid_w;
    wire [31:1] csr_redir_pc_w;
    wire csr_redir_sleep_w;
    wire [4:0] csr_redir_ftq_w;
    wire [1:0] csr_redir_pos_w;
    wire csr_redir_taken_w;
    wire csr_redir_call_w;
    wire csr_wake_w;
    // LSU.
    wire ls_mem_hold_w;
    wire ls_load_hold_w;
    wire [6:0] ls_sd_ps_w;
    wire ls_ag_valid_w;
    wire [5:0] ls_ag_tag_w;
    wire ls_m1_valid_w;
    wire [5:0] ls_m1_tag_w;
    wire ls_m2_valid_w;
    wire [5:0] ls_m2_tag_w;
    wire ls_cf_valid_w;
    wire [5:0] ls_cf_tag_w;
    wire ls_fail_w;
    wire [13:0] ls_prf_reg_w;
    wire ls_lm2_valid_w;
    wire [5:0] ls_lm2_tag_w;
    wire [31:0] ls_lm2_data_w;
    wire ls_lwb_valid_w;
    wire [5:0] ls_lwb_tag_w;
    wire [31:0] ls_lwb_data_w;
    wire ls_wrl_en_w;
    wire ls_done2_valid_w;
    wire [5:0] ls_done2_rob_w;
    wire ls_done2_exp_w;
    wire ls_done2_head_w;
    wire ls_done3_valid_w;
    wire [5:0] ls_done3_rob_w;
    wire ls_done3_exp_w;
    wire ls_flt_valid_w;
    wire [6:0] ls_flt_rob_w;
    wire [3:0] ls_flt_cause_w;
    wire [31:0] ls_flt_addr_w;
    wire [4:0] ls_sq_head_w;
    wire ls_sq_empty_w;
    wire [13:3] ls_lk_addr_w;
    wire ls_lru_en_w;
    wire [8:0] ls_lru_set_w;
    wire ls_lru_way_w;
    wire ls_alloc_w;
    wire [31:5] ls_alloc_line_w;
    wire ls_alloc_way_w;
    wire ls_alloc_dirty_w;
    wire [17:0] ls_alloc_vtag_w;
    wire [8:0] ls_dr_rd_set_w;
    wire ls_dr_wr_w;
    wire ls_dr_way_w;
    wire [10:0] ls_dr_idx_w;
    wire [63:0] ls_dr_data_w;
    wire [7:0] ls_dr_mask_w;
    wire ls_dr_dirty_w;
    wire [17:0] ls_dr_tag_w;
    wire ls_dev_req_w;
    wire ls_dev_store_w;
    wire [31:0] ls_dev_addr_w;
    wire [1:0] ls_dev_size_w;
    wire [31:0] ls_dev_wdata_w;
    wire ls_sq_drained_w;
    wire ls_st_err_w;
    wire [31:0] ls_st_err_addr_w;
    // D$.
    wire dc_steal_w;
    wire [127:0] dc_lk_data_w;
    wire [39:0] dc_lk_tag_w;
    wire dc_lk_lru_w;
    wire dc_tag_we_w;
    wire dc_tw_foreign_w;
    wire dc_alloc_ok_w;
    wire dc_wb_free_w;
    wire [1:0] dc_mr_valid_w;
    wire [53:0] dc_mr_line_w;
    wire [1:0] dc_mr_way_w;
    wire dc_err_valid_w;
    wire [31:5] dc_err_line_w;
    wire [39:0] dc_dr_tag_w;
    wire dc_dev_done_w;
    wire dc_dev_err_w;
    wire [63:0] dc_dev_rdata_w;
    wire dc_fencei_done_w;
    wire dc_maint_w;
    wire dc_drain_block_w;
    wire dc_miss_event_w;
    // Cache control.
    wire maint_req_valid_w;
    wire maint_req_ready_w;
    wire [2:0] maint_cmd_w;
    wire [31:0] maint_addr_w;
    wire [31:0] maint_size_w;
    wire maint_busy_w;
    wire wb_err_w;
    wire [31:0] wb_err_addr_w;

    // ------------------------------------------------------------------
    // Fetch redirect: control (traps, serial instructions, ROB recovery) first, then the
    // EX mispredict, then the rename fix, which also waits for a free training port
    // (spec 5.6.4).
    // ------------------------------------------------------------------
    wire ex_redir_w;
    wire fix_take_w;
    wire f_redir_valid_w;
    wire [31:1] f_redir_pc_w;
    wire [4:0] f_redir_ftq_w;
    wire [1:0] f_redir_pos_w;
    wire f_redir_taken_w;
    wire f_redir_call_w;
    wire f_trn_valid_w;
    wire f_trn_clear_w;
    wire [4:0] f_trn_ftq_w;
    wire [1:0] f_trn_pos_w;
    wire rn_walk_w;
    assign ex_redir_w = ex_br_valid_w && !rob_walk_w;
    assign fix_take_w = rn_fix_valid_w && !csr_redir_valid_w && !ex_redir_w && !ex_trn_valid_w;
    assign f_redir_valid_w = csr_redir_valid_w || ex_redir_w || fix_take_w;
    assign f_redir_pc_w = csr_redir_valid_w ? csr_redir_pc_w : ex_redir_w ? ex_br_pc_w :
        rn_fix_pc_w;
    assign f_redir_ftq_w = csr_redir_valid_w ? csr_redir_ftq_w : ex_redir_w ? ex_trn_ftq_w :
        rn_fix_ftq_w;
    assign f_redir_pos_w = csr_redir_valid_w ? csr_redir_pos_w : ex_redir_w ? ex_trn_pos_w :
        rn_fix_pos_w;
    assign f_redir_taken_w = csr_redir_valid_w ? csr_redir_taken_w :
        ex_redir_w ? ex_trn_taken_w : !rn_fix_bad_w;
    assign f_redir_call_w = csr_redir_valid_w ? csr_redir_call_w :
        ex_redir_w ? ex_trn_call_w : rn_fix_call_w;
    // A false BTB hit found by rename clears its entry through the training port.
    assign f_trn_valid_w = ex_trn_valid_w || (fix_take_w && rn_fix_bad_w);
    assign f_trn_clear_w = !ex_trn_valid_w;
    assign f_trn_ftq_w = ex_trn_valid_w ? ex_trn_ftq_w : rn_fix_ftq_w;
    assign f_trn_pos_w = ex_trn_valid_w ? ex_trn_pos_w : rn_fix_pos_w;
    // Rename takes nothing while a control redirect reaches fetch.
    assign rn_walk_w = rob_walk_w || csr_redir_valid_w;

    // ------------------------------------------------------------------
    // Front end.
    // ------------------------------------------------------------------
    edrv32_cpu3_fetch u_fetch (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .redir_valid_i(f_redir_valid_w),
        .redir_pc_i(f_redir_pc_w),
        .redir_sleep_i(csr_redir_valid_w && csr_redir_sleep_w),
        .redir_ftq_i(f_redir_ftq_w),
        .redir_pos_i(f_redir_pos_w),
        .redir_cond_i(ex_redir_w && ex_trn_cond_w),
        .redir_taken_i(f_redir_taken_w),
        .redir_jalr_i(ex_redir_w && ex_trn_jalr_w),
        .redir_call_i(f_redir_call_w),
        .redir_ret_i(ex_redir_w && ex_trn_ret_w),
        .wake_i(csr_wake_w),
        .trn_valid_i(f_trn_valid_w),
        .trn_clear_i(f_trn_clear_w),
        .trn_ftq_i(f_trn_ftq_w),
        .trn_pos_i(f_trn_pos_w),
        .trn_cond_i(ex_trn_cond_w),
        .trn_jalr_i(ex_trn_jalr_w),
        .trn_call_i(ex_trn_call_w),
        .trn_ret_i(ex_trn_ret_w),
        .trn_taken_i(ex_trn_taken_w),
        .trn_mispredict_i(ex_trn_mispredict_w),
        .trn_target_i(ex_trn_target_w),
        .rr_ftq_i(ex_ftq_w),
        .rr_pc_o(f_rr_pc_w),
        .rr_taken_o(f_rr_taken_w),
        .rr_pos_o(f_rr_pos_w),
        .rr_target_o(f_rr_target_w),
        .head_ftq_i(rob_head_ftq_w),
        .grp_valid_o(f_grp_valid_w),
        .grp_pc_o(f_grp_pc_w),
        .grp_data_o(f_grp_data_w),
        .grp_first_o(f_grp_first_w),
        .grp_last_o(f_grp_last_w),
        .grp_taken_o(f_grp_taken_w),
        .grp_err_o(f_grp_err_w),
        .grp_ftq_o(f_grp_ftq_w),
        .fb_cnt_i(al_fb_cnt_w),
        .ic_ready_i(ic_ready_w),
        .ic_rd_en_o(ic_rd_en_w),
        .ic_rd_addr_o(ic_rd_addr_w),
        .ic_f1_addr_o(ic_f1_addr_w),
        .ic_f1_use_o(ic_f1_use_w),
        .ic_hit_i(ic_hit_w),
        .ic_data_i(ic_data_w),
        .ic_miss_req_o(ic_miss_req_w),
        .ic_miss_addr_o(ic_miss_addr_w),
        .ic_miss_cacheable_o(ic_miss_cacheable_w),
        .ic_miss_accept_i(ic_miss_accept_w),
        .ic_miss_done_i(ic_miss_done_w),
        .ic_miss_err_i(ic_miss_err_w),
        .ic_miss_data_i(ic_miss_data_w)
    );

    edrv32_cpu2_icache u_icache (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .ready_o(ic_ready_w),
        .rd_en_i(ic_rd_en_w),
        .rd_addr_i(ic_rd_addr_w),
        .f1_addr_i(ic_f1_addr_w),
        .f1_use_i(ic_f1_use_w),
        .hit_o(ic_hit_w),
        .data_o(ic_data_w),
        .miss_req_i(ic_miss_req_w),
        .miss_addr_i(ic_miss_addr_w),
        .miss_cacheable_i(ic_miss_cacheable_w),
        .miss_accept_o(ic_miss_accept_w),
        .miss_done_o(ic_miss_done_w),
        .miss_err_o(ic_miss_err_w),
        .miss_data_o(ic_miss_data_w),
        .miss_event_o(ic_miss_event_w),
        .inv_req_i(ic_inv_req_w),
        .inv_done_o(ic_inv_done_w),
        .axi_arid_o(ic_axi_arid_o),
        .axi_araddr_o(ic_axi_araddr_o),
        .axi_arlen_o(ic_axi_arlen_o),
        .axi_arsize_o(ic_axi_arsize_o),
        .axi_arburst_o(ic_axi_arburst_o),
        .axi_arvalid_o(ic_axi_arvalid_o),
        .axi_arready_i(ic_axi_arready_i),
        .axi_rid_i(ic_axi_rid_i),
        .axi_rdata_i(ic_axi_rdata_i),
        .axi_rresp_i(ic_axi_rresp_i),
        .axi_rlast_i(ic_axi_rlast_i),
        .axi_rvalid_i(ic_axi_rvalid_i),
        .axi_rready_o(ic_axi_rready_o)
    );
    assign ic_inv_req_w = csr_ic_inv_req_w;

    edrv32_cpu3_align u_align (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .flush_i(f_redir_valid_w),
        .grp_valid_i(f_grp_valid_w),
        .grp_pc_i(f_grp_pc_w),
        .grp_data_i(f_grp_data_w),
        .grp_first_i(f_grp_first_w),
        .grp_last_i(f_grp_last_w),
        .grp_taken_i(f_grp_taken_w),
        .grp_err_i(f_grp_err_w),
        .grp_ftq_i(f_grp_ftq_w),
        .fb_cnt_o(al_fb_cnt_w),
        .a_valid_o(al_a_valid_w),
        .a_instr_o(al_a_instr_w),
        .a_pc_o(al_a_pc_w),
        .a_ftq_o(al_a_ftq_w),
        .a_pos_o(al_a_pos_w),
        .a_class_o(al_a_class_w),
        .a_taken_o(al_a_taken_w),
        .a_bad_o(al_a_bad_w),
        .a_err_o(al_a_err_w),
        .a_err_hi_o(al_a_err_hi_w),
        .b_valid_o(al_b_valid_w),
        .b_instr_o(al_b_instr_w),
        .b_ftq_o(al_b_ftq_w),
        .b_pos_o(al_b_pos_w),
        .b_class_o(al_b_class_w),
        .a_take_i(rn_a_take_w),
        .b_take_i(rn_b_take_w)
    );

    // ------------------------------------------------------------------
    // Rename, ROB, issue queues and register file.
    // ------------------------------------------------------------------
    edrv32_cpu3_rename u_rename (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .a_valid_i(al_a_valid_w),
        .a_instr_i(al_a_instr_w),
        .a_pc_i(al_a_pc_w),
        .a_ftq_i(al_a_ftq_w),
        .a_pos_i(al_a_pos_w),
        .a_class_i(al_a_class_w[3:0]),
        .a_serial_i(al_a_class_w[4]),
        .a_taken_i(al_a_taken_w),
        .a_bad_i(al_a_bad_w),
        .a_err_i(al_a_err_w),
        .b_valid_i(al_b_valid_w),
        .b_instr_i(al_b_instr_w),
        .b_ftq_i(al_b_ftq_w),
        .b_pos_i(al_b_pos_w),
        .b_class_i(al_b_class_w),
        .a_take_o(rn_a_take_w),
        .b_take_o(rn_b_take_w),
        .hold_i(csr_hold_w),
        .ser_valid_o(rn_ser_valid_w),
        .ser_illegal_o(rn_ser_illegal_w),
        .ser_go_i(csr_ser_go_w),
        .ser_drop_i(csr_ser_drop_w),
        .solo_set_i(csr_solo_set_w),
        .fix_valid_o(rn_fix_valid_w),
        .fix_bad_o(rn_fix_bad_w),
        .fix_call_o(rn_fix_call_w),
        .fix_pc_o(rn_fix_pc_w),
        .fix_ftq_o(rn_fix_ftq_w),
        .fix_pos_o(rn_fix_pos_w),
        .fix_take_i(fix_take_w),
        .redir_valid_i(ex_redir_w),
        .redir_rob_i(ex_br_rob_w),
        .redir_ck_i(ex_br_ck_w),
        .ck_done_i(ex_ck_done_w),
        .ck_done_id_i(ex_ck_done_id_w),
        .walk_i(rn_walk_w),
        .walk_cnt_i(rob_walk_cnt_w),
        .walk0_wr_i(rob_walk0_wr_w),
        .walk0_rd_i(rob_walk0_rd_w),
        .walk0_old_i(rob_walk0_old_w),
        .walk0_grp_i(rob_walk0_grp_w),
        .walk1_wr_i(rob_walk1_wr_w),
        .walk1_rd_i(rob_walk1_rd_w),
        .walk1_old_i(rob_walk1_old_w),
        .walk1_grp_i(rob_walk1_grp_w),
        .free0_valid_i(rob_free0_valid_w),
        .free0_i(rob_free0_w),
        .free1_valid_i(rob_free1_valid_w),
        .free1_i(rob_free1_w),
        .rob_head_i(rob_head_w),
        .sq_commit_i(rob_sq_commit_w),
        .sq_head_i(ls_sq_head_w),
        .sq_tail_o(rn_sq_tail_w),
        .init_o(rn_init_w),
        .init_reg_o(rn_init_reg_w),
        .iq_diff_i(iq_diff_w),
        .dp_ready_i(iq_dp_ready_w),
        .dp_a_valid_o(dp_a_valid_w),
        .dp_a_instr_o(dp_a_instr_w),
        .dp_a_wr_o(dp_a_wr_w),
        .dp_a_rd_o(dp_a_rd_w),
        .dp_a_pd_o(dp_a_pd_w),
        .dp_a_old_o(dp_a_old_w),
        .dp_a_ps1_o(dp_a_ps1_w),
        .dp_a_ps2_o(dp_a_ps2_w),
        .dp_a_ps_v_o(dp_a_ps_v_w),
        .dp_a_unit_o(dp_a_unit_w),
        .dp_a_store_o(dp_a_store_w),
        .dp_a_three_o(dp_a_three_w),
        .dp_a_long_o(dp_a_long_w),
        .dp_a_illegal_o(dp_a_illegal_w),
        .dp_a_class_o(dp_a_class_w),
        .dp_a_rob_o(dp_a_rob_w),
        .dp_a_sq_o(dp_a_sq_w),
        .dp_a_ftq_o(dp_a_ftq_w),
        .dp_a_pos_o(dp_a_pos_w),
        .dp_b_valid_o(dp_b_valid_w),
        .dp_b_instr_o(dp_b_instr_w),
        .dp_b_wr_o(dp_b_wr_w),
        .dp_b_rd_o(dp_b_rd_w),
        .dp_b_pd_o(dp_b_pd_w),
        .dp_b_old_o(dp_b_old_w),
        .dp_b_ps1_o(dp_b_ps1_w),
        .dp_b_ps2_o(dp_b_ps2_w),
        .dp_b_ps1_map_o(dp_b_ps1_map_w),
        .dp_b_ps2_map_o(dp_b_ps2_map_w),
        .dp_b_ps_v_o(dp_b_ps_v_w),
        .dp_b_dep_o(dp_b_dep_w),
        .dp_b_unit_o(dp_b_unit_w),
        .dp_b_store_o(dp_b_store_w),
        .dp_b_three_o(dp_b_three_w),
        .dp_b_long_o(dp_b_long_w),
        .dp_b_illegal_o(dp_b_illegal_w),
        .dp_b_class_o(dp_b_class_w),
        .dp_b_rob_o(dp_b_rob_w),
        .dp_b_sq_o(dp_b_sq_w),
        .dp_b_ftq_o(dp_b_ftq_w),
        .dp_b_pos_o(dp_b_pos_w),
        .dp_ck_o(dp_ck_w)
    );

    edrv32_cpu3_rob u_rob (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .dp_fire_i(iq_dp_fire_w),
        .dp_a_valid_i(dp_a_valid_w),
        .dp_a_wr_i(dp_a_wr_w),
        .dp_a_rd_i(dp_a_rd_w),
        .dp_a_old_i(dp_a_old_w),
        .dp_a_unit_i(dp_a_unit_w),
        .dp_a_store_i(dp_a_store_w),
        // The ROB long bit is the 32-bit width (class bit 0), not the latency class.
        .dp_a_long_i(dp_a_class_w[0]),
        .dp_a_illegal_i(dp_a_illegal_w),
        .dp_a_rob_i(dp_a_rob_w),
        .dp_a_ftq_i(dp_a_ftq_w),
        .dp_a_pos_i(dp_a_pos_w),
        .dp_b_valid_i(dp_b_valid_w),
        .dp_b_wr_i(dp_b_wr_w),
        .dp_b_rd_i(dp_b_rd_w),
        .dp_b_old_i(dp_b_old_w),
        .dp_b_unit_i(dp_b_unit_w),
        .dp_b_store_i(dp_b_store_w),
        .dp_b_long_i(dp_b_class_w[0]),
        .dp_b_illegal_i(dp_b_illegal_w),
        .dp_b_rob_i(dp_b_rob_w),
        .dp_b_ftq_i(dp_b_ftq_w),
        .dp_b_pos_i(dp_b_pos_w),
        .dp_a_exp_o(rob_a_exp_w),
        .dp_b_exp_o(rob_b_exp_w),
        .done_valid_i({ls_done3_valid_w, ls_done2_valid_w, ex_done1_valid_w,
            ex_done0_valid_w}),
        .done0_rob_i(ex_done0_rob_w),
        .done1_rob_i(ex_done1_rob_w),
        .done2_rob_i(ls_done2_rob_w),
        .done3_rob_i(ls_done3_rob_w),
        .done_exp_i({ls_done3_exp_w, ls_done2_exp_w, ex_done1_exp_w, ex_done0_exp_w}),
        .done2_head_i(ls_done2_head_w),
        .redir_valid_i(ex_redir_w),
        .redir_rob_i(ex_br_rob_w),
        .jal_valid_i(ex_jal_valid_w),
        .jal_rob_i(ex_jal_rob_w),
        .jal_target_i(ex_jal_target_w),
        .flt_valid_i(ls_flt_valid_w),
        .flt_rob_i(ls_flt_rob_w),
        .flt_cause_i(ls_flt_cause_w),
        .flt_addr_i(ls_flt_addr_w),
        .walk_o(rob_walk_w),
        .walk_cnt_o(rob_walk_cnt_w),
        .walk0_wr_o(rob_walk0_wr_w),
        .walk0_rd_o(rob_walk0_rd_w),
        .walk0_old_o(rob_walk0_old_w),
        .walk0_grp_o(rob_walk0_grp_w),
        .walk1_wr_o(rob_walk1_wr_w),
        .walk1_rd_o(rob_walk1_rd_w),
        .walk1_old_o(rob_walk1_old_w),
        .walk1_grp_o(rob_walk1_grp_w),
        .rec_valid_o(rob_rec_valid_w),
        .rec_kind_o(rob_rec_kind_w),
        .rec_cause_o(rob_rec_cause_w),
        .rec_tval_o(rob_rec_tval_w),
        .rec_ftq_o(rob_rec_ftq_w),
        .rec_pos_o(rob_rec_pos_w),
        .rec_long_o(rob_rec_long_w),
        .rec_call_o(rob_rec_call_w),
        .rob_head_o(rob_head_w),
        .cm_cnt_o(rob_cm_cnt_w),
        .free0_valid_o(rob_free0_valid_w),
        .free0_o(rob_free0_w),
        .free1_valid_o(rob_free1_valid_w),
        .free1_o(rob_free1_w),
        .head_ftq_o(rob_head_ftq_w),
        .sq_commit_o(rob_sq_commit_w),
        .rob_cnt_o(rob_cnt_w)
    );

    edrv32_cpu3_iq u_iq (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .dp_a_valid_i(dp_a_valid_w),
        .dp_a_instr_i(dp_a_instr_w),
        .dp_a_wr_i(dp_a_wr_w),
        .dp_a_pd_i(dp_a_pd_w),
        .dp_a_ps1_i(dp_a_ps1_w),
        .dp_a_ps2_i(dp_a_ps2_w),
        .dp_a_ps_v_i(dp_a_ps_v_w),
        .dp_a_unit_i(dp_a_unit_w),
        .dp_a_store_i(dp_a_store_w),
        .dp_a_three_i(dp_a_three_w),
        .dp_a_long_i(dp_a_long_w),
        .dp_a_class_i(dp_a_class_w),
        .dp_a_rob_i(dp_a_rob_w),
        .dp_a_exp_i(rob_a_exp_w),
        .dp_a_sq_i(dp_a_sq_w),
        .dp_a_ftq_i(dp_a_ftq_w),
        .dp_a_pos_i(dp_a_pos_w),
        .dp_b_valid_i(dp_b_valid_w),
        .dp_b_instr_i(dp_b_instr_w),
        .dp_b_wr_i(dp_b_wr_w),
        .dp_b_pd_i(dp_b_pd_w),
        .dp_b_ps1_i(dp_b_ps1_w),
        .dp_b_ps2_i(dp_b_ps2_w),
        .dp_b_ps1_map_i(dp_b_ps1_map_w),
        .dp_b_ps2_map_i(dp_b_ps2_map_w),
        .dp_b_ps_v_i(dp_b_ps_v_w),
        .dp_b_dep_i(dp_b_dep_w),
        .dp_b_unit_i(dp_b_unit_w),
        .dp_b_store_i(dp_b_store_w),
        .dp_b_three_i(dp_b_three_w),
        .dp_b_long_i(dp_b_long_w),
        .dp_b_class_i(dp_b_class_w),
        .dp_b_rob_i(dp_b_rob_w),
        .dp_b_exp_i(rob_b_exp_w),
        .dp_b_sq_i(dp_b_sq_w),
        .dp_b_ftq_i(dp_b_ftq_w),
        .dp_b_pos_i(dp_b_pos_w),
        .dp_ck_i(dp_ck_w),
        .dp_ready_o(iq_dp_ready_w),
        .dp_fire_o(iq_dp_fire_w),
        .iq_diff_o(iq_diff_w),
        .redir_valid_i(ex_redir_w),
        .redir_rob_i(ex_br_rob_w),
        .walk_i(rob_walk_w),
        .ag_valid_i(ls_ag_valid_w),
        .ag_tag_i(ls_ag_tag_w),
        .m1_valid_i(ls_m1_valid_w),
        .m1_tag_i(ls_m1_tag_w),
        .m2_valid_i(ls_m2_valid_w),
        .m2_tag_i(ls_m2_tag_w),
        .cf_valid_i(ls_cf_valid_w),
        .cf_tag_i(ls_cf_tag_w),
        .fail_i(ls_fail_w),
        .mem_hold_i(ls_mem_hold_w),
        .load_hold_i(ls_load_hold_w),
        .long_busy_i(ex_long_busy_w),
        .long_done_i(ex_long_done_w),
        .long_go_o(iq_long_go_w),
        .init_i(rn_init_w),
        .init_reg_i(rn_init_reg_w),
        .sd_ps_i(ls_sd_ps_w),
        .sd_busy_o(iq_sd_busy_w),
        .ex_valid_o(iq_ex_valid_w),
        .ex_pd_o(iq_ex_pd_w),
        .wb_valid_o(iq_wb_valid_w),
        .wb_pd_o(iq_wb_pd_w),
        .rr0_valid_o(iq_rr0_valid_w),
        .rr0_data_o(iq_rr0_data_w),
        .rr0_mark_o(iq_rr0_mark_w),
        .rr1_valid_o(iq_rr1_valid_w),
        .rr1_data_o(iq_rr1_data_w),
        .rr1_mark_o(iq_rr1_mark_w),
        .rrm_valid_o(iq_rrm_valid_w),
        .rrm_data_o(iq_rrm_data_w),
        .rrm_mark_o(iq_rrm_mark_w),
        .int_cnt_o(iq_int_cnt_w),
        .mem_cnt_o(iq_mem_cnt_w)
    );

    edrv32_cpu3_prf u_prf (
        .clk_i(clk_i),
        .wr0_en_i(iq_wb_valid_w[0]),
        .wr0_reg_i(iq_wb_pd_w[4:0]),
        .wr0_data_i(ex_wb0_data_w),
        .wr1_en_i(iq_wb_valid_w[1]),
        .wr1_reg_i(iq_wb_pd_w[9:5]),
        .wr1_data_i(ex_wb1_data_w),
        .wrl_en_i(ls_wrl_en_w),
        .wrl_reg_i(ls_lwb_tag_w),
        .wrl_data_i(ls_lwb_data_w),
        .rd_reg_i({ls_prf_reg_w, ex_prf_reg_w}),
        .rd_data_o(prf_rd_data_w)
    );

    // ------------------------------------------------------------------
    // Execute, CSR and serial control.
    // ------------------------------------------------------------------
    edrv32_cpu3_exec u_exec (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .rr0_valid_i(iq_rr0_valid_w),
        .rr0_data_i(iq_rr0_data_w),
        .rr0_mark_i(iq_rr0_mark_w),
        .rr1_valid_i(iq_rr1_valid_w),
        .rr1_data_i(iq_rr1_data_w),
        .rr1_mark_i(iq_rr1_mark_w),
        .fail_i(ls_fail_w),
        .walk_i(rob_walk_w),
        .ex_valid_i(iq_ex_valid_w),
        .ex_pd_i(iq_ex_pd_w),
        .wb_valid_i(iq_wb_valid_w),
        .wb_pd_i(iq_wb_pd_w),
        .lm2_valid_i(ls_lm2_valid_w),
        .lm2_tag_i(ls_lm2_tag_w),
        .lm2_data_i(ls_lm2_data_w),
        .lwb_valid_i(ls_lwb_valid_w),
        .lwb_tag_i(ls_lwb_tag_w),
        .lwb_data_i(ls_lwb_data_w),
        .prf_reg_o(ex_prf_reg_w),
        .prf_data_i(prf_rd_data_w[127:0]),
        .ftq_o(ex_ftq_w),
        .ftq_pc_i(f_rr_pc_w),
        .ftq_taken_i(f_rr_taken_w),
        .ftq_pos_i(f_rr_pos_w),
        .ftq_target_i(f_rr_target_w),
        .rec_ftq_i(rob_rec_ftq_w),
        .rec_pos_i(rob_rec_pos_w),
        .rec_long_i(rob_rec_long_w),
        .rec_pc_o(ex_rec_pc_w),
        .ex0_res_o(ex_ex0_res_w),
        .ex1_res_o(ex_ex1_res_w),
        .wb0_data_o(ex_wb0_data_w),
        .wb1_data_o(ex_wb1_data_w),
        .done0_valid_o(ex_done0_valid_w),
        .done0_rob_o(ex_done0_rob_w),
        .done0_exp_o(ex_done0_exp_w),
        .done1_valid_o(ex_done1_valid_w),
        .done1_rob_o(ex_done1_rob_w),
        .done1_exp_o(ex_done1_exp_w),
        .br_valid_o(ex_br_valid_w),
        .br_pc_o(ex_br_pc_w),
        .br_rob_o(ex_br_rob_w),
        .br_ck_o(ex_br_ck_w),
        .trn_valid_o(ex_trn_valid_w),
        .trn_ftq_o(ex_trn_ftq_w),
        .trn_pos_o(ex_trn_pos_w),
        .trn_cond_o(ex_trn_cond_w),
        .trn_jalr_o(ex_trn_jalr_w),
        .trn_call_o(ex_trn_call_w),
        .trn_ret_o(ex_trn_ret_w),
        .trn_taken_o(ex_trn_taken_w),
        .trn_mispredict_o(ex_trn_mispredict_w),
        .trn_target_o(ex_trn_target_w),
        .ck_done_o(ex_ck_done_w),
        .ck_done_id_o(ex_ck_done_id_w),
        .jal_valid_o(ex_jal_valid_w),
        .jal_rob_o(ex_jal_rob_w),
        .jal_target_o(ex_jal_target_w),
        .long_busy_o(ex_long_busy_w),
        .long_done_o(ex_long_done_w),
        .long_go_i(iq_long_go_w),
        .csr_valid_o(ex_csr_valid_w),
        .csr_instr_o(ex_csr_instr_w),
        .csr_src_o(ex_csr_src_w),
        .csr_rdata_i(csr_rdata_w)
    );

    edrv32_cpu3_csr u_csr (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .ser_valid_i(rn_ser_valid_w),
        .ser_illegal_i(rn_ser_illegal_w),
        .a_instr_i(al_a_instr_w),
        .a_pc_i(al_a_pc_w),
        .a_long_i(al_a_class_w[0]),
        .a_ftq_i(al_a_ftq_w),
        .a_pos_i(al_a_pos_w),
        .a_err_i(al_a_err_w),
        .a_err_hi_i(al_a_err_hi_w),
        .a_take_i(rn_a_take_w),
        .ser_go_o(csr_ser_go_w),
        .ser_drop_o(csr_ser_drop_w),
        .solo_set_o(csr_solo_set_w),
        .hold_o(csr_hold_w),
        .rec_valid_i(rob_rec_valid_w),
        .rec_kind_i(rob_rec_kind_w),
        .rec_cause_i(rob_rec_cause_w),
        .rec_tval_i(rob_rec_tval_w),
        .rec_ftq_i(rob_rec_ftq_w),
        .rec_pos_i(rob_rec_pos_w),
        .rec_call_i(rob_rec_call_w),
        .rec_pc_i(ex_rec_pc_w),
        .sq_empty_i(ls_sq_empty_w),
        .dc_clean_req_o(csr_dc_clean_req_w),
        .dc_clean_done_i(dc_fencei_done_w),
        .ic_inv_req_o(csr_ic_inv_req_w),
        .ic_inv_done_i(ic_inv_done_w),
        .csr_valid_i(ex_csr_valid_w),
        .csr_instr_i(ex_csr_instr_w),
        .csr_src_i(ex_csr_src_w),
        .csr_rdata_o(csr_rdata_w),
        .retire_count_i(rob_cm_cnt_w),
        .irq_meip_i(irq_meip_i),
        .irq_msip_i(irq_msip_i),
        .irq_mtip_i(irq_mtip_i),
        .mtime_i(mtime_i),
        .redir_valid_o(csr_redir_valid_w),
        .redir_pc_o(csr_redir_pc_w),
        .redir_sleep_o(csr_redir_sleep_w),
        .redir_ftq_o(csr_redir_ftq_w),
        .redir_pos_o(csr_redir_pos_w),
        .redir_taken_o(csr_redir_taken_w),
        .redir_call_o(csr_redir_call_w),
        .wake_o(csr_wake_w)
    );

    // ------------------------------------------------------------------
    // Load/store unit, D$ and cache control.
    // ------------------------------------------------------------------
    edrv32_cpu3_lsu u_lsu (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .dp_fire_i(iq_dp_fire_w),
        .dp_a_valid_i(dp_a_valid_w),
        .dp_a_store_i(dp_a_store_w),
        .dp_a_sq_i(dp_a_sq_w),
        .dp_a_rob_i(dp_a_rob_w),
        .dp_a_exp_i(rob_a_exp_w),
        .dp_a_ps2_i(dp_a_ps2_w),
        .dp_a_ps2_v_i(dp_a_ps_v_w[1]),
        .dp_b_valid_i(dp_b_valid_w),
        .dp_b_store_i(dp_b_store_w),
        .dp_b_sq_i(dp_b_sq_w),
        .dp_b_rob_i(dp_b_rob_w),
        .dp_b_exp_i(rob_b_exp_w),
        .dp_b_ps2_i(dp_b_ps2_w),
        .dp_b_ps2_v_i(dp_b_ps_v_w[1]),
        .rrm_valid_i(iq_rrm_valid_w),
        .rrm_data_i(iq_rrm_data_w),
        .rrm_mark_i(iq_rrm_mark_w),
        .mem_hold_o(ls_mem_hold_w),
        .load_hold_o(ls_load_hold_w),
        .sd_ps_o(ls_sd_ps_w),
        .sd_busy_i(iq_sd_busy_w),
        .ag_valid_o(ls_ag_valid_w),
        .ag_tag_o(ls_ag_tag_w),
        .m1_valid_o(ls_m1_valid_w),
        .m1_tag_o(ls_m1_tag_w),
        .m2_valid_o(ls_m2_valid_w),
        .m2_tag_o(ls_m2_tag_w),
        .cf_valid_o(ls_cf_valid_w),
        .cf_tag_o(ls_cf_tag_w),
        .fail_o(ls_fail_w),
        .prf_reg_o(ls_prf_reg_w),
        .prf_data_i(prf_rd_data_w[191:128]),
        .ex_valid_i(iq_ex_valid_w),
        .ex_pd_i(iq_ex_pd_w),
        .wb_valid_i(iq_wb_valid_w),
        .wb_pd_i(iq_wb_pd_w),
        .ex0_res_i(ex_ex0_res_w),
        .ex1_res_i(ex_ex1_res_w),
        .wb0_data_i(ex_wb0_data_w),
        .wb1_data_i(ex_wb1_data_w),
        .lm2_valid_o(ls_lm2_valid_w),
        .lm2_tag_o(ls_lm2_tag_w),
        .lm2_data_o(ls_lm2_data_w),
        .lwb_valid_o(ls_lwb_valid_w),
        .lwb_tag_o(ls_lwb_tag_w),
        .lwb_data_o(ls_lwb_data_w),
        .wrl_en_o(ls_wrl_en_w),
        .redir_valid_i(ex_redir_w),
        .redir_rob_i(ex_br_rob_w),
        .walk_i(rob_walk_w),
        .done2_valid_o(ls_done2_valid_w),
        .done2_rob_o(ls_done2_rob_w),
        .done2_exp_o(ls_done2_exp_w),
        .done2_head_o(ls_done2_head_w),
        .done3_valid_o(ls_done3_valid_w),
        .done3_rob_o(ls_done3_rob_w),
        .done3_exp_o(ls_done3_exp_w),
        .flt_valid_o(ls_flt_valid_w),
        .flt_rob_o(ls_flt_rob_w),
        .flt_cause_o(ls_flt_cause_w),
        .flt_addr_o(ls_flt_addr_w),
        .rob_head_i(rob_head_w),
        .sq_commit_i(rob_sq_commit_w),
        .sq_tail_i(rn_sq_tail_w),
        .sq_head_o(ls_sq_head_w),
        .sq_empty_o(ls_sq_empty_w),
        .lk_addr_o(ls_lk_addr_w),
        .steal_i(dc_steal_w),
        .lk_data_i(dc_lk_data_w),
        .lk_tag_i(dc_lk_tag_w),
        .lk_lru_i(dc_lk_lru_w),
        .tag_we_i(dc_tag_we_w),
        .tw_foreign_i(dc_tw_foreign_w),
        .lru_en_o(ls_lru_en_w),
        .lru_set_o(ls_lru_set_w),
        .lru_way_o(ls_lru_way_w),
        .alloc_o(ls_alloc_w),
        .alloc_line_o(ls_alloc_line_w),
        .alloc_way_o(ls_alloc_way_w),
        .alloc_dirty_o(ls_alloc_dirty_w),
        .alloc_vtag_o(ls_alloc_vtag_w),
        .alloc_ok_i(dc_alloc_ok_w),
        .wb_free_i(dc_wb_free_w),
        .mr_valid_i(dc_mr_valid_w),
        .mr_line_i(dc_mr_line_w),
        .mr_way_i(dc_mr_way_w),
        .err_valid_i(dc_err_valid_w),
        .err_line_i(dc_err_line_w),
        .dr_rd_set_o(ls_dr_rd_set_w),
        .dr_tag_i(dc_dr_tag_w),
        .dr_wr_o(ls_dr_wr_w),
        .dr_way_o(ls_dr_way_w),
        .dr_idx_o(ls_dr_idx_w),
        .dr_data_o(ls_dr_data_w),
        .dr_mask_o(ls_dr_mask_w),
        .dr_dirty_o(ls_dr_dirty_w),
        .dr_tag_o(ls_dr_tag_w),
        .dev_req_o(ls_dev_req_w),
        .dev_store_o(ls_dev_store_w),
        .dev_addr_o(ls_dev_addr_w),
        .dev_size_o(ls_dev_size_w),
        .dev_wdata_o(ls_dev_wdata_w),
        .dev_done_i(dc_dev_done_w),
        .dev_err_i(dc_dev_err_w),
        .dev_rdata_i(dc_dev_rdata_w),
        .maint_i(dc_maint_w),
        .drain_block_i(dc_drain_block_w),
        .sq_drained_o(ls_sq_drained_w),
        .st_err_o(ls_st_err_w),
        .st_err_addr_o(ls_st_err_addr_w)
    );

    edrv32_cpu3_dcache u_dcache (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .lk_addr_i(ls_lk_addr_w),
        .steal_o(dc_steal_w),
        .lk_data_o(dc_lk_data_w),
        .lk_tag_o(dc_lk_tag_w),
        .lk_lru_o(dc_lk_lru_w),
        .tag_we_o(dc_tag_we_w),
        .tw_foreign_o(dc_tw_foreign_w),
        .lru_en_i(ls_lru_en_w),
        .lru_set_i(ls_lru_set_w),
        .lru_way_i(ls_lru_way_w),
        .alloc_i(ls_alloc_w),
        .alloc_line_i(ls_alloc_line_w),
        .alloc_way_i(ls_alloc_way_w),
        .alloc_dirty_i(ls_alloc_dirty_w),
        .alloc_vtag_i(ls_alloc_vtag_w),
        .alloc_ok_o(dc_alloc_ok_w),
        .wb_free_o(dc_wb_free_w),
        .mr_valid_o(dc_mr_valid_w),
        .mr_line_o(dc_mr_line_w),
        .mr_way_o(dc_mr_way_w),
        .walk_i(rob_walk_w),
        .err_valid_o(dc_err_valid_w),
        .err_line_o(dc_err_line_w),
        .dr_rd_set_i(ls_dr_rd_set_w),
        .dr_tag_o(dc_dr_tag_w),
        .dr_wr_i(ls_dr_wr_w),
        .dr_way_i(ls_dr_way_w),
        .dr_idx_i(ls_dr_idx_w),
        .dr_data_i(ls_dr_data_w),
        .dr_mask_i(ls_dr_mask_w),
        .dr_dirty_i(ls_dr_dirty_w),
        .dr_tag_i(ls_dr_tag_w),
        .dev_req_i(ls_dev_req_w),
        .dev_store_i(ls_dev_store_w),
        .dev_addr_i(ls_dev_addr_w),
        .dev_size_i(ls_dev_size_w),
        .dev_wdata_i(ls_dev_wdata_w),
        .dev_done_o(dc_dev_done_w),
        .dev_err_o(dc_dev_err_w),
        .dev_rdata_o(dc_dev_rdata_w),
        .maint_req_valid_i(maint_req_valid_w),
        .maint_req_ready_o(maint_req_ready_w),
        .maint_cmd_i(maint_cmd_w),
        .maint_addr_i(maint_addr_w),
        .maint_size_i(maint_size_w),
        .maint_busy_o(maint_busy_w),
        .fencei_req_i(csr_dc_clean_req_w),
        .fencei_done_o(dc_fencei_done_w),
        .sq_drained_i(ls_sq_drained_w),
        .maint_o(dc_maint_w),
        .drain_block_o(dc_drain_block_w),
        .wb_err_o(wb_err_w),
        .wb_err_addr_o(wb_err_addr_w),
        .st_err_i(ls_st_err_w),
        .st_err_addr_i(ls_st_err_addr_w),
        .miss_event_o(dc_miss_event_w),
        .axi_arid_o(dc_axi_arid_o),
        .axi_araddr_o(dc_axi_araddr_o),
        .axi_arlen_o(dc_axi_arlen_o),
        .axi_arsize_o(dc_axi_arsize_o),
        .axi_arburst_o(dc_axi_arburst_o),
        .axi_arvalid_o(dc_axi_arvalid_o),
        .axi_arready_i(dc_axi_arready_i),
        .axi_rid_i(dc_axi_rid_i),
        .axi_rdata_i(dc_axi_rdata_i),
        .axi_rresp_i(dc_axi_rresp_i),
        .axi_rlast_i(dc_axi_rlast_i),
        .axi_rvalid_i(dc_axi_rvalid_i),
        .axi_rready_o(dc_axi_rready_o),
        .axi_awid_o(dc_axi_awid_o),
        .axi_awaddr_o(dc_axi_awaddr_o),
        .axi_awlen_o(dc_axi_awlen_o),
        .axi_awsize_o(dc_axi_awsize_o),
        .axi_awburst_o(dc_axi_awburst_o),
        .axi_awvalid_o(dc_axi_awvalid_o),
        .axi_awready_i(dc_axi_awready_i),
        .axi_wdata_o(dc_axi_wdata_o),
        .axi_wstrb_o(dc_axi_wstrb_o),
        .axi_wlast_o(dc_axi_wlast_o),
        .axi_wvalid_o(dc_axi_wvalid_o),
        .axi_wready_i(dc_axi_wready_i),
        .axi_bid_i(dc_axi_bid_i),
        .axi_bresp_i(dc_axi_bresp_i),
        .axi_bvalid_i(dc_axi_bvalid_i),
        .axi_bready_o(dc_axi_bready_o)
    );

    edrv32_cpu2_cache_ctrl u_cache_ctrl (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .apb_paddr_i(apb_paddr_i),
        .apb_psel_i(apb_psel_i),
        .apb_penable_i(apb_penable_i),
        .apb_pwrite_i(apb_pwrite_i),
        .apb_pwdata_i(apb_pwdata_i),
        .apb_pstrb_i(apb_pstrb_i),
        .apb_pready_o(apb_pready_o),
        .apb_prdata_o(apb_prdata_o),
        .apb_pslverr_o(apb_pslverr_o),
        .maint_req_valid_o(maint_req_valid_w),
        .maint_req_ready_i(maint_req_ready_w),
        .maint_cmd_o(maint_cmd_w),
        .maint_addr_o(maint_addr_w),
        .maint_size_o(maint_size_w),
        .maint_busy_i(maint_busy_w),
        .wb_err_i(wb_err_w),
        .wb_err_addr_i(wb_err_addr_w),
        .cache_irq_o(cache_irq_o)
    );

    // ------------------------------------------------------------------
    // Observation (spec 4.3).
    // ------------------------------------------------------------------
    assign debug_o = {43'b0, dc_miss_event_w, ic_miss_event_w, ls_fail_w, csr_redir_valid_w,
        ex_redir_w, rob_cm_cnt_w == 2'd2, rob_cm_cnt_w != 2'd0, iq_mem_cnt_w, iq_int_cnt_w,
        rob_cnt_w[6] ? 6'd63 : rob_cnt_w[5:0]};
endmodule
