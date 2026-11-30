// File: edrv32_cpu2_dcache.v
// Spec: cpu-v2-spec 3.7, 5.5, 6.4; cache-spec 2.3, 5.3, 5.4, 6.
// Description: Shared read port, two reserved response contexts and tagged store preparation.
// One write buffer and serialized maintenance/refill use synchronous RAM. Clock: clk_sys.
module edrv32_cpu2_dcache #(
    parameter ISSUE_WIDTH = 2,
    parameter [31:0] FPU_FORMAT = "NONE"
) (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // LSU request and prepared response.
    input wire dc_req_valid_i,
    output wire dc_req_ready_o,
    input wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] dc_req_tag_i,
    input wire dc_req_beat_i,
    input wire [31:0] dc_req_addr_i,
    input wire dc_req_store_i,
    input wire [1:0] dc_req_size_i,
    input wire [31:0] dc_req_data_i,
    input wire [3:0] dc_req_mask_i,
    input wire dc_req_early_i,
    output wire dc_resp_valid_o,
    output wire [1:0] dc_resp_context_o,
    output wire [1:0] dc_resp_match_o,
    output wire dc_resp_known_way1_o,
    input wire dc_resp_ready_i,
    output wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] dc_resp_tag_o,
    output wire dc_resp_beat_o,
    output wire [1:0] dc_resp_way_hit_o,
    output wire [31:0] dc_resp_way0_data_o,
    output wire [31:0] dc_resp_way1_data_o,
    output wire dc_resp_error_o,
    output wire dc_resp_device_o,

    // Head authorization and final beat completion.
    input wire dc_commit_valid_i,
    output wire dc_commit_ready_o,
    input wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] dc_commit_tag_i,
    input wire dc_commit_beat_i,
    input wire [31:0] dc_commit_data_i,
    input wire [3:0] dc_commit_mask_i,
    output wire dc_done_valid_o,
    input wire dc_done_ready_i,
    output wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] dc_done_tag_o,
    output wire dc_done_beat_o,
    output wire dc_done_error_o,
    output wire [31:0] dc_done_data_o,

    // Registered LSU/replay reservations for the ID bank credit.

    // Shared-port early query.
    input wire dc_early_valid_i,
    input wire [31:0] dc_early_addr_i,
    input wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] dc_early_tag_i,
    output wire dc_early_resp_valid_o,
    output wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] dc_early_resp_tag_o,
    output wire [1:0] dc_early_hit_o,
    output wire [1:0] dc_early_known_hit_o,
    output wire dc_early_lookup_o,
    output wire [1:0] dc_early_match_o,
    output wire dc_early_data_live_o,
    output wire [31:0] dc_early_way0_data_o,
    output wire [31:0] dc_early_way1_data_o,

    // AXI64 read and write master.
    output wire [3:0] axi_arid_o,
    output wire [31:0] axi_araddr_o,
    output wire [7:0] axi_arlen_o,
    output wire [2:0] axi_arsize_o,
    output wire [1:0] axi_arburst_o,
    output wire axi_arvalid_o,
    input wire axi_arready_i,
    input wire [3:0] axi_rid_i,
    input wire [63:0] axi_rdata_i,
    input wire [1:0] axi_rresp_i,
    input wire axi_rlast_i,
    input wire axi_rvalid_i,
    output wire axi_rready_o,
    output wire [3:0] axi_awid_o,
    output wire [31:0] axi_awaddr_o,
    output wire [7:0] axi_awlen_o,
    output wire [2:0] axi_awsize_o,
    output wire [1:0] axi_awburst_o,
    output wire axi_awvalid_o,
    input wire axi_awready_i,
    output wire [63:0] axi_wdata_o,
    output wire [7:0] axi_wstrb_o,
    output wire axi_wlast_o,
    output wire axi_wvalid_o,
    input wire axi_wready_i,
    input wire [3:0] axi_bid_i,
    input wire [1:0] axi_bresp_i,
    input wire axi_bvalid_i,
    output wire axi_bready_o,

    // Age cancellation and fences.
    input wire dc_cancel_valid_i,
    input wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] dc_cancel_tag_i,
    input wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] dc_age_head_i,
    input wire lsu_store_drained_i,
    input wire dc_fence_valid_i,
    output wire dc_fence_ready_o,
    input wire dc_fence_clean_all_i,
    output wire dc_fence_done_o,

    // Maintenance mailbox.
    input wire maint_req_valid_i,
    output wire maint_req_ready_o,
    input wire [2:0] maint_cmd_i,
    input wire [31:0] maint_addr_i,
    input wire [31:0] maint_size_i,
    output wire maint_busy_o,

    // Error and performance events.
    output wire wb_err_o,
    output wire [31:0] wb_err_addr_o,
    output wire dc_wb_event_o,
    output wire dc_miss_event_o,
    // I06: architectural store beat observation, no IP external ports.
    output wire trace_mem_effect_valid_o,
    output wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] trace_mem_effect_tag_o,
    output wire [31:0] trace_mem_effect_addr_o,
    output wire [31:0] trace_mem_effect_data_o,
    output wire [3:0] trace_mem_effect_mask_o,
    output wire debug_miss_o
);
    /* verilator lint_off UNUSEDPARAM */
    `include "edrv32_soc_map.vh"
    /* verilator lint_on UNUSEDPARAM */
    localparam T = ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3;
    localparam N = 1 << T;
    localparam ROM_BITS = $clog2(EDRV32_ROM_SIZE);
    localparam SRAM_BITS = $clog2(EDRV32_SRAM_SIZE);
    localparam CLINT_BITS = $clog2(EDRV32_CLINT_SIZE);
    localparam PLIC_BITS = $clog2(EDRV32_PLIC_SIZE);
    localparam SYS_BITS = $clog2(EDRV32_SYS_APB_SIZE);
    localparam MEDIA_BITS = $clog2(EDRV32_MEDIA_APB_SIZE);
    localparam DDR_BITS = $clog2(EDRV32_DDR_SIZE);
    localparam ALIAS_BITS = $clog2(EDRV32_DDR_UNCACHED_SIZE);
    localparam [3:0] S_IDLE = 4'd0;
    localparam [3:0] S_WB_AR = 4'd1;
    localparam [3:0] S_WB_READ = 4'd2;
    localparam [3:0] S_WB_DATA = 4'd3;
    localparam [3:0] S_WB_B = 4'd4;
    localparam [3:0] S_FILL_AR = 4'd5;
    localparam [3:0] S_FILL = 4'd6;
    localparam [2:0] M_IDLE = 3'd0;
    localparam [2:0] M_START = 3'd1;
    localparam [2:0] M_READ = 3'd2;
    localparam [2:0] M_CHECK = 3'd3;
    localparam [2:0] M_WAY1 = 3'd4;
    localparam [2:0] M_WAIT = 3'd5;
    localparam [2:0] M_NEXT = 3'd6;
    localparam [2:0] D_IDLE = 3'd0;
    localparam [2:0] D_READ_AR = 3'd1;
    localparam [2:0] D_READ = 3'd2;
    localparam [2:0] D_WRITE = 3'd3;
    localparam [2:0] D_B = 3'd4;
    reg [3:0] state_r;
    reg [2:0] maint_state_r;
    reg [2:0] device_state_r;
    reg scan_r;
    reg [8:0] scan_idx_r;
    reg [1:0] valid_r;
    reg [1:0] resolved_r;
    reg [1:0] canceled_r;
    reg head_r;
    reg tail_r;
    reg [1:0] count_r;
    reg [31:0] addr_r [0:1];
    reg [T-1:0] tag_r [0:1];
    reg [1:0] beat_r;
    reg [1:0] store_r;
    reg [1:0] size_r [0:1];
    reg [31:0] result0_r [0:1];
    reg [31:0] result1_r [0:1];
    reg [1:0] result_hit_r [0:1];
    reg [1:0] result_error_r;
    reg [1:0] result_device_r;
    reg pipe_valid_r;
    reg pipe_slot_r;
    reg pipe_array_r;
    reg pipe_early_r;
    reg pipe_cached_r;
    reg pipe_device_r;
    reg pipe_error_r;
    reg [31:0] pipe_addr_r;
    reg [T-1:0] pipe_tag_r;
    reg pipe_beat_r;
    reg pipe_store_r;
    reg [1:0] pipe_size_r;
    reg [31:0] pipe_early0_r;
    reg [31:0] pipe_early1_r;
    reg [1:0] pipe_early_hit_r;
    reg [2*N-1:0] pending_valid_r;
    reg [2*N-1:0] pending_stale_r;
    reg refresh_busy_r;
    reg pipe_refresh_r;
    reg miss_refresh_r;
    reg refresh_error_r;
    reg [T:0] refresh_index_r;
    wire refresh_needed_w;
    wire refresh_start_w;
    wire refresh_failed_w;
    wire invalidate_accept_w;
    reg [31:0] pending_addr_r [0:2*N-1];
    reg pending_store_r [0:2*N-1];
    reg pending_device_r [0:2*N-1];
    reg [1:0] pending_size_r [0:2*N-1];
    reg pending_way_r [0:2*N-1];
    reg buffer_valid_r;
    reg [31:0] buffer_addr_r;
    reg buffer_way_r;
    reg [31:0] buffer_data_r;
    reg [3:0] buffer_mask_r;
    reg pipe_buffer_valid_r;
    reg [31:0] pipe_buffer_addr_r;
    reg pipe_buffer_way_r;
    reg [31:0] pipe_buffer_data_r;
    reg [3:0] pipe_buffer_mask_r;
    reg early_valid_r;
    reg early_grant_r;
    reg [31:0] early_addr_r;
    reg [T-1:0] early_tag_r;
    reg early_cached_r;
    reg early_held_r;
    reg [31:0] early_held_data_r;
    reg [1:0] early_held_hit_r;
    reg [31:0] miss_addr_r;
    reg miss_slot_r;
    reg victim_r;
    reg [1:0] bus_beat_r;
    reg fill_error_r;
    reg wb_maint_r;
    reg [31:0] wb_addr_r;
    reg [31:0] segment_dirty_r;
    reg [2:0] maint_cmd_r;
    reg [26:0] maint_start_r;
    reg [28:0] maint_end_r;
    reg [8:0] maint_idx_r;
    reg [9:0] maint_left_r;
    reg maint_fence_r;
    reg maint_way_r;
    reg [19:0] maint_tag1_r;
    reg fence_done_r;
    reg wb_err_r;
    reg [31:0] wb_err_addr_r;
    reg lru_valid_r;
    reg [8:0] lru_set_r;
    reg lru_data_r;
    reg done_valid_r;
    reg [T-1:0] done_tag_r;
    reg done_beat_r;
    reg done_error_r;
    reg [31:0] done_data_r;
    reg [T:0] device_index_r;
    reg [31:0] device_addr_r;
    reg [1:0] device_size_r;
    reg [31:0] device_data_r;
    reg [3:0] device_mask_r;
    reg device_aw_r;
    reg device_w_r;
    wire accept_w;
    wire pop_w;
    wire replay_w;
    wire query_w;
    wire read_array_w;
    wire [31:0] query_addr_w;
    wire query_store_w;
    wire [1:0] query_size_w;
    wire query_cached_w;
    wire query_device_w;
    wire query_error_w;
    wire query_rom_w;
    wire query_device_region_w;
    wire promote_w;
    wire early_tag_match_w;
    wire array_free_w;
    wire early_read_w;
    wire [2*N-1:0] pending_cached_store_w;
    wire store_drain_wait_w;
    wire miss_store_wait_w;
    wire unused_observation_w = miss_store_wait_w;
    wire [2*N-1:0] early_conflict_w;
    wire [1:0] early_hit_w;
    wire early_array_write_w;
    wire early_buffer_write_w;
    wire early_reuse_w;
    wire [29:0] early_conflict_word_w;
    wire early_cancel_w;
    wire early_consume_w;
    wire [19:0] early_tag_way_w [0:1];
    wire [63:0] early_data_way_w [0:1];
    wire [1:0] hit_w;
    wire [19:0] tag_unequal0_w;
    wire [19:0] tag_unequal1_w;
    wire [19:0] early_tag_unequal0_w;
    wire [19:0] early_tag_unequal1_w;
    wire response_saved_w;
    wire response_lookup_w;
    wire response_cached_w;
    wire pipe_use_w;
    wire pipe_ordered_w;
    wire pipe_resolved_w;
    wire pipe_miss_w;
    wire [31:0] response0_w;
    wire [31:0] response1_w;
    wire [19:0] tag0_w;
    wire [19:0] tag1_w;
    wire [63:0] data0_w;
    wire [63:0] data1_w;
    wire [19:0] tag_way_w [0:1];
    wire [63:0] data_way_w [0:1];
    wire lru_w;
    wire early_lru_w;
    wire early_held_next_w;
    wire [19:0] early_victim_w;
    wire [19:0] pipe_victim_w;
    wire [19:0] normal_victim_w;
    wire early_replacement_w;
    wire normal_replacement_w;
    wire [17:0] victim_tag_w;
    wire [63:0] selected_data_w;
    wire [31:0] raw0_w;
    wire [31:0] raw1_w;
    wire [31:0] merged0_w;
    wire [31:0] merged1_w;
    wire current_merge_w;
    wire [31:0] current_mask_w;
    wire [31:0] final0_w;
    wire [31:0] final1_w;
    wire [31:0] merge_mask_w;
    wire merge_w;
    wire replacement_w;
    wire victim_dirty_w;
    wire [T:0] pipe_index_w;
    wire [T:0] commit_index_w;
    wire commit_cached_w;
    wire commit_device_w;
    wire commit_fire_w;
    wire done_space_w;
    wire [T-1:0] pipe_age_w;
    wire [T-1:0] cancel_age_w;
    wire pipe_canceled_w;
    wire maint_accept_w;
    wire fence_accept_w;
    wire [32:0] range_end_w;
    wire [33:0] range_lines_w;
    wire maint_read_w;
    wire maint_match0_w;
    wire maint_match1_w;
    wire [31:0] maint_line0_w;
    wire [31:0] maint_line1_w;
    wire maint_clean_w;
    wire maint_inv_w;
    wire maint_clear0_w;
    wire maint_clear1_w;
    wire wb_finish_w;
    wire fill_last_w;
    wire [31:0] fill_word_w;
    wire [63:0] early_shift0_w;
    wire [63:0] early_shift1_w;
    wire [63:0] device_shift_w;
    wire read_enable_w;
    wire [8:0] read_set_w;
    wire [10:0] read_data_addr_w;
    wire [31:0] port_addr_w;
    wire data_write_w;
    wire [10:0] data_write_addr_w;
    wire [63:0] data_write_data_w;
    wire [7:0] data_write_mask_w;
    wire tag_fill_w;
    wire tag_replace_w;
    wire unused_w;
    integer entry;

    assign tag0_w = tag_way_w[0];
    assign tag1_w = tag_way_w[1];
    assign data0_w = data_way_w[0];
    assign data1_w = data_way_w[1];
    assign array_free_w = !scan_r && state_r == S_IDLE && maint_state_r == M_IDLE &&
        device_state_r == D_IDLE;
    assign dc_req_ready_o = !scan_r && !refresh_busy_r &&
        count_r < 2 && state_r == S_IDLE &&
        (!valid_r[head_r] || pipe_valid_r || resolved_r[head_r]);
    wire [2:0] accept_flags_w = {1'b0,!(dc_req_valid_i),!(dc_req_ready_o)} + {1'b0,{2{1'b1}}};
    wire unused_accept_w = ^accept_flags_w[1:0];
    assign accept_w = !accept_flags_w[2];

    assign pop_w = dc_resp_valid_o && dc_resp_ready_i;
    assign replay_w = !refresh_busy_r && !pipe_valid_r && array_free_w &&
        valid_r[head_r] && !resolved_r[head_r];
    assign early_tag_match_w = early_valid_r && early_tag_r == dc_req_tag_i;
    assign refresh_needed_w = pending_stale_r[commit_index_w] &&
        pending_store_r[commit_index_w] && !pending_device_r[commit_index_w];
    assign refresh_failed_w = refresh_error_r && refresh_index_r == commit_index_w;
    wire [6:0] refresh_start_flags_w = {1'b0,!(dc_commit_valid_i),!(refresh_needed_w),!(
        !refresh_busy_r),!(array_free_w),!(!maint_accept_w),!(!fence_accept_w)} + {1'b0,{6{1'b1}}};
    wire unused_refresh_start_w = ^refresh_start_flags_w[5:0];
    assign refresh_start_w = !refresh_start_flags_w[6];

    wire [3:0] query_flags_w = {1'b0,(refresh_start_w),(accept_w),(replay_w)} + {1'b0,{3{1'b1}}};
    wire unused_query_w = ^query_flags_w[2:0];
    assign query_w = query_flags_w[3];

    assign query_addr_w = refresh_start_w ? pending_addr_r[commit_index_w] :
        replay_w ? addr_r[head_r] : dc_req_addr_i;
    assign query_store_w = refresh_start_w || (replay_w ?
        store_r[head_r] : dc_req_store_i);
    assign query_size_w = refresh_start_w ? pending_size_r[commit_index_w] :
        replay_w ? size_r[head_r] : dc_req_size_i;
    assign query_rom_w = query_addr_w[31:ROM_BITS] == EDRV32_ROM_BASE[31:ROM_BITS];
    assign query_cached_w =
        query_addr_w[31:SRAM_BITS] == EDRV32_SRAM_BASE[31:SRAM_BITS] ||
        query_addr_w[31:DDR_BITS] == EDRV32_DDR_BASE[31:DDR_BITS];
    assign query_device_region_w =
        query_addr_w[31:CLINT_BITS] == EDRV32_CLINT_BASE[31:CLINT_BITS] ||
        query_addr_w[31:PLIC_BITS] == EDRV32_PLIC_BASE[31:PLIC_BITS] ||
        query_addr_w[31:SYS_BITS] == EDRV32_SYS_APB_BASE[31:SYS_BITS] ||
        query_addr_w[31:MEDIA_BITS] == EDRV32_MEDIA_APB_BASE[31:MEDIA_BITS] ||
        query_addr_w[31:ALIAS_BITS] == EDRV32_DDR_UNCACHED_BASE[31:ALIAS_BITS];
    assign query_device_w = query_device_region_w || (query_rom_w && !query_store_w);
    assign query_error_w = !(query_cached_w || query_device_w);
    wire [5:0] promote_flags_w = {1'b0,!(accept_w),!(!refresh_start_w),!(dc_req_early_i),!(
        early_tag_match_w),!(early_reuse_w)} + {1'b0,{5{1'b1}}};
    wire unused_promote_w = ^promote_flags_w[4:0];
    assign promote_w = !promote_flags_w[5];

    wire [3:0] read_array_flags_w = {1'b0,!(query_w),!(array_free_w),!(!promote_w)} + {1'b0,
        {3{1'b1}}};
    wire unused_read_array_w = ^read_array_flags_w[2:0];
    assign read_array_w = !read_array_flags_w[3];

    wire [7:0] early_valid_regions_w;
    assign early_valid_regions_w[0] = 1'b0;
    assign early_valid_regions_w[1] = dc_early_valid_i;
    wire [7:0] early_valid_regions1_q_w;
    wire unused_early_valid_regions1_w = ^(early_valid_regions1_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_early_valid_regions1 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{early_valid_regions_w[1]}}}),
        .data1_i({{6{1'b0}}, {2{early_valid_regions_w[1]}}}),
        .select_i(1'b0),
        .data_o(early_valid_regions1_q_w)
    );
    assign early_valid_regions_w[2 +: 2] = early_valid_regions1_q_w[1:0];
    wire [7:0] early_valid_regions2_q_w;
    wire unused_early_valid_regions2_w = ^(early_valid_regions2_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_early_valid_regions2 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{early_valid_regions_w[2]}}}),
        .data1_i({{6{1'b0}}, {2{early_valid_regions_w[2]}}}),
        .select_i(1'b0),
        .data_o(early_valid_regions2_q_w)
    );
    assign early_valid_regions_w[4 +: 2] = early_valid_regions2_q_w[1:0];
    wire [7:0] early_valid_regions3_q_w;
    wire unused_early_valid_regions3_w = ^(early_valid_regions3_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_early_valid_regions3 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{early_valid_regions_w[3]}}}),
        .data1_i({{6{1'b0}}, {2{early_valid_regions_w[3]}}}),
        .select_i(1'b0),
        .data_o(early_valid_regions3_q_w)
    );
    assign early_valid_regions_w[6 +: 2] = early_valid_regions3_q_w[1:0];
    wire unused_early_valid_regions_w = ^early_valid_regions_w;
    // ID address admission: all eligibility cofactors use existing state.
    // The same two-bit collision comparison is the sole late selection.
    wire early_allow0_w;
    wire early_space0_w;
    wire [2:0] early_space0_flags_w = {1'b0,(!read_array_w),(ISSUE_WIDTH == 2 && query_store_w)} +
        {1'b0,{2{1'b1}}};
    wire unused_early_space0_w = ^early_space0_flags_w[1:0];
    assign early_space0_w = early_space0_flags_w[2];
    wire [2:0] early_allow0_flags_w = {1'b0,!(array_free_w),!(early_space0_w)} + {1'b0,{2{1'b1}}};
    wire unused_early_allow0_w = ^early_allow0_flags_w[1:0];
    assign early_allow0_w = !early_allow0_flags_w[2];

    wire early_allow1_w;
    wire early_space1_w;
    wire [2:0] early_space1_flags_w = {1'b0,(!read_array_w),(ISSUE_WIDTH == 2)} + {1'b0,{2{1'b1}}};
    wire unused_early_space1_w = ^early_space1_flags_w[1:0];
    assign early_space1_w = early_space1_flags_w[2];
    wire [2:0] early_allow1_flags_w = {1'b0,!(array_free_w),!(early_space1_w)} + {1'b0,{2{1'b1}}};
    wire unused_early_allow1_w = ^early_allow1_flags_w[1:0];
    assign early_allow1_w = !early_allow1_flags_w[2];

    wire early_bank_collision_w = ISSUE_WIDTH == 2 &&
    dc_early_addr_i[3:2] != query_addr_w[3:2];
    wire early_allowed_w;
    wire [7:0] early_allowed_q_w;
    wire unused_early_allowed_w = ^(early_allowed_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_early_allowed (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, early_allow0_w}),
        .data1_i({{7{1'b0}}, early_allow1_w}),
        .select_i(early_bank_collision_w),
        .data_o(early_allowed_q_w)
    );
    assign early_allowed_w = early_allowed_q_w[0:0];
    wire [7:0] early_read_q_w;
    wire unused_early_read_w = ^(early_read_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_early_read (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, 1'b0}),
        .data1_i({{7{1'b0}}, early_allowed_w}),
        .select_i(early_valid_regions_w[7]),
        .data_o(early_read_q_w)
    );
    assign early_read_w = early_read_q_w[0:0];
    wire [15:0] early_read_regions_w;
    assign early_read_regions_w[0] = 1'b0;
    assign early_read_regions_w[1] = early_read_w;
    wire [7:0] early_read_regions1_q_w;
    wire unused_early_read_regions1_w = ^(early_read_regions1_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_early_read_regions1 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{early_read_regions_w[1]}}}),
        .data1_i({{6{1'b0}}, {2{early_read_regions_w[1]}}}),
        .select_i(1'b0),
        .data_o(early_read_regions1_q_w)
    );
    assign early_read_regions_w[2 +: 2] = early_read_regions1_q_w[1:0];
    wire [7:0] early_read_regions2_q_w;
    wire unused_early_read_regions2_w = ^(early_read_regions2_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_early_read_regions2 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{early_read_regions_w[2]}}}),
        .data1_i({{6{1'b0}}, {2{early_read_regions_w[2]}}}),
        .select_i(1'b0),
        .data_o(early_read_regions2_q_w)
    );
    assign early_read_regions_w[4 +: 2] = early_read_regions2_q_w[1:0];
    wire [7:0] early_read_regions3_q_w;
    wire unused_early_read_regions3_w = ^(early_read_regions3_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_early_read_regions3 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{early_read_regions_w[3]}}}),
        .data1_i({{6{1'b0}}, {2{early_read_regions_w[3]}}}),
        .select_i(1'b0),
        .data_o(early_read_regions3_q_w)
    );
    assign early_read_regions_w[6 +: 2] = early_read_regions3_q_w[1:0];
    wire [7:0] early_read_regions4_q_w;
    wire unused_early_read_regions4_w = ^(early_read_regions4_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_early_read_regions4 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{early_read_regions_w[4]}}}),
        .data1_i({{6{1'b0}}, {2{early_read_regions_w[4]}}}),
        .select_i(1'b0),
        .data_o(early_read_regions4_q_w)
    );
    assign early_read_regions_w[8 +: 2] = early_read_regions4_q_w[1:0];
    wire [7:0] early_read_regions5_q_w;
    wire unused_early_read_regions5_w = ^(early_read_regions5_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_early_read_regions5 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{early_read_regions_w[5]}}}),
        .data1_i({{6{1'b0}}, {2{early_read_regions_w[5]}}}),
        .select_i(1'b0),
        .data_o(early_read_regions5_q_w)
    );
    assign early_read_regions_w[10 +: 2] = early_read_regions5_q_w[1:0];
    wire [7:0] early_read_regions6_q_w;
    wire unused_early_read_regions6_w = ^(early_read_regions6_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_early_read_regions6 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{early_read_regions_w[6]}}}),
        .data1_i({{6{1'b0}}, {2{early_read_regions_w[6]}}}),
        .select_i(1'b0),
        .data_o(early_read_regions6_q_w)
    );
    assign early_read_regions_w[12 +: 2] = early_read_regions6_q_w[1:0];
    wire [7:0] early_read_regions7_q_w;
    wire unused_early_read_regions7_w = ^(early_read_regions7_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_early_read_regions7 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{early_read_regions_w[7]}}}),
        .data1_i({{6{1'b0}}, {2{early_read_regions_w[7]}}}),
        .select_i(1'b0),
        .data_o(early_read_regions7_q_w)
    );
    assign early_read_regions_w[14 +: 2] = early_read_regions7_q_w[1:0];
    wire unused_early_read_regions_w = ^early_read_regions_w;

    generate
        if (ISSUE_WIDTH == 1) begin : g_early_port
            wire [31:0] port_addr_a_w = query_addr_w;
            wire [31:0] port_addr_b_w = dc_early_addr_i;
            wire [1:0] port_addr_regions_w;
            wire [7:0] port_addr_regions_q_w;
            wire unused_port_addr_regions_w = ^(port_addr_regions_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_port_addr_regions (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{early_read_regions_w[8]}}}),
                .data1_i({{6{1'b0}}, {2{early_read_regions_w[8]}}}),
                .select_i(1'b0),
                .data_o(port_addr_regions_q_w)
            );
            assign port_addr_regions_w = port_addr_regions_q_w[1:0];
            wire [7:0] port_addr0_q_w;
            wire unused_port_addr0_w = ^(port_addr0_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_port_addr0 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, port_addr_a_w[7:0]}),
                .data1_i({{0{1'b0}}, port_addr_b_w[7:0]}),
                .select_i(port_addr_regions_w[0]),
                .data_o(port_addr0_q_w)
            );
            assign port_addr_w[7:0] = port_addr0_q_w[7:0];
            wire [7:0] port_addr8_q_w;
            wire unused_port_addr8_w = ^(port_addr8_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_port_addr8 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, port_addr_a_w[15:8]}),
                .data1_i({{0{1'b0}}, port_addr_b_w[15:8]}),
                .select_i(port_addr_regions_w[0]),
                .data_o(port_addr8_q_w)
            );
            assign port_addr_w[15:8] = port_addr8_q_w[7:0];
            wire [7:0] port_addr16_q_w;
            wire unused_port_addr16_w = ^(port_addr16_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_port_addr16 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, port_addr_a_w[23:16]}),
                .data1_i({{0{1'b0}}, port_addr_b_w[23:16]}),
                .select_i(port_addr_regions_w[1]),
                .data_o(port_addr16_q_w)
            );
            assign port_addr_w[23:16] = port_addr16_q_w[7:0];
            wire [7:0] port_addr24_q_w;
            wire unused_port_addr24_w = ^(port_addr24_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_port_addr24 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, port_addr_a_w[31:24]}),
                .data1_i({{0{1'b0}}, port_addr_b_w[31:24]}),
                .select_i(port_addr_regions_w[1]),
                .data_o(port_addr24_q_w)
            );
            assign port_addr_w[31:24] = port_addr24_q_w[7:0];
        end else begin : g_normal_port
            assign port_addr_w = query_addr_w;
        end
    endgenerate

    assign pipe_use_w = pipe_valid_r && (pipe_refresh_r || !resolved_r[pipe_slot_r]);
    // Carry reduction keeps each RAM tag comparison to one ordinary LUT
    // before its final validity/response qualification.
    assign tag_unequal0_w = {1'b0, !tag0_w[19], (tag0_w[17:0] ^ pipe_addr_r[31:14])} + 20'h7ffff;
    assign tag_unequal1_w = {1'b0, !tag1_w[19], (tag1_w[17:0] ^ pipe_addr_r[31:14])} + 20'h7ffff;
    assign hit_w = pipe_early_r ? pipe_early_hit_r :
        {!tag_unequal1_w[19],
        !tag_unequal0_w[19]};
    // A blocked older miss owns replay; younger lookups cannot start a fill/preparation.
    assign pipe_ordered_w = pipe_refresh_r || pipe_slot_r == head_r ||
        !valid_r[head_r] || resolved_r[head_r];
    assign pipe_resolved_w = pipe_error_r || pipe_device_r ||
        (pipe_cached_r && pipe_array_r && |hit_w &&
        (!pipe_store_r || (state_r == S_IDLE && maint_state_r == M_IDLE &&
        pipe_ordered_w)));
    assign pipe_miss_w = pipe_use_w && pipe_ordered_w && pipe_cached_r &&
        pipe_array_r && !(|hit_w) && state_r == S_IDLE && maint_state_r == M_IDLE &&
        device_state_r == D_IDLE && !commit_device_w;
    assign store_drain_wait_w = |pending_cached_store_w || !lsu_store_drained_i;
    assign miss_store_wait_w = pipe_miss_w && !pipe_refresh_r &&
        !pipe_canceled_w && store_drain_wait_w;
    assign pipe_age_w = pipe_tag_r - dc_age_head_i;
    assign cancel_age_w = dc_cancel_tag_i - dc_age_head_i;
    assign pipe_canceled_w = !pipe_refresh_r && (canceled_r[pipe_slot_r] ||
        (dc_cancel_valid_i && pipe_age_w >= cancel_age_w));
    // Resolve the registered context before applying the current RAM hit.
    assign response_lookup_w = valid_r[head_r] && !canceled_r[head_r] &&
        !resolved_r[head_r] && pipe_use_w && !pipe_refresh_r && pipe_slot_r == head_r;
    assign response_saved_w = valid_r[head_r] && !canceled_r[head_r] &&
        resolved_r[head_r] && (maint_state_r == M_IDLE ||
        result_device_r[head_r] || result_error_r[head_r]);
    assign response_cached_w = response_lookup_w && maint_state_r == M_IDLE &&
        pipe_cached_r && pipe_array_r &&
        (!pipe_store_r || (state_r == S_IDLE && pipe_ordered_w));
    (* keep = "true", syn_keep = 1 *) wire response_normal_w =
        response_cached_w && !pipe_early_r;
    (* keep = "true", syn_keep = 1 *) wire response_registered_w = response_saved_w ||
        (response_lookup_w && (pipe_device_r || pipe_error_r)) ||
        (response_cached_w && pipe_early_r && |pipe_early_hit_r);
    assign dc_resp_context_o = {response_normal_w, response_registered_w};
    assign dc_resp_match_o = {!tag_unequal1_w[19], !tag_unequal0_w[19]};
    assign dc_resp_valid_o = dc_resp_context_o[0] ||
        (dc_resp_context_o[1] && |dc_resp_match_o);
    assign dc_resp_known_way1_o = resolved_r[head_r] ? result_hit_r[head_r][1] :
        !(pipe_device_r || pipe_error_r) && pipe_early_hit_r[1];
    assign dc_resp_tag_o = tag_r[head_r];
    assign dc_resp_beat_o = beat_r[head_r];
    // A valid response is either the saved head or its current pipe lookup.
    // Select payloads from the registered resolution state, independently of
    // the current hit/response-valid reduction; invalid payloads are unused.
    assign dc_resp_way_hit_o = resolved_r[head_r] ? result_hit_r[head_r] :
        (pipe_device_r || pipe_error_r ? 2'b01 : hit_w);
    assign dc_resp_way0_data_o = resolved_r[head_r] ? result0_r[head_r] : response0_w;
    assign dc_resp_way1_data_o = resolved_r[head_r] ? result1_r[head_r] : response1_w;
    assign dc_resp_error_o = resolved_r[head_r] ? result_error_r[head_r] : pipe_error_r;
    assign dc_resp_device_o = resolved_r[head_r] ? result_device_r[head_r] : pipe_device_r;
    assign raw0_w = pipe_addr_r[2] ? data0_w[63:32] : data0_w[31:0];
    assign raw1_w = pipe_addr_r[2] ? data1_w[63:32] : data1_w[31:0];
    assign merge_w = pipe_buffer_valid_r && pipe_buffer_addr_r[31:2] == pipe_addr_r[31:2];
    assign merge_mask_w = {{8{pipe_buffer_mask_r[3]}}, {8{pipe_buffer_mask_r[2]}},
                        {8{pipe_buffer_mask_r[1]}}, {8{pipe_buffer_mask_r[0]}}};
    assign merged0_w = merge_w ? (raw0_w & ~merge_mask_w) |
        (pipe_buffer_data_r & merge_mask_w) : raw0_w;
    assign merged1_w = merge_w ? (raw1_w & ~merge_mask_w) |
        (pipe_buffer_data_r & merge_mask_w) : raw1_w;
    assign current_merge_w = buffer_valid_r && buffer_addr_r[31:2] == pipe_addr_r[31:2];
    assign current_mask_w = {{8{buffer_mask_r[3]}}, {8{buffer_mask_r[2]}},
                            {8{buffer_mask_r[1]}}, {8{buffer_mask_r[0]}}};
    assign final0_w = current_merge_w ? (merged0_w & ~current_mask_w) |
        (buffer_data_r & current_mask_w) : merged0_w;
    assign final1_w = current_merge_w ? (merged1_w & ~current_mask_w) |
        (buffer_data_r & current_mask_w) : merged1_w;
    assign response0_w = pipe_early_r ? pipe_early0_r :
        final0_w >> {pipe_addr_r[1:0], 3'd0};
    assign response1_w = pipe_early_r ? pipe_early1_r :
        final1_w >> {pipe_addr_r[1:0], 3'd0};
    assign normal_replacement_w = !tag0_w[19] ? 1'b0 : !tag1_w[19] ? 1'b1 : lru_w;
    assign early_replacement_w = !early_tag_way_w[0][19] ? 1'b0 :
        !early_tag_way_w[1][19] ? 1'b1 : early_lru_w;
    // Capture the selected victim of the lookup, not both way tags.
    assign early_victim_w = {early_replacement_w,
        early_tag_way_w[0][19] && early_tag_way_w[1][19] &&
        (early_lru_w ? early_tag_way_w[1][18] : early_tag_way_w[0][18]),
        early_replacement_w ? early_tag_way_w[1][17:0] : early_tag_way_w[0][17:0]};
    assign normal_victim_w = {normal_replacement_w,
        tag0_w[19] && tag1_w[19] && (lru_w ? tag1_w[18] : tag0_w[18]),
        normal_replacement_w ? tag1_w[17:0] : tag0_w[17:0]};
    assign replacement_w = pipe_victim_w[19];
    assign victim_tag_w = pipe_victim_w[17:0];
    assign victim_dirty_w = pipe_victim_w[18] || (pipe_buffer_valid_r &&
        pipe_buffer_addr_r[13:5] == pipe_addr_r[13:5] &&
        pipe_buffer_way_r == replacement_w) || (buffer_valid_r &&
        buffer_addr_r[13:5] == pipe_addr_r[13:5] && buffer_way_r == replacement_w) ||
        (commit_cached_w && pending_addr_r[commit_index_w][13:5] == pipe_addr_r[13:5] &&
        pending_way_r[commit_index_w] == replacement_w);
    assign pipe_index_w = {pipe_tag_r, pipe_beat_r};
    assign commit_index_w = {dc_commit_tag_i, dc_commit_beat_i};
    assign done_space_w = !done_valid_r || dc_done_ready_i;
    assign dc_commit_ready_o = !scan_r && done_space_w && device_state_r == D_IDLE &&
        state_r == S_IDLE && !refresh_busy_r && !refresh_needed_w &&
        (pending_device_r[commit_index_w] ||
        maint_state_r == M_IDLE || maint_state_r == M_START);
    assign commit_fire_w = dc_commit_valid_i && dc_commit_ready_o;
    assign commit_cached_w = commit_fire_w && !pending_device_r[commit_index_w] &&
        !refresh_failed_w;
    assign commit_device_w = commit_fire_w && pending_device_r[commit_index_w];
    assign dc_done_valid_o = done_valid_r;
    assign dc_done_tag_o = done_tag_r;
    assign dc_done_beat_o = done_beat_r;
    assign dc_done_error_o = done_error_r;
    assign dc_done_data_o = done_data_r;
    assign dc_early_resp_valid_o = early_valid_r;
    assign dc_early_resp_tag_o = early_tag_r;
    assign early_tag_unequal0_w =
        {1'b0, !early_tag_way_w[0][19],
        (early_tag_way_w[0][17:0] ^ early_addr_r[31:14])} + 20'h7ffff;
    assign early_tag_unequal1_w =
        {1'b0, !early_tag_way_w[1][19],
        (early_tag_way_w[1][17:0] ^ early_addr_r[31:14])} + 20'h7ffff;
    assign early_hit_w = {
        !early_tag_unequal1_w[19],
        !early_tag_unequal0_w[19]};
    // Early hits require array_free_w: scan, refill, writeback and
    // maintenance tag writes are excluded by registered state. The write
    // buffer is the only remaining writer and updates its tag set as well.
    // Maintenance/fence acceptance discards the held query. Remaining
    // writers use registered set addresses, independent of tag RAM results.
    assign early_array_write_w = early_buffer_write_w ||
        (scan_r && scan_idx_r == early_addr_r[13:5]) ||
        (state_r == S_FILL && axi_rvalid_i && miss_addr_r[13:5] == early_addr_r[13:5]);
    assign early_buffer_write_w = buffer_valid_r &&
        buffer_addr_r[13:5] == early_addr_r[13:5];
    assign early_conflict_word_w = early_addr_r[31:2];
    // CPU 5.1: ID suppresses new queries whenever the shared cancel is valid.
    // Cancellation therefore only examines the already registered query tag.
    assign early_cancel_w = dc_cancel_valid_i &&
        (early_tag_r-dc_age_head_i) >= cancel_age_w;
    assign early_consume_w = accept_w && dc_req_early_i && early_valid_r &&
        early_tag_r == dc_req_tag_i;
    assign early_reuse_w = early_valid_r && early_grant_r && early_cached_r &&
        !(|early_conflict_w) && array_free_w && !maint_accept_w && !fence_accept_w &&
        !early_buffer_write_w;
    assign dc_early_known_hit_o = early_reuse_w && early_held_r ? early_held_hit_r : 2'b00;
    assign dc_early_lookup_o = early_reuse_w && !early_held_r;
    assign dc_early_match_o = early_hit_w;
    assign dc_early_data_live_o = !early_held_r;
    assign dc_early_hit_o = dc_early_known_hit_o |
        ({2{dc_early_lookup_o}} & dc_early_match_o);
    assign early_shift0_w = early_data_way_w[0] >>
        {(ISSUE_WIDTH == 1 && early_addr_r[2]),early_addr_r[1:0],3'd0};
    assign dc_early_way0_data_o = early_held_r ? early_held_data_r : early_shift0_w[31:0];
    assign early_shift1_w = early_data_way_w[1] >>
        {(ISSUE_WIDTH == 1 && early_addr_r[2]),early_addr_r[1:0],3'd0};
    assign dc_early_way1_data_o = early_held_r ? early_held_data_r : early_shift1_w[31:0];
    assign device_shift_w = axi_rdata_i >> {device_addr_r[2:0], 3'd0};
    assign maint_req_ready_o = !scan_r && maint_state_r == M_IDLE &&
        lsu_store_drained_i && !buffer_valid_r;
    assign dc_fence_ready_o = maint_req_ready_o && !maint_req_valid_i;
    assign maint_accept_w = maint_req_valid_i && maint_req_ready_o;
    assign invalidate_accept_w = maint_accept_w && maint_size_i != 0 &&
        (maint_cmd_i == 2 || maint_cmd_i == 3);
    assign fence_accept_w = dc_fence_valid_i && dc_fence_ready_o;
    assign maint_busy_o = maint_state_r != M_IDLE;
    assign dc_fence_done_o = fence_done_r;
    assign range_end_w = {1'b0, maint_addr_i} + {1'b0, maint_size_i};
    assign range_lines_w = ({1'b0, range_end_w} + 34'd31) >> 5;
    assign maint_read_w = maint_state_r == M_READ && state_r == S_IDLE &&
        !buffer_valid_r && device_state_r == D_IDLE;
    assign maint_line0_w = {tag0_w[17:0], maint_idx_r, 5'd0};
    assign maint_line1_w = {tag1_w[17:0], maint_idx_r, 5'd0};
    assign maint_match0_w = tag0_w[19] && (maint_cmd_r == 4 ||
        ({2'b0, tag0_w[17:0], maint_idx_r} < maint_end_r &&
        {tag0_w[17:0], maint_idx_r} >= maint_start_r));
    assign maint_match1_w = tag1_w[19] && (maint_cmd_r == 4 ||
        ({2'b0, tag1_w[17:0], maint_idx_r} < maint_end_r &&
        {tag1_w[17:0], maint_idx_r} >= maint_start_r));
    assign maint_clean_w = maint_cmd_r != 2;
    assign maint_inv_w = maint_cmd_r == 2 || maint_cmd_r == 3;
    assign maint_clear0_w = maint_state_r == M_CHECK && state_r == S_IDLE &&
        maint_match0_w && !(maint_clean_w && tag0_w[18]);
    assign maint_clear1_w = maint_state_r == M_CHECK && state_r == S_IDLE &&
        maint_match1_w && !(maint_clean_w && tag1_w[18]);
    assign wb_finish_w = state_r == S_WB_B && axi_bvalid_i;
    assign fill_last_w = state_r == S_FILL && axi_rvalid_i && axi_rlast_i;
    assign fill_word_w = miss_addr_r[2] ? axi_rdata_i[63:32] : axi_rdata_i[31:0];
    wire [4:0] read_flags_w = {1'b0,read_array_w,early_read_regions_w[9],
    maint_read_w,(state_r == S_WB_READ)} + 5'h0f;
    wire unused_read_flags_w = ^read_flags_w[3:0];
    assign read_enable_w = read_flags_w[4];

    wire [8:0] writeback_set_w;
    wire [8:0] writeback_set_a_w = port_addr_w[13:5];
    wire [8:0] writeback_set_b_w = wb_addr_r[13:5];
    wire [0:0] writeback_set_regions_w;
    wire [7:0] writeback_set_regions_q_w;
    wire unused_writeback_set_regions_w = ^(writeback_set_regions_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_writeback_set_regions (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, {1{state_r == S_WB_READ}}}),
        .data1_i({{7{1'b0}}, {1{state_r == S_WB_READ}}}),
        .select_i(1'b0),
        .data_o(writeback_set_regions_q_w)
    );
    assign writeback_set_regions_w = writeback_set_regions_q_w[0:0];
    wire [7:0] writeback_set0_q_w;
    wire unused_writeback_set0_w = ^(writeback_set0_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_writeback_set0 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, writeback_set_a_w[7:0]}),
        .data1_i({{0{1'b0}}, writeback_set_b_w[7:0]}),
        .select_i(writeback_set_regions_w[0]),
        .data_o(writeback_set0_q_w)
    );
    assign writeback_set_w[7:0] = writeback_set0_q_w[7:0];
    wire [7:0] writeback_set8_q_w;
    wire unused_writeback_set8_w = ^(writeback_set8_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_writeback_set8 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, writeback_set_a_w[8:8]}),
        .data1_i({{7{1'b0}}, writeback_set_b_w[8:8]}),
        .select_i(writeback_set_regions_w[0]),
        .data_o(writeback_set8_q_w)
    );
    assign writeback_set_w[8:8] = writeback_set8_q_w[0:0];
    wire [8:0] read_set_a_w = writeback_set_w;
    wire [8:0] read_set_b_w = maint_idx_r;
    wire [0:0] read_set_regions_w;
    wire [7:0] read_set_regions_q_w;
    wire unused_read_set_regions_w = ^(read_set_regions_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_set_regions (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, {1{maint_read_w}}}),
        .data1_i({{7{1'b0}}, {1{maint_read_w}}}),
        .select_i(1'b0),
        .data_o(read_set_regions_q_w)
    );
    assign read_set_regions_w = read_set_regions_q_w[0:0];
    wire [7:0] read_set0_q_w;
    wire unused_read_set0_w = ^(read_set0_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_set0 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, read_set_a_w[7:0]}),
        .data1_i({{0{1'b0}}, read_set_b_w[7:0]}),
        .select_i(read_set_regions_w[0]),
        .data_o(read_set0_q_w)
    );
    assign read_set_w[7:0] = read_set0_q_w[7:0];
    wire [7:0] read_set8_q_w;
    wire unused_read_set8_w = ^(read_set8_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_set8 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, read_set_a_w[8:8]}),
        .data1_i({{7{1'b0}}, read_set_b_w[8:8]}),
        .select_i(read_set_regions_w[0]),
        .data_o(read_set8_q_w)
    );
    assign read_set_w[8:8] = read_set8_q_w[0:0];

    wire [10:0] read_data_addr_a_w = port_addr_w[13:3];
    wire [10:0] read_data_addr_b_w = {wb_addr_r[13:5],bus_beat_r};
    wire [0:0] read_data_addr_regions_w;
    wire [7:0] read_data_addr_regions_q_w;
    wire unused_read_data_addr_regions_w = ^(read_data_addr_regions_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_data_addr_regions (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, {1{state_r == S_WB_READ}}}),
        .data1_i({{7{1'b0}}, {1{state_r == S_WB_READ}}}),
        .select_i(1'b0),
        .data_o(read_data_addr_regions_q_w)
    );
    assign read_data_addr_regions_w = read_data_addr_regions_q_w[0:0];
    wire [7:0] read_data_addr0_q_w;
    wire unused_read_data_addr0_w = ^(read_data_addr0_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_data_addr0 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, read_data_addr_a_w[7:0]}),
        .data1_i({{0{1'b0}}, read_data_addr_b_w[7:0]}),
        .select_i(read_data_addr_regions_w[0]),
        .data_o(read_data_addr0_q_w)
    );
    assign read_data_addr_w[7:0] = read_data_addr0_q_w[7:0];
    wire [7:0] read_data_addr8_q_w;
    wire unused_read_data_addr8_w = ^(read_data_addr8_q_w >> 3);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_data_addr8 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{5{1'b0}}, read_data_addr_a_w[10:8]}),
        .data1_i({{5{1'b0}}, read_data_addr_b_w[10:8]}),
        .select_i(read_data_addr_regions_w[0]),
        .data_o(read_data_addr8_q_w)
    );
    assign read_data_addr_w[10:8] = read_data_addr8_q_w[2:0];

    assign data_write_w = buffer_valid_r || (state_r == S_FILL && axi_rvalid_i);
    assign data_write_addr_w = buffer_valid_r ? buffer_addr_r[13:3] :
        {miss_addr_r[13:5], bus_beat_r};
    assign data_write_data_w = buffer_valid_r ?
        (buffer_addr_r[2] ? {buffer_data_r, 32'd0} : {32'd0, buffer_data_r}) : axi_rdata_i;
    assign data_write_mask_w = buffer_valid_r ?
        (buffer_addr_r[2] ? {buffer_mask_r, 4'd0} : {4'd0, buffer_mask_r}) : 8'hff;
    assign tag_fill_w = fill_last_w && !fill_error_r && axi_rresp_i == 0;
    assign tag_replace_w = state_r == S_FILL && axi_rvalid_i && bus_beat_r == 0;
    assign dc_wb_event_o = state_r == S_WB_AR && axi_awready_i;
    assign dc_miss_event_o = pipe_miss_w && !pipe_canceled_w;
    assign wb_err_o = wb_err_r;
    assign wb_err_addr_o = wb_err_addr_r;
    assign selected_data_w = victim_r ? data1_w : data0_w;
    assign axi_arid_o = 4'd0;
    assign axi_araddr_o = device_state_r == D_READ_AR ? device_addr_r :
        {miss_addr_r[31:5], 5'd0};
    assign axi_arlen_o = device_state_r == D_READ_AR ? 8'd0 : 8'd3;
    assign axi_arsize_o = device_state_r == D_READ_AR ? {1'b0, device_size_r} : 3'd3;
    assign axi_arburst_o = 2'b01;
    assign axi_arvalid_o = device_state_r == D_READ_AR || state_r == S_FILL_AR;
    assign axi_rready_o = device_state_r == D_READ ? done_space_w : state_r == S_FILL;
    assign axi_awid_o = 4'd0;
    assign axi_awaddr_o = device_state_r == D_WRITE ? device_addr_r : wb_addr_r;
    assign axi_awlen_o = device_state_r == D_WRITE ? 8'd0 : 8'd3;
    assign axi_awsize_o = device_state_r == D_WRITE ? {1'b0, device_size_r} : 3'd3;
    assign axi_awburst_o = 2'b01;
    assign axi_awvalid_o = device_state_r == D_WRITE ? !device_aw_r : state_r == S_WB_AR;
    assign axi_wdata_o = device_state_r == D_WRITE ?
        {32'd0, device_data_r} << {device_addr_r[2:0], 3'd0} : selected_data_w;
    assign axi_wstrb_o = device_state_r == D_WRITE ?
        {4'd0, device_mask_r} << device_addr_r[2:0] : 8'hff;
    assign axi_wlast_o = device_state_r == D_WRITE || bus_beat_r == 3;
    assign axi_wvalid_o = device_state_r == D_WRITE ? !device_w_r : state_r == S_WB_DATA;
    assign axi_bready_o = device_state_r == D_B ? done_space_w : state_r == S_WB_B;
    assign unused_w = ^{tag_unequal0_w[18:0], tag_unequal1_w[18:0],
        early_tag_unequal0_w[18:0], early_tag_unequal1_w[18:0],
        dc_req_data_i, dc_req_mask_i, axi_rid_i, axi_bid_i,
        miss_addr_r[1:0],
        pipe_buffer_addr_r[1:0], early_shift0_w[63:32], early_shift1_w[63:32],
        device_shift_w[63:32], port_addr_w[31:14], port_addr_w[2:0]};
    wire drop_w;
    wire release_w;
    wire [33:0] range_count_w;
    reg device_canceled_r;
    wire [T-1:0] device_age_w;
    wire device_cancel_w;
    assign device_age_w = device_index_r[T:1] - dc_age_head_i;
    assign device_cancel_w = device_canceled_r ||
        (dc_cancel_valid_i && device_age_w >= cancel_age_w);
    assign drop_w = valid_r[head_r] && canceled_r[head_r] && state_r == S_IDLE;
    assign release_w = pop_w || drop_w;
    assign range_count_w = range_lines_w - {7'd0, maint_addr_i[31:5]};
    wire [2:0] lru_read_flags_w = {1'b0,read_array_w,
    (ISSUE_WIDTH == 1 && early_read_regions_w[9])} + 3'd3;
    wire lru_read_w = lru_read_flags_w[2];
    wire unused_lru_read_w = ^lru_read_flags_w[1:0];
    genvar way;
    genvar word_bank;
    genvar record;
    generate
        for (record = 0; record < 2*N; record = record + 1) begin : g_conflict
            // Comparison leaves are independent; the reduction only qualifies an early hit.
            assign pending_cached_store_w[record] = pending_valid_r[record] &&
                pending_store_r[record] && !pending_device_r[record] && !pending_stale_r[record];
            assign early_conflict_w[record] = pending_valid_r[record] &&
                pending_store_r[record] &&
                pending_addr_r[record][31:2] == early_conflict_word_w;
        end
        for (way = 0; way < 2; way = way + 1) begin : g_way
            localparam WAY = way != 0;
            wire tag_write_w;
            reg [8:0] tag_addr_w;
            reg [19:0] tag_data_w;
            wire clear_w;
            wire [19:0] read_tag_w;
            wire unused_tag_dirty_w;
            assign unused_tag_dirty_w = read_tag_w[18];
            assign read_tag_w = WAY ? tag1_w : tag0_w;
            assign clear_w = WAY ? maint_clear1_w : maint_clear0_w;
            assign tag_write_w = scan_r || (buffer_valid_r && buffer_way_r == WAY) ||
                ((tag_fill_w || tag_replace_w) && victim_r == WAY) || clear_w ||
                (wb_finish_w && wb_maint_r && victim_r == WAY);
            always @(*) begin
                tag_addr_w = miss_addr_r[13:5];
                tag_data_w = {tag_fill_w, 1'b0, miss_addr_r[31:14]};
                if (clear_w) begin
                    tag_addr_w = maint_idx_r;
                    tag_data_w = {read_tag_w[19] && !maint_inv_w, 1'b0, read_tag_w[17:0]};
                end
                if (wb_finish_w && wb_maint_r) begin
                    tag_addr_w = wb_addr_r[13:5];
                    tag_data_w = {!maint_inv_w, 1'b0, wb_addr_r[31:14]};
                end
                if (buffer_valid_r) begin
                    tag_addr_w = buffer_addr_r[13:5];
                    tag_data_w = {2'b11, buffer_addr_r[31:14]};
                end
                if (scan_r) begin
                    tag_addr_w = scan_idx_r;
                    tag_data_w = 20'd0;
                end
            end
            edrv32_ram_cpu2_cache_dtag u_tag (
                .clk_i(clk_i),
                .wr_en_i(tag_write_w),
                .wr_addr_i(tag_addr_w),
                .wr_data_i(tag_data_w),
                .rd_en_i(ISSUE_WIDTH == 1 ? read_enable_w :
                    read_array_w || maint_read_w || state_r == S_WB_READ),
                .rd_addr_i(read_set_w),
                .rd_data_o(tag_way_w[way])
            );
            if (ISSUE_WIDTH == 1) begin : g_single_read
                edrv32_ram_cpu2_cache_data64 u_data (
                    .clk_i(clk_i),
                    .wr_en_i(data_write_w &&
                        (buffer_valid_r ? buffer_way_r == WAY : victim_r == WAY)),
                    .wr_addr_i(data_write_addr_w),
                    .wr_data_i(data_write_data_w),
                    .wr_mask_i(data_write_mask_w),
                    .rd_en_i(read_enable_w),
                    .rd_addr_i(read_data_addr_w),
                    .rd_data_o(data_way_w[way])
                );
                assign early_tag_way_w[way] = tag_way_w[way];
                assign early_data_way_w[way] = data_way_w[way];
            end else begin : g_word_banks
                wire [31:0] bank_data_w [0:3];
                wire [31:0] low_word_w;
                wire [31:0] high_word_w;
                wire [31:0] early_word_w;
                edrv32_ram_cpu2_cache_dtag u_early_tag (
                    .clk_i(clk_i),
                    .wr_en_i(tag_write_w),
                    .wr_addr_i(tag_addr_w),
                    .wr_data_i(tag_data_w),
                    .rd_en_i(early_read_regions_w[14]),
                    .rd_addr_i(dc_early_addr_i[13:5]),
                    .rd_data_o(early_tag_way_w[way])
                );
                for (word_bank = 0; word_bank < 4; word_bank = word_bank+1) begin : g_bank
                    localparam [1:0] BANK = word_bank;
                    wire normal_read_w = (read_array_w && !query_store_w &&
                        query_addr_w[3:2] == BANK) ||
                        (state_r == S_WB_READ && read_data_addr_w[0] == BANK[1]);
                    wire early_bank_read_w;
                    wire [7:0] early_bank_read_q_w;
                    wire unused_early_bank_read_w = ^(early_bank_read_q_w >> 1);
                    (* keep = "true", keep_hierarchy =
                        "yes" *) edrv32_cpu2_late_mux8 u_early_bank_read (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i({{7{1'b0}}, 1'b0}),
                        .data1_i({{7{1'b0}}, (dc_early_addr_i[3:2] == BANK)}),
                        .select_i(early_read_regions_w[10+word_bank]),
                        .data_o(early_bank_read_q_w)
                    );
                    assign early_bank_read_w = early_bank_read_q_w[0:0];

                    wire [9:0] normal_row_w = {read_data_addr_w[10:2],read_data_addr_w[1]};
                    wire [9:0] early_row_w = {dc_early_addr_i[13:5],dc_early_addr_i[4]};
                    wire [2:0] bank_read_flags_w =
                    {1'b0,normal_read_w,early_bank_read_w} + 3'd3;
                    wire bank_read_w = bank_read_flags_w[2];
                    wire unused_bank_read_w = ^bank_read_flags_w[1:0];
                    wire [9:0] bank_read_row_w;
                    wire [9:0] bank_read_row_a_w = early_row_w;
                    wire [9:0] bank_read_row_b_w = normal_row_w;
                    wire [3:0] bank_read_row_select_w;
                    assign bank_read_row_select_w[1] = normal_read_w;
                    wire [7:0] bank_read_row_copy1_q_w;
                    wire unused_bank_read_row_copy1_w = ^(bank_read_row_copy1_q_w >> 2);
                    (* keep = "true", keep_hierarchy =
                        "yes" *) edrv32_cpu2_late_mux8 u_bank_read_row_copy1 (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i({{6{1'b0}}, {2{bank_read_row_select_w[1]}}}),
                        .data1_i({{6{1'b0}}, {2{bank_read_row_select_w[1]}}}),
                        .select_i(1'b0),
                        .data_o(bank_read_row_copy1_q_w)
                    );
                    assign bank_read_row_select_w[2 +: 2] = bank_read_row_copy1_q_w[1:0];
                    wire [7:0] bank_read_row0_q_w;
                    wire unused_bank_read_row0_w = ^(bank_read_row0_q_w >> 8);
                    (* keep = "true", keep_hierarchy =
                        "yes" *) edrv32_cpu2_late_mux8 u_bank_read_row0 (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i({{0{1'b0}}, bank_read_row_a_w[7:0]}),
                        .data1_i({{0{1'b0}}, bank_read_row_b_w[7:0]}),
                        .select_i(bank_read_row_select_w[2]),
                        .data_o(bank_read_row0_q_w)
                    );
                    assign bank_read_row_w[7:0] = bank_read_row0_q_w[7:0];
                    wire [7:0] bank_read_row8_q_w;
                    wire unused_bank_read_row8_w = ^(bank_read_row8_q_w >> 2);
                    (* keep = "true", keep_hierarchy =
                        "yes" *) edrv32_cpu2_late_mux8 u_bank_read_row8 (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i({{6{1'b0}}, bank_read_row_a_w[9:8]}),
                        .data1_i({{6{1'b0}}, bank_read_row_b_w[9:8]}),
                        .select_i(bank_read_row_select_w[2]),
                        .data_o(bank_read_row8_q_w)
                    );
                    assign bank_read_row_w[9:8] = bank_read_row8_q_w[1:0];
                    wire unused_bank_read_row_select_w = ^bank_read_row_select_w;
                    assign bank_read_row_select_w[0] = 1'b0;
                    edrv32_ram_cpu2_cache_word_bank u_data (
                        .clk_i(clk_i),
                        .wr_en_i(data_write_w &&
                            (buffer_valid_r ? buffer_way_r == WAY : victim_r == WAY) &&
                            data_write_addr_w[0] == BANK[1]),
                        .wr_addr_i({data_write_addr_w[10:2],data_write_addr_w[1]}),
                        .wr_data_i(data_write_data_w[32*(word_bank%2) +: 32]),
                        .wr_mask_i(data_write_mask_w[4*(word_bank%2) +: 4]),
                        .rd_en_i(bank_read_w),
                        .rd_addr_i(bank_read_row_w),
                        .rd_data_o(bank_data_w[word_bank])
                    );
                end
                // Normal requests need one word; eviction reads both words of a bus beat.
                assign low_word_w = state_r == S_WB_DATA ?
                    (bus_beat_r[0] ? bank_data_w[2] : bank_data_w[0]) :
                    (pipe_addr_r[3] ? bank_data_w[2] : bank_data_w[0]);
                assign high_word_w = state_r == S_WB_DATA ?
                    (bus_beat_r[0] ? bank_data_w[3] : bank_data_w[1]) :
                    (pipe_addr_r[3] ? bank_data_w[3] : bank_data_w[1]);
                assign data_way_w[way] = {high_word_w,low_word_w};
                assign early_word_w =
                    ({32{early_addr_r[3:2] == 2'd0}} & bank_data_w[0]) |
                    ({32{early_addr_r[3:2] == 2'd1}} & bank_data_w[1]) |
                    ({32{early_addr_r[3:2] == 2'd2}} & bank_data_w[2]) |
                    ({32{early_addr_r[3:2] == 2'd3}} & bank_data_w[3]);
                assign early_data_way_w[way] = {32'd0,early_word_w};
            end
        end
    endgenerate
    edrv32_ram_cpu2_cache_lru u_lru (
        .clk_i(clk_i),
        .wr_en_i(scan_r || lru_valid_r),
        .wr_addr_i(scan_r ? scan_idx_r : lru_set_r),
        .wr_data_i(scan_r ? 1'b0 : lru_data_r),
        .rd_en_i(lru_read_w),
        .rd_addr_i(ISSUE_WIDTH == 1 ? port_addr_w[13:5] : query_addr_w[13:5]),
        .rd_data_o(lru_w)
    );

    // Preserve the old control/data FFs and CEs. Only the incoming ID query
    // selects their replacement values; ordinary response control is unchanged.
    wire early_clear_w = early_cancel_w || early_consume_w || early_array_write_w ||
    maint_accept_w || fence_accept_w;
    wire early_old_conflict_w = early_valid_r && ((|early_conflict_w) ||
        (buffer_valid_r && buffer_addr_r[31:2] == early_addr_r[31:2]));
    wire [2:0] early_base_w = {
    early_valid_r && !early_clear_w,
    early_grant_r && !early_clear_w && !early_old_conflict_w,
    !early_clear_w && (early_valid_r || early_held_r)};
    wire [29:0] new_buffer_word_w = buffer_addr_r[31:2];
    wire [9:0] new_buffer_equal_w;
    genvar early_buffer_part;
    generate
        for (early_buffer_part = 0; early_buffer_part < 10;
            early_buffer_part = early_buffer_part+1) begin : g_early_buffer_word
            assign new_buffer_equal_w[early_buffer_part] =
            new_buffer_word_w[3*early_buffer_part +: 3] ==
            dc_early_addr_i[3*early_buffer_part+2 +: 3];
        end
    endgenerate
    wire [11:0] new_buffer_unequal_w =
    {1'b0,!buffer_valid_r,~new_buffer_equal_w} + 12'h7ff;
    wire unused_new_buffer_w = ^new_buffer_unequal_w[10:0];
    wire early_new_grant_w;
    wire early_new_query_w;
    wire [2:0] early_next_w;
    wire [7:0] early_new_grant_q_w;
    wire unused_early_new_grant_w = ^(early_new_grant_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_early_new_grant (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, 1'b0}),
        .data1_i({{7{1'b0}}, early_read_regions_w[15]}),
        .select_i(new_buffer_unequal_w[11]),
        .data_o(early_new_grant_q_w)
    );
    assign early_new_grant_w = early_new_grant_q_w[0:0];
    wire [7:0] early_new_query_q_w;
    wire unused_early_new_query_w = ^(early_new_query_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_early_new_query (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, 1'b0}),
        .data1_i({{7{1'b0}}, (!maint_accept_w && !fence_accept_w)}),
        .select_i(early_valid_regions_w[7]),
        .data_o(early_new_query_q_w)
    );
    assign early_new_query_w = early_new_query_q_w[0:0];
    wire [7:0] early_state_q_w;
    wire unused_early_state_w = ^(early_state_q_w >> 3);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_early_state (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{5{1'b0}}, early_base_w}),
        .data1_i({{5{1'b0}}, {1'b1,early_new_grant_w,1'b0}}),
        .select_i(early_new_query_w),
        .data_o(early_state_q_w)
    );
    assign early_next_w = early_state_q_w[2:0];
    assign early_held_next_w = early_next_w[0];

    wire [32-SRAM_BITS:0] early_sram_unequal_w =
    {1'b0,(dc_early_addr_i[31:SRAM_BITS] ^ EDRV32_SRAM_BASE[31:SRAM_BITS])} +
    {1'b0,{(32-SRAM_BITS){1'b1}}};
    wire [32-DDR_BITS:0] early_ddr_unequal_w =
    {1'b0,(dc_early_addr_i[31:DDR_BITS] ^ EDRV32_DDR_BASE[31:DDR_BITS])} +
    {1'b0,{(32-DDR_BITS){1'b1}}};
    wire [2:0] early_region_w = {1'b0,!early_sram_unequal_w[32-SRAM_BITS],
    !early_ddr_unequal_w[32-DDR_BITS]} + 3'd3;
    wire unused_early_region_w = ^{early_sram_unequal_w[31-SRAM_BITS:0],
    early_ddr_unequal_w[31-DDR_BITS:0],early_region_w[1:0]};
    wire [31:0] early_capture_data_w;
    genvar capture_half;
    generate
        for (capture_half = 0; capture_half < 2;
            capture_half = capture_half+1) begin : g_capture_way
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_way (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i(early_shift0_w[16*capture_half +: 16]),
                .data1_i(early_shift1_w[16*capture_half +: 16]),
                .live_i(early_valid_r && !early_held_r),
                .known_way1_i(1'b0),
                .late_way1_i(dc_early_match_o[1]),
                .data_o(early_capture_data_w[16*capture_half +: 16])
            );
        end
    endgenerate
    genvar meta_part;
    generate
        if (ISSUE_WIDTH == 1) begin : g_shared_early_lru
            assign early_lru_w = lru_w;
        end else begin : g_early_lru
            // The second image keeps the same writes and read capture edge.
            edrv32_ram_cpu2_cache_lru u_lru (
                .clk_i(clk_i),
                .wr_en_i(scan_r || lru_valid_r),
                .wr_addr_i(scan_r ? scan_idx_r : lru_set_r),
                .wr_data_i(scan_r ? 1'b0 : lru_data_r),
                .rd_en_i(early_read_regions_w[15]),
                .rd_addr_i(dc_early_addr_i[13:5]),
                .rd_data_o(early_lru_w)
            );
        end
        for (meta_part = 0; meta_part < 3; meta_part = meta_part+1) begin : g_early_victim
            localparam BITS = meta_part == 2 ? 6 : 7;
            (* keep = "true", syn_preserve = 1, syn_keep = 1 *) reg held_r;
            (* keep = "true", syn_preserve = 1, syn_keep = 1 *) reg early_source_r;
            reg [BITS-1:0] held_victim_r;
            reg [BITS-1:0] pipe_victim_r;
            (* keep = "true" *) always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) held_r <= 1'b0;
                else held_r <= early_held_next_w;
            end
            (* keep = "true" *) always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) early_source_r <= 1'b0;
                else early_source_r <= promote_w;
            end
            always @(posedge clk_i) begin
                if (!held_r) held_victim_r <= early_victim_w[7*meta_part +: BITS];
                pipe_victim_r <= held_r ? held_victim_r : early_victim_w[7*meta_part +: BITS];
            end
            assign pipe_victim_w[7*meta_part +: BITS] = early_source_r ?
                pipe_victim_r : normal_victim_w[7*meta_part +: BITS];
        end
    endgenerate

    // Retain the existing main held-state copy beside the three metadata
    // copies; identical next values must not collapse their physical regions.
    (* keep = "true" *) always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) early_held_r <= 1'b0;
        else early_held_r <= early_next_w[0];
    end
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            state_r <= S_IDLE;
            maint_state_r <= M_IDLE;
            device_state_r <= D_IDLE;
            scan_r <= 1'b1;
            scan_idx_r <= 9'd0;
            valid_r <= 2'd0;
            resolved_r <= 2'd0;
            canceled_r <= 2'd0;
            head_r <= 1'b0;
            tail_r <= 1'b0;
            count_r <= 2'd0;
            pipe_valid_r <= 1'b0;
            pending_valid_r <= 0;
            pending_stale_r <= 0;
            refresh_busy_r <= 1'b0;
            pipe_refresh_r <= 1'b0;
            miss_refresh_r <= 1'b0;
            refresh_error_r <= 1'b0;
            buffer_valid_r <= 1'b0;
            early_valid_r <= 1'b0;
            early_grant_r <= 1'b0;
            bus_beat_r <= 2'd0;
            fill_error_r <= 1'b0;
            segment_dirty_r <= 32'd0;
            fence_done_r <= 1'b0;
            wb_err_r <= 1'b0;
            done_valid_r <= 1'b0;
            device_aw_r <= 1'b0;
            device_w_r <= 1'b0;
            device_canceled_r <= 1'b0;
            lru_valid_r <= 1'b0;
        end else begin
            fence_done_r <= 1'b0;
            wb_err_r <= 1'b0;
            lru_valid_r <= 1'b0;
            pipe_valid_r <= query_w;
            if (query_w) pipe_refresh_r <= refresh_start_w;
            if (refresh_start_w) begin
                refresh_busy_r <= 1'b1;
                refresh_error_r <= 1'b0;
            end
            if (commit_fire_w && refresh_failed_w) refresh_error_r <= 1'b0;
            early_valid_r <= early_next_w[2];
            early_grant_r <= early_next_w[1];
            if (scan_r) begin
                scan_idx_r <= scan_idx_r + 9'd1;
                if (scan_idx_r == 511) scan_r <= 1'b0;
            end
            if (done_valid_r && dc_done_ready_i) done_valid_r <= 1'b0;
            // The preceding buffer entry drains on this edge; a new entry may replace it.
            buffer_valid_r <= commit_cached_w;
            if (buffer_valid_r) segment_dirty_r[buffer_addr_r[13:9]] <= 1'b1;
            if (release_w) begin
                valid_r[head_r] <= 1'b0;
                head_r <= !head_r;
            end
            if (accept_w) begin
                valid_r[tail_r] <= 1'b1;
                resolved_r[tail_r] <= 1'b0;
                canceled_r[tail_r] <= dc_cancel_valid_i &&
                    ((dc_req_tag_i - dc_age_head_i) >= cancel_age_w);
                tail_r <= !tail_r;
            end
            if (pipe_use_w && pipe_resolved_w) begin
                if (pipe_refresh_r) begin
                    refresh_busy_r <= 1'b0;
                    pending_stale_r[refresh_index_r] <= 1'b0;
                    pending_valid_r[refresh_index_r] <= 1'b1;
                end else begin
                    resolved_r[pipe_slot_r] <= 1'b1;
                    if (!pipe_canceled_w && !pipe_error_r && (pipe_store_r || pipe_device_r)) begin
                        pending_valid_r[pipe_index_w] <= 1'b1;
                        pending_stale_r[pipe_index_w] <= 1'b0;
                    end
                end
                lru_valid_r <= pipe_cached_r && |hit_w;
            end
            if (fill_last_w) begin
                if (miss_refresh_r) begin
                    refresh_busy_r <= 1'b0;
                    refresh_error_r <= fill_error_r || |axi_rresp_i;
                    pending_stale_r[refresh_index_r] <= 1'b0;
                    pending_valid_r[refresh_index_r] <= !(fill_error_r || |axi_rresp_i);
                    if (fill_error_r || |axi_rresp_i) wb_err_r <= 1'b1;
                end else begin
                    resolved_r[miss_slot_r] <= 1'b1;
                    if (!canceled_r[miss_slot_r] && store_r[miss_slot_r] &&
                        !(fill_error_r || |axi_rresp_i)) begin
                        pending_valid_r[{tag_r[miss_slot_r], beat_r[miss_slot_r]}] <= 1'b1;
                        pending_stale_r[{tag_r[miss_slot_r], beat_r[miss_slot_r]}] <= 1'b0;
                    end
                end
                lru_valid_r <= tag_fill_w;
            end
            // Invalid records have no transaction; fresh preparation replaces their stale bit.
            if (invalidate_accept_w || (pipe_miss_w && pipe_refresh_r))
                pending_stale_r <= {2*N{1'b1}};
            if (commit_fire_w) pending_valid_r[commit_index_w] <= 1'b0;
            if (dc_cancel_valid_i) begin
                if (valid_r[0] && ((tag_r[0] - dc_age_head_i) >= cancel_age_w))
                    canceled_r[0] <= 1'b1;
                if (valid_r[1] && ((tag_r[1] - dc_age_head_i) >= cancel_age_w))
                    canceled_r[1] <= 1'b1;
                for (entry = 0; entry < 2*N; entry = entry + 1) begin
                    if (((entry[T:1] - dc_age_head_i) >= cancel_age_w))
                        pending_valid_r[entry] <= 1'b0;
                end
                if (done_valid_r && ((done_tag_r - dc_age_head_i) >= cancel_age_w))
                    done_valid_r <= 1'b0;
                if (device_state_r != D_IDLE && device_age_w >= cancel_age_w)
                    device_canceled_r <= 1'b1;
            end
            case ({accept_w, release_w})
                2'b10: count_r <= count_r + 2'd1;
                2'b01: count_r <= count_r - 2'd1;
                default: begin end
            endcase
            begin
                case (state_r)
                    S_IDLE: begin
                        if (pipe_miss_w && device_state_r == D_IDLE && !commit_device_w &&
                            !pipe_canceled_w && (!store_drain_wait_w || pipe_refresh_r)) begin
                            miss_refresh_r <= pipe_refresh_r;
                            state_r <= victim_dirty_w ? S_WB_AR : S_FILL_AR;
                            bus_beat_r <= 2'd0;
                            fill_error_r <= 1'b0;
                            wb_maint_r <= 1'b0;
                        end
                    end
                    S_WB_AR: if (axi_awready_i) state_r <= S_WB_READ;
                    S_WB_READ: state_r <= S_WB_DATA;
                    S_WB_DATA: begin
                        if (axi_wready_i) begin
                            bus_beat_r <= bus_beat_r + 2'd1;
                            state_r <= bus_beat_r == 3 ? S_WB_B : S_WB_READ;
                        end
                    end
                    S_WB_B: begin
                        if (axi_bvalid_i) begin
                            if (|axi_bresp_i) wb_err_r <= 1'b1;
                            if (wb_maint_r) begin
                                state_r <= S_IDLE;
                                maint_state_r <= maint_way_r ? M_NEXT : M_WAY1;
                            end else begin
                                state_r <= S_FILL_AR;
                                bus_beat_r <= 2'd0;
                            end
                        end
                    end
                    S_FILL_AR: if (axi_arready_i) state_r <= S_FILL;
                    S_FILL: begin
                        if (axi_rvalid_i) begin
                            fill_error_r <= fill_error_r || |axi_rresp_i;
                            bus_beat_r <= bus_beat_r + 2'd1;
                            if (axi_rlast_i) state_r <= S_IDLE;
                        end
                    end
                    default: begin end
                endcase
            end
            if (maint_accept_w || fence_accept_w) begin
                maint_state_r <= maint_accept_w && maint_cmd_i != 4 && maint_size_i == 0 ?
                    M_IDLE : M_START;
            end else begin
                case (maint_state_r)
                    M_START: begin
                        // Old commits were drained at acceptance. Newly committed stale
                        // targets must retry after invalidation, rather than block its scan.
                        if ((maint_inv_w || lsu_store_drained_i) && !buffer_valid_r &&
                            state_r == S_IDLE && !pipe_valid_r) begin
                            if (maint_cmd_r == 0 || maint_left_r == 0) begin
                                maint_state_r <= M_IDLE;
                                fence_done_r <= maint_fence_r;
                            end else maint_state_r <= M_READ;
                        end
                    end
                    M_READ: begin
                        if (maint_read_w && !commit_device_w) begin
                            if (maint_cmd_r == 4 && maint_idx_r[3:0] == 0 &&
                                !segment_dirty_r[maint_idx_r[8:4]]) begin
                                if (maint_left_r <= 16) begin
                                    maint_state_r <= M_IDLE;
                                    fence_done_r <= maint_fence_r;
                                end
                            end else maint_state_r <= M_CHECK;
                        end
                    end
                    M_CHECK: begin
                        if (state_r == S_IDLE && device_state_r == D_IDLE && !commit_device_w) begin
                            if (maint_match0_w && maint_clean_w && tag0_w[18]) begin
                                state_r <= S_WB_AR;
                                bus_beat_r <= 2'd0;
                                wb_maint_r <= 1'b1;
                                maint_way_r <= 1'b0;
                                maint_state_r <= M_WAIT;
                            end else if (maint_match1_w && maint_clean_w && tag1_w[18]) begin
                                state_r <= S_WB_AR;
                                bus_beat_r <= 2'd0;
                                wb_maint_r <= 1'b1;
                                maint_way_r <= 1'b1;
                                maint_state_r <= M_WAIT;
                            end else maint_state_r <= M_NEXT;
                        end
                    end
                    M_WAY1: begin
                        if (device_state_r == D_IDLE && !commit_device_w) begin
                            if (maint_tag1_r[19:18] == 2'b11 && maint_clean_w &&
                                (maint_cmd_r == 4 ||
                                ({2'b0, maint_tag1_r[17:0], maint_idx_r} < maint_end_r &&
                                {maint_tag1_r[17:0], maint_idx_r} >= maint_start_r))) begin
                                state_r <= S_WB_AR;
                                bus_beat_r <= 2'd0;
                                wb_maint_r <= 1'b1;
                                maint_way_r <= 1'b1;
                                maint_state_r <= M_WAIT;
                            end else maint_state_r <= M_NEXT;
                        end
                    end
                    M_NEXT: begin
                        if (maint_cmd_r == 4 && maint_idx_r[3:0] == 15)
                            segment_dirty_r[maint_idx_r[8:4]] <= 1'b0;
                        if (maint_left_r == 1) begin
                            maint_state_r <= M_IDLE;
                            fence_done_r <= maint_fence_r;
                        end else maint_state_r <= M_READ;
                    end
                    default: begin end
                endcase
            end
            if (commit_device_w) begin
                device_state_r <= pending_store_r[commit_index_w] ? D_WRITE : D_READ_AR;
                device_aw_r <= 1'b0;
                device_w_r <= 1'b0;
                device_canceled_r <= 1'b0;
            end else begin
                case (device_state_r)
                    D_READ_AR: if (axi_arready_i) device_state_r <= D_READ;
                    D_READ: begin
                        if (axi_rvalid_i && done_space_w) begin
                            done_valid_r <= !device_cancel_w;
                            done_error_r <= |axi_rresp_i;
                            device_state_r <= D_IDLE;
                        end
                    end
                    D_WRITE: begin
                        if (axi_awready_i) device_aw_r <= 1'b1;
                        if (axi_wready_i) device_w_r <= 1'b1;
                        if ((device_aw_r || axi_awready_i) && (device_w_r || axi_wready_i))
                            device_state_r <= D_B;
                    end
                    D_B: begin
                        if (axi_bvalid_i && done_space_w) begin
                            done_valid_r <= !device_cancel_w;
                            done_error_r <= |axi_bresp_i;
                            device_state_r <= D_IDLE;
                        end
                    end
                    default: begin end
                endcase
            end
        end
    end
    always @(posedge clk_i) begin
        if (accept_w) begin
            addr_r[tail_r] <= dc_req_addr_i;
            tag_r[tail_r] <= dc_req_tag_i;
            beat_r[tail_r] <= dc_req_beat_i;
            store_r[tail_r] <= dc_req_store_i;
            size_r[tail_r] <= dc_req_size_i;
        end
        if (refresh_start_w) refresh_index_r <= commit_index_w;
        if (query_w) begin
            pipe_slot_r <= refresh_start_w ? head_r : replay_w ? head_r : tail_r;
            pipe_addr_r <= query_addr_w;
            pipe_tag_r <= refresh_start_w ? dc_commit_tag_i :
                replay_w ? tag_r[head_r] : dc_req_tag_i;
            pipe_beat_r <= refresh_start_w ? dc_commit_beat_i :
                replay_w ? beat_r[head_r] : dc_req_beat_i;
            pipe_store_r <= query_store_w;
            pipe_size_r <= query_size_w;
            pipe_array_r <= array_free_w;
            pipe_early_r <= promote_w;
            pipe_cached_r <= query_cached_w;
            pipe_device_r <= query_device_w;
            pipe_error_r <= query_error_w;
            pipe_buffer_valid_r <= buffer_valid_r;
            pipe_buffer_addr_r <= buffer_addr_r;
            pipe_buffer_way_r <= buffer_way_r;
            pipe_buffer_data_r <= buffer_data_r;
            pipe_buffer_mask_r <= buffer_mask_r;
            pipe_early0_r <= dc_early_way0_data_o;
            pipe_early1_r <= dc_early_way1_data_o;
            pipe_early_hit_r <= dc_early_hit_o;
        end
        if (early_valid_regions_w[4]) early_addr_r[15:0] <= dc_early_addr_i[15:0];
        if (early_valid_regions_w[5]) early_addr_r[31:16] <= dc_early_addr_i[31:16];
        if (early_valid_regions_w[6]) begin
            early_tag_r <= dc_early_tag_i;
            early_cached_r <= early_region_w[2];
        end
        if (early_valid_r && !early_held_r) begin
            early_held_data_r <= early_capture_data_w;
            early_held_hit_r <= early_hit_w;
        end
        if (pipe_use_w && pipe_resolved_w && !pipe_refresh_r) begin
            result0_r[pipe_slot_r] <= response0_w;
            result1_r[pipe_slot_r] <= response1_w;
            result_hit_r[pipe_slot_r] <= pipe_device_r || pipe_error_r ? 2'b01 : hit_w;
            result_error_r[pipe_slot_r] <= pipe_error_r;
            result_device_r[pipe_slot_r] <= pipe_device_r;
            if (pipe_store_r || pipe_device_r) begin
                pending_addr_r[pipe_index_w] <= pipe_addr_r;
                pending_store_r[pipe_index_w] <= pipe_store_r;
                pending_device_r[pipe_index_w] <= pipe_device_r;
                pending_size_r[pipe_index_w] <= pipe_size_r;
                pending_way_r[pipe_index_w] <= hit_w[1];
            end
            lru_set_r <= pipe_addr_r[13:5];
            lru_data_r <= !hit_w[1];
        end
        if (pipe_use_w && pipe_resolved_w && pipe_refresh_r) begin
            pending_way_r[refresh_index_r] <= hit_w[1];
            lru_set_r <= pipe_addr_r[13:5];
            lru_data_r <= !hit_w[1];
        end
        if (pipe_miss_w) begin
            miss_addr_r <= pipe_addr_r;
            miss_slot_r <= pipe_slot_r;
            victim_r <= replacement_w;
            wb_addr_r <= {victim_tag_w,
                        pipe_addr_r[13:5], 5'd0};
        end
        if (state_r == S_FILL && !miss_refresh_r && axi_rvalid_i &&
            bus_beat_r == miss_addr_r[4:3])
            result0_r[miss_slot_r] <= fill_word_w >> {miss_addr_r[1:0], 3'd0};
        if (fill_last_w && !miss_refresh_r) begin
            result_hit_r[miss_slot_r] <= 2'b01;
            result_error_r[miss_slot_r] <= fill_error_r || |axi_rresp_i;
            result_device_r[miss_slot_r] <= 1'b0;
            if (store_r[miss_slot_r]) begin
                pending_addr_r[{tag_r[miss_slot_r], beat_r[miss_slot_r]}] <=
                    addr_r[miss_slot_r];
                pending_store_r[{tag_r[miss_slot_r], beat_r[miss_slot_r]}] <= 1'b1;
                pending_device_r[{tag_r[miss_slot_r], beat_r[miss_slot_r]}] <= 1'b0;
                pending_size_r[{tag_r[miss_slot_r], beat_r[miss_slot_r]}] <= size_r[miss_slot_r];
            pending_way_r[{tag_r[miss_slot_r], beat_r[miss_slot_r]}] <= victim_r;
            end
            lru_set_r <= miss_addr_r[13:5];
            lru_data_r <= !victim_r;
        end
        if (fill_last_w && miss_refresh_r) begin
            pending_way_r[refresh_index_r] <= victim_r;
            lru_set_r <= miss_addr_r[13:5];
            lru_data_r <= !victim_r;
            if (fill_error_r || |axi_rresp_i) wb_err_addr_r <= miss_addr_r;
        end
        if (commit_cached_w) begin
            buffer_addr_r <= pending_addr_r[commit_index_w];
            buffer_way_r <= pending_way_r[commit_index_w];
            buffer_data_r <= dc_commit_data_i << {pending_addr_r[commit_index_w][1:0], 3'd0};
            buffer_mask_r <= dc_commit_mask_i << pending_addr_r[commit_index_w][1:0];
            done_tag_r <= dc_commit_tag_i;
            done_beat_r <= dc_commit_beat_i;
        end
        if (commit_device_w) begin
            device_index_r <= commit_index_w;
            device_addr_r <= pending_addr_r[commit_index_w];
            device_size_r <= pending_size_r[commit_index_w];
            device_data_r <= dc_commit_data_i;
            device_mask_r <= dc_commit_mask_i;
        end
        if ((device_state_r == D_READ && axi_rvalid_i && done_space_w) ||
            (device_state_r == D_B && axi_bvalid_i && done_space_w)) begin
            done_tag_r <= device_index_r[T:1];
            done_beat_r <= device_index_r[0];
            done_data_r <= device_shift_w[31:0];
        end
        if (maint_accept_w || fence_accept_w) begin
            maint_cmd_r <= fence_accept_w ? (dc_fence_clean_all_i ? 3'd4 : 3'd0) :
                maint_cmd_i;
            maint_start_r <= maint_addr_i[31:5];
            maint_end_r <= range_lines_w[28:0];
            maint_idx_r <= (fence_accept_w || maint_cmd_i == 4) ? 9'd0 : maint_addr_i[13:5];
            maint_left_r <= (fence_accept_w || maint_cmd_i == 4) ? 10'd512 :
                maint_size_i == 0 ? 10'd0 : range_count_w >= 512 ? 10'd512 :
                range_count_w[9:0];
            maint_fence_r <= fence_accept_w;
        end else if (maint_state_r == M_READ && maint_read_w && !commit_device_w &&
            maint_cmd_r == 4 && maint_idx_r[3:0] == 0 &&
            !segment_dirty_r[maint_idx_r[8:4]]) begin
            maint_idx_r <= maint_idx_r + 9'd16;
            maint_left_r <= maint_left_r - 10'd16;
        end else if (maint_state_r == M_NEXT) begin
            maint_idx_r <= maint_idx_r + 9'd1;
            maint_left_r <= maint_left_r - 10'd1;
        end
        if (maint_state_r == M_CHECK && state_r == S_IDLE &&
            device_state_r == D_IDLE && !commit_device_w) begin
            maint_tag1_r <= tag1_w;
            if (maint_match0_w && maint_clean_w && tag0_w[18]) begin
                wb_addr_r <= maint_line0_w;
                victim_r <= 1'b0;
            end else if (maint_match1_w && maint_clean_w && tag1_w[18]) begin
                wb_addr_r <= maint_line1_w;
                victim_r <= 1'b1;
            end
        end
        if (maint_state_r == M_WAY1 && device_state_r == D_IDLE && !commit_device_w) begin
            wb_addr_r <= {maint_tag1_r[17:0], maint_idx_r, 5'd0};
            victim_r <= 1'b1;
        end
        if (wb_finish_w && |axi_bresp_i) wb_err_addr_r <= wb_addr_r;
    end
    wire trace_device_write_w;
    assign trace_device_write_w = device_state_r == D_WRITE && !device_w_r && axi_wready_i;
    // Cached stores became architectural at retirement; only device beats report effects.
    assign trace_mem_effect_valid_o = trace_device_write_w;
    assign trace_mem_effect_tag_o = device_index_r[T:1];
    assign trace_mem_effect_addr_o = device_addr_r;
    assign trace_mem_effect_data_o = device_data_r;
    assign trace_mem_effect_mask_o = device_mask_r;
    assign debug_miss_o = state_r != S_IDLE;
endmodule
