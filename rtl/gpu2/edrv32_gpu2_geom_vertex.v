// File: edrv32_gpu2_geom_vertex.v
// Spec: gpu-v2-spec 2.4; G2-06 1024x176 program, 14 contexts, immutable draw constants.
// Description: Static instruction-major rotation, three RF read replicas and one masked writer.
// Clock domain: clk_gpu. Program control byte c waits before issuing context c.
module edrv32_gpu2_geom_vertex (
    input wire clk_i,
    input wire rst_n_i,

    input wire program_write_i,
    input wire [9:0] program_addr_i,
    input wire [175:0] program_data_i,  // 64 + 8*14 (PROGRAM_BITS)
    input wire program_scan_enable_i,
    input wire [9:0] program_scan_addr_i,
    output wire [63:0] program_scan_data_o,
    input wire constant_write_i,
    input wire [6:0] constant_addr_i,
    input wire [127:0] constant_data_i,
    input wire start_valid_i,
    output wire start_ready_o,
    input wire [9:0] start_entry_i,
    input wire phase_ready_i,
    output wire done_valid_o,
    input wire done_ready_i,

    output wire [3:0] attr_context_o,
    output wire [2:0] attr_index_o,
    output wire attr_request_o,
    output wire attr_hold_o,
    input wire attr_valid_i,
    input wire [127:0] attr_data_i,
    output wire store_valid_o,
    output wire [3:0] store_context_o,
    output wire [2:0] store_index_o,
    output wire [127:0] store_data_o,

    output wire math_valid_o,
    input wire math_ready_i,
    output wire [4:0] math_op_o,
    output wire math_sfu_o,
    output wire [127:0] math_a_o,
    output wire [127:0] math_b_o,
    output wire [127:0] math_c_o,
    output wire [13:0] math_tag_o,
    input wire math_valid_i,
    input wire [127:0] math_data_i,
    input wire [13:0] math_tag_i,

    output wire active_o
);
    localparam VERTEX_CONTEXTS = 14;
    localparam PROGRAM_BITS = 64 + 8 * VERTEX_CONTEXTS;
    localparam PROGRAM_BANKS = (PROGRAM_BITS + 35) / 36;
    localparam [3:0] LAST_CONTEXT = VERTEX_CONTEXTS - 1;
    localparam S_IDLE = 3'd0;
    localparam S_FETCH = 3'd1;
    localparam S_CAPTURE = 3'd2;
    localparam S_DECODE = 3'd3;
    localparam S_RUN = 3'd4;
    localparam S_ADVANCE = 3'd5;
    localparam S_END = 3'd6;
    localparam S_DONE = 3'd7;
    reg [2:0] state_r;
    reg [9:0] pc_r;
    reg [3:0] context_r;
    reg [7:0] wait_r;
    reg [6:0] outstanding_r;
    reg [9:0] loop_pc_r;
    reg [3:0] loop_count_r;
    reg [2:0] lamp_r;
    reg [63:0] instruction_r;
    reg next_end_r;
    reg next_loop_r;
    reg [7:0] next_wait_r;
    reg [8*VERTEX_CONTEXTS-1:0] controls_r;
    wire [36*PROGRAM_BANKS-1:0] program_read_w;
    wire [36*PROGRAM_BANKS-1:0] program_write_w;
    wire [4:0] opcode_w;
    wire [3:0] next_context_w;
    reg [7:0] control_wait_w;
    wire enqueue_w;
    wire issue_w;
    reg operand_valid_r;
    reg [4:0] operand_op_r;
    reg operand_sfu_r;
    reg [127:0] operand_a_r;
    reg [127:0] operand_b_r;
    reg [127:0] operand_c_r;
    reg [13:0] operand_tag_r;
    // Synchronous RF outputs replace the former RF capture edge.
    reg source_valid_r;
    reg [4:0] source_op_r;
    (* keep = "true", syn_preserve = 1 *) reg [7:0] source_attribute_r;
    wire [127:0] source1_rf_w;
    reg [13:0] source_tag_r;
    reg [7:0] source_swizzle0_r;
    reg [7:0] source_swizzle1_r;
    reg [7:0] source_swizzle2_r;
    reg source_absolute_r;
    reg [2:0] source_negate_r;
    reg store_valid_r;
    reg [13:0] store_tag_r;
    reg [127:0] store_data_r;
    wire operand_space_w;
    wire source_advance_w;
    wire [8:0] rf_addr0_w;
    wire [8:0] rf_addr1_w;
    wire [8:0] rf_addr2_w;
    wire [8:0] rf_write_addr_w;
    wire [127:0] rf0_w;
    wire [127:0] rf1_w;
    wire [127:0] rf2_w;
    wire [9:0] read_address1_w;
    wire [9:0] read_address2_w;
    wire [127:0] source0_w;
    wire [127:0] source1_w;
    wire [127:0] source2_w;
    wire [6:0] relative_w;
    wire [6:0] stride_w;
    wire [6:0] relative_low_w;
    wire [6:0] relative_high_w;
    wire [6:0] constant1_addr_w;
    wire [6:0] constant2_addr_w;
    wire [9:0] program_read_addr_w;
    assign program_read_addr_w = state_r == S_IDLE ? program_scan_addr_i
        : state_r == S_FETCH ? pc_r : pc_r + 10'd1;
    assign program_scan_data_o = program_read_w[63:0];
    assign stride_w = {3'b0, instruction_r[50:47]};
    assign relative_low_w = (lamp_r[0] ? stride_w : 7'b0)
        + (lamp_r[1] ? {stride_w[5:0], 1'b0} : 7'b0);
    assign relative_high_w = lamp_r[2] ? {stride_w[4:0], 2'b0} : 7'b0;
    assign relative_w = relative_low_w + relative_high_w;
    assign constant1_addr_w = instruction_r[36:30]
        + (opcode_w == 5'd18 ? relative_w : 7'b0);
    assign constant2_addr_w = instruction_r[53:47];
    assign program_write_w = {{(36*PROGRAM_BANKS-PROGRAM_BITS){1'b0}}, program_data_i};
    assign opcode_w = instruction_r[4:0];
    assign next_context_w = context_r + 4'd1;
    // PROGRAM waits use this fixed SFU modulo-four origin, independent of DDR latency.
    assign start_ready_o = state_r == S_IDLE && phase_ready_i;
    assign active_o = state_r != S_IDLE && state_r != S_DONE;
    assign done_valid_o = state_r == S_DONE;
    assign attr_context_o = context_r;
    assign attr_index_o = instruction_r[32:30];
    assign attr_request_o = state_r == S_RUN && opcode_w == 5'd14 && wait_r == 0
        && (!source_valid_r || operand_space_w);
    assign attr_hold_o = source_valid_r && source_attribute_r[0] && !source_advance_w;
    assign rf_addr0_w = {context_r, instruction_r[18:14]};
    assign rf_addr1_w = {context_r, instruction_r[34:30]};
    assign rf_addr2_w = {context_r, instruction_r[51:47]};
    assign rf_write_addr_w = math_tag_i[12:4];
    assign read_address1_w = opcode_w == 5'd18 || instruction_r[29]
        ? {3'b100, constant1_addr_w} : {1'b0, rf_addr1_w};
    assign read_address2_w = instruction_r[46]
        ? {3'b100, constant2_addr_w} : {1'b0, rf_addr2_w};
    assign store_valid_o = store_valid_r;
    assign store_context_o = store_tag_r[12:9];
    assign store_index_o = store_tag_r[6:4];
    assign math_valid_o = operand_valid_r;
    assign math_op_o = operand_op_r;
    assign math_sfu_o = operand_sfu_r;
    assign math_a_o = operand_a_r;
    assign math_b_o = operand_b_r;
    assign math_c_o = operand_c_r;
    assign math_tag_o = operand_tag_r;
    assign issue_w = operand_valid_r && math_ready_i;
    assign operand_space_w = !operand_valid_r || math_ready_i;
    assign source_advance_w = source_valid_r && operand_space_w;
    assign enqueue_w = state_r == S_RUN && wait_r == 0
        && (!source_valid_r || operand_space_w) && (opcode_w != 5'd14 || attr_valid_i);
    always @(*) begin
        control_wait_w = 8'b0;
        case (next_context_w)
            4'd0: control_wait_w = controls_r[7:0];
            4'd1: control_wait_w = controls_r[15:8];
            4'd2: control_wait_w = controls_r[23:16];
            4'd3: control_wait_w = controls_r[31:24];
            4'd4: control_wait_w = controls_r[39:32];
            4'd5: control_wait_w = controls_r[47:40];
            4'd6: control_wait_w = controls_r[55:48];
            4'd7: control_wait_w = controls_r[63:56];
            4'd8: control_wait_w = controls_r[71:64];
            4'd9: control_wait_w = controls_r[79:72];
            4'd10: control_wait_w = controls_r[87:80];
            4'd11: control_wait_w = controls_r[95:88];
            4'd12: control_wait_w = controls_r[103:96];
            4'd13: control_wait_w = controls_r[111:104];
            default: control_wait_w = 8'b0;
        endcase
    end
    genvar bank;
    genvar lane;
    genvar region;
    generate
        for (region = 0; region < 8; region = region + 1) begin : g_attribute
            // Select after swizzle/modifiers: the RF read path stays within two LUTs.
            assign source1_w[region*16 +: 16] = source_attribute_r[region]
                ? attr_data_i[region*16 +: 16] : source1_rf_w[region*16 +: 16];
        end
        for (bank = 0; bank < PROGRAM_BANKS; bank = bank + 1) begin : g_program
            edrv32_ram_gpu2_sdp36 u_program (
                .clk_i(clk_i),
                .wr_en_i(program_write_i),
                .wr_addr_i(program_addr_i),
                .wr_data_i(program_write_w[bank*36 +: 36]),
                .rd_en_i(active_o || program_scan_enable_i),
                .rd_addr_i(program_read_addr_w),
                .rd_data_o(program_read_w[bank*36 +: 36])
            );
        end
        for (lane = 0; lane < 4; lane = lane + 1) begin : g_rf_lane
            assign store_data_o[lane*32 +: 32] = store_tag_r[lane]
                ? store_data_r[lane*32 +: 32] : 32'b0;
            wire write_w;
            wire [9:0] mixed_address_w;
            wire [31:0] mixed_data_w;
            assign write_w = math_valid_i && !math_tag_i[13] && math_tag_i[lane];
            assign mixed_address_w = constant_write_i
                ? {3'b100, constant_addr_i} : {1'b0, rf_write_addr_w};
            assign mixed_data_w = constant_write_i
                ? constant_data_i[lane*32 +: 32] : math_data_i[lane*32 +: 32];
            edrv32_ram_gpu2_geom_rf32 u_rf0 (
                .clk_i(clk_i),
                .wr_en_i(write_w),
                .wr_addr_i({1'b0, rf_write_addr_w}),
                .wr_data_i(math_data_i[lane*32 +: 32]),
                .rd_en_i(enqueue_w),
                .rd_addr_i({1'b0, rf_addr0_w}),
                .rd_data_o(rf0_w[lane*32 +: 32])
            );
            edrv32_ram_gpu2_geom_rf32 u_rf1 (
                .clk_i(clk_i),
                .wr_en_i(write_w || constant_write_i),
                .wr_addr_i(mixed_address_w),
                .wr_data_i(mixed_data_w),
                .rd_en_i(enqueue_w),
                .rd_addr_i(read_address1_w),
                .rd_data_o(rf1_w[lane*32 +: 32])
            );
            edrv32_ram_gpu2_geom_rf32 u_rf2 (
                .clk_i(clk_i),
                .wr_en_i(write_w || constant_write_i),
                .wr_addr_i(mixed_address_w),
                .wr_data_i(mixed_data_w),
                .rd_en_i(enqueue_w),
                .rd_addr_i(read_address2_w),
                .rd_data_o(rf2_w[lane*32 +: 32])
            );
        end
    endgenerate
    edrv32_gpu2_geom_source u_source0 (
        .data_i(rf0_w),
        .swizzle_i(source_swizzle0_r),
        .absolute_i(source_absolute_r),
        .negate_i(source_negate_r[0]),
        .data_o(source0_w)
    );
    edrv32_gpu2_geom_source u_source1 (
        .data_i(rf1_w),
        .swizzle_i(source_swizzle1_r),
        .absolute_i(1'b0),
        .negate_i(source_negate_r[1]),
        .data_o(source1_rf_w)
    );
    edrv32_gpu2_geom_source u_source2 (
        .data_i(rf2_w),
        .swizzle_i(source_swizzle2_r),
        .absolute_i(1'b0),
        .negate_i(source_negate_r[2]),
        .data_o(source2_w)
    );
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            state_r <= S_IDLE;
            context_r <= 4'b0;
            wait_r <= 8'b0;
            outstanding_r <= 7'b0;
            operand_valid_r <= 1'b0;
            source_valid_r <= 1'b0;
            store_valid_r <= 1'b0;
            pc_r <= 10'b0;
            lamp_r <= 3'b0;
            loop_count_r <= 4'b0;
        end else begin
            outstanding_r <= outstanding_r + {6'b0, issue_w} - {6'b0, math_valid_i};
            store_valid_r <= source_advance_w && source_tag_r[13];
            if (issue_w) operand_valid_r <= 1'b0;
            if (source_advance_w) begin
                operand_valid_r <= !source_tag_r[13];
                source_valid_r <= 1'b0;
            end
            if (enqueue_w) source_valid_r <= 1'b1;
            case (state_r)
                S_IDLE: begin
                    if (start_valid_i && start_ready_o) begin
                        pc_r <= start_entry_i;
                        state_r <= S_FETCH;
                    end
                end
                S_FETCH: state_r <= S_CAPTURE;
                S_CAPTURE: state_r <= S_DECODE;
                S_DECODE: begin
                    context_r <= 4'b0;
                    wait_r <= controls_r[7:0];
                    if (opcode_w == 5'd0) state_r <= S_END;
                    else if (opcode_w == 5'd16) begin
                        lamp_r <= 3'b0;
                        loop_count_r <= {1'b0, instruction_r[32:30]} + 4'd1;
                        pc_r <= pc_r + 10'd1;
                        state_r <= S_FETCH;
                    end else if (opcode_w == 5'd17) begin
                        if ({1'b0, lamp_r} + 4'd1 < loop_count_r) begin
                            lamp_r <= lamp_r + 3'd1;
                            pc_r <= loop_pc_r;
                        end else pc_r <= pc_r + 10'd1;
                        state_r <= S_FETCH;
                    end else state_r <= S_RUN;
                end
                S_RUN: begin
                    if (wait_r != 0) wait_r <= wait_r - 8'd1;
                    if (enqueue_w) begin
                        context_r <= next_context_w;
                        wait_r <= control_wait_w;
                        if (context_r == LAST_CONTEXT) begin
                            context_r <= 4'b0;
                            wait_r <= next_wait_r;
                            pc_r <= pc_r + 10'd1;
                            if (next_end_r) state_r <= S_END;
                            else if (next_loop_r) state_r <= S_ADVANCE;
                        end
                    end
                end
                S_ADVANCE: begin
                    state_r <= S_DECODE;
                end
                S_END: if (outstanding_r == 0 && !operand_valid_r && !source_valid_r
                    && !store_valid_r)
                    state_r <= S_DONE;
                S_DONE: if (done_ready_i) state_r <= S_IDLE;
                default: begin
                    state_r <= S_IDLE;
                end
            endcase
        end
    end
    wire unused_program_padding_w;
    assign unused_program_padding_w = ^{program_read_w[36*PROGRAM_BANKS-1:PROGRAM_BITS],
        instruction_r[63],
        store_tag_r[13], store_tag_r[8:7]};
    always @(posedge clk_i) begin
        // The next program row is stable throughout this fourteen-context sweep.
        // Classify on context12, before context13 may finish the current row.
        if (enqueue_w && context_r == LAST_CONTEXT - 4'd1) begin
            next_end_r <= program_read_w[4:0] == 5'd0;
            next_loop_r <= program_read_w[4:1] == 4'd8;
            next_wait_r <= program_read_w[71:64];
        end
        if (state_r == S_CAPTURE || (enqueue_w && context_r == LAST_CONTEXT)) begin
            instruction_r <= program_read_w[63:0];
            controls_r <= program_read_w[PROGRAM_BITS-1:64];
        end
        if (state_r == S_DECODE && opcode_w == 5'd16) loop_pc_r <= pc_r + 10'd1;
        if (enqueue_w) begin
            source_op_r <= opcode_w == 5'd14 || opcode_w == 5'd15 || opcode_w == 5'd18
                ? 5'd1 : opcode_w;
            source_attribute_r <= {8{opcode_w == 5'd14}};
            source_tag_r <= {opcode_w == 5'd15, context_r, instruction_r[9:5],
                (opcode_w == 5'd15 && instruction_r[9:5] >= 5'd5)
                ? {3'b0, instruction_r[10]} : instruction_r[13:10]};
            source_swizzle0_r <= instruction_r[26:19];
            source_swizzle1_r <= opcode_w == 5'd14 || opcode_w == 5'd18
                ? 8'he4 : instruction_r[44:37];
            source_swizzle2_r <= instruction_r[61:54];
            source_absolute_r <= instruction_r[28];
            source_negate_r <= {instruction_r[62],
                opcode_w != 5'd14 && opcode_w != 5'd18 && instruction_r[45],
                instruction_r[27]};
        end
        if (source_advance_w) begin
            // STORE owns its output writer and may coincide with a scheduled RF return.
            store_tag_r <= source_tag_r;
            store_data_r <= source1_w;
            operand_op_r <= source_op_r;
            operand_sfu_r <= source_op_r >= 5'd10 && source_op_r <= 5'd13;
            operand_a_r <= source0_w;
            operand_b_r <= source1_w;
            operand_c_r <= source2_w;
            operand_tag_r <= source_tag_r;
        end
    end
endmodule
