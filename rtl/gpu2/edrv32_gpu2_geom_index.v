// File: edrv32_gpu2_geom_index.v
// Spec: gpu-v2-spec 2.5; G2-05 64-entry fully associative FIFO index cache.
// Description: 64 parallel LUTRAM tags; bounded equality chunks end at match FF.
// Clock domain: clk_gpu. Lookup does not alter FIFO order; insert only after a miss.
module edrv32_gpu2_geom_index (
    input wire clk_i,
    input wire rst_n_i,

    input wire clear_i,
    input wire lookup_valid_i,
    output wire lookup_ready_o,
    input wire [31:0] lookup_index_i,
    output reg result_valid_o,
    input wire result_ready_i,
    output reg result_hit_o,
    output reg [5:0] result_slot_o,

    input wire insert_i,
    input wire [31:0] insert_index_i,
    output wire [5:0] insert_slot_o
);
    wire [63:0] valid_w;
    reg [5:0] replace_r;
    wire [63:0] compare0_w;
    wire [63:0] compare1_w;
    reg [63:0] matches0_r;
    reg [63:0] matches1_r;
    wire [7:0] group_hit_w;
    wire [23:0] group_slot_w;
    reg [7:0] group_hit_r;
    reg [23:0] group_slot_r;
    reg [2:0] valid_pipe_r;
    reg busy_r;
    wire accept_w;
    reg [2:0] selected_group_w;
    reg [2:0] selected_slot_w;
    assign lookup_ready_o = !busy_r;
    assign accept_w = lookup_valid_i && lookup_ready_o;
    assign insert_slot_o = replace_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            replace_r <= 6'b0;
            valid_pipe_r <= 3'b0;
            busy_r <= 1'b0;
            result_valid_o <= 1'b0;
        end else begin
            if (clear_i) begin
                replace_r <= 6'b0;
            end else if (insert_i) begin
                replace_r <= replace_r + 6'd1;
            end
            valid_pipe_r <= {valid_pipe_r[1:0], accept_w};
            if (accept_w) busy_r <= 1'b1;
            if (valid_pipe_r[2]) result_valid_o <= 1'b1;
            if (result_valid_o && result_ready_i) begin
                result_valid_o <= 1'b0;
                busy_r <= 1'b0;
            end
        end
    end
    always @(posedge clk_i) begin
        matches0_r <= compare0_w;
        matches1_r <= compare1_w;
        group_hit_r <= group_hit_w;
        group_slot_r <= group_slot_w;
        if (valid_pipe_r[2]) begin
            result_hit_o <= |group_hit_r;
            result_slot_o <= {selected_group_w, selected_slot_w};
        end
    end
    genvar group;
    genvar entry;
    genvar compare_chunk;
    generate
        for (group = 0; group < 8; group = group + 1) begin : g_group
            // Query copies terminate eight 32-bit comparators per regional group.
            wire [7:0] match_w;
            reg [2:0] slot_w;
            reg [7:0] valid_r;
            reg insert_enable_r;
            reg [2:0] insert_slot_r;
            (* keep = "true", syn_preserve = 1 *) reg [31:0] query_r;
            (* keep = "true", syn_preserve = 1 *) reg [31:0] insert_key_r;
            localparam [2:0] GROUP = group;
            // Insert capture fans out to eight local RAMs; it adds no lookup edge.
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) begin
                    valid_r <= 8'b0;
                    insert_enable_r <= 1'b0;
                end else begin
                    insert_enable_r <= insert_i && replace_r[5:3] == GROUP;
                    if (clear_i) valid_r <= 8'b0;
                    else if (insert_i && replace_r[5:3] == GROUP)
                        valid_r[replace_r[2:0]] <= 1'b1;
                end
            end
            always @(posedge clk_i) begin
                query_r <= lookup_index_i;
                insert_key_r <= insert_index_i;
                insert_slot_r <= replace_r[2:0];
            end
            assign valid_w[group*8 +: 8] = valid_r;
            for (entry = 0; entry < 8; entry = entry + 1) begin : g_entry
                localparam [2:0] ENTRY = entry;
                wire [31:0] tag_w;
                (* keep = "true" *) wire [11:0] equality_chunks_w;
                edrv32_ram_gpu2_queue u_tag (
                    .clk_i(clk_i),
                    .wr_en_i(insert_enable_r && insert_slot_r == ENTRY),
                    .wr_addr_i(4'b0),
                    .wr_data_i(insert_key_r),
                    .rd_addr_i(4'b0),
                    .rd_data_o(tag_w)
                );
                // Keep six <=6-input equality terms per half word. This
                // prevents global query predecode from lengthening RAM exits;
                // each term and the six-way AND use one ordinary LUT level.
                for (compare_chunk = 0; compare_chunk < 5; compare_chunk = compare_chunk+1)
                    begin : g_compare
                    assign equality_chunks_w[compare_chunk] =
                        tag_w[compare_chunk*3 +: 3] == query_r[compare_chunk*3 +: 3];
                    assign equality_chunks_w[compare_chunk+6] =
                        tag_w[16+compare_chunk*3 +: 3] == query_r[16+compare_chunk*3 +: 3];
                end
                assign equality_chunks_w[5] = tag_w[15] == query_r[15];
                assign equality_chunks_w[11] = tag_w[31] == query_r[31];
                assign compare0_w[group*8+entry] = &equality_chunks_w[5:0];
                assign compare1_w[group*8+entry] = &equality_chunks_w[11:6];
            end
            assign match_w = matches0_r[group*8 +: 8] & matches1_r[group*8 +: 8]
                & valid_w[group*8 +: 8];
            always @(*) begin
                slot_w = 3'd0;
                if (match_w[0]) slot_w = 3'd0;
                else if (match_w[1]) slot_w = 3'd1;
                else if (match_w[2]) slot_w = 3'd2;
                else if (match_w[3]) slot_w = 3'd3;
                else if (match_w[4]) slot_w = 3'd4;
                else if (match_w[5]) slot_w = 3'd5;
                else if (match_w[6]) slot_w = 3'd6;
                else if (match_w[7]) slot_w = 3'd7;
            end
            assign group_hit_w[group] = |match_w;
            assign group_slot_w[group*3 +: 3] = slot_w;
        end
    endgenerate
    always @(*) begin
        selected_group_w = 3'd0;
        selected_slot_w = group_slot_r[2:0];
        if (group_hit_r[0]) begin
            selected_group_w = 3'd0;
            selected_slot_w = group_slot_r[2:0];
        end else if (group_hit_r[1]) begin
            selected_group_w = 3'd1;
            selected_slot_w = group_slot_r[5:3];
        end else if (group_hit_r[2]) begin
            selected_group_w = 3'd2;
            selected_slot_w = group_slot_r[8:6];
        end else if (group_hit_r[3]) begin
            selected_group_w = 3'd3;
            selected_slot_w = group_slot_r[11:9];
        end else if (group_hit_r[4]) begin
            selected_group_w = 3'd4;
            selected_slot_w = group_slot_r[14:12];
        end else if (group_hit_r[5]) begin
            selected_group_w = 3'd5;
            selected_slot_w = group_slot_r[17:15];
        end else if (group_hit_r[6]) begin
            selected_group_w = 3'd6;
            selected_slot_w = group_slot_r[20:18];
        end else if (group_hit_r[7]) begin
            selected_group_w = 3'd7;
            selected_slot_w = group_slot_r[23:21];
        end
    end
endmodule
