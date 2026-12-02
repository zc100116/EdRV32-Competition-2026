// File: edrv32_cpu2_top.v
// Spec: cpu-v2-spec 1, 3.9, 3.11; design 2026-11-30-cpu2-rewrite-microarch.
// Description: CPU v2 IP top: frontend with I$, IB and in-order backend selected by
// ISSUE_WIDTH, D$ and cache control.
// Clock domain: clk_sys.
module edrv32_cpu2_top #(
    parameter ISSUE_WIDTH = 1,
    parameter [31:0] FPU_FORMAT = "NONE"
) (
    input wire clk_i,
    input wire rst_n_i,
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
    input wire irq_meip_i,
    input wire irq_msip_i,
    input wire irq_mtip_i,
    input wire [63:0] mtime_i,
    output wire [63:0] debug_o
);

    // ------------------------------------------------------------------
    // Frontend <-> IB and backend.
    // ------------------------------------------------------------------
    wire grp_valid_w;
    wire [216:0] grp_w;
    wire [3:0] ib_cnt_w;
    wire [4:0] ib_level_w;
    wire redir_valid_w;
    wire [31:0] redir_pc_w;
    wire redir_sleep_w;
    wire irq_wake_w;
    wire bpu_valid_w;
    wire [31:0] bpu_pc_w;
    wire [113:0] bpu_bp_w;
    wire bpu_cond_w;
    wire bpu_jump_w;
    wire bpu_jalr_w;
    wire bpu_call_w;
    wire bpu_ret_w;
    wire bpu_taken_w;
    wire [31:0] bpu_target_w;
    wire bpu_mispredict_w;
    wire [7:0] fe_debug_w;

    // Frontend <-> I$.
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

    // Backend <-> D$.
    wire [31:0] dc_d_addr_w;
    wire [2:0] dc_d_funct3_w;
    wire dc_d_go_w;
    wire dc_d_port_ok_w;
    wire dc_e_port_w;
    wire dc_e_valid_w;
    wire [31:0] dc_e_addr_w;
    wire [2:0] dc_e_funct3_w;
    wire dc_e_store_w;
    wire dc_e_fire_w;
    wire [31:2] dc_e_early_addr_w;
    wire dc_e_hit_w;
    wire [31:0] dc_e_data_w;
    wire dc_m_store_w;
    wire [31:0] dc_m_addr_w;
    wire dc_w_store_w;
    wire [31:0] dc_w_addr_w;
    wire dc_m_hit_w;
    wire dc_m_way_w;
    wire [31:0] dc_m_data_w;
    wire dc_hold_w;
    wire dc_w_req_w;
    wire dc_w_cacheable_w;
    wire [31:0] dc_w_req_addr_w;
    wire [2:0] dc_w_funct3_w;
    wire dc_w_req_store_w;
    wire [31:0] dc_w_wdata_w;
    wire dc_w_busy_w;
    wire dc_w_done_w;
    wire dc_w_err_w;
    wire dc_w_way_w;
    wire [31:0] dc_w_rdata_w;
    wire dc_sq_push_w;
    wire [31:0] dc_sq_addr_w;
    wire [31:0] dc_sq_data_w;
    wire [3:0] dc_sq_mask_w;
    wire dc_sq_way_w;
    wire dc_sq_full_w;
    wire dc_sq_empty_w;
    wire dc_relookup_w;
    wire dc_w_pair_w;
    wire dc_fencei_req_w;
    wire dc_fencei_done_w;
    wire dc_miss_event_w;

    // D$ <-> cache_ctrl.
    wire maint_req_valid_w;
    wire maint_req_ready_w;
    wire [2:0] maint_cmd_w;
    wire [31:0] maint_addr_w;
    wire [31:0] maint_size_w;
    wire maint_busy_w;
    wire wb_err_w;
    wire [31:0] wb_err_addr_w;

    // Retirement trace (spec 3.11; internal wires, older instruction in the low fields).
    wire [ISSUE_WIDTH-1:0] trace_valid_w;
    wire [32*ISSUE_WIDTH-1:0] trace_pc_w;
    wire [32*ISSUE_WIDTH-1:0] trace_instr_w;
    wire [5*ISSUE_WIDTH-1:0] trace_rd_w;
    wire [64*ISSUE_WIDTH-1:0] trace_rd_data_w;
    wire [ISSUE_WIDTH-1:0] trace_rd_late_w;
    wire [ISSUE_WIDTH-1:0] trace_mem_valid_w;
    wire [ISSUE_WIDTH-1:0] trace_mem_store_w;
    wire [32*ISSUE_WIDTH-1:0] trace_mem_addr_w;
    wire [64*ISSUE_WIDTH-1:0] trace_mem_data_w;
    wire [8*ISSUE_WIDTH-1:0] trace_mem_mask_w;
    wire [ISSUE_WIDTH-1:0] trace_csr_valid_w;
    wire [12*ISSUE_WIDTH-1:0] trace_csr_addr_w;
    wire [32*ISSUE_WIDTH-1:0] trace_csr_data_w;
    wire trace_late_valid_w;
    wire [4:0] trace_late_rd_w;
    wire [31:0] trace_late_data_w;
    wire trace_fp_valid_w;
    wire [4:0] trace_fp_rd_w;
    wire [63:0] trace_fp_data_w;
    wire trace_trap_w;
    wire [31:0] trace_cause_w;
    wire [31:0] trace_trap_pc_w;
    wire [31:0] trace_tval_w;

    edrv32_cpu2_frontend #(
        .ISSUE_WIDTH(ISSUE_WIDTH)
    ) u_frontend (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .redir_valid_i(redir_valid_w),
        .redir_pc_i(redir_pc_w),
        .redir_sleep_i(redir_sleep_w),
        .wake_i(irq_wake_w),
        .bpu_valid_i(bpu_valid_w),
        .bpu_pc_i(bpu_pc_w),
        .bpu_bp_i(bpu_bp_w),
        .bpu_cond_i(bpu_cond_w),
        .bpu_jump_i(bpu_jump_w),
        .bpu_jalr_i(bpu_jalr_w),
        .bpu_call_i(bpu_call_w),
        .bpu_ret_i(bpu_ret_w),
        .bpu_taken_i(bpu_taken_w),
        .bpu_target_i(bpu_target_w),
        .bpu_mispredict_i(bpu_mispredict_w),
        .grp_valid_o(grp_valid_w),
        .grp_o(grp_w),
        .ib_cnt_i(ib_cnt_w),
        .ib_level_i(ib_level_w),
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
        .ic_miss_data_i(ic_miss_data_w),
        .debug_o(fe_debug_w)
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

    generate
        if (ISSUE_WIDTH == 2) begin : g_dual
            wire [1:0] ib_valid_w;
            wire ib_pair_w;
            wire [1:0] ib_pop_w;
            wire ib_swap_w;
            wire [31:0] ib_old_instr_w;
            wire [31:0] ib_young_instr_w;
            wire [31:0] ib_p0_instr_w;
            wire [31:0] ib_p1_instr_w;
            wire [31:0] ib_p0_pc_w;
            wire [31:0] ib_p1_pc_w;
            wire ib_p0_known_w;
            wire ib_err_w;
            wire [4:0] ib_nx_a_rs1_w;
            wire [4:0] ib_nx_b_rs1_w;
            wire [1:0] ib_nx_p0_w;
            wire [1:0] ib_old_fp_w;
            wire [1:0] ib_young_fp_w;
            wire [1:0] ib_bx_w;
            wire [31:0] ib_bx_instr_w;
            wire [31:0] ib_bx_pc_w;
            wire [113:0] ib_bx_bp_w;
            edrv32_cpu2_ib2 #(
                .FPU_FORMAT(FPU_FORMAT)
            ) u_ib (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .flush_i(redir_valid_w),
                .grp_valid_i(grp_valid_w),
                .grp_i(grp_w),
                .cnt_o(ib_cnt_w),
                .level_o(ib_level_w),
                .valid_o(ib_valid_w),
                .pair_o(ib_pair_w),
                .pop_i(ib_pop_w),
                .swap_o(ib_swap_w),
                .old_instr_o(ib_old_instr_w),
                .young_instr_o(ib_young_instr_w),
                .p0_instr_o(ib_p0_instr_w),
                .p1_instr_o(ib_p1_instr_w),
                .p0_pc_o(ib_p0_pc_w),
                .p1_pc_o(ib_p1_pc_w),
                .p0_known_o(ib_p0_known_w),
                .err_o(ib_err_w),
                .nx_a_rs1_o(ib_nx_a_rs1_w),
                .nx_b_rs1_o(ib_nx_b_rs1_w),
                .nx_p0_o(ib_nx_p0_w),
                .old_fp_o(ib_old_fp_w),
                .young_fp_o(ib_young_fp_w),
                .bx_o(ib_bx_w),
                .bx_instr_o(ib_bx_instr_w),
                .bx_pc_o(ib_bx_pc_w),
                .bx_bp_o(ib_bx_bp_w)
            );
            edrv32_cpu2_backend2 #(
                .FPU_FORMAT(FPU_FORMAT)
            ) u_backend (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .ib_valid_i(ib_valid_w),
                .ib_pair_i(ib_pair_w),
                .ib_pop_o(ib_pop_w),
                .ib_swap_i(ib_swap_w),
                .ib_old_instr_i(ib_old_instr_w),
                .ib_young_instr_i(ib_young_instr_w),
                .ib_p0_instr_i(ib_p0_instr_w),
                .ib_p1_instr_i(ib_p1_instr_w),
                .ib_p0_pc_i(ib_p0_pc_w),
                .ib_p1_pc_i(ib_p1_pc_w),
                .ib_p0_known_i(ib_p0_known_w),
                .ib_err_i(ib_err_w),
                .ib_nx_a_rs1_i(ib_nx_a_rs1_w),
                .ib_nx_b_rs1_i(ib_nx_b_rs1_w),
                .ib_nx_p0_i(ib_nx_p0_w),
                .ib_old_fp_i(ib_old_fp_w),
                .ib_young_fp_i(ib_young_fp_w),
                .ib_bx_i(ib_bx_w),
                .ib_bx_instr_i(ib_bx_instr_w),
                .ib_bx_pc_i(ib_bx_pc_w),
                .ib_bx_bp_i(ib_bx_bp_w),
                .redir_valid_o(redir_valid_w),
                .redir_pc_o(redir_pc_w),
                .redir_sleep_o(redir_sleep_w),
                .irq_wake_o(irq_wake_w),
                .bpu_valid_o(bpu_valid_w),
                .bpu_pc_o(bpu_pc_w),
                .bpu_bp_o(bpu_bp_w),
                .bpu_cond_o(bpu_cond_w),
                .bpu_jump_o(bpu_jump_w),
                .bpu_jalr_o(bpu_jalr_w),
                .bpu_call_o(bpu_call_w),
                .bpu_ret_o(bpu_ret_w),
                .bpu_taken_o(bpu_taken_w),
                .bpu_target_o(bpu_target_w),
                .bpu_mispredict_o(bpu_mispredict_w),
                .dc_d_addr_o(dc_d_addr_w),
                .dc_d_funct3_o(dc_d_funct3_w),
                .dc_d_go_o(dc_d_go_w),
                .dc_d_port_ok_i(dc_d_port_ok_w),
                .dc_e_port_o(dc_e_port_w),
                .dc_e_valid_o(dc_e_valid_w),
                .dc_e_addr_o(dc_e_addr_w),
                .dc_e_funct3_o(dc_e_funct3_w),
                .dc_e_store_o(dc_e_store_w),
                .dc_e_fire_o(dc_e_fire_w),
                .dc_e_early_addr_o(dc_e_early_addr_w),
                .dc_e_hit_i(dc_e_hit_w),
                .dc_e_data_i(dc_e_data_w),
                .dc_m_store_o(dc_m_store_w),
                .dc_m_addr_o(dc_m_addr_w),
                .dc_w_store_o(dc_w_store_w),
                .dc_w_addr_o(dc_w_addr_w),
                .dc_m_hit_i(dc_m_hit_w),
                .dc_m_way_i(dc_m_way_w),
                .dc_m_data_i(dc_m_data_w),
                .dc_hold_o(dc_hold_w),
                .dc_w_req_o(dc_w_req_w),
                .dc_w_cacheable_o(dc_w_cacheable_w),
                .dc_w_req_addr_o(dc_w_req_addr_w),
                .dc_w_funct3_o(dc_w_funct3_w),
                .dc_w_req_store_o(dc_w_req_store_w),
                .dc_w_wdata_o(dc_w_wdata_w),
                .dc_w_busy_i(dc_w_busy_w),
                .dc_w_done_i(dc_w_done_w),
                .dc_w_err_i(dc_w_err_w),
                .dc_w_way_i(dc_w_way_w),
                .dc_w_rdata_i(dc_w_rdata_w),
                .dc_sq_push_o(dc_sq_push_w),
                .dc_sq_addr_o(dc_sq_addr_w),
                .dc_sq_data_o(dc_sq_data_w),
                .dc_sq_mask_o(dc_sq_mask_w),
                .dc_sq_way_o(dc_sq_way_w),
                .dc_sq_full_i(dc_sq_full_w),
                .dc_sq_empty_i(dc_sq_empty_w),
                .dc_relookup_i(dc_relookup_w),
                .dc_w_pair_o(dc_w_pair_w),
                .dc_fencei_req_o(dc_fencei_req_w),
                .dc_fencei_done_i(dc_fencei_done_w),
                .ic_inv_req_o(ic_inv_req_w),
                .ic_inv_done_i(ic_inv_done_w),
                .irq_meip_i(irq_meip_i),
                .irq_msip_i(irq_msip_i),
                .irq_mtip_i(irq_mtip_i),
                .mtime_i(mtime_i),
                .ic_miss_event_i(ic_miss_event_w),
                .dc_miss_event_i(dc_miss_event_w),
                .fe_debug_i(fe_debug_w),
                .debug_o(debug_o),
                .trace_valid_o(trace_valid_w),
                .trace_pc_o(trace_pc_w),
                .trace_instr_o(trace_instr_w),
                .trace_rd_o(trace_rd_w),
                .trace_rd_data_o(trace_rd_data_w),
                .trace_rd_late_o(trace_rd_late_w),
                .trace_mem_valid_o(trace_mem_valid_w),
                .trace_mem_store_o(trace_mem_store_w),
                .trace_mem_addr_o(trace_mem_addr_w),
                .trace_mem_data_o(trace_mem_data_w),
                .trace_mem_mask_o(trace_mem_mask_w),
                .trace_csr_valid_o(trace_csr_valid_w),
                .trace_csr_addr_o(trace_csr_addr_w),
                .trace_csr_data_o(trace_csr_data_w),
                .trace_late_valid_o(trace_late_valid_w),
                .trace_late_rd_o(trace_late_rd_w),
                .trace_late_data_o(trace_late_data_w),
                .trace_fp_valid_o(trace_fp_valid_w),
                .trace_fp_rd_o(trace_fp_rd_w),
                .trace_fp_data_o(trace_fp_data_w),
                .trace_trap_o(trace_trap_w),
                .trace_cause_o(trace_cause_w),
                .trace_trap_pc_o(trace_trap_pc_w),
                .trace_tval_o(trace_tval_w)
            );
        end else begin : g_single
            wire ib_valid_w;
            wire [31:0] ib_instr_w;
            wire [31:0] ib_pc_w;
            wire ib_err_w;
            wire [113:0] ib_bp_w;
            wire ib_pop_w;
            edrv32_cpu2_ib u_ib (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .flush_i(redir_valid_w),
                .grp_valid_i(grp_valid_w),
                .grp_i(grp_w),
                .cnt_o(ib_cnt_w),
                .level_o(ib_level_w),
                .ib_valid_o(ib_valid_w),
                .ib_instr_o(ib_instr_w),
                .ib_pc_o(ib_pc_w),
                .ib_err_o(ib_err_w),
                .ib_bp_o(ib_bp_w),
                .ib_pop_i(ib_pop_w)
            );
            edrv32_cpu2_backend #(
                .FPU_FORMAT(FPU_FORMAT)
            ) u_backend (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .ib_valid_i(ib_valid_w),
                .ib_instr_i(ib_instr_w),
                .ib_pc_i(ib_pc_w),
                .ib_err_i(ib_err_w),
                .ib_bp_i(ib_bp_w),
                .ib_pop_o(ib_pop_w),
                .redir_valid_o(redir_valid_w),
                .redir_pc_o(redir_pc_w),
                .redir_sleep_o(redir_sleep_w),
                .irq_wake_o(irq_wake_w),
                .bpu_valid_o(bpu_valid_w),
                .bpu_pc_o(bpu_pc_w),
                .bpu_bp_o(bpu_bp_w),
                .bpu_cond_o(bpu_cond_w),
                .bpu_jump_o(bpu_jump_w),
                .bpu_jalr_o(bpu_jalr_w),
                .bpu_call_o(bpu_call_w),
                .bpu_ret_o(bpu_ret_w),
                .bpu_taken_o(bpu_taken_w),
                .bpu_target_o(bpu_target_w),
                .bpu_mispredict_o(bpu_mispredict_w),
                .dc_d_addr_o(dc_d_addr_w),
                .dc_d_funct3_o(dc_d_funct3_w),
                .dc_d_go_o(dc_d_go_w),
                .dc_d_port_ok_i(dc_d_port_ok_w),
                .dc_e_port_o(dc_e_port_w),
                .dc_e_valid_o(dc_e_valid_w),
                .dc_e_addr_o(dc_e_addr_w),
                .dc_e_funct3_o(dc_e_funct3_w),
                .dc_e_store_o(dc_e_store_w),
                .dc_e_fire_o(dc_e_fire_w),
                .dc_e_early_addr_o(dc_e_early_addr_w),
                .dc_e_hit_i(dc_e_hit_w),
                .dc_e_data_i(dc_e_data_w),
                .dc_m_store_o(dc_m_store_w),
                .dc_m_addr_o(dc_m_addr_w),
                .dc_w_store_o(dc_w_store_w),
                .dc_w_addr_o(dc_w_addr_w),
                .dc_m_hit_i(dc_m_hit_w),
                .dc_m_way_i(dc_m_way_w),
                .dc_m_data_i(dc_m_data_w),
                .dc_hold_o(dc_hold_w),
                .dc_w_req_o(dc_w_req_w),
                .dc_w_cacheable_o(dc_w_cacheable_w),
                .dc_w_req_addr_o(dc_w_req_addr_w),
                .dc_w_funct3_o(dc_w_funct3_w),
                .dc_w_req_store_o(dc_w_req_store_w),
                .dc_w_wdata_o(dc_w_wdata_w),
                .dc_w_busy_i(dc_w_busy_w),
                .dc_w_done_i(dc_w_done_w),
                .dc_w_err_i(dc_w_err_w),
                .dc_w_way_i(dc_w_way_w),
                .dc_w_rdata_i(dc_w_rdata_w),
                .dc_sq_push_o(dc_sq_push_w),
                .dc_sq_addr_o(dc_sq_addr_w),
                .dc_sq_data_o(dc_sq_data_w),
                .dc_sq_mask_o(dc_sq_mask_w),
                .dc_sq_way_o(dc_sq_way_w),
                .dc_sq_full_i(dc_sq_full_w),
                .dc_sq_empty_i(dc_sq_empty_w),
                .dc_relookup_i(dc_relookup_w),
                .dc_w_pair_o(dc_w_pair_w),
                .dc_fencei_req_o(dc_fencei_req_w),
                .dc_fencei_done_i(dc_fencei_done_w),
                .ic_inv_req_o(ic_inv_req_w),
                .ic_inv_done_i(ic_inv_done_w),
                .irq_meip_i(irq_meip_i),
                .irq_msip_i(irq_msip_i),
                .irq_mtip_i(irq_mtip_i),
                .mtime_i(mtime_i),
                .ic_miss_event_i(ic_miss_event_w),
                .dc_miss_event_i(dc_miss_event_w),
                .fe_debug_i(fe_debug_w),
                .debug_o(debug_o),
                .trace_valid_o(trace_valid_w[0]),
                .trace_pc_o(trace_pc_w[31:0]),
                .trace_instr_o(trace_instr_w[31:0]),
                .trace_rd_o(trace_rd_w[4:0]),
                .trace_rd_data_o(trace_rd_data_w[31:0]),
                .trace_rd_late_o(trace_rd_late_w[0]),
                .trace_mem_valid_o(trace_mem_valid_w[0]),
                .trace_mem_store_o(trace_mem_store_w[0]),
                .trace_mem_addr_o(trace_mem_addr_w[31:0]),
                .trace_mem_data_o(trace_mem_data_w),
                .trace_mem_mask_o(trace_mem_mask_w),
                .trace_csr_valid_o(trace_csr_valid_w[0]),
                .trace_csr_addr_o(trace_csr_addr_w[11:0]),
                .trace_csr_data_o(trace_csr_data_w[31:0]),
                .trace_late_valid_o(trace_late_valid_w),
                .trace_late_rd_o(trace_late_rd_w),
                .trace_late_data_o(trace_late_data_w),
                .trace_fp_valid_o(trace_fp_valid_w),
                .trace_fp_rd_o(trace_fp_rd_w),
                .trace_fp_data_o(trace_fp_data_w),
                .trace_trap_o(trace_trap_w),
                .trace_cause_o(trace_cause_w),
                .trace_trap_pc_o(trace_trap_pc_w),
                .trace_tval_o(trace_tval_w)
            );
            assign trace_rd_data_w[63:32] = 32'b0;
        end
    endgenerate

    edrv32_cpu2_dcache #(
        .ISSUE_WIDTH(ISSUE_WIDTH)
    ) u_dcache (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .d_addr_i(dc_d_addr_w),
        .d_funct3_i(dc_d_funct3_w),
        .d_go_i(dc_d_go_w),
        .d_port_ok_o(dc_d_port_ok_w),
        .e_port_i(dc_e_port_w),
        .e_valid_i(dc_e_valid_w),
        .e_addr_i(dc_e_addr_w),
        .e_funct3_i(dc_e_funct3_w),
        .e_store_i(dc_e_store_w),
        .e_fire_i(dc_e_fire_w),
        .e_early_addr_i(dc_e_early_addr_w),
        .e_hit_o(dc_e_hit_w),
        .e_data_o(dc_e_data_w),
        .m_store_i(dc_m_store_w),
        .m_addr_i(dc_m_addr_w),
        .w_store_i(dc_w_store_w),
        .w_addr_i(dc_w_addr_w),
        .m_hit_o(dc_m_hit_w),
        .m_way_o(dc_m_way_w),
        .m_data_o(dc_m_data_w),
        .hold_i(dc_hold_w),
        .wreq_valid_i(dc_w_req_w),
        .wreq_cacheable_i(dc_w_cacheable_w),
        .wreq_addr_i(dc_w_req_addr_w),
        .wreq_funct3_i(dc_w_funct3_w),
        .wreq_store_i(dc_w_req_store_w),
        .wreq_wdata_i(dc_w_wdata_w),
        .wreq_busy_o(dc_w_busy_w),
        .wreq_done_o(dc_w_done_w),
        .wreq_err_o(dc_w_err_w),
        .wreq_way_o(dc_w_way_w),
        .wreq_rdata_o(dc_w_rdata_w),
        .sq_push_i(dc_sq_push_w),
        .sq_addr_i(dc_sq_addr_w),
        .sq_data_i(dc_sq_data_w),
        .sq_mask_i(dc_sq_mask_w),
        .sq_way_i(dc_sq_way_w),
        .sq_full_o(dc_sq_full_w),
        .sq_empty_o(dc_sq_empty_w),
        .relookup_o(dc_relookup_w),
        .w_pair_i(dc_w_pair_w),
        .fencei_req_i(dc_fencei_req_w),
        .fencei_done_o(dc_fencei_done_w),
        .maint_req_valid_i(maint_req_valid_w),
        .maint_req_ready_o(maint_req_ready_w),
        .maint_cmd_i(maint_cmd_w),
        .maint_addr_i(maint_addr_w),
        .maint_size_i(maint_size_w),
        .maint_busy_o(maint_busy_w),
        .wb_err_o(wb_err_w),
        .wb_err_addr_o(wb_err_addr_w),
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

    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_w = ^{trace_valid_w, trace_pc_w, trace_instr_w, trace_rd_w, trace_rd_data_w,
        trace_rd_late_w, trace_mem_valid_w, trace_mem_store_w, trace_mem_addr_w,
        trace_mem_data_w, trace_mem_mask_w, trace_csr_valid_w, trace_csr_addr_w,
        trace_csr_data_w, trace_late_valid_w, trace_late_rd_w, trace_late_data_w,
        trace_fp_valid_w, trace_fp_rd_w, trace_fp_data_w,
        trace_trap_w, trace_cause_w, trace_trap_pc_w, trace_tval_w};
    /* verilator lint_on UNUSEDSIGNAL */
endmodule
