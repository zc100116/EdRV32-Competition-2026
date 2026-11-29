// File: edrv32_gpu2_geom_pending.v
// Spec: gpu-v2-spec 2.5; G-RG approved FIFO-reference lifetime scheduling.
// Description: Fourteen primitive register records; compare every live reference before reuse.
// Clock domain: clk_gpu. All entries are observed in parallel, so these are registers, not RAM.
module edrv32_gpu2_geom_pending (
    input wire clk_i,
    input wire write_i,
    input wire [3:0] write_index_i,
    input wire [5:0] write_slot0_i,
    input wire [5:0] write_slot1_i,
    input wire [5:0] write_slot2_i,
    input wire [1:0] write_size_i,
    input wire [1:0] write_provoking_i,
    input wire [2:0] write_saved_i,

    input wire [3:0] read_index_i,
    output wire [5:0] read_slot0_o,
    output wire [5:0] read_slot1_o,
    output wire [5:0] read_slot2_o,
    output wire [1:0] read_size_o,
    output wire [1:0] read_provoking_o,
    output wire [2:0] read_saved_o,

    input wire [4:0] count_i,
    input wire [5:0] victim_i,
    output wire victim_busy_o
);
    wire [349:0] item_w;
    reg [24:0] read_w;
    wire [13:0] match_w;
    assign read_slot0_o = read_w[5:0];
    assign read_slot1_o = read_w[11:6];
    assign read_slot2_o = read_w[17:12];
    assign read_size_o = read_w[19:18];
    assign read_provoking_o = read_w[21:20];
    assign read_saved_o = read_w[24:22];
    assign victim_busy_o = |match_w;
    always @(*) begin
        read_w = item_w[0 +: 25];
        case (read_index_i)
            4'd0: read_w = item_w[0 +: 25];
            4'd1: read_w = item_w[25 +: 25];
            4'd2: read_w = item_w[50 +: 25];
            4'd3: read_w = item_w[75 +: 25];
            4'd4: read_w = item_w[100 +: 25];
            4'd5: read_w = item_w[125 +: 25];
            4'd6: read_w = item_w[150 +: 25];
            4'd7: read_w = item_w[175 +: 25];
            4'd8: read_w = item_w[200 +: 25];
            4'd9: read_w = item_w[225 +: 25];
            4'd10: read_w = item_w[250 +: 25];
            4'd11: read_w = item_w[275 +: 25];
            4'd12: read_w = item_w[300 +: 25];
            4'd13: read_w = item_w[325 +: 25];
            default: read_w = item_w[0 +: 25];
        endcase
    end
    genvar group;
    genvar entry;
    generate
        for (group = 0; group < 7; group = group + 1) begin : g_group
            // One regional victim copy feeds six six-bit equality comparators.
            (* keep = "true", syn_preserve = 1 *) reg [5:0] victim_r;
            always @(posedge clk_i) begin
                victim_r <= victim_i;
            end
            for (entry = 0; entry < 2; entry = entry + 1) begin : g_entry
                localparam [4:0] INDEX = group*2 + entry;
                reg [24:0] record_r;
                always @(posedge clk_i) begin
                    if (write_i && write_index_i == INDEX[3:0]) record_r <= {
                        write_saved_i, write_provoking_i, write_size_i,
                        write_slot2_i, write_slot1_i, write_slot0_i};
                end
                assign item_w[(group*2+entry)*25 +: 25] = record_r;
                assign match_w[group*2+entry] = count_i > INDEX
                    && ((!record_r[22] && record_r[5:0] == victim_r)
                        || (!record_r[23] && record_r[19:18] >= 2'd2
                            && record_r[11:6] == victim_r)
                        || (!record_r[24] && record_r[19:18] == 2'd3
                            && record_r[17:12] == victim_r));
            end
        end
    endgenerate
endmodule
