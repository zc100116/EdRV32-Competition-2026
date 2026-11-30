// File: edrv32_gpu2_tile_cache_lookup.v
// Spec: gpu-v2-spec 2.8, four-way texture tags and FIFO replacement.
// Description: Two distinct lines across eight taps per clock; coalesce both lanes.
//              A drained miss performs a fresh victim read on port0 before insertion.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_cache_lookup #(
    parameter CACHE_KIB = 64
) (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Address-row output from the reservation RAM; pending means not yet looked up.
    input wire request_valid_i,
    input wire [3:0] request_slot_i,
    input wire [7:0] request_mask_i,
    input wire [255:0] request_addresses_i,
    output wire [7:0] request_granted_o,

    // Victim query is exclusive with the normal request after all hit reads drain.
    input wire victim_valid_i,
    input wire [31:0] victim_address_i,
    output wire victim_valid_o,
    output wire [1:0] victim_way_o,

    // Two normal responses; locations are {segment2,way2,stored_layout1} per port.
    output wire [1:0] response_valid_o,
    output wire [7:0] response_slot_o,
    output wire [15:0] response_mask_o,
    output wire [1:0] response_hit_o,
    output wire [9:0] response_location_o,
    output wire [19:0] response_set_o,
    output wire [35:0] response_tag_o,

    // Whole-word tag and FIFO pointer writes, including the initialization sweep.
    input wire [9:0] write_set_i,
    input wire [3:0] write_way_i,
    input wire [19:0] write_data_i,
    input wire fifo_write_i,
    input wire [1:0] fifo_data_i,
    input wire gpu_stop_i,
    output wire idle_o
);
    localparam INDEX_LATENCY = CACHE_KIB == 192 ? 4 : 1;
    wire [31:0] addresses_w [0:7];
    wire [9:0] index_set_w [0:1];
    wire [17:0] index_tag_w [0:1];
    wire [159:0] read_tags_w;
    wire [1:0] fifo_w;
    wire [1:0] pipeline_busy_w;
    wire [1:0] mode_w;
    wire [1:0] unused_query_valid_w;
    wire [3:0] hit_bits_w [0:1];
    wire [3:0] valid_bits_w [0:1];
    wire [7:0] line0_select_w;
    wire [7:0] line1_select_w;
    wire [7:0] line0_group_w;
    wire [7:0] line1_group_w;
    wire [7:0] second_pending_w;
    wire [31:0] line0_address_w;
    wire [31:0] line1_address_w;
    assign line0_select_w[0] = request_mask_i[0];
    assign line0_select_w[1] = request_mask_i[1] && !(|request_mask_i[0:0]);
    assign line0_select_w[2] = request_mask_i[2] && !(|request_mask_i[1:0]);
    assign line0_select_w[3] = request_mask_i[3] && !(|request_mask_i[2:0]);
    assign line0_select_w[4] = request_mask_i[4] && !(|request_mask_i[3:0]);
    assign line0_select_w[5] = request_mask_i[5] && !(|request_mask_i[4:0]);
    assign line0_select_w[6] = request_mask_i[6] && !(|request_mask_i[5:0]);
    assign line0_select_w[7] = request_mask_i[7] && !(|request_mask_i[6:0]);
    assign line0_address_w = ({32{line0_select_w[0]}} & addresses_w[0]) |
        ({32{line0_select_w[1]}} & addresses_w[1]) |
        ({32{line0_select_w[2]}} & addresses_w[2]) |
        ({32{line0_select_w[3]}} & addresses_w[3]) |
        ({32{line0_select_w[4]}} & addresses_w[4]) |
        ({32{line0_select_w[5]}} & addresses_w[5]) |
        ({32{line0_select_w[6]}} & addresses_w[6]) |
        ({32{line0_select_w[7]}} & addresses_w[7]);
    assign line0_group_w[0] = request_mask_i[0] && addresses_w[0][31:6] == line0_address_w[31:6];
    assign line0_group_w[1] = request_mask_i[1] && addresses_w[1][31:6] == line0_address_w[31:6];
    assign line0_group_w[2] = request_mask_i[2] && addresses_w[2][31:6] == line0_address_w[31:6];
    assign line0_group_w[3] = request_mask_i[3] && addresses_w[3][31:6] == line0_address_w[31:6];
    assign line0_group_w[4] = request_mask_i[4] && addresses_w[4][31:6] == line0_address_w[31:6];
    assign line0_group_w[5] = request_mask_i[5] && addresses_w[5][31:6] == line0_address_w[31:6];
    assign line0_group_w[6] = request_mask_i[6] && addresses_w[6][31:6] == line0_address_w[31:6];
    assign line0_group_w[7] = request_mask_i[7] && addresses_w[7][31:6] == line0_address_w[31:6];
    assign second_pending_w = request_mask_i & ~line0_group_w;
    assign line1_select_w[0] = second_pending_w[0];
    assign line1_select_w[1] = second_pending_w[1] && !(|second_pending_w[0:0]);
    assign line1_select_w[2] = second_pending_w[2] && !(|second_pending_w[1:0]);
    assign line1_select_w[3] = second_pending_w[3] && !(|second_pending_w[2:0]);
    assign line1_select_w[4] = second_pending_w[4] && !(|second_pending_w[3:0]);
    assign line1_select_w[5] = second_pending_w[5] && !(|second_pending_w[4:0]);
    assign line1_select_w[6] = second_pending_w[6] && !(|second_pending_w[5:0]);
    assign line1_select_w[7] = second_pending_w[7] && !(|second_pending_w[6:0]);
    assign line1_address_w = ({32{line1_select_w[0]}} & addresses_w[0]) |
        ({32{line1_select_w[1]}} & addresses_w[1]) |
        ({32{line1_select_w[2]}} & addresses_w[2]) |
        ({32{line1_select_w[3]}} & addresses_w[3]) |
        ({32{line1_select_w[4]}} & addresses_w[4]) |
        ({32{line1_select_w[5]}} & addresses_w[5]) |
        ({32{line1_select_w[6]}} & addresses_w[6]) |
        ({32{line1_select_w[7]}} & addresses_w[7]);
    assign line1_group_w[0] = second_pending_w[0] && addresses_w[0][31:6] == line1_address_w[31:6];
    assign line1_group_w[1] = second_pending_w[1] && addresses_w[1][31:6] == line1_address_w[31:6];
    assign line1_group_w[2] = second_pending_w[2] && addresses_w[2][31:6] == line1_address_w[31:6];
    assign line1_group_w[3] = second_pending_w[3] && addresses_w[3][31:6] == line1_address_w[31:6];
    assign line1_group_w[4] = second_pending_w[4] && addresses_w[4][31:6] == line1_address_w[31:6];
    assign line1_group_w[5] = second_pending_w[5] && addresses_w[5][31:6] == line1_address_w[31:6];
    assign line1_group_w[6] = second_pending_w[6] && addresses_w[6][31:6] == line1_address_w[31:6];
    assign line1_group_w[7] = second_pending_w[7] && addresses_w[7][31:6] == line1_address_w[31:6];
    assign request_granted_o = request_valid_i ? (line0_group_w | line1_group_w) : 8'b0;
    genvar tap;
    genvar port;
    genvar way;
    generate
        for (tap = 0; tap < 8; tap = tap+1) begin : g_address
            assign addresses_w[tap] = request_addresses_i[tap*32 +: 32];
        end
        for (port = 0; port < 2; port = port+1) begin : g_port
            localparam BASE = port*4;
            wire [7:0] pending_w;
            wire [31:0] address_w;
            wire [7:0] group_w;
            wire valid_w;
            wire victim_w;
            wire [31:0] query_address_w;
            wire [12:0] input_metadata_w;
            reg [12:0] metadata_r [0:INDEX_LATENCY];
            reg [INDEX_LATENCY:0] valid_r;
            reg [27:0] query_r;
            wire [12:0] metadata_w;
            wire [79:0] tags_w;
            wire [3:0] hits_w;
            wire [1:0] hit_way_w;
            wire layout_w;
            wire [3:0] layouts_w;
            wire unused_index_valid_w;
            integer stage;
            if (port == 0) begin : g_first_line
                assign pending_w = request_mask_i;
                assign address_w = line0_address_w;
                assign group_w = line0_group_w;
            end else begin : g_second_line
                assign pending_w = second_pending_w;
                assign address_w = line1_address_w;
                assign group_w = line1_group_w;
            end
            if (BASE == 0) begin : g_victim
                assign victim_w = victim_valid_i;
                assign query_address_w = victim_valid_i ? victim_address_i : address_w;
            end else begin : g_normal
                assign victim_w = 1'b0;
                assign query_address_w = address_w;
            end
            assign valid_w = victim_w || (request_valid_i && (|pending_w));
            assign input_metadata_w = {victim_w, request_slot_i, group_w};
            assign metadata_w = metadata_r[INDEX_LATENCY];
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) valid_r <= {(INDEX_LATENCY+1){1'b0}};
                else if (gpu_stop_i) valid_r <= {(INDEX_LATENCY+1){1'b0}};
                else valid_r <= {valid_r[INDEX_LATENCY-1:0], valid_w};
            end
            always @(posedge clk_i) begin
                metadata_r[0] <= input_metadata_w;
                for (stage = 1; stage <= INDEX_LATENCY; stage = stage+1)
                    metadata_r[stage] <= metadata_r[stage-1];
            end
            edrv32_gpu2_tile_cache_index #(.CACHE_KIB(CACHE_KIB)) u_index (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .valid_i(valid_w),
                .address_i(query_address_w),
                .valid_o(unused_index_valid_w),
                .set_o(index_set_w[port]),
                .tag_o(index_tag_w[port])
            );
            always @(posedge clk_i) begin
                query_r <= {index_set_w[port], index_tag_w[port]};
            end
            assign tags_w = read_tags_w[port*80 +: 80];
            for (way = 0; way < 4; way = way+1) begin : g_way
                wire [19:0] tag_w;
                assign tag_w = tags_w[way*20 +: 20];
                assign layouts_w[way] = tag_w[18];
                assign hits_w[way] = tag_w[19] && tag_w[17:0] == query_r[17:0];
                assign valid_bits_w[port][way] = tag_w[19];
            end
            assign hit_way_w = hits_w[0] ? 2'd0 : hits_w[1] ? 2'd1 :
                hits_w[2] ? 2'd2 : 2'd3;
            assign layout_w = layouts_w[hit_way_w];
            assign response_valid_o[port] = valid_r[INDEX_LATENCY] && !metadata_w[12];
            assign response_slot_o[port*4 +: 4] = metadata_w[11:8];
            assign response_mask_o[port*8 +: 8] = metadata_w[7:0];
            assign response_hit_o[port] = |hits_w;
            assign response_location_o[port*5 +: 5] = {query_r[27:26],hit_way_w,layout_w};
            assign response_set_o[port*10 +: 10] = query_r[27:18];
            assign response_tag_o[port*18 +: 18] = query_r[17:0];
            assign mode_w[port] = metadata_w[12];
            assign hit_bits_w[port] = hits_w;
            assign pipeline_busy_w[port] = |valid_r;
            assign unused_query_valid_w[port] = valid_r[INDEX_LATENCY];
            wire unused_w;
            assign unused_w = unused_index_valid_w;
        end
    endgenerate
    edrv32_gpu2_tile_cache_tags #(.CACHE_KIB(CACHE_KIB)) u_tags (
        .clk_i(clk_i),
        .write_set_i(write_set_i),
        .write_way_i(write_way_i),
        .write_data_i(write_data_i),
        .fifo_write_i(fifo_write_i),
        .fifo_data_i(fifo_data_i),
        .read_set_i({index_set_w[1],index_set_w[0]}),
        .read_tags_o(read_tags_w),
        .fifo_set_i(index_set_w[0]),
        .fifo_data_o(fifo_w)
    );
    assign victim_valid_o = unused_query_valid_w[0] && mode_w[0];
    assign victim_way_o = !valid_bits_w[0][0] ? 2'd0 : !valid_bits_w[0][1] ? 2'd1 :
        !valid_bits_w[0][2] ? 2'd2 : !valid_bits_w[0][3] ? 2'd3 : fifo_w;
    assign idle_o = !(|pipeline_busy_w);
    wire unused_w;
    assign unused_w = ^{hit_bits_w[0], hit_bits_w[1], mode_w[1]};
endmodule
