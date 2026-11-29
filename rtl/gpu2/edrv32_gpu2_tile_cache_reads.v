// File: edrv32_gpu2_tile_cache_reads.v
// Spec: gpu-v2-spec 2.8, four banks and two 32-bit accesses per bank.
// Description: Coalesce a lane's duplicate words and select up to two words per bank.
//              With both lanes present each receives one port; conflicts remain pending.
// Clock domain: combinational clk_gpu datapath.
module edrv32_gpu2_tile_cache_reads (
    // Up to four taps per lane, lane0 low. Location is {segment2,way2,layout1} per tap.
    input wire [7:0] pending_i,
    input wire [255:0] addresses_i,
    input wire [39:0] locations_i,

    // Bank*2+port ordering; masks identify all taps served by each physical word.
    output wire [7:0] read_valid_o,
    output wire [79:0] read_set_o,
    output wire [15:0] read_way_o,
    output wire [15:0] read_word_o,
    output wire [63:0] read_masks_o,
    output wire [7:0] granted_o
);
    wire [15:0] keys_w [0:7];
    wire [7:0] unique_w;
    wire [31:0] equivalent_w;
    genvar tap;
    genvar previous;
    genvar bank;
    generate
        for (tap = 0; tap < 8; tap = tap+1) begin : g_tap
            localparam LANE_BASE = (tap/4)*4;
            wire [31:0] address_w;
            wire [4:0] location_w;
            wire [1:0] bank_w;
            wire [1:0] word_w;
            wire [3:0] earlier_w;
            assign address_w = addresses_i[tap*32 +: 32];
            assign location_w = locations_i[tap*5 +: 5];
            assign bank_w = location_w[0] ? address_w[3:2] : {address_w[4], address_w[2]};
            assign word_w = location_w[0] ? address_w[5:4] : {address_w[5], address_w[3]};
            assign keys_w[tap] = {bank_w, location_w[2:1], location_w[4:3],
                address_w[13:6], word_w};
            for (previous = 0; previous < 4; previous = previous+1) begin : g_previous
                localparam PREVIOUS = previous;
                assign equivalent_w[tap*4+PREVIOUS] =
                    keys_w[tap] == keys_w[LANE_BASE+PREVIOUS];
                if (PREVIOUS < tap%4) begin : g_earlier
                    assign earlier_w[PREVIOUS] = pending_i[LANE_BASE+PREVIOUS] &&
                        equivalent_w[tap*4+PREVIOUS];
                end else begin : g_unused
                    assign earlier_w[PREVIOUS] = 1'b0;
                end
            end
            assign unique_w[tap] = pending_i[tap] && !(|earlier_w);
            wire unused_w;
            assign unused_w = ^{address_w[31:14], address_w[1:0]};
        end
        for (bank = 0; bank < 4; bank = bank+1) begin : g_bank
            localparam [1:0] BANK = bank;
            wire [7:0] candidates_w;
            wire [7:0] raw_w;
            wire [5:0] two0_w;
            wire [5:0] two1_w;
            for (tap = 0; tap < 8; tap = tap+1) begin : g_candidate
                assign raw_w[tap] = pending_i[tap] && keys_w[tap][15:14] == BANK;
                assign candidates_w[tap] = unique_w[tap] && raw_w[tap];
            end
            // Priority masks stay one-hot through the 14-bit address selection.
            wire [7:0] first_w;
            wire [7:0] second_w;
            wire [7:0] select_a_w;
            wire [7:0] select_b_w;
            wire lane0_w;
            wire lane1_w;
            wire [13:0] a_key_w;
            wire [13:0] b_key_w;
            assign lane0_w = |candidates_w[3:0];
            assign lane1_w = |candidates_w[7:4];
            for (tap = 0; tap < 8; tap = tap+1) begin : g_select
                localparam BASE = (tap/4)*4;
                localparam OFFSET = tap%4;
                wire [3:0] lane_w;
                wire [3:0] before_w;
                assign lane_w = candidates_w[BASE +: 4];
                assign before_w = lane_w & (4'b1111 >> (4-OFFSET));
                assign first_w[tap] = candidates_w[tap] && !(|before_w);
                assign second_w[tap] = candidates_w[tap] &&
                    (before_w == 4'b0001 || before_w == 4'b0010 || before_w == 4'b0100);
                if (BASE == 0) begin : g_lane0
                    assign select_a_w[tap] = first_w[tap];
                    assign select_b_w[tap] = second_w[tap] && !lane1_w;
                end else begin : g_lane1
                    assign select_a_w[tap] = first_w[tap] && !lane0_w;
                    assign select_b_w[tap] = lane0_w ? first_w[tap] : second_w[tap];
                end
            end
            assign a_key_w = ({14{select_a_w[0]}} & keys_w[0][13:0]) |
                ({14{select_a_w[1]}} & keys_w[1][13:0]) |
                ({14{select_a_w[2]}} & keys_w[2][13:0]) |
                ({14{select_a_w[3]}} & keys_w[3][13:0]) |
                ({14{select_a_w[4]}} & keys_w[4][13:0]) |
                ({14{select_a_w[5]}} & keys_w[5][13:0]) |
                ({14{select_a_w[6]}} & keys_w[6][13:0]) |
                ({14{select_a_w[7]}} & keys_w[7][13:0]);
            assign b_key_w = ({14{select_b_w[0]}} & keys_w[0][13:0]) |
                ({14{select_b_w[1]}} & keys_w[1][13:0]) |
                ({14{select_b_w[2]}} & keys_w[2][13:0]) |
                ({14{select_b_w[3]}} & keys_w[3][13:0]) |
                ({14{select_b_w[4]}} & keys_w[4][13:0]) |
                ({14{select_b_w[5]}} & keys_w[5][13:0]) |
                ({14{select_b_w[6]}} & keys_w[6][13:0]) |
                ({14{select_b_w[7]}} & keys_w[7][13:0]);
            // A read exists before priority/address selection. Port B needs either
            // both lanes or two distinct words in one lane, also checked in parallel.
            assign two0_w[0] = raw_w[0] && raw_w[1] && !equivalent_w[1];
            assign two0_w[1] = raw_w[0] && raw_w[2] && !equivalent_w[2];
            assign two0_w[2] = raw_w[0] && raw_w[3] && !equivalent_w[3];
            assign two0_w[3] = raw_w[1] && raw_w[2] && !equivalent_w[6];
            assign two0_w[4] = raw_w[1] && raw_w[3] && !equivalent_w[7];
            assign two0_w[5] = raw_w[2] && raw_w[3] && !equivalent_w[11];
            assign two1_w[0] = raw_w[4] && raw_w[5] && !equivalent_w[17];
            assign two1_w[1] = raw_w[4] && raw_w[6] && !equivalent_w[18];
            assign two1_w[2] = raw_w[4] && raw_w[7] && !equivalent_w[19];
            assign two1_w[3] = raw_w[5] && raw_w[6] && !equivalent_w[22];
            assign two1_w[4] = raw_w[5] && raw_w[7] && !equivalent_w[23];
            assign two1_w[5] = raw_w[6] && raw_w[7] && !equivalent_w[27];
            assign read_valid_o[bank*2] = |raw_w;
            assign read_valid_o[bank*2+1] = ((|raw_w[3:0]) && (|raw_w[7:4])) ||
                (|two0_w) || (|two1_w);
            assign read_set_o[bank*20 +: 10] = a_key_w[11:2];
            assign read_set_o[bank*20+10 +: 10] = b_key_w[11:2];
            assign read_way_o[bank*4 +: 2] = a_key_w[13:12];
            assign read_way_o[bank*4+2 +: 2] = b_key_w[13:12];
            assign read_word_o[bank*4 +: 2] = a_key_w[1:0];
            assign read_word_o[bank*4+2 +: 2] = b_key_w[1:0];
            for (tap = 0; tap < 8; tap = tap+1) begin : g_masks
                localparam BASE = (tap/4)*4;
                wire [3:0] matches_w;
                assign matches_w = equivalent_w[tap*4 +: 4];
                assign read_masks_o[bank*16+tap] = pending_i[tap] &&
                    (|(select_a_w[BASE +: 4] & matches_w));
                assign read_masks_o[bank*16+8+tap] = pending_i[tap] &&
                    (|(select_b_w[BASE +: 4] & matches_w));
            end
        end
        for (tap = 0; tap < 8; tap = tap+1) begin : g_grants
            // Count distinct earlier words directly, independent of the port-address mux.
            localparam BASE = (tap/4)*4;
            localparam OTHER = 4-BASE;
            localparam OFFSET = tap%4;
            wire [3:0] earlier_different_w;
            wire [3:0] other_bank_w;
            wire [3:0] matching_w;
            wire unused_matching_w;
            assign unused_matching_w = ^matching_w;
            wire [2:0] two_different_w;
            for (previous = 0; previous < 4; previous = previous+1) begin : g_prior
                localparam PREVIOUS = previous;
                assign matching_w[PREVIOUS] = pending_i[BASE+PREVIOUS] &&
                    equivalent_w[tap*4+PREVIOUS];
                assign other_bank_w[PREVIOUS] = pending_i[OTHER+PREVIOUS] &&
                    keys_w[tap][15:14] == keys_w[OTHER+PREVIOUS][15:14];
                if (PREVIOUS < OFFSET) begin : g_earlier
                    assign earlier_different_w[PREVIOUS] = unique_w[BASE+PREVIOUS] &&
                        !(|(matching_w & (4'b1111 >> (4-PREVIOUS)))) &&
                        keys_w[tap][15:14] == keys_w[BASE+PREVIOUS][15:14] &&
                        !equivalent_w[tap*4+PREVIOUS];
                end else begin : g_later
                    assign earlier_different_w[PREVIOUS] = 1'b0;
                end
            end
            assign two_different_w[0] = earlier_different_w[0] && earlier_different_w[1] &&
                !equivalent_w[BASE*4+1];
            assign two_different_w[1] = earlier_different_w[0] && earlier_different_w[2] &&
                !equivalent_w[BASE*4+2];
            assign two_different_w[2] = earlier_different_w[1] && earlier_different_w[2] &&
                !equivalent_w[(BASE+1)*4+2];
            assign granted_o[tap] = pending_i[tap] &&
                ((|other_bank_w) ? !(|earlier_different_w) : !(|two_different_w));
        end
    endgenerate
endmodule
