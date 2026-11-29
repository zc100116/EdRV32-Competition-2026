// File: edrv32_gpu2_tile_cache.v
// Spec: gpu-v2-spec 2.8, banked texture cache and merged line refills.
// Description: Sixteen ordered two-pixel batches; hit reads drain before FIFO replacement.
//              One accepted two-beat DDR burst, with all same-line waiters published together.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_cache #(
    parameter CACHE_KIB = 64
) (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Eight byte-addressed taps, four for each pixel lane.
    input wire request_valid_i,
    output wire request_ready_o,
    input wire [255:0] request_addresses_i,
    input wire [7:0] request_mask_i,
    input wire request_layout_i,
    output wire response_valid_o,
    input wire response_ready_i,
    output wire [255:0] response_words_o,
    output wire [7:0] response_mask_o,
    output wire response_layout_o,

    // T texture read channel; size=32 bytes, INCR, two beats per line.
    output wire arvalid_o,
    input wire arready_i,
    output wire [31:0] araddr_o,
    output wire [3:0] arlen_o,
    input wire rvalid_i,
    output wire rready_o,
    input wire [255:0] rdata_i,
    input wire [1:0] rresp_i,
    input wire rlast_i,

    // Invalidation is ordered after all preceding responses have retired.
    input wire invalidate_valid_i,
    output wire invalidate_ready_o,
    output wire invalidate_done_o,
    input wire gpu_stop_i,
    output wire idle_o,
    output wire miss_o
);
    localparam [3:0] S_CLEAR = 4'd0;
    localparam [3:0] S_RUN = 4'd1;
    localparam [3:0] S_DRAIN = 4'd2;
    localparam [3:0] S_MISS_ADDR = 4'd3;
    localparam [3:0] S_VICTIM_REQ = 4'd4;
    localparam [3:0] S_VICTIM_WAIT = 4'd5;
    localparam [3:0] S_FILL = 4'd6;
    localparam [3:0] S_FILL_READ = 4'd7;
    localparam [3:0] S_STOP = 4'd8;
    localparam [3:0] S_STOP_CLEAR = 4'd9;
    localparam [2:0] T_UNKNOWN = 3'd0;
    localparam [2:0] T_TAG_PENDING = 3'd1;
    localparam [2:0] T_READY = 3'd2;
    localparam [2:0] T_DATA_PENDING = 3'd3;
    localparam [2:0] T_DONE = 3'd4;
    localparam [2:0] T_MISS = 3'd5;
    localparam [2:0] T_WAIT = 3'd6;
    localparam integer LAST_SET = CACHE_KIB*4-1;
    reg [3:0] state_r;
    reg [9:0] clear_set_r;
    reg invalidate_pending_r;
    reg invalidate_ready_r;
    reg invalidate_done_r;
    reg miss_r;
    reg arvalid_r;
    reg pending_r;
    reg fill_beat_r;
    reg fill_done_r;
    reg scan_done_r;
    reg [3:0] scan_counter_r;
    reg scan_valid_r;
    reg [3:0] scan_slot_r;
    reg [25:0] active_line_r;
    reg [1:0] active_way_r;
    reg active_layout_r;
    wire [9:0] active_set_w;
    wire [17:0] active_tag_w;
    reg [9:0] unused_active_set_r;
    reg [17:0] unused_active_tag_r;
    wire [4:0] active_location_w;
    wire [15:0] occupied_w;
    wire [3:0] head_w;
    wire queue_idle_w;
    wire allocate_w;
    wire [3:0] allocate_slot_w;
    wire [15:0] complete_w;
    wire [8*(15+1)-1:0] unknown_masks_w;
    wire [8*(15+1)-1:0] ready_masks_w;
    wire [8*(15+1)-1:0] miss_masks_w;
    wire [40*(15+1)-1:0] locations_w;
    wire [15:0] unknown_slots_w;
    wire [15:0] ready_slots_w;
    wire [15:0] miss_slots_w;
    wire [15:0] busy_slots_w;
    reg layouts_r [0:15];
    // Packed read aliases avoid PDS wire-array RAM inference.
    wire [15:0] layouts_r_mux_w;
    assign layouts_r_mux_w[0 +: 1] = layouts_r[0];
    assign layouts_r_mux_w[1 +: 1] = layouts_r[1];
    assign layouts_r_mux_w[2 +: 1] = layouts_r[2];
    assign layouts_r_mux_w[3 +: 1] = layouts_r[3];
    assign layouts_r_mux_w[4 +: 1] = layouts_r[4];
    assign layouts_r_mux_w[5 +: 1] = layouts_r[5];
    assign layouts_r_mux_w[6 +: 1] = layouts_r[6];
    assign layouts_r_mux_w[7 +: 1] = layouts_r[7];
    assign layouts_r_mux_w[8 +: 1] = layouts_r[8];
    assign layouts_r_mux_w[9 +: 1] = layouts_r[9];
    assign layouts_r_mux_w[10 +: 1] = layouts_r[10];
    assign layouts_r_mux_w[11 +: 1] = layouts_r[11];
    assign layouts_r_mux_w[12 +: 1] = layouts_r[12];
    assign layouts_r_mux_w[13 +: 1] = layouts_r[13];
    assign layouts_r_mux_w[14 +: 1] = layouts_r[14];
    assign layouts_r_mux_w[15 +: 1] = layouts_r[15];
    wire tag_enable_w;
    wire data_enable_w;
    wire tag_select_valid_w;
    wire [3:0] tag_select_slot_w;
    wire data_select_valid_w;
    wire [3:0] data_select_slot_w;
    wire miss_select_valid_w;
    wire [3:0] miss_select_slot_w;
    wire [15:0] tag_eligible_w;
    wire [15:0] data_eligible_w;
    reg tag_valid_r;
    reg [3:0] tag_slot_r;
    reg [7:0] tag_mask_r;
    reg data_valid_r;
    reg [3:0] data_slot_r;
    reg [7:0] data_mask_r;
    reg [39:0] data_locations_r;
    wire [3:0] data_address_slot_w;
    wire [255:0] tag_addresses_w;
    wire [255:0] data_addresses_w;
    wire [7:0] tag_granted_w;
    wire [1:0] tag_response_valid_w;
    wire [7:0] tag_response_slot_w;
    wire [15:0] tag_response_mask_w;
    wire [1:0] tag_response_hit_w;
    wire [9:0] tag_response_location_w;
    wire [19:0] tag_response_set_w;
    wire [35:0] tag_response_tag_w;
    wire victim_valid_w;
    wire [1:0] victim_way_w;
    wire lookup_idle_w;
    wire [9:0] tag_write_set_w;
    wire [3:0] tag_write_way_w;
    wire [19:0] tag_write_data_w;
    wire fifo_write_w;
    wire [1:0] fifo_data_w;
    wire [7:0] bank_valid_w;
    wire [79:0] bank_set_w;
    wire [15:0] bank_way_w;
    wire [15:0] bank_word_w;
    wire [63:0] bank_masks_w;
    wire [7:0] data_granted_w;
    // One global bank-request boundary separates address arbitration from native RAM pins.
    reg [7:0] bank_request_valid_r;
    reg [79:0] bank_request_set_r;
    reg [15:0] bank_request_way_r;
    reg [15:0] bank_request_word_r;
    reg [63:0] bank_request_masks_r;
    reg [3:0] bank_request_slot_r;
    wire [7:0] memory_valid_w;
    wire [255:0] memory_data_w;
    reg [63:0] memory_masks_r;
    reg [3:0] memory_slot_r;
    reg return_valid_r;
    reg [255:0] return_words_r;
    reg [63:0] return_masks_r;
    reg [3:0] return_slot_r;
    wire [7:0] result_mask_w;
    wire [255:0] result_words_w;
    wire ar_fire_w;
    wire r_fire_w;
    wire publish_w;
    wire scan_issue_w;
    wire drained_w;
    wire miss_address_w;
    wire [32*(7+1)-1:0] miss_addresses_w;
    reg [3:0] miss_slot_r;
    reg [7:0] miss_mask_r;
    wire [2:0] first_miss_w;
    wire [31:0] miss_address_data_w;
    assign tag_enable_w = state_r == S_RUN || state_r == S_DRAIN;
    assign data_enable_w = tag_enable_w || state_r == S_FILL_READ;
    assign tag_eligible_w = unknown_slots_w & ~(tag_valid_r ? 16'b1 << tag_slot_r : 16'b0);
    assign data_eligible_w = ready_slots_w & ~(data_valid_r ? 16'b1 << data_slot_r : 16'b0);
    assign arvalid_o = arvalid_r;
    assign araddr_o = {active_line_r,6'b0};
    assign arlen_o = 4'd1;
    assign rready_o = pending_r;
    assign ar_fire_w = arvalid_r && arready_i;
    assign r_fire_w = pending_r && rvalid_i;
    assign publish_w = state_r == S_FILL && fill_done_r && scan_done_r &&
        !scan_valid_r && !gpu_stop_i;
    assign scan_issue_w = state_r == S_FILL && !scan_done_r;
    assign drained_w = !(|unknown_slots_w) && !(|ready_slots_w) && !(|busy_slots_w) &&
        lookup_idle_w && !tag_valid_r && !data_valid_r && !(|bank_request_valid_r) &&
        !(|memory_valid_w) && !return_valid_r;
    assign miss_address_w = state_r == S_DRAIN && drained_w && miss_select_valid_w;
    assign data_address_slot_w = scan_issue_w ? scan_counter_r :
        miss_address_w ? miss_select_slot_w : data_select_slot_w;
    assign first_miss_w = miss_mask_r[0] ? 3'd0 : miss_mask_r[1] ? 3'd1 :
        miss_mask_r[2] ? 3'd2 : miss_mask_r[3] ? 3'd3 : miss_mask_r[4] ? 3'd4 :
        miss_mask_r[5] ? 3'd5 : miss_mask_r[6] ? 3'd6 : 3'd7;
    assign miss_address_data_w = miss_addresses_w[(first_miss_w)*32 +: 32];
    assign active_location_w = {active_set_w[9:8],active_way_r,active_layout_r};
    assign invalidate_ready_o = invalidate_ready_r;
    assign invalidate_done_o = invalidate_done_r;
    assign miss_o = miss_r;
    assign idle_o = queue_idle_w && lookup_idle_w && !tag_valid_r && !data_valid_r &&
        !(|bank_request_valid_r) && !(|memory_valid_w) && !return_valid_r &&
        !pending_r && !arvalid_r &&
        (state_r == S_RUN || state_r == S_STOP || state_r == S_STOP_CLEAR);
    generate
        if (CACHE_KIB == 64) begin : g_active64
            assign active_set_w = {2'b0,active_line_r[7:0]};
            assign active_tag_w = active_line_r[25:8];
        end else if (CACHE_KIB == 128) begin : g_active128
            assign active_set_w = {1'b0,active_line_r[8:0]};
            assign active_tag_w = {1'b0,active_line_r[25:9]};
        end else if (CACHE_KIB == 192) begin : g_active192
            assign active_set_w = unused_active_set_r;
            assign active_tag_w = unused_active_tag_r;
        end
    endgenerate
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) pending_r <= 1'b0;
        else if (r_fire_w && rlast_i) pending_r <= 1'b0;
        else if (ar_fire_w) pending_r <= 1'b1;
    end
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            state_r <= S_CLEAR;
            clear_set_r <= 10'b0;
            invalidate_pending_r <= 1'b0;
            invalidate_ready_r <= 1'b0;
            invalidate_done_r <= 1'b0;
            miss_r <= 1'b0;
            arvalid_r <= 1'b0;
            fill_beat_r <= 1'b0;
            fill_done_r <= 1'b0;
            scan_done_r <= 1'b0;
            scan_counter_r <= 4'b0;
        end else if (gpu_stop_i) begin
            state_r <= state_r == S_CLEAR || state_r == S_STOP_CLEAR ? S_STOP_CLEAR : S_STOP;
            clear_set_r <= 10'b0;
            invalidate_pending_r <= 1'b0;
            invalidate_ready_r <= 1'b0;
            invalidate_done_r <= 1'b0;
            miss_r <= 1'b0;
            arvalid_r <= 1'b0;
            fill_beat_r <= 1'b0;
            fill_done_r <= 1'b0;
            scan_done_r <= 1'b0;
            scan_counter_r <= 4'b0;
        end else begin
            invalidate_done_r <= 1'b0;
            miss_r <= 1'b0;
            invalidate_ready_r <= state_r == S_RUN && queue_idle_w && lookup_idle_w &&
                !tag_valid_r && !data_valid_r && !return_valid_r;
            if (ar_fire_w) arvalid_r <= 1'b0;
            if (r_fire_w) begin
                fill_beat_r <= !fill_beat_r;
                if (rlast_i) fill_done_r <= 1'b1;
            end
            if (scan_issue_w) begin
                scan_counter_r <= scan_counter_r + 4'd1;
                if (scan_counter_r == 4'd15) scan_done_r <= 1'b1;
            end
            case (state_r)
                S_CLEAR: begin
                    clear_set_r <= clear_set_r + 10'd1;
                    if ({22'b0,clear_set_r} == LAST_SET) begin
                        state_r <= S_RUN;
                        invalidate_done_r <= invalidate_pending_r;
                        invalidate_pending_r <= 1'b0;
                    end
                end
                S_RUN: begin
                    if (invalidate_valid_i && invalidate_ready_r) begin
                        state_r <= S_CLEAR;
                        clear_set_r <= 10'b0;
                        invalidate_pending_r <= 1'b1;
                    end else if ((tag_response_valid_w[0] && !tag_response_hit_w[0]) ||
                        (tag_response_valid_w[1] && !tag_response_hit_w[1])) state_r <= S_DRAIN;
                end
                S_DRAIN: begin
                    if (miss_address_w) state_r <= S_MISS_ADDR;
                    else if (drained_w && !miss_select_valid_w) state_r <= S_RUN;
                end
                S_MISS_ADDR: state_r <= S_VICTIM_REQ;
                S_VICTIM_REQ: state_r <= S_VICTIM_WAIT;
                S_VICTIM_WAIT: begin
                    if (victim_valid_w) begin
                        state_r <= S_FILL;
                        arvalid_r <= 1'b1;
                        fill_beat_r <= 1'b0;
                        fill_done_r <= 1'b0;
                        scan_done_r <= 1'b0;
                        scan_counter_r <= 4'b0;
                        miss_r <= 1'b1;
                    end
                end
                S_FILL: if (publish_w) state_r <= S_FILL_READ;
                S_FILL_READ: begin
                    if (!(|ready_slots_w) && !(|busy_slots_w) && !data_valid_r &&
                        !(|bank_request_valid_r) && !(|memory_valid_w) && !return_valid_r)
                        state_r <= S_DRAIN;
                end
                S_STOP: if (!pending_r) state_r <= S_RUN;
                S_STOP_CLEAR: if (!pending_r) state_r <= S_CLEAR;
                default: begin end
            endcase
        end
    end
    always @(posedge clk_i) begin
        if (allocate_w) layouts_r[allocate_slot_w] <= request_layout_i;
        if (miss_address_w) begin
            miss_slot_r <= miss_select_slot_w;
            miss_mask_r <= miss_masks_w[(miss_select_slot_w)*8 +: 8];
        end
        if (state_r == S_MISS_ADDR) begin
            active_line_r <= miss_address_data_w[31:6];
            active_layout_r <= layouts_r_mux_w[(miss_slot_r)*1];
        end
        if (victim_valid_w) begin
            active_way_r <= victim_way_w;
            unused_active_set_r <= tag_response_set_w[9:0];
            unused_active_tag_r <= tag_response_tag_w[17:0];
        end
    end
    // Location selection is captured with the address-row read: the 16-slot mux is
    // outside the following seven-level bank arbiter, without reducing its issue rate.
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            tag_valid_r <= 1'b0;
            data_valid_r <= 1'b0;
            scan_valid_r <= 1'b0;
            return_valid_r <= 1'b0;
            bank_request_valid_r <= 8'b0;
        end else if (gpu_stop_i) begin
            tag_valid_r <= 1'b0;
            data_valid_r <= 1'b0;
            scan_valid_r <= 1'b0;
            return_valid_r <= 1'b0;
            bank_request_valid_r <= 8'b0;
        end else begin
            tag_valid_r <= tag_enable_w && tag_select_valid_w;
            data_valid_r <= data_enable_w && data_select_valid_w;
            scan_valid_r <= scan_issue_w;
            return_valid_r <= |memory_valid_w;
            bank_request_valid_r <= bank_valid_w;
        end
    end
    always @(posedge clk_i) begin
        tag_slot_r <= tag_select_slot_w;
        tag_mask_r <= unknown_masks_w[(tag_select_slot_w)*8 +: 8];
        data_slot_r <= data_select_slot_w;
        data_mask_r <= ready_masks_w[(data_select_slot_w)*8 +: 8];
        data_locations_r <= locations_w[(data_select_slot_w)*40 +: 40];
        scan_slot_r <= scan_counter_r;
        // The arbiter's seven-level select ends here. Native RAM input muxing and
        // output way selection are in the next clock interval; II remains one.
        bank_request_set_r <= bank_set_w;
        bank_request_way_r <= bank_way_w;
        bank_request_word_r <= bank_word_w;
        bank_request_masks_r <= bank_masks_w;
        bank_request_slot_r <= data_slot_r;
        memory_masks_r <= bank_request_masks_r;
        memory_slot_r <= bank_request_slot_r;
        // Native DRM output plus way selection is captured before the eight-port
        // return routing. Each RAM-output path therefore ends at this register.
        return_words_r <= memory_data_w;
        return_masks_r <= memory_masks_r;
        return_slot_r <= memory_slot_r;
    end
    edrv32_gpu2_tile_cache_select u_tag_select (
        .eligible_i(tag_eligible_w),
        .head_i(head_w),
        .valid_o(tag_select_valid_w),
        .slot_o(tag_select_slot_w)
    );
    edrv32_gpu2_tile_cache_select u_data_select (
        .eligible_i(data_eligible_w),
        .head_i(head_w),
        .valid_o(data_select_valid_w),
        .slot_o(data_select_slot_w)
    );
    edrv32_gpu2_tile_cache_select u_miss_select (
        .eligible_i(miss_slots_w),
        .head_i(head_w),
        .valid_o(miss_select_valid_w),
        .slot_o(miss_select_slot_w)
    );
    edrv32_gpu2_tile_cache_queue u_queue (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .request_valid_i(request_valid_i),
        .request_ready_o(request_ready_o),
        .request_addresses_i(request_addresses_i),
        .request_mask_i(request_mask_i),
        .request_layout_i(request_layout_i),
        .allocate_o(allocate_w),
        .allocate_slot_o(allocate_slot_w),
        .tag_slot_i(tag_select_slot_w),
        .tag_addresses_o(tag_addresses_w),
        .data_slot_i(data_address_slot_w),
        .data_addresses_o(data_addresses_w),
        .result_slot_i(return_slot_r),
        .result_mask_i(result_mask_w),
        .result_words_i(result_words_w),
        .complete_i(complete_w),
        .response_valid_o(response_valid_o),
        .response_ready_i(response_ready_i),
        .response_words_o(response_words_o),
        .response_mask_o(response_mask_o),
        .response_layout_o(response_layout_o),
        .head_o(head_w),
        .occupied_o(occupied_w),
        .idle_o(queue_idle_w),
        .enable_i(state_r >= S_RUN && state_r <= S_FILL_READ),
        .gpu_stop_i(gpu_stop_i)
    );
    assign tag_write_set_w = state_r == S_CLEAR ? clear_set_r : active_set_w;
    assign tag_write_way_w = gpu_stop_i ? 4'b0 : state_r == S_CLEAR ? 4'b1111 :
        victim_valid_w ? 4'b1 << victim_way_w : publish_w ? 4'b1 << active_way_r : 4'b0;
    // A victim response carries the fresh set/tag; active_set/tag become registered
    // for the following refill. The invalid insertion does not publish texel data.
    wire [9:0] write_set_w;
    assign write_set_w = victim_valid_w ? tag_response_set_w[9:0] : tag_write_set_w;
    assign tag_write_data_w = state_r == S_CLEAR ? 20'b0 :
        {publish_w,active_layout_r,active_tag_w};
    assign fifo_write_w = !gpu_stop_i && (state_r == S_CLEAR || victim_valid_w);
    assign fifo_data_w = state_r == S_CLEAR ? 2'b0 : victim_way_w + 2'd1;
    edrv32_gpu2_tile_cache_lookup #(.CACHE_KIB(CACHE_KIB)) u_lookup (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .request_valid_i(tag_valid_r && !gpu_stop_i),
        .request_slot_i(tag_slot_r),
        .request_mask_i(tag_mask_r),
        .request_addresses_i(tag_addresses_w),
        .request_granted_o(tag_granted_w),
        .victim_valid_i(state_r == S_VICTIM_REQ),
        .victim_address_i({active_line_r,6'b0}),
        .victim_valid_o(victim_valid_w),
        .victim_way_o(victim_way_w),
        .response_valid_o(tag_response_valid_w),
        .response_slot_o(tag_response_slot_w),
        .response_mask_o(tag_response_mask_w),
        .response_hit_o(tag_response_hit_w),
        .response_location_o(tag_response_location_w),
        .response_set_o(tag_response_set_w),
        .response_tag_o(tag_response_tag_w),
        .write_set_i(write_set_w),
        .write_way_i(tag_write_way_w),
        .write_data_i(tag_write_data_w),
        .fifo_write_i(fifo_write_w),
        .fifo_data_i(fifo_data_w),
        .gpu_stop_i(gpu_stop_i),
        .idle_o(lookup_idle_w)
    );
    edrv32_gpu2_tile_cache_reads u_reads (
        .pending_i(data_valid_r && !gpu_stop_i ? data_mask_r : 8'b0),
        .addresses_i(data_addresses_w),
        .locations_i(data_locations_r),
        .read_valid_o(bank_valid_w),
        .read_set_o(bank_set_w),
        .read_way_o(bank_way_w),
        .read_word_o(bank_word_w),
        .read_masks_o(bank_masks_w),
        .granted_o(data_granted_w)
    );
    edrv32_gpu2_tile_cache_data #(.CACHE_KIB(CACHE_KIB)) u_data (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .read_valid_i(bank_request_valid_r & {8{!gpu_stop_i}}),
        .read_set_i(bank_request_set_r),
        .read_way_i(bank_request_way_r),
        .read_word_i(bank_request_word_r),
        .read_valid_o(memory_valid_w),
        .read_data_o(memory_data_w),
        .fill_valid_i(state_r == S_FILL && r_fire_w && !gpu_stop_i),
        .fill_set_i(active_set_w),
        .fill_way_i(active_way_r),
        .fill_layout_i(active_layout_r),
        .fill_beat_i(fill_beat_r),
        .fill_data_i(rdata_i)
    );
    wire [31:0] return_ports_w [0:7];
    genvar tap;
    genvar slot;
    genvar port;
    generate
        for (port = 0; port < 8; port = port+1) begin : g_return_port
            assign return_ports_w[port] = return_words_r[port*32 +: 32];
        end
        for (tap = 0; tap < 8; tap = tap+1) begin : g_return_tap
            wire [7:0] selected_w;
            for (port = 0; port < 8; port = port+1) begin : g_port
                assign selected_w[port] = return_valid_r && return_masks_r[port*8+tap];
            end
            assign result_mask_w[tap] = |selected_w;
            assign result_words_w[tap*32 +: 32] =
                ({32{selected_w[0]}} & return_ports_w[0]) |
                ({32{selected_w[1]}} & return_ports_w[1]) |
                ({32{selected_w[2]}} & return_ports_w[2]) |
                ({32{selected_w[3]}} & return_ports_w[3]) |
                ({32{selected_w[4]}} & return_ports_w[4]) |
                ({32{selected_w[5]}} & return_ports_w[5]) |
                ({32{selected_w[6]}} & return_ports_w[6]) |
                ({32{selected_w[7]}} & return_ports_w[7]);
            assign miss_addresses_w[(tap)*32 +: 32] = data_addresses_w[tap*32 +: 32];
        end
        for (slot = 0; slot < 16; slot = slot+1) begin : g_slot
            localparam [3:0] SLOT = slot;
            wire [39:0] location_row_w;
            wire [7:0] done_w;
            wire [7:0] busy_w;
            wire allocate_slot_event_w;
            assign allocate_slot_event_w = allocate_w && allocate_slot_w == SLOT;
            assign locations_w[(slot)*40 +: 40] = location_row_w;
            assign complete_w[slot] = &done_w;
            assign unknown_slots_w[slot] = occupied_w[slot] && (|unknown_masks_w[(slot)*8 +: 8]);
            assign ready_slots_w[slot] = occupied_w[slot] && (|ready_masks_w[(slot)*8 +: 8]);
            assign miss_slots_w[slot] = occupied_w[slot] && (|miss_masks_w[(slot)*8 +: 8]);
            assign busy_slots_w[slot] = occupied_w[slot] && (|busy_w);
            for (tap = 0; tap < 8; tap = tap+1) begin : g_tap
                reg [2:0] tap_state_r;
                reg [4:0] location_r;
                wire [2:0] state_w;
                wire [2:0] next_state_w;
                wire [4:0] next_location_w;
                wire [25:0] incoming_line_w;
                wire [25:0] scanned_line_w;
                wire tag0_w;
                wire tag1_w;
                wire tag_hit0_w;
                wire tag_hit1_w;
                wire tag_miss_w;
                wire tag_issue_w;
                wire data_issue_w;
                wire done_event_w;
                wire scan_wait_w;
                wire incoming_wait_w;
                wire publish_tap_w;
                wire wait_event_w;
                wire ready_event_w;
                wire update_w;
                wire location_update_w;
                assign state_w = tap_state_r;
                assign location_row_w[tap*5 +: 5] = location_r;
                assign incoming_line_w = request_addresses_i[tap*32+6 +: 26];
                assign scanned_line_w = data_addresses_w[tap*32+6 +: 26];
                assign unknown_masks_w[(slot)*8+(tap)] = state_w == T_UNKNOWN;
                assign ready_masks_w[(slot)*8+(tap)] = state_w == T_READY;
                assign miss_masks_w[(slot)*8+(tap)] = state_w == T_MISS;
                assign done_w[tap] = state_w == T_DONE;
                assign busy_w[tap] = state_w == T_TAG_PENDING || state_w == T_DATA_PENDING;
                assign tag0_w = tag_response_valid_w[0] &&
                    tag_response_slot_w[3:0] == SLOT && tag_response_mask_w[tap];
                assign tag1_w = tag_response_valid_w[1] &&
                    tag_response_slot_w[7:4] == SLOT && tag_response_mask_w[8+tap];
                assign tag_hit0_w = tag0_w && tag_response_hit_w[0];
                assign tag_hit1_w = tag1_w && tag_response_hit_w[1];
                assign tag_miss_w = (tag0_w && !tag_response_hit_w[0]) ||
                    (tag1_w && !tag_response_hit_w[1]);
                assign tag_issue_w = tag_valid_r && tag_slot_r == SLOT &&
                    tag_granted_w[tap];
                assign data_issue_w = data_valid_r && data_slot_r == SLOT &&
                    data_granted_w[tap];
                assign done_event_w = (result_mask_w[tap] && return_slot_r == SLOT) ||
                    (allocate_slot_event_w && !request_mask_i[tap]);
                assign scan_wait_w = scan_valid_r && scan_slot_r == SLOT && state_w == T_MISS &&
                    scanned_line_w == active_line_r;
                assign incoming_wait_w = allocate_slot_event_w && request_mask_i[tap] &&
                    state_r == S_FILL && !publish_w &&
                    incoming_line_w == active_line_r;
                assign publish_tap_w = publish_w && state_w == T_WAIT && occupied_w[slot];
                assign wait_event_w = scan_wait_w || incoming_wait_w;
                assign ready_event_w = publish_tap_w || tag_hit0_w || tag_hit1_w;
                assign update_w = allocate_slot_event_w || tag_issue_w || data_issue_w ||
                    done_event_w || wait_event_w || ready_event_w || tag_miss_w;
                // Events for a tap are disjoint: accepted requests, tag lookup,
                // hit data, and one active-line refill each own a distinct state.
                assign next_state_w =
                    ({3{tag_issue_w}} & T_TAG_PENDING) |
                    ({3{data_issue_w}} & T_DATA_PENDING) |
                    ({3{done_event_w}} & T_DONE) | ({3{wait_event_w}} & T_WAIT) |
                    ({3{ready_event_w}} & T_READY) | ({3{tag_miss_w}} & T_MISS);
                assign location_update_w = publish_tap_w || tag_hit0_w || tag_hit1_w;
                assign next_location_w =
                    ({5{publish_tap_w}} & active_location_w) |
                    ({5{tag_hit0_w}} & tag_response_location_w[4:0]) |
                    ({5{tag_hit1_w}} & tag_response_location_w[9:5]);
                always @(posedge clk_i) begin
                    if (update_w) tap_state_r <= next_state_w;
                    if (location_update_w) location_r <= next_location_w;
                end
            end
        end
    endgenerate
    // P owns read-response fault reporting and gpu_stop. A line becomes valid only
    // at the publication edge after RLAST, so an errored response is never published.
    wire unused_w;
    assign unused_w = ^{rresp_i,tag_response_set_w[19:10],tag_response_tag_w[35:18],
        miss_mask_r[7],miss_address_data_w[5:0]};
endmodule
