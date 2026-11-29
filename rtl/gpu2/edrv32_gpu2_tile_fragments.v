// File: edrv32_gpu2_tile_fragments.v
// Spec: gpu-v2-unit-interfaces 4.3 and 4.6, registered two-lane fragment stream.
// Description: Four ordered reservations, separate 32-bit RAM words for fragment fields.
//              Registered head reads sustain one pair per clock and hold during stalls.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_fragments (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Ordered raster/state/clear/tile-end items, lane0 low.
    input wire emit_valid_i,
    output wire emit_ready_o,
    input wire [2:0] emit_kind_i,
    input wire [1:0] emit_lane_valid_i,
    input wire [11:0] emit_x_i,
    input wire [11:0] emit_y_i,
    input wire [47:0] emit_depth_i,
    input wire [63:0] emit_primary_i,
    input wire [63:0] emit_tex0_i,
    input wire [63:0] emit_tex1_i,
    input wire [25:0] emit_fog_i,
    input wire [15:0] emit_coverage_i,

    // Package stream, with all payload fields directly from one-edge RAM read registers.
    output wire frag_valid_o,
    input wire frag_ready_i,
    output wire [2:0] frag_kind_o,
    output wire [1:0] frag_lane_valid_o,
    output wire [11:0] frag_x_o,
    output wire [11:0] frag_y_o,
    output wire [47:0] frag_depth_o,
    output wire [63:0] frag_primary_o,
    output wire [63:0] frag_tex0_o,
    output wire [63:0] frag_tex1_o,
    output wire [25:0] frag_fog_o,
    output wire [15:0] frag_coverage_o,

    // Abort flushes reservations and validity, without resetting stored pixel data.
    input wire gpu_stop_i,
    output wire idle_o
);
    reg [2:0] count_r;
    reg [1:0] head_r;
    reg [1:0] tail_r;
    reg [3:0] occupied_r;
    reg ready_r;
    reg valid_r;
    wire push_w;
    wire pop_w;
    wire [2:0] next_count_w;
    wire [1:0] next_head_w;
    wire [31:0] write_words_w [0:9];
    wire [31:0] read_words_w [0:9];
    assign push_w = emit_valid_i && ready_r;
    assign pop_w = valid_r && frag_ready_i;
    assign next_count_w = count_r + {2'b0,push_w} - {2'b0,pop_w};
    assign next_head_w = head_r + {1'b0,pop_w};
    assign emit_ready_o = ready_r;
    assign frag_valid_o = valid_r;
    assign idle_o = count_r == 3'b0;
    assign write_words_w[0] = {3'b0,emit_y_i,emit_x_i,emit_lane_valid_i,emit_kind_i};
    assign write_words_w[1] = {emit_coverage_i[7:0],emit_depth_i[23:0]};
    assign write_words_w[2] = {emit_coverage_i[15:8],emit_depth_i[47:24]};
    assign write_words_w[3] = emit_primary_i[31:0];
    assign write_words_w[4] = emit_primary_i[63:32];
    assign write_words_w[5] = emit_tex0_i[31:0];
    assign write_words_w[6] = emit_tex0_i[63:32];
    assign write_words_w[7] = emit_tex1_i[31:0];
    assign write_words_w[8] = emit_tex1_i[63:32];
    assign write_words_w[9] = {6'b0,emit_fog_i};
    assign frag_kind_o = read_words_w[0][2:0];
    assign frag_lane_valid_o = read_words_w[0][4:3];
    assign frag_x_o = read_words_w[0][16:5];
    assign frag_y_o = read_words_w[0][28:17];
    assign frag_depth_o = {read_words_w[2][23:0],read_words_w[1][23:0]};
    assign frag_coverage_o = {read_words_w[2][31:24],read_words_w[1][31:24]};
    assign frag_primary_o = {read_words_w[4],read_words_w[3]};
    assign frag_tex0_o = {read_words_w[6],read_words_w[5]};
    assign frag_tex1_o = {read_words_w[8],read_words_w[7]};
    assign frag_fog_o = read_words_w[9][25:0];
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            count_r <= 3'b0;
            head_r <= 2'b0;
            tail_r <= 2'b0;
            occupied_r <= 4'b0;
            ready_r <= 1'b1;
            valid_r <= 1'b0;
        end else if (gpu_stop_i) begin
            count_r <= 3'b0;
            head_r <= 2'b0;
            tail_r <= 2'b0;
            occupied_r <= 4'b0;
            ready_r <= 1'b0;
            valid_r <= 1'b0;
        end else begin
            count_r <= next_count_w;
            ready_r <= next_count_w < 3'd4;
            if (push_w) tail_r <= tail_r + 2'd1;
            if (pop_w) head_r <= head_r + 2'd1;
            occupied_r <= (occupied_r | (push_w ? 4'b1 << tail_r : 4'b0)) &
                ~(pop_w ? 4'b1 << head_r : 4'b0);
            if (!valid_r || pop_w) valid_r <= occupied_r[next_head_w];
        end
    end
    genvar word_index;
    generate
        for (word_index = 0; word_index < 10; word_index = word_index+1) begin : g_word
            edrv32_ram_gpu2_tile_16x32 u_storage (
                .clk_i(clk_i),
                .wr_en_i(push_w),
                .wr_addr_i({2'b0,tail_r}),
                .wr_data_i(write_words_w[word_index]),
                .rd_en_i(1'b1),
                .rd_addr_i({2'b0,next_head_w}),
                .rd_data_o(read_words_w[word_index])
            );
        end
    endgenerate
    wire unused_w;
    assign unused_w = ^{read_words_w[0][31:29],read_words_w[9][31:26]};
endmodule
