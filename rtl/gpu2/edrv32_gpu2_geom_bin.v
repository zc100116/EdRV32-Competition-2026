// File: edrv32_gpu2_geom_bin.v
// Spec: gpu-v2-spec 2.3/2.5; G2-05 eight word banks, 480 used rows.
// Description: Ordered state/primitive/clear insertion; allocate successor before flushing.
// Clock domain: clk_gpu. FRAME_END completes only after every tail's B response.
module edrv32_gpu2_geom_bin (
    input wire clk_i,
    input wire rst_n_i,

    input wire begin_valid_i,
    output wire begin_ready_o,
    input wire [31:0] begin_base_i,
    input wire [7:0] begin_tiles_i,
    input wire append_valid_i,
    output wire append_ready_o,
    input wire [7:0] append_tile_i,
    input wire [95:0] append_item_i,
    input wire [31:0] append_pixel_i,
    input wire seal_valid_i,
    output wire seal_ready_o,
    output reg done_o,

    output wire gwr_awvalid_o,
    input wire gwr_awready_i,
    output wire [31:0] gwr_awaddr_o,
    output wire [3:0] gwr_awlen_o,
    output wire gwr_wvalid_o,
    input wire gwr_wready_i,
    output wire [255:0] gwr_wdata_o,
    output wire [31:0] gwr_wstrb_o,
    output wire gwr_wlast_o,
    input wire gwr_bvalid_i,
    output wire gwr_bready_o,
    input wire [1:0] gwr_bresp_i,

    input wire gpu_stop_i,
    output wire quiet_o,
    output wire idle_o
);
    localparam S_IDLE = 4'd0;
    localparam S_INIT = 4'd1;
    localparam S_LOOKUP = 4'd2;
    localparam S_CHECK = 4'd3;
    localparam S_INSERT = 4'd4;
    localparam S_READ0 = 4'd5;
    localparam S_CAPTURE0 = 4'd6;
    localparam S_READ1 = 4'd7;
    localparam S_CAPTURE1 = 4'd8;
    localparam S_AW = 4'd9;
    localparam S_W0 = 4'd10;
    localparam S_W1 = 4'd11;
    localparam S_B = 4'd12;
    localparam S_ADVANCE = 4'd13;
    reg [3:0] state_r;
    reg [7:0] tile_r;
    reg [7:0] tiles_r;
    reg [31:0] base_r;
    reg [31:0] next_address_r;
    reg [31:0] current_address_r;
    reg [31:0] successor_r;
    reg [2:0] count_r;
    reg [31:0] pixel_r;
    reg pixel_valid_r;
    reg [95:0] item_r;
    reg [31:0] request_pixel_r;
    reg need_state_r;
    reg sealing_r;
    reg [255:0] beat0_r;
    reg [255:0] beat1_r;
    wire start_w;
    wire append_w;
    wire seal_w;
    wire metadata_write_w;
    wire [7:0] metadata_addr_w;
    wire [31:0] metadata_address_w;
    wire [31:0] metadata_pixel_w;
    wire [15:0] metadata_control_w;
    wire [31:0] stored_address_w;
    wire [31:0] stored_pixel_w;
    wire [15:0] stored_control_w;
    assign begin_ready_o = state_r == S_IDLE && !gpu_stop_i;
    assign append_ready_o = state_r == S_IDLE && !gpu_stop_i;
    assign seal_ready_o = state_r == S_IDLE && !gpu_stop_i;
    assign idle_o = state_r == S_IDLE;
    assign quiet_o = state_r != S_W0 && state_r != S_W1 && state_r != S_B;
    assign start_w = begin_valid_i && begin_ready_o;
    assign append_w = append_valid_i && append_ready_o;
    assign seal_w = seal_valid_i && seal_ready_o;
    assign metadata_write_w = state_r == S_INIT || state_r == S_INSERT;
    assign metadata_addr_w = tile_r;
    assign metadata_address_w = state_r == S_INIT ? base_r + {18'b0, tile_r, 6'b0}
        : current_address_r;
    assign metadata_pixel_w = state_r == S_INIT ? 32'b0
        : need_state_r ? request_pixel_r : pixel_r;
    assign metadata_control_w = state_r == S_INIT ? 16'b0
        : {12'b0, pixel_valid_r || need_state_r, count_r + 3'd1};
    genvar field;
    generate
        for (field = 0; field < 2; field = field + 1) begin : g_metadata
            edrv32_ram_gpu2_geom_word16_256 u_address (
                .clk_i(clk_i),
                .wr_en_i(metadata_write_w),
                .wr_addr_i(metadata_addr_w),
                .wr_data_i(metadata_address_w[field*16 +: 16]),
                .rd_addr_i(metadata_addr_w),
                .rd_data_o(stored_address_w[field*16 +: 16])
            );
            edrv32_ram_gpu2_geom_word16_256 u_pixel (
                .clk_i(clk_i),
                .wr_en_i(metadata_write_w),
                .wr_addr_i(metadata_addr_w),
                .wr_data_i(metadata_pixel_w[field*16 +: 16]),
                .rd_addr_i(metadata_addr_w),
                .rd_data_o(stored_pixel_w[field*16 +: 16])
            );
        end
    endgenerate
    edrv32_ram_gpu2_geom_word16_256 u_control (
        .clk_i(clk_i),
        .wr_en_i(metadata_write_w),
        .wr_addr_i(metadata_addr_w),
        .wr_data_i(metadata_control_w),
        .rd_addr_i(metadata_addr_w),
        .rd_data_o(stored_control_w)
    );
    wire [95:0] insert_item_w;
    assign insert_item_w = need_state_r ? {64'b0, 2'b00, 3'd3, request_pixel_r[31:5]}
        : item_r;
    // Item index selects three distinct banks. Item 2 crosses from row0 to row1.
    wire [287:0] bank_read_w;
    wire read_half_w;
    wire read_enable_w;
    assign read_half_w = state_r == S_READ1;
    assign read_enable_w = state_r == S_READ0 || state_r == S_READ1;
    genvar bank;
    generate
        for (bank = 0; bank < 8; bank = bank + 1) begin : g_tail
            localparam [3:0] BANK = bank;
            reg write_w;
            reg half_w;
            reg [31:0] data_w;
            always @(*) begin
                write_w = 1'b0;
                half_w = 1'b0;
                data_w = 32'b0;
                case (count_r)
                    3'd0: begin
                        if (BANK == 4'd0) begin
                            write_w = 1'b1;
                            data_w = insert_item_w[31:0];
                        end
                        if (BANK == 4'd1) begin
                            write_w = 1'b1;
                            data_w = insert_item_w[63:32];
                        end
                        if (BANK == 4'd2) begin
                            write_w = 1'b1;
                            data_w = insert_item_w[95:64];
                        end
                    end
                    3'd1: begin
                        if (BANK == 4'd3) begin
                            write_w = 1'b1;
                            data_w = insert_item_w[31:0];
                        end
                        if (BANK == 4'd4) begin
                            write_w = 1'b1;
                            data_w = insert_item_w[63:32];
                        end
                        if (BANK == 4'd5) begin
                            write_w = 1'b1;
                            data_w = insert_item_w[95:64];
                        end
                    end
                    3'd2: begin
                        if (BANK == 4'd6) begin
                            write_w = 1'b1;
                            data_w = insert_item_w[31:0];
                        end
                        if (BANK == 4'd7) begin
                            write_w = 1'b1;
                            data_w = insert_item_w[63:32];
                        end
                        if (BANK == 4'd0) begin
                            write_w = 1'b1;
                            half_w = 1'b1;
                            data_w = insert_item_w[95:64];
                        end
                    end
                    3'd3: begin
                        half_w = 1'b1;
                        if (BANK == 4'd1) begin
                            write_w = 1'b1;
                            data_w = insert_item_w[31:0];
                        end
                        if (BANK == 4'd2) begin
                            write_w = 1'b1;
                            data_w = insert_item_w[63:32];
                        end
                        if (BANK == 4'd3) begin
                            write_w = 1'b1;
                            data_w = insert_item_w[95:64];
                        end
                    end
                    3'd4: begin
                        half_w = 1'b1;
                        if (BANK == 4'd4) begin
                            write_w = 1'b1;
                            data_w = insert_item_w[31:0];
                        end
                        if (BANK == 4'd5) begin
                            write_w = 1'b1;
                            data_w = insert_item_w[63:32];
                        end
                        if (BANK == 4'd6) begin
                            write_w = 1'b1;
                            data_w = insert_item_w[95:64];
                        end
                    end
                    default: begin
                        write_w = 1'b0;
                    end
                endcase
            end
            edrv32_ram_gpu2_sdp36 u_bank (
                .clk_i(clk_i),
                .wr_en_i(state_r == S_INSERT && write_w),
                .wr_addr_i({1'b0, tile_r, half_w}),
                .wr_data_i({4'b0, data_w}),
                .rd_en_i(read_enable_w),
                .rd_addr_i({1'b0, tile_r, read_half_w}),
                .rd_data_o(bank_read_w[bank*36 +: 36])
            );
        end
    endgenerate
    wire [4:0] used_words_w;
    assign used_words_w = {2'b0, count_r} + {1'b0, count_r, 1'b0};
    integer capture;
    always @(posedge clk_i) begin
        for (capture = 0; capture < 8; capture = capture + 1) begin
            if (state_r == S_CAPTURE0) begin
                beat0_r[capture*32 +: 32] <= {27'b0, used_words_w} > capture
                    ? bank_read_w[capture*36 +: 32] : 32'b0;
            end
            if (state_r == S_CAPTURE1) begin
                if (capture == 7) begin
                    beat1_r[capture*32 +: 32] <= {3'b0, count_r, successor_r[31:6]};
                end else begin
                    beat1_r[capture*32 +: 32] <= {27'b0, used_words_w} > capture + 8
                        ? bank_read_w[capture*36 +: 32] : 32'b0;
                end
            end
        end
    end
    assign gwr_awvalid_o = state_r == S_AW && !gpu_stop_i;
    assign gwr_awaddr_o = current_address_r;
    assign gwr_awlen_o = 4'd1;
    assign gwr_wvalid_o = state_r == S_W0 || state_r == S_W1;
    assign gwr_wdata_o = state_r == S_W0 ? beat0_r : beat1_r;
    assign gwr_wstrb_o = 32'hffffffff;
    assign gwr_wlast_o = state_r == S_W1;
    assign gwr_bready_o = state_r == S_B;
    // BRESP is reported centrally by P; G only drains the accepted transaction.
    wire unused_bresp_w;
    assign unused_bresp_w = ^{gwr_bresp_i, stored_control_w[15:4]};
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            state_r <= S_IDLE;
            tile_r <= 8'b0;
            count_r <= 3'b0;
            sealing_r <= 1'b0;
            need_state_r <= 1'b0;
            pixel_valid_r <= 1'b0;
            done_o <= 1'b0;
        end else begin
            done_o <= 1'b0;
            if (gpu_stop_i && quiet_o) begin
                state_r <= S_IDLE;
            end else begin
            case (state_r)
                S_IDLE: begin
                    if (start_w) begin
                        tile_r <= 8'b0;
                        state_r <= S_INIT;
                    end else if (append_w || seal_w) begin
                        tile_r <= seal_w ? 8'b0 : append_tile_i;
                        sealing_r <= seal_w;
                        state_r <= S_LOOKUP;
                    end
                end
                S_INIT: begin
                    if (tile_r == tiles_r - 8'd1) begin
                        state_r <= S_IDLE;
                        done_o <= 1'b1;
                    end else tile_r <= tile_r + 8'd1;
                end
                S_LOOKUP: begin
                    count_r <= stored_control_w[2:0];
                    pixel_valid_r <= stored_control_w[3];
                    need_state_r <= !sealing_r && item_r[29:27] < 3'd3
                        && (!stored_control_w[3] || stored_pixel_w != request_pixel_r);
                    state_r <= S_CHECK;
                end
                S_CHECK: begin
                    if (sealing_r || count_r == 3'd5) state_r <= S_READ0;
                    else state_r <= S_INSERT;
                end
                S_INSERT: begin
                    count_r <= count_r + 3'd1;
                    if (need_state_r) begin
                        need_state_r <= 1'b0;
                        pixel_valid_r <= 1'b1;
                        state_r <= S_CHECK;
                    end else begin
                        state_r <= S_IDLE;
                        done_o <= 1'b1;
                    end
                end
                S_READ0: state_r <= S_CAPTURE0;
                S_CAPTURE0: state_r <= S_READ1;
                S_READ1: state_r <= S_CAPTURE1;
                S_CAPTURE1: state_r <= S_AW;
                S_AW: begin
                    if (gwr_awvalid_o && gwr_awready_i) state_r <= S_W0;
                end
                S_W0: begin
                    if (gwr_wready_i) state_r <= S_W1;
                end
                S_W1: begin
                    if (gwr_wready_i) state_r <= S_B;
                end
                S_B: begin
                    if (gwr_bvalid_i) state_r <= S_ADVANCE;
                end
                S_ADVANCE: begin
                    if (sealing_r) begin
                        if (tile_r == tiles_r - 8'd1) begin
                            done_o <= 1'b1;
                            state_r <= S_IDLE;
                        end else begin
                            tile_r <= tile_r + 8'd1;
                            state_r <= S_LOOKUP;
                        end
                    end else begin
                        count_r <= 3'd0;
                        state_r <= S_INSERT;
                    end
                end
                default: begin
                    state_r <= S_IDLE;
                end
            endcase
            end
        end
    end
    always @(posedge clk_i) begin
        if (start_w) begin
            base_r <= begin_base_i;
            tiles_r <= begin_tiles_i;
            next_address_r <= begin_base_i + {18'b0, begin_tiles_i, 6'b0};
        end else if (state_r == S_CHECK && !sealing_r && count_r == 3'd5) begin
            next_address_r <= next_address_r + 32'd64;
        end
        if (append_w) begin
            item_r <= append_item_i;
            request_pixel_r <= append_pixel_i;
        end
        if (state_r == S_LOOKUP) begin
            current_address_r <= stored_address_w;
            pixel_r <= stored_pixel_w;
        end else if (state_r == S_ADVANCE && !sealing_r) begin
            current_address_r <= successor_r;
        end
        if (state_r == S_CHECK) successor_r <= sealing_r ? 32'b0 : next_address_r;
        if (state_r == S_INSERT && need_state_r) pixel_r <= request_pixel_r;
    end
endmodule
