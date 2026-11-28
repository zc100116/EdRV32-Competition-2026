// File: edrv32_cpu2_snapshot.v
// Spec: cpu-v2-spec 3.3; backend microarchitecture 5 (R1 group snapshots).
// Description: One LUTRAM row per fetch group, with EX/MEM training read copies.
// Group-entry RAS and slot0 action share one recovery read port; no bank routing.
// Clock domain: clk_sys.
module edrv32_cpu2_snapshot #(
    parameter ISSUE_WIDTH = 2,
    parameter [31:0] FPU_FORMAT = "NONE"
) (
    input wire clk_i,
    input wire rst_n_i,
    input wire write_valid_i,
    input wire [2-1:0] retire_group_count_i,
    input wire cancel_valid_i,
    input wire cancel_all_i,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 5 : 4)-1:0] cancel_gid_i,
    input wire cancel_keep_group_i,
    output wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 6 : 5)-1:0] write0_sid_o,
    output wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 6 : 5)-1:0] write1_sid_o,
    output wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 5 : 4)+1-1:0] credit_o,
    input wire [2-1:0] write_slot0_action_i,
    input wire write0_token_i,
    input wire [3-1:0] write0_provider_i,
    input wire write0_alternate_i,
    input wire [9-1:0] write0_index0_i,
    input wire [9-1:0] write0_index1_i,
    input wire [9-1:0] write0_index2_i,
    input wire [9-1:0] write0_index3_i,
    input wire [10-1:0] write0_tag0_i,
    input wire [10-1:0] write0_tag1_i,
    input wire [10-1:0] write0_tag2_i,
    input wire [10-1:0] write0_tag3_i,
    input wire [12-1:0] write0_base_index_i,
    input wire [12-1:0] write0_fast_index_i,
    input wire write1_token_i,
    input wire [3-1:0] write1_provider_i,
    input wire write1_alternate_i,
    input wire [9-1:0] write1_index0_i,
    input wire [9-1:0] write1_index1_i,
    input wire [9-1:0] write1_index2_i,
    input wire [9-1:0] write1_index3_i,
    input wire [10-1:0] write1_tag0_i,
    input wire [10-1:0] write1_tag1_i,
    input wire [10-1:0] write1_tag2_i,
    input wire [10-1:0] write1_tag3_i,
    input wire [12-1:0] write1_base_index_i,
    input wire [12-1:0] write1_fast_index_i,
    input wire [128*ISSUE_WIDTH-1:0] write_ras_data_i,
    output wire [128*ISSUE_WIDTH-1:0] restore_ras_data_o,
    input wire [ISSUE_WIDTH+1-1:0] write_ras_ptr_i,
    output wire [ISSUE_WIDTH+1-1:0] restore_ras_ptr_o,
    input wire [ISSUE_WIDTH+2-1:0] write_ras_count_i,
    output wire [ISSUE_WIDTH+2-1:0] restore_ras_count_o,
    output wire [2-1:0] restore_slot0_action_o,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 6 : 5)-1:0] ex_sid_i,
    output wire ex_token_o,
    output wire [3-1:0] ex_provider_o,
    output wire ex_alternate_o,
    output wire [9-1:0] ex_index0_o,
    output wire [9-1:0] ex_index1_o,
    output wire [9-1:0] ex_index2_o,
    output wire [9-1:0] ex_index3_o,
    output wire [10-1:0] ex_tag0_o,
    output wire [10-1:0] ex_tag1_o,
    output wire [10-1:0] ex_tag2_o,
    output wire [10-1:0] ex_tag3_o,
    output wire [12-1:0] ex_base_index_o,
    output wire [12-1:0] ex_fast_index_o,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 6 : 5)-1:0] mem_sid_i,
    output wire mem_token_o,
    output wire [3-1:0] mem_provider_o,
    output wire mem_alternate_o,
    output wire [9-1:0] mem_index0_o,
    output wire [9-1:0] mem_index1_o,
    output wire [9-1:0] mem_index2_o,
    output wire [9-1:0] mem_index3_o,
    output wire [10-1:0] mem_tag0_o,
    output wire [10-1:0] mem_tag1_o,
    output wire [10-1:0] mem_tag2_o,
    output wire [10-1:0] mem_tag3_o,
    output wire [12-1:0] mem_base_index_o,
    output wire [12-1:0] mem_fast_index_o,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 6 : 5)-1:0] restore_sid_i
);
    localparam GID = (ISSUE_WIDTH == 2 || FPU_FORMAT == "FD") ? 5 : 4;
    localparam SID = GID+1;
    localparam TRAIN = ISSUE_WIDTH == 2 ? 105 : 12;
    localparam READS = ISSUE_WIDTH == 2 ? 2 : 1;
    localparam RAS_BITS = 128*ISSUE_WIDTH;
    localparam PTR_BITS = ISSUE_WIDTH+1;
    localparam COUNT_BITS = ISSUE_WIDTH+2;
    localparam CTRL = PTR_BITS+COUNT_BITS+2;
    localparam [GID:0] DEPTH = {1'b1, {GID{1'b0}}};
    reg [GID-1:0] head_r;
    reg [GID-1:0] tail_r;
    reg [GID:0] count_r;
    wire [GID-1:0] rollback_w = cancel_all_i ? head_r : cancel_gid_i +
        {{(GID-1){1'b0}}, cancel_keep_group_i};
    wire [GID-1:0] retained_w = rollback_w - head_r;
    wire write_w = write_valid_i && !cancel_valid_i;
    wire [4:0] write_addr_w = {{(5-GID){1'b0}}, tail_r};
    assign write0_sid_o = {tail_r, 1'b0};
    assign write1_sid_o = {tail_r, 1'b1};
    assign credit_o = DEPTH - count_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            head_r <= {GID{1'b0}};
            tail_r <= {GID{1'b0}};
            count_r <= {(GID+1){1'b0}};
        end else begin
            head_r <= head_r + {{(GID-2){1'b0}}, retire_group_count_i};
            if (cancel_valid_i) begin
                tail_r <= rollback_w;
                count_r <= {1'b0, retained_w} -
                    {{(GID-1){1'b0}}, retire_group_count_i};
            end else begin
                tail_r <= tail_r + {{(GID-1){1'b0}}, write_valid_i};
                count_r <= count_r + {{GID{1'b0}}, write_valid_i} -
                    {{(GID-1){1'b0}}, retire_group_count_i};
            end
        end
    end
    wire [TRAIN-1:0] train_write_w [0:1];
    wire [TRAIN-1:0] train_ex_w;
    wire [TRAIN-1:0] unused_train_mem_w;
    generate
        if (ISSUE_WIDTH == 2) begin : g_full_training
            assign train_write_w[0] = {
                write0_token_i, write0_provider_i, write0_alternate_i,
                write0_index0_i, write0_index1_i, write0_index2_i, write0_index3_i,
                write0_tag0_i, write0_tag1_i, write0_tag2_i, write0_tag3_i,
                write0_base_index_i, write0_fast_index_i};
            assign train_write_w[1] = {
                write1_token_i, write1_provider_i, write1_alternate_i,
                write1_index0_i, write1_index1_i, write1_index2_i, write1_index3_i,
                write1_tag0_i, write1_tag1_i, write1_tag2_i, write1_tag3_i,
                write1_base_index_i, write1_fast_index_i};
            assign {
                ex_token_o, ex_provider_o, ex_alternate_o,
                ex_index0_o, ex_index1_o, ex_index2_o, ex_index3_o,
                ex_tag0_o, ex_tag1_o, ex_tag2_o, ex_tag3_o,
                ex_base_index_o, ex_fast_index_o} = train_ex_w;
            assign {
                mem_token_o, mem_provider_o, mem_alternate_o,
                mem_index0_o, mem_index1_o, mem_index2_o, mem_index3_o,
                mem_tag0_o, mem_tag1_o, mem_tag2_o, mem_tag3_o,
                mem_base_index_o, mem_fast_index_o} = unused_train_mem_w;
        end else begin : g_small_training
            wire unused_training_w = &{1'b0,
                write0_token_i, write0_provider_i, write0_alternate_i,
                write0_index0_i, write0_index1_i, write0_index2_i,
                write0_index3_i, write0_tag0_i, write0_tag1_i,
                write0_tag2_i, write0_tag3_i, write0_base_index_i,
                write1_token_i, write1_provider_i, write1_alternate_i,
                write1_index0_i, write1_index1_i, write1_index2_i,
                write1_index3_i, write1_tag0_i, write1_tag1_i,
                write1_tag2_i, write1_tag3_i, write1_base_index_i};
            assign train_write_w[0] = write0_fast_index_i;
            assign train_write_w[1] = write1_fast_index_i;
            assign ex_fast_index_o = train_ex_w;
            assign mem_fast_index_o = 12'd0;
            assign ex_token_o = 1'd0;
            assign ex_provider_o = 3'd0;
            assign ex_alternate_o = 1'd0;
            assign ex_index0_o = 9'd0;
            assign ex_index1_o = 9'd0;
            assign ex_index2_o = 9'd0;
            assign ex_index3_o = 9'd0;
            assign ex_tag0_o = 10'd0;
            assign ex_tag1_o = 10'd0;
            assign ex_tag2_o = 10'd0;
            assign ex_tag3_o = 10'd0;
            assign ex_base_index_o = 12'd0;
            assign mem_token_o = 1'd0;
            assign mem_provider_o = 3'd0;
            assign mem_alternate_o = 1'd0;
            assign mem_index0_o = 9'd0;
            assign mem_index1_o = 9'd0;
            assign mem_index2_o = 9'd0;
            assign mem_index3_o = 9'd0;
            assign mem_tag0_o = 10'd0;
            assign mem_tag1_o = 10'd0;
            assign mem_tag2_o = 10'd0;
            assign mem_tag3_o = 10'd0;
            assign mem_base_index_o = 12'd0;
        end
    endgenerate
    wire [TRAIN-1:0] train_read_w [0:1];
    assign train_ex_w = train_read_w[0];
    assign unused_train_mem_w = train_read_w[1];
    genvar read_port;
    genvar word;
    generate
        for (read_port = 0; read_port < READS;
            read_port = read_port+1) begin : g_training_read
            wire [SID-1:0] sid_w = read_port == 0 ? ex_sid_i : mem_sid_i;
            wire [4:0] addr_w = {{(5-GID){1'b0}}, sid_w[SID-1:1]};
            wire [2*TRAIN-1:0] data_w;
            wire [2*TRAIN-1:0] write_data_w = {train_write_w[1], train_write_w[0]};
            for (word = 0; word < (2*TRAIN+31)/32; word = word+1) begin : g_word
                localparam WIDTH = 2*TRAIN-32*word < 32 ? 2*TRAIN-32*word : 32;
                wire [31:0] unused_word_data_w;
                edrv32_ram_cpu2_rf u_ram (
                    .clk_i(clk_i),
                    .wr_en_i(write_w),
                    .wr_addr_i(write_addr_w),
                    .wr_data_i({{(32-WIDTH){1'b0}},
                        write_data_w[32*word +: WIDTH]}),
                    .rd_addr_i(addr_w),
                    .rd_data_o(unused_word_data_w)
                );
                assign data_w[32*word +: WIDTH] = unused_word_data_w[WIDTH-1:0];
            end
            assign train_read_w[read_port] = sid_w[0] ?
                data_w[TRAIN +: TRAIN] : data_w[0 +: TRAIN];
        end
        if (ISSUE_WIDTH == 1) begin : g_no_mem
            wire unused_mem_sid_w = &{1'b0, mem_sid_i};
            assign train_read_w[1] = {TRAIN{1'b0}};
        end
    endgenerate
    wire [4:0] restore_addr_w = {{(5-GID){1'b0}}, restore_sid_i[SID-1:1]};
    wire unused_restore_slot_w = restore_sid_i[0];
    wire [CTRL-1:0] restore_ctrl_w;
    wire [31:0] unused_ctrl_data_w;
    generate
        for (word = 0; word < RAS_BITS/32; word = word+1) begin : g_ras_word
            wire [31:0] data_w;
            edrv32_ram_cpu2_rf u_ram (
                .clk_i(clk_i),
                .wr_en_i(write_w),
                .wr_addr_i(write_addr_w),
                .wr_data_i(write_ras_data_i[32*word +: 32]),
                .rd_addr_i(restore_addr_w),
                .rd_data_o(data_w)
            );
            assign restore_ras_data_o[32*word +: 32] = data_w;
        end
    endgenerate
    edrv32_ram_cpu2_rf u_ras_ctrl (
        .clk_i(clk_i),
        .wr_en_i(write_w),
        .wr_addr_i(write_addr_w),
        .wr_data_i({{(32-CTRL){1'b0}}, write_ras_ptr_i, write_ras_count_i,
            write_slot0_action_i}),
        .rd_addr_i(restore_addr_w),
        .rd_data_o(unused_ctrl_data_w)
    );
    assign restore_ctrl_w = unused_ctrl_data_w[CTRL-1:0];
    assign {restore_ras_ptr_o, restore_ras_count_o, restore_slot0_action_o} =
        restore_ctrl_w;
endmodule
