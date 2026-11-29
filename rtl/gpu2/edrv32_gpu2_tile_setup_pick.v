// File: edrv32_gpu2_tile_setup_pick.v
// Spec: gpu-v2-spec 2.6, ten contexts with four active attributes each.
// Description: Four parallel oldest-context ranks over forty eligible slots.
//              Five eight-bit population groups avoid serial forty-entry searches.
// Clock domain: combinational clk_gpu scheduling logic.
module edrv32_gpu2_tile_setup_pick (
    // Slots are context*4+attribute_slot; head identifies the oldest context.
    input wire [39:0] eligible_i,
    input wire [3:0] head_i,
    output wire [3:0] valid_o,
    output wire [23:0] slot_o
);
    function [3:0] count_eight;
        input [7:0] bits_i;
        reg [1:0] p0_w;
        reg [1:0] p1_w;
        reg [1:0] p2_w;
        reg [1:0] p3_w;
        reg [2:0] q0_w;
        reg [2:0] q1_w;
        begin
            p0_w = {1'b0,bits_i[0]} + {1'b0,bits_i[1]};
            p1_w = {1'b0,bits_i[2]} + {1'b0,bits_i[3]};
            p2_w = {1'b0,bits_i[4]} + {1'b0,bits_i[5]};
            p3_w = {1'b0,bits_i[6]} + {1'b0,bits_i[7]};
            q0_w = {1'b0,p0_w} + {1'b0,p1_w};
            q1_w = {1'b0,p2_w} + {1'b0,p3_w};
            count_eight = {1'b0,q0_w} + {1'b0,q1_w};
        end
    endfunction
    wire [39:0] before_head_w;
    wire [3:0] group_count_w [0:4];
    wire [3:0] older_count_w [0:4];
    wire [5:0] group_prefix_w [0:4];
    wire [4:0] count01_w;
    wire [4:0] count23_w;
    wire [5:0] count0123_w;
    wire [5:0] total_w;
    wire [4:0] older01_w;
    wire [4:0] older23_w;
    wire [5:0] older0123_w;
    wire [5:0] older_w;
    wire [5:0] forward_w;
    wire [5:0] rank_w [0:39];
    wire [39:0] winners_w [0:3];
    assign count01_w = {1'b0,group_count_w[0]} + {1'b0,group_count_w[1]};
    assign count23_w = {1'b0,group_count_w[2]} + {1'b0,group_count_w[3]};
    assign count0123_w = {1'b0,count01_w} + {1'b0,count23_w};
    assign total_w = count0123_w + {2'b0,group_count_w[4]};
    assign group_prefix_w[0] = 6'b0;
    assign group_prefix_w[1] = {2'b0,group_count_w[0]};
    assign group_prefix_w[2] = {1'b0,count01_w};
    assign group_prefix_w[3] = {1'b0,count01_w} + {2'b0,group_count_w[2]};
    assign group_prefix_w[4] = count0123_w;
    assign older01_w = {1'b0,older_count_w[0]} + {1'b0,older_count_w[1]};
    assign older23_w = {1'b0,older_count_w[2]} + {1'b0,older_count_w[3]};
    assign older0123_w = {1'b0,older01_w} + {1'b0,older23_w};
    assign older_w = older0123_w + {2'b0,older_count_w[4]};
    assign forward_w = total_w - older_w;
    genvar group;
    genvar slot;
    genvar rank;
    genvar bit_index;
    generate
        for (group = 0; group < 5; group = group+1) begin : g_group
            assign group_count_w[group] = count_eight(eligible_i[group*8 +: 8]);
            assign older_count_w[group] = count_eight(before_head_w[group*8 +: 8]);
        end
        for (slot = 0; slot < 40; slot = slot+1) begin : g_slot
            localparam integer CONTEXT_VALUE = slot/4;
            localparam [3:0] CONTEXT = CONTEXT_VALUE[3:0];
            localparam GROUP = slot/8;
            localparam [7:0] BEFORE = 8'hff >> (8-slot%8);
            wire [3:0] within_w;
            wire [5:0] prefix_w;
            assign before_head_w[slot] = eligible_i[slot] && CONTEXT < head_i;
            assign within_w = count_eight(eligible_i[GROUP*8 +: 8] & BEFORE);
            assign prefix_w = group_prefix_w[GROUP] + {2'b0,within_w};
            assign rank_w[slot] = CONTEXT < head_i ? forward_w + prefix_w : prefix_w - older_w;
            for (rank = 0; rank < 4; rank = rank+1) begin : g_rank
                localparam [5:0] RANK = rank;
                assign winners_w[rank][slot] = eligible_i[slot] && rank_w[slot] == RANK;
            end
        end
        for (rank = 0; rank < 4; rank = rank+1) begin : g_output
            assign valid_o[rank] = |winners_w[rank];
            for (bit_index = 0; bit_index < 6; bit_index = bit_index+1) begin : g_bit
                wire [39:0] selected_w;
                for (slot = 0; slot < 40; slot = slot+1) begin : g_slot
                    localparam [5:0] SLOT = slot;
                    assign selected_w[slot] = SLOT[bit_index] && winners_w[rank][slot];
                end
                assign slot_o[rank*6+bit_index] = |selected_w;
            end
        end
    endgenerate
endmodule
