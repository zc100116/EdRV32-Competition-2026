// File: edrv32_gpu2_tile_cache_data.v
// Spec: gpu-v2-spec 2.8, four-bank/four-way texture cache data.
// Description: Two 32-bit reads per bank; a refill writes eight words per DDR beat.
//              A line records its byte-layout class; identity remains the DDR address.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_cache_data #(
    parameter CACHE_KIB = 64
) (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Two logical ports for each bank, port number bank*2+port.
    input wire [7:0] read_valid_i,
    input wire [79:0] read_set_i,
    input wire [15:0] read_way_i,
    input wire [15:0] read_word_i,
    output wire [7:0] read_valid_o,
    output wire [255:0] read_data_o,

    // Refill owns both ports; its address mux is shared across all ways.
    input wire fill_valid_i,
    input wire [9:0] fill_set_i,
    input wire [1:0] fill_way_i,
    input wire fill_layout_i,
    input wire fill_beat_i,
    input wire [255:0] fill_data_i
);
    localparam SEGMENTS = CACHE_KIB / 64;
    localparam SELECT_WIDTH = $clog2(4*SEGMENTS);
    reg [7:0] valid_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) valid_r <= 8'b0;
        else valid_r <= read_valid_i;
    end
    assign read_valid_o = valid_r;
    genvar bank;
    genvar way;
    genvar segment;
    generate
        for (bank = 0; bank < 4; bank = bank+1) begin : g_bank
            localparam WORD_A = (bank/2)*4 + bank%2;
            localparam WORD_B = WORD_A + 2;
            wire [9:0] a_set_w;
            wire [9:0] b_set_w;
            wire [1:0] a_way_w;
            wire [1:0] b_way_w;
            wire [1:0] a_word_w;
            wire [1:0] b_word_w;
            wire unused_set_w;
            assign unused_set_w = ^{a_set_w[9:8],b_set_w[9:8]};
            wire [31:0] fill_a_w;
            wire [31:0] fill_b_w;
            wire [32*(4*SEGMENTS-1+1)-1:0] a_data_w;
            wire [32*(4*SEGMENTS-1+1)-1:0] b_data_w;
            reg [SELECT_WIDTH-1:0] a_selected_r;
            reg [SELECT_WIDTH-1:0] b_selected_r;
            assign a_set_w = read_set_i[bank*20 +: 10];
            assign b_set_w = read_set_i[bank*20+10 +: 10];
            assign a_way_w = read_way_i[bank*4 +: 2];
            assign b_way_w = read_way_i[bank*4+2 +: 2];
            assign a_word_w = read_word_i[bank*4 +: 2];
            assign b_word_w = read_word_i[bank*4+2 +: 2];
            // Layout0: bank={DDRword[2],DDRword[0]}, word={DDRword[3],DDRword[1]}.
            // Layout1 (one-byte formats): bank=DDRword[1:0], word=DDRword[3:2].
            assign fill_a_w = fill_layout_i ? fill_data_i[bank*32 +: 32] :
                fill_data_i[WORD_A*32 +: 32];
            assign fill_b_w = fill_layout_i ? fill_data_i[(bank+4)*32 +: 32] :
                fill_data_i[WORD_B*32 +: 32];
            if (CACHE_KIB == 64) begin : g_select64
                always @(posedge clk_i) begin
                    a_selected_r <= a_way_w;
                    b_selected_r <= b_way_w;
                end
            end else if (CACHE_KIB == 128) begin : g_select128
                always @(posedge clk_i) begin
                    a_selected_r <= {a_way_w, a_set_w[8]};
                    b_selected_r <= {b_way_w, b_set_w[8]};
                end
            end else if (CACHE_KIB == 192) begin : g_select192
                reg [3:0] a_base_w;
                reg [3:0] b_base_w;
                always @(*) begin
                    a_base_w = 4'd0;
                    case (a_way_w)
                        2'd0: a_base_w = 4'd0;
                        2'd1: a_base_w = 4'd3;
                        2'd2: a_base_w = 4'd6;
                        2'd3: a_base_w = 4'd9;
                        default: begin end
                    endcase
                end
                always @(*) begin
                    b_base_w = 4'd0;
                    case (b_way_w)
                        2'd0: b_base_w = 4'd0;
                        2'd1: b_base_w = 4'd3;
                        2'd2: b_base_w = 4'd6;
                        2'd3: b_base_w = 4'd9;
                        default: begin end
                    endcase
                end
                always @(posedge clk_i) begin
                    a_selected_r <= a_base_w + {2'b0, a_set_w[9:8]};
                    b_selected_r <= b_base_w + {2'b0, b_set_w[9:8]};
                end
            end
            assign read_data_o[bank*64 +: 32] = a_data_w[(a_selected_r)*32 +: 32];
            assign read_data_o[bank*64+32 +: 32] = b_data_w[(b_selected_r)*32 +: 32];
            for (way = 0; way < 4; way = way+1) begin : g_way
                localparam [1:0] WAY = way;
                for (segment = 0; segment < SEGMENTS; segment = segment+1) begin : g_segment
                    localparam [1:0] SEGMENT = segment;
                    localparam INDEX = way*SEGMENTS+segment;
                    wire fill_w;
                    // Read ways/segments in parallel; the registered selector chooses
                    // the result. Read enables do not depend on the address arbitration.
                    wire a_read_w;
                    wire b_read_w;
                    assign fill_w = fill_valid_i && fill_way_i == WAY &&
                        fill_set_i[9:8] == SEGMENT;
                    assign a_read_w = read_valid_i[bank*2];
                    assign b_read_w = read_valid_i[bank*2+1];
                    edrv32_ram_gpu2_tile_data u_segment (
                        .clk_i(clk_i),
                        .a_en_i(fill_w || a_read_w),
                        .a_write_i(fill_w),
                        .a_addr_i(fill_valid_i ? {fill_set_i[7:0], fill_beat_i, 1'b0} :
                            {a_set_w[7:0], a_word_w}),
                        .a_data_i(fill_a_w),
                        .a_data_o(a_data_w[(INDEX)*32 +: 32]),
                        .b_en_i(fill_w || b_read_w),
                        .b_write_i(fill_w),
                        .b_addr_i(fill_valid_i ? {fill_set_i[7:0], fill_beat_i, 1'b1} :
                            {b_set_w[7:0], b_word_w}),
                        .b_data_i(fill_b_w),
                        .b_data_o(b_data_w[(INDEX)*32 +: 32])
                    );
                end
            end
        end
    endgenerate
endmodule
