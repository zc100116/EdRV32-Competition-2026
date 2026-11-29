// File: edrv32_gpu2_cmd_control.v
// Spec: gpu-v2-spec 2.2/5/6; unit-interfaces 4.1/4.2/4.4.
// Description: Two submitted-list ownership records, two frame slots and four pixel tokens.
//              A geometry-idle boundary identifies each list before later geometry is issued.
// Clock domain: clk_gpu.
module edrv32_gpu2_cmd_control (
    // Register control, geometry status, command DMA and ordered pixel work.
    input wire clk_i,
    input wire rst_n_i,
    input wire soft_reset_i,
    input wire doorbell_i,
    input wire abort_i,
    input wire bus_fault_i,
    input wire [31:0] desc_base_i,
    input wire [31:0] desc_count_i,
    input wire geom_idle_i,
    input wire geom_quiet_i,
    input wire tile_quiet_i,
    input wire memory_quiet_i,
    input wire pixel_quiet_i,
    input wire geom_slot_ready_valid_i,
    input wire geom_slot_ready_slot_i,
    output wire cmd_arvalid_o,
    input wire cmd_arready_i,
    output wire [31:0] cmd_araddr_o,
    input wire cmd_rvalid_i,
    output wire cmd_rready_o,
    input wire [255:0] cmd_rdata_i,
    output wire gcmd_valid_o,
    input wire gcmd_ready_i,
    output wire [255:0] gcmd_data_o,
    output wire work_valid_o,
    input wire work_ready_i,
    output wire work_kind_o,
    output wire [31:0] work_desc_o,
    output wire [31:0] work_frame_o,
    output wire [19:0] work_range_o,
    input wire work_done_i,
    output wire busy_o,
    output wire idle_o,
    output wire list_ready_o,
    output wire gpu_stop_o,
    output wire [3:0] slot_status_o,
    output reg done_o,
    output reg frame_o,
    output reg fence_o,
    output reg fault_o,
    output reg aborted_o,
    output reg [31:0] frame_id_o,
    output wire [31:0] fence_sequence_o,
    output reg [1:0] fault_code_o
);
    localparam F_IDLE = 2'd0;
    localparam F_ADDR = 2'd1;
    localparam F_DATA = 2'd2;
    localparam F_WORD = 2'd3;
    localparam D_IDLE = 2'd0;
    localparam D_GEOM = 2'd1;
    localparam D_FENCE = 2'd2;
    localparam D_ERROR = 2'd3;
    reg [1:0] fetch_r;
    reg [1:0] decode_r;
    reg [255:0] packet_r;
    wire [255:0] packet_next_w;
    reg pixel_quiet_r;
    genvar packet_region;
    reg [31:0] command_addr_r;
    reg [31:0] remaining_r;
    reg decoding_r;
    reg current_list_r;
    reg current_slot_r;
    reg geometry_issued_r;
    reg boundary_valid_r;
    reg boundary_owner_r;
    reg halted_r;
    reg stop_r;
    reg abort_pending_r;
    reg [1:0] list_count_r;
    reg list_head_r;
    reg list_tail_r;
    reg [1:0] decoded_r;
    reg [1:0] geometry_done_r;
    reg [2:0] pending0_r;
    reg [2:0] pending1_r;
    reg [3:0] slots_r;
    reg [3:0] slots_w;
    reg [31:0] desc0_r;
    reg [31:0] desc1_r;
    reg [31:0] frame0_r;
    reg [31:0] frame1_r;
    reg [19:0] range0_r;
    reg [19:0] range1_r;
    reg [2:0] queue_r [0:3];
    reg [1:0] queue_head_r;
    reg [1:0] queue_tail_r;
    reg [2:0] queue_count_r;
    reg work_active_r;
    wire [2:0] queue_head_w;
    wire [7:0] opcode_w;
    wire submit_w;
    wire retire_w;
    wire normal_w;
    wire geometry_accept_w;
    wire pixel_accept_w;
    wire pixel_pop_w;
    wire pixel_push_w;
    wire consume_w;
    wire last_w;
    wire fence_ready_w;
    wire opcode_fault_w;
    wire abort_finish_w;
    wire boundary_finish_w;
    wire [1:0] submit_mask_w;
    wire [1:0] retire_mask_w;
    wire [1:0] decode_mask_w;
    wire [1:0] boundary_mask_w;
    wire [1:0] geometry_mask_w;
    wire [1:0] list_change_w;
    wire [1:0] queue_change_w;
    wire push0_w;
    wire push1_w;
    wire pop0_w;
    wire pop1_w;
    wire begin_free_w;
    wire head_ready_w;

    assign opcode_w = packet_r[7:0];
    assign queue_head_w = queue_r[queue_head_r];
    assign busy_o = list_count_r != 2'b0 || abort_pending_r;
    assign idle_o = !busy_o;
    assign list_ready_o = !decoding_r && list_count_r < 2'd2 &&
        !halted_r && !stop_r && !abort_pending_r;
    assign submit_w = doorbell_i && list_ready_o && !abort_i && !bus_fault_i;
    assign normal_w = !stop_r && !abort_pending_r && !abort_i && !bus_fault_i;
    assign retire_w = list_count_r != 2'b0 && decoded_r[list_head_r] &&
        geometry_done_r[list_head_r] && (list_head_r ? pending1_r == 3'b0 :
        pending0_r == 3'b0) && !abort_i && !abort_pending_r;
    assign list_change_w = {submit_w, retire_w};
    assign cmd_arvalid_o = fetch_r == F_ADDR;
    assign cmd_araddr_o = command_addr_r;
    assign cmd_rready_o = fetch_r == F_DATA;
    assign gcmd_valid_o = decode_r == D_GEOM && !stop_r && !abort_pending_r;
    assign gcmd_data_o = packet_r;
    assign geometry_accept_w = gcmd_valid_o && gcmd_ready_i && normal_w;
    assign head_ready_w = queue_head_w[1] ? slots_r[3:2] == 2'd2 : slots_r[1:0] == 2'd2;
    assign work_valid_o = queue_count_r != 3'b0 && !work_active_r &&
        (queue_head_w[0] || head_ready_w) && !stop_r && !abort_pending_r;
    assign work_kind_o = queue_head_w[0];
    assign work_desc_o = queue_head_w[0] ? 32'b0 : queue_head_w[1] ? desc1_r : desc0_r;
    assign work_frame_o = queue_head_w[0] ? 32'b0 : queue_head_w[1] ? frame1_r : frame0_r;
    assign work_range_o = queue_head_w[0] ? 20'b0 : queue_head_w[1] ? range1_r : range0_r;
    assign pixel_accept_w = work_valid_o && work_ready_i && normal_w;
    assign pixel_pop_w = work_active_r && work_done_i && normal_w;
    assign fence_ready_w = geom_idle_i && pixel_quiet_r && memory_quiet_i &&
        queue_count_r == 3'b0 && !work_active_r;
    assign consume_w = normal_w && (geometry_accept_w ||
        (decode_r == D_FENCE && fence_ready_w) ||
        (fetch_r == F_WORD && decode_r == D_IDLE && !halted_r &&
        opcode_w == 8'h43 && queue_count_r < 3'd4));
    assign last_w = consume_w && remaining_r == 32'd1;
    assign pixel_push_w = consume_w && (opcode_w == 8'h41 || opcode_w == 8'h43);
    assign queue_change_w = {pixel_push_w, pixel_pop_w};
    assign push0_w = pixel_push_w && !current_list_r;
    assign push1_w = pixel_push_w && current_list_r;
    assign pop0_w = pixel_pop_w && !queue_head_w[2];
    assign pop1_w = pixel_pop_w && queue_head_w[2];
    assign boundary_finish_w = boundary_valid_r && geom_idle_i && normal_w;
    assign abort_finish_w = abort_pending_r && fetch_r == F_IDLE &&
        geom_quiet_i && tile_quiet_i && pixel_quiet_i && memory_quiet_i;
    assign begin_free_w = packet_r[8] ? slots_r[3:2] == 2'd0 : slots_r[1:0] == 2'd0;
    assign opcode_fault_w = fetch_r == F_WORD && decode_r == D_IDLE && !halted_r &&
        normal_w && !(opcode_w == 8'h01 || opcode_w == 8'h02 || opcode_w == 8'h03 ||
        opcode_w == 8'h10 || opcode_w == 8'h11 || opcode_w == 8'h20 ||
        opcode_w == 8'h21 || opcode_w == 8'h41 || opcode_w == 8'h42 || opcode_w == 8'h43);
    assign submit_mask_w = submit_w ? (list_tail_r ? 2'b10 : 2'b01) : 2'b00;
    assign retire_mask_w = retire_w ? (list_head_r ? 2'b10 : 2'b01) : 2'b00;
    assign decode_mask_w = last_w ? (current_list_r ? 2'b10 : 2'b01) : 2'b00;
    assign boundary_mask_w = boundary_finish_w ?
        (boundary_owner_r ? 2'b10 : 2'b01) : 2'b00;
    assign geometry_mask_w = last_w && !geometry_issued_r && !geometry_accept_w ?
        decode_mask_w : 2'b00;
    assign slot_status_o = slots_r;
    assign gpu_stop_o = stop_r;
    assign fence_sequence_o = packet_r[63:32];

    // The R-valid owner selection must not drive 256 packet FF enables.
    // Capture throughout the registered read phase, including its accepted R
    // edge. Packet contents are consumed only in F_WORD, so earlier samples
    // while waiting are unobserved. Sixteen local controls each drive 16 FFs.
    generate
        for (packet_region = 0; packet_region < 16; packet_region = packet_region + 1)
            begin : g_packet_capture
            (* keep = "true", syn_preserve = 1 *) reg read_capture_r;
            (* keep = "true" *) always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) read_capture_r <= 1'b0;
                else if (soft_reset_i) read_capture_r <= 1'b0;
                else if (cmd_arvalid_o && cmd_arready_i) read_capture_r <= 1'b1;
                else if (cmd_rvalid_i && read_capture_r) read_capture_r <= 1'b0;
            end
            assign packet_next_w[packet_region*16 +: 16] = read_capture_r ?
                cmd_rdata_i[packet_region*16 +: 16] : packet_r[packet_region*16 +: 16];
        end
    endgenerate
    // Sample pixel quiet in the command region, breaking the RMW occupancy cone.
    // Geometry, bus and queue conditions remain live at barrier consumption.
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) pixel_quiet_r <= 1'b0;
        else if (soft_reset_i) pixel_quiet_r <= 1'b0;
        else pixel_quiet_r <= pixel_quiet_i;
    end

    // Slot payload remains immutable until the corresponding queued frame is retired.
    always @(posedge clk_i) begin
        packet_r <= packet_next_w;
        if (submit_w) begin
            command_addr_r <= desc_base_i;
            remaining_r <= desc_count_i;
        end else if (consume_w) begin
            command_addr_r <= command_addr_r + 32'd32;
            remaining_r <= remaining_r - 32'd1;
        end
        if (geometry_accept_w && opcode_w == 8'h10) begin
            if (packet_r[8]) desc1_r <= packet_r[95:64];
            else desc0_r <= packet_r[95:64];
        end
        if (geometry_accept_w && opcode_w == 8'h41) begin
            if (current_slot_r) begin
                frame1_r <= packet_r[63:32];
                range1_r <= packet_r[115:96];
            end else begin
                frame0_r <= packet_r[63:32];
                range0_r <= packet_r[115:96];
            end
        end
        if (pixel_push_w) queue_r[queue_tail_r] <= {current_list_r,
            opcode_w == 8'h43 ? 1'b0 : current_slot_r, opcode_w == 8'h43};
        if (pixel_pop_w && !queue_head_w[0]) frame_id_o <=
            queue_head_w[1] ? frame1_r : frame0_r;
        if (bus_fault_i) fault_code_o <= 2'd2;
        else if (opcode_fault_w) fault_code_o <= 2'd1;
    end

    always @(*) begin
        slots_w = slots_r;
        if (geom_slot_ready_valid_i && normal_w) begin
            if (geom_slot_ready_slot_i) slots_w[3:2] = 2'd2;
            else slots_w[1:0] = 2'd2;
        end
        if (pixel_accept_w && !queue_head_w[0]) begin
            if (queue_head_w[1]) slots_w[3:2] = 2'd3;
            else slots_w[1:0] = 2'd3;
        end
        if (pixel_pop_w && !queue_head_w[0]) begin
            if (queue_head_w[1]) slots_w[3:2] = 2'd0;
            else slots_w[1:0] = 2'd0;
        end
        if (geometry_accept_w && opcode_w == 8'h10) begin
            if (packet_r[8]) slots_w[3:2] = 2'd1;
            else slots_w[1:0] = 2'd1;
        end
    end

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            fetch_r <= F_IDLE;
            decode_r <= D_IDLE;
            decoding_r <= 1'b0;
            current_list_r <= 1'b0;
            current_slot_r <= 1'b0;
            geometry_issued_r <= 1'b0;
            boundary_valid_r <= 1'b0;
            boundary_owner_r <= 1'b0;
            halted_r <= 1'b0;
            stop_r <= 1'b0;
            abort_pending_r <= 1'b0;
            list_count_r <= 2'b0;
            list_head_r <= 1'b0;
            list_tail_r <= 1'b0;
            decoded_r <= 2'b0;
            geometry_done_r <= 2'b0;
            pending0_r <= 3'b0;
            pending1_r <= 3'b0;
            slots_r <= 4'b0;
            queue_head_r <= 2'b0;
            queue_tail_r <= 2'b0;
            queue_count_r <= 3'b0;
            work_active_r <= 1'b0;
            done_o <= 1'b0;
            frame_o <= 1'b0;
            fence_o <= 1'b0;
            fault_o <= 1'b0;
            aborted_o <= 1'b0;
        end else if (soft_reset_i) begin
            fetch_r <= F_IDLE;
            decode_r <= D_IDLE;
            decoding_r <= 1'b0;
            current_list_r <= 1'b0;
            current_slot_r <= 1'b0;
            geometry_issued_r <= 1'b0;
            boundary_valid_r <= 1'b0;
            boundary_owner_r <= 1'b0;
            halted_r <= 1'b0;
            stop_r <= 1'b0;
            abort_pending_r <= 1'b0;
            list_count_r <= 2'b0;
            list_head_r <= 1'b0;
            list_tail_r <= 1'b0;
            decoded_r <= 2'b0;
            geometry_done_r <= 2'b0;
            pending0_r <= 3'b0;
            pending1_r <= 3'b0;
            slots_r <= 4'b0;
            queue_head_r <= 2'b0;
            queue_tail_r <= 2'b0;
            queue_count_r <= 3'b0;
            work_active_r <= 1'b0;
            done_o <= 1'b0;
            frame_o <= 1'b0;
            fence_o <= 1'b0;
            fault_o <= 1'b0;
            aborted_o <= 1'b0;
        end else begin
            done_o <= retire_w;
            frame_o <= pixel_pop_w && !queue_head_w[0];
            fence_o <= consume_w && opcode_w == 8'h42;
            fault_o <= opcode_fault_w || bus_fault_i;
            aborted_o <= abort_finish_w;
            if (abort_finish_w) begin
                fetch_r <= F_IDLE;
                decode_r <= D_IDLE;
                decoding_r <= 1'b0;
                geometry_issued_r <= 1'b0;
                boundary_valid_r <= 1'b0;
                halted_r <= 1'b0;
                stop_r <= 1'b0;
                abort_pending_r <= 1'b0;
                list_count_r <= 2'b0;
                list_head_r <= 1'b0;
                list_tail_r <= 1'b0;
                decoded_r <= 2'b0;
                geometry_done_r <= 2'b0;
                pending0_r <= 3'b0;
                pending1_r <= 3'b0;
                slots_r <= 4'b0;
                queue_head_r <= 2'b0;
                queue_tail_r <= 2'b0;
                queue_count_r <= 3'b0;
                work_active_r <= 1'b0;
            end else begin
                // Retire only the oldest list, independent of later accepted work.
                case (list_change_w)
                    2'b10: list_count_r <= list_count_r + 2'd1;
                    2'b01: list_count_r <= list_count_r - 2'd1;
                    default: begin end
                endcase
                begin
                    if (retire_w) list_head_r <= ~list_head_r;
                    if (submit_w) list_tail_r <= ~list_tail_r;
                end
                decoded_r <= ((decoded_r & ~submit_mask_w) & ~retire_mask_w) |
                    decode_mask_w | (desc_count_i == 32'b0 ? submit_mask_w : 2'b0);
                geometry_done_r <= ((geometry_done_r & ~submit_mask_w) & ~retire_mask_w) |
                    geometry_mask_w | boundary_mask_w |
                    (desc_count_i == 32'b0 ? submit_mask_w : 2'b0);
                if (submit_mask_w[0] || retire_mask_w[0]) pending0_r <= 3'b0;
                else pending0_r <= pending0_r + {2'b0, push0_w} - {2'b0, pop0_w};
                if (submit_mask_w[1] || retire_mask_w[1]) pending1_r <= 3'b0;
                else pending1_r <= pending1_r + {2'b0, push1_w} - {2'b0, pop1_w};
                slots_r <= slots_w;
                if (pixel_push_w) queue_tail_r <= queue_tail_r + 2'd1;
                if (pixel_pop_w) queue_head_r <= queue_head_r + 2'd1;
                case (queue_change_w)
                    2'b10: queue_count_r <= queue_count_r + 3'd1;
                    2'b01: queue_count_r <= queue_count_r - 3'd1;
                    default: begin end
                endcase
                begin
                    if (pixel_accept_w) work_active_r <= 1'b1;
                    if (pixel_pop_w) work_active_r <= 1'b0;
                end
                if (boundary_finish_w) boundary_valid_r <= 1'b0;
                if (submit_w) begin
                    current_list_r <= list_tail_r;
                    geometry_issued_r <= 1'b0;
                    decoding_r <= desc_count_i != 32'b0;
                    fetch_r <= desc_count_i == 32'b0 ? F_IDLE : F_ADDR;
                    decode_r <= D_IDLE;
                end
                if (abort_i || bus_fault_i) begin
                    stop_r <= 1'b1;
                    if (abort_i) abort_pending_r <= 1'b1;
                    if (bus_fault_i) halted_r <= 1'b1;
                    decode_r <= D_ERROR;
                    if (fetch_r == F_ADDR)
                        fetch_r <= cmd_arready_i ? F_DATA : F_ADDR;
                    else if (fetch_r == F_DATA && !cmd_rvalid_i) fetch_r <= F_DATA;
                    else fetch_r <= F_IDLE;
                end else if (stop_r) begin
                    // Already asserted AR requests and accepted reads must still drain.
                    if (fetch_r == F_ADDR && cmd_arready_i) fetch_r <= F_DATA;
                    if (fetch_r == F_DATA && cmd_rvalid_i) fetch_r <= F_IDLE;
                end else begin
                    if (fetch_r == F_ADDR && cmd_arready_i) fetch_r <= F_DATA;
                    if (fetch_r == F_DATA && cmd_rvalid_i) fetch_r <= F_WORD;
                    if (geometry_accept_w) begin
                        geometry_issued_r <= 1'b1;
                        if (opcode_w == 8'h10) current_slot_r <= packet_r[8];
                    end
                    if (consume_w) begin
                        decode_r <= D_IDLE;
                        fetch_r <= last_w ? F_IDLE : F_ADDR;
                        if (last_w) begin
                            decoding_r <= 1'b0;
                            if (geometry_issued_r || geometry_accept_w) begin
                                boundary_valid_r <= 1'b1;
                                boundary_owner_r <= current_list_r;
                            end
                        end
                    end else if (fetch_r == F_WORD && decode_r == D_IDLE && !halted_r) begin
                        case (opcode_w)
                            8'h01, 8'h02, 8'h03, 8'h11, 8'h20, 8'h21:
                                if (!boundary_valid_r) decode_r <= D_GEOM;
                            8'h10: if (!boundary_valid_r && begin_free_w) decode_r <= D_GEOM;
                            8'h41: if (!boundary_valid_r && queue_count_r < 3'd4)
                                decode_r <= D_GEOM;
                            8'h42: decode_r <= D_FENCE;
                            8'h43: begin end
                            default: begin
                                halted_r <= 1'b1;
                                decode_r <= D_ERROR;
                            end
                        endcase
                    end
                end
            end
        end
    end
endmodule
