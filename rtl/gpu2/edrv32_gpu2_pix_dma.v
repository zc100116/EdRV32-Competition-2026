// File: edrv32_gpu2_pix_dma.v
// Spec: gpu-v2-spec 2.2/2.10/5/6; unit-interfaces 4.5 P internal memory port.
// Description: Native target row load/store, partial edge strobes and 4 KiB burst splitting.
//              One cached row bridges one pair/cycle tile RAM and stalled AXI256 beats.
// Clock domain: clk_gpu. Descriptor and coordinates remain stable until quiet.
module edrv32_gpu2_pix_dma #(
    parameter COLOR_BITS = 16,
    parameter DEPTH_BITS = 16
) (
    input wire clk_i,
    input wire rst_n_i,
    input wire soft_reset_i,
    input wire stop_i,
    input wire start_i,
    input wire store_i,
    input wire [31:0] color_base_i,
    input wire [31:0] depth_base_i,
    input wire [31:0] stencil_base_i,
    input wire [15:0] color_pitch_i,
    input wire [15:0] depth_pitch_i,
    input wire [15:0] stencil_pitch_i,
    input wire [11:0] width_i,
    input wire [11:0] height_i,
    input wire [4:0] tile_x_i,
    input wire [4:0] tile_y_i,
    input wire rgba8_i,
    input wire depth24_i,
    input wire [2:0] load_fields_i,
    input wire [2:0] store_fields_i,
    output wire quiet_o,
    output reg done_o,

    // Tile-buffer maintenance owner; its read latency is one edge plus this row capture.
    output wire tile_wr_en_o,
    output wire [10:0] tile_wr_addr_o,
    output wire [2*COLOR_BITS-1:0] tile_wr_color_o,
    output wire [2*DEPTH_BITS-1:0] tile_wr_depth_o,
    output wire [15:0] tile_wr_stencil_o,
    output wire tile_rd_en_o,
    output wire [10:0] tile_rd_addr_o,
    input wire [2*COLOR_BITS-1:0] tile_rd_color_i,
    input wire [2*DEPTH_BITS-1:0] tile_rd_depth_i,
    input wire [15:0] tile_rd_stencil_i,

    // Aligned bursts, no IDs; central arbiter detects and reports non-OKAY responses.
    output wire prd_arvalid_o,
    input wire prd_arready_i,
    output wire [31:0] prd_araddr_o,
    output wire [3:0] prd_arlen_o,
    input wire prd_rvalid_i,
    output wire prd_rready_o,
    input wire [255:0] prd_rdata_i,
    input wire prd_rlast_i,
    output wire pwr_awvalid_o,
    input wire pwr_awready_i,
    output wire [31:0] pwr_awaddr_o,
    output wire [3:0] pwr_awlen_o,
    output wire pwr_wvalid_o,
    input wire pwr_wready_i,
    output wire [255:0] pwr_wdata_o,
    output wire [31:0] pwr_wstrb_o,
    output wire pwr_wlast_o,
    input wire pwr_bvalid_i,
    output wire pwr_bready_o
);
    localparam S_IDLE = 4'd0;
    localparam S_ORIGIN = 4'd1;
    localparam S_ROW = 4'd2;
    localparam S_PLANE = 4'd3;
    localparam S_AR = 4'd4;
    localparam S_R = 4'd5;
    localparam S_UNPACK = 4'd6;
    localparam S_FLUSH = 4'd7;
    localparam S_READ = 4'd8;
    localparam S_READ_TAIL = 4'd9;
    localparam S_AW = 4'd10;
    localparam S_PACK = 4'd11;
    localparam S_W = 4'd12;
    localparam S_B = 4'd13;
    reg [3:0] state_r;
    reg store_r;
    reg [1:0] plane_r;
    reg [5:0] row_r;
    reg [4:0] pair_r;
    reg [4:0] chunk_r;
    reg [3:0] remaining_r;
    reg [3:0] segment_r;
    reg last_read_r;
    reg tile_capture_r;
    reg [4:0] tile_capture_pair_r;
    reg [31:0] address_r;
    reg [255:0] read_data_r;
    reg [255:0] write_data_r;
    reg [31:0] write_strobe_r;
    wire address_start_w;
    wire row_step_w;
    reg row_step_r;
    wire [2:0] origin_done_w;
    wire [31:0] origin_w [0:2];
    wire [31:0] base_w [0:2];
    wire [15:0] pitch_w [0:2];
    wire [12:0] x_offset_w [0:2];
    wire [11:0] x_origin_w;
    wire [11:0] y_origin_w;
    wire [11:0] width_left_w;
    wire [11:0] height_left_w;
    wire [6:0] row_pixels_w;
    wire [6:0] row_count_w;
    wire [5:0] pair_count_w;
    wire empty_w;
    wire row_last_w;
    wire pair_last_w;
    wire plane_enabled_w;
    wire [2:0] fields_w;
    wire word64_w;
    wire stencil_plane_w;
    wire [4:0] pairs_per_beat_w;
    wire [3:0] row_beats_w;
    wire [7:0] boundary_beats_w;
    wire [3:0] burst_beats_w;
    wire [3:0] burst_len_w;
    wire [8:0] burst_bytes_w;
    wire [4:0] cache_wr_addr_w;
    wire [2:0] cache_wr_fields_w;
    wire [2*COLOR_BITS-1:0] loaded_color_w;
    wire [2*DEPTH_BITS-1:0] loaded_depth_w;
    wire [15:0] loaded_stencil_w;
    wire [2*COLOR_BITS-1:0] row_color_w;
    wire [2*DEPTH_BITS-1:0] row_depth_w;
    wire [15:0] row_stencil_w;
    wire [31:0] color16_w;
    wire [63:0] color32_w;
    wire [31:0] depth16_w;
    wire [63:0] depth24_w;
    wire [1:0] pixel_valid_w;
    wire [3:0] short_strobe_w;
    wire [7:0] long_strobe_w;
    wire [3:0] packed_strobe_w;
    wire load_unpack_w;
    wire store_capture_w;
    wire finish_row_w;
    genvar p;

    assign x_origin_w = {1'b0, tile_x_i, 6'b0};
    assign y_origin_w = {1'b0, tile_y_i, 6'b0};
    assign width_left_w = width_i - x_origin_w;
    assign height_left_w = height_i - y_origin_w;
    assign empty_w = x_origin_w >= width_i || y_origin_w >= height_i;
    assign row_pixels_w = width_left_w >= 12'd64 ? 7'd64 : width_left_w[6:0];
    assign row_count_w = height_left_w >= 12'd64 ? 7'd64 : height_left_w[6:0];
    assign pair_count_w = row_pixels_w[6:1] + {5'b0, row_pixels_w[0]};
    assign row_last_w = {1'b0, row_r} + 7'd1 == row_count_w;
    assign pair_last_w = {1'b0, pair_r} + 6'd1 == pair_count_w;
    assign quiet_o = state_r == S_IDLE;
    assign address_start_w = start_i && quiet_o;
    assign finish_row_w = state_r == S_FLUSH && pair_last_w ||
        state_r == S_PLANE && plane_r == 2'd3 && store_r;
    assign row_step_w = finish_row_w && !row_last_w && !stop_i;
    assign base_w[0] = color_base_i;
    assign base_w[1] = depth_base_i;
    assign base_w[2] = stencil_base_i;
    assign pitch_w[0] = color_pitch_i;
    assign pitch_w[1] = depth_pitch_i;
    assign pitch_w[2] = stencil_pitch_i;
    assign x_offset_w[0] = rgba8_i ? {tile_x_i, 8'b0} : {1'b0, tile_x_i, 7'b0};
    assign x_offset_w[1] = depth24_i ? {tile_x_i, 8'b0} : {1'b0, tile_x_i, 7'b0};
    assign x_offset_w[2] = {2'b0, tile_x_i, 6'b0};
    assign fields_w = store_r ? store_fields_i : load_fields_i;
    assign plane_enabled_w = plane_r == 2'd0 ? fields_w[0] :
        plane_r == 2'd1 ? (depth24_i ? |fields_w[2:1] : fields_w[1]) :
        plane_r == 2'd2 && !depth24_i && fields_w[2];
    assign stencil_plane_w = plane_r == 2'd2;
    assign word64_w = plane_r == 2'd0 ? rgba8_i : depth24_i;
    assign pairs_per_beat_w = stencil_plane_w ? 5'd16 : word64_w ? 5'd4 : 5'd8;
    assign row_beats_w = stencil_plane_w ?
        ({2'b0, row_pixels_w[6:5]} + {3'b0, |row_pixels_w[4:0]}) : word64_w ?
        (row_pixels_w[6:3] + {3'b0, |row_pixels_w[2:0]}) :
        ({1'b0, row_pixels_w[6:4]} + {3'b0, |row_pixels_w[3:0]});
    assign boundary_beats_w = {1'b0, ~address_r[11:5]} + 8'd1;
    assign burst_beats_w = {4'b0, remaining_r} <= boundary_beats_w ?
        remaining_r : boundary_beats_w[3:0];
    assign burst_len_w = burst_beats_w - 4'd1;
    assign burst_bytes_w = {burst_beats_w, 5'b0};
    assign prd_arvalid_o = state_r == S_AR;
    assign prd_araddr_o = address_r;
    assign prd_arlen_o = burst_len_w;
    assign prd_rready_o = state_r == S_R;
    assign pwr_awvalid_o = state_r == S_AW;
    assign pwr_awaddr_o = address_r;
    assign pwr_awlen_o = burst_len_w;
    assign pwr_wvalid_o = state_r == S_W;
    assign pwr_wdata_o = write_data_r;
    assign pwr_wstrb_o = write_strobe_r;
    assign pwr_wlast_o = segment_r == 4'd1;
    assign pwr_bready_o = state_r == S_B;
    assign tile_wr_en_o = state_r == S_FLUSH && !stop_i;
    assign tile_wr_addr_o = {row_r, pair_r};
    assign tile_wr_color_o = load_fields_i[0] ? row_color_w : {2*COLOR_BITS{1'b0}};
    assign tile_wr_depth_o = load_fields_i[1] ? row_depth_w : {2*DEPTH_BITS{1'b0}};
    assign tile_wr_stencil_o = load_fields_i[2] ? row_stencil_w : 16'b0;
    assign tile_rd_en_o = state_r == S_READ && !stop_i;
    assign tile_rd_addr_o = {row_r, pair_r};
    assign load_unpack_w = state_r == S_UNPACK && !stop_i;
    assign store_capture_w = tile_capture_r && !stop_i;
    assign cache_wr_addr_w = store_capture_w ? tile_capture_pair_r : pair_r;
    assign cache_wr_fields_w = store_capture_w ? 3'b111 : !load_unpack_w ? 3'b0 :
        plane_r == 2'd0 ? 3'b001 : plane_r == 2'd2 ? 3'b100 :
        {depth24_i && load_fields_i[2], load_fields_i[1], 1'b0};
    assign loaded_stencil_w = depth24_i ? {read_data_r[63:56], read_data_r[31:24]} :
        read_data_r[15:0];
    assign pixel_valid_w[0] = {1'b0, pair_r, 1'b0} < row_pixels_w;
    assign pixel_valid_w[1] = {1'b0, pair_r, 1'b1} < row_pixels_w;
    assign short_strobe_w = {{2{pixel_valid_w[1]}}, {2{pixel_valid_w[0]}}};
    assign packed_strobe_w = {store_fields_i[2], {3{store_fields_i[1]}}};
    assign long_strobe_w = plane_r == 2'd1 ?
        {{4{pixel_valid_w[1]}} & packed_strobe_w,
        {4{pixel_valid_w[0]}} & packed_strobe_w} :
        {{4{pixel_valid_w[1]}}, {4{pixel_valid_w[0]}}};
    // Row completion is decoded before the existing ROW setup edge. The origin
    // update lands at that edge, before PLANE captures it; no transfer cycle is added.
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) row_step_r <= 1'b0;
        else if (soft_reset_i || stop_i) row_step_r <= 1'b0;
        else row_step_r <= row_step_w;
    end
    generate
        for (p = 0; p < 3; p = p + 1) begin : g_origin
            edrv32_gpu2_pix_address u_address (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .soft_reset_i(soft_reset_i),
                .stop_i(stop_i),
                .start_i(address_start_w),
                .step_i(row_step_r),
                .base_i(base_w[p]),
                .x_offset_i(x_offset_w[p]),
                .pitch_i(pitch_w[p]),
                .tile_y_i(tile_y_i),
                .address_o(origin_w[p]),
                .done_o(origin_done_w[p])
            );
        end
        if (COLOR_BITS == 32) begin : g_color32
            assign loaded_color_w = rgba8_i ? read_data_r[63:0] :
                {16'b0, read_data_r[31:16], 16'b0, read_data_r[15:0]};
            assign color16_w = {row_color_w[47:32], row_color_w[15:0]};
            assign color32_w = row_color_w;
        end else begin : g_color16
            assign loaded_color_w = read_data_r[31:0];
            assign color16_w = row_color_w;
            assign color32_w = {32'b0, row_color_w};
        end
        if (DEPTH_BITS == 24) begin : g_depth24
            assign loaded_depth_w = depth24_i ? {read_data_r[55:32], read_data_r[23:0]} :
                {8'b0, read_data_r[31:16], 8'b0, read_data_r[15:0]};
            assign depth16_w = {row_depth_w[39:24], row_depth_w[15:0]};
            assign depth24_w = {row_stencil_w[15:8], row_depth_w[47:24],
                row_stencil_w[7:0], row_depth_w[23:0]};
        end else begin : g_depth16
            assign loaded_depth_w = read_data_r[31:0];
            assign depth16_w = row_depth_w;
            assign depth24_w = {row_stencil_w[15:8], 8'b0, row_depth_w[31:16],
                row_stencil_w[7:0], 8'b0, row_depth_w[15:0]};
        end
    endgenerate
    edrv32_gpu2_pix_row #(
        .COLOR_BITS(COLOR_BITS),
        .DEPTH_BITS(DEPTH_BITS)
    ) u_row (
        .clk_i(clk_i),
        .wr_addr_i(cache_wr_addr_w),
        .wr_fields_i(cache_wr_fields_w),
        .wr_color_i(store_capture_w ? tile_rd_color_i : loaded_color_w),
        .wr_depth_i(store_capture_w ? tile_rd_depth_i : loaded_depth_w),
        .wr_stencil_i(store_capture_w ? tile_rd_stencil_i : loaded_stencil_w),
        .rd_addr_i(pair_r),
        .rd_color_o(row_color_w),
        .rd_depth_o(row_depth_w),
        .rd_stencil_o(row_stencil_w)
    );

    // Single beat holding registers absorb all bus backpressure; data are never reset.
    always @(posedge clk_i) begin
        tile_capture_pair_r <= pair_r;
        if (state_r == S_PLANE && plane_r != 2'd3) address_r <= origin_w[plane_r];
        else if ((state_r == S_AR && prd_arready_i) ||
                (state_r == S_AW && pwr_awready_i))
            address_r <= address_r + {23'b0, burst_bytes_w};
        if (state_r == S_R && prd_rvalid_i) begin
            read_data_r <= prd_rdata_i;
            last_read_r <= prd_rlast_i;
        end else if (state_r == S_UNPACK) begin
            if (stencil_plane_w) read_data_r <= {16'b0, read_data_r[255:16]};
            else if (word64_w) read_data_r <= {64'b0, read_data_r[255:64]};
            else read_data_r <= {32'b0, read_data_r[255:32]};
        end
        if (state_r == S_PACK) begin
            if (stencil_plane_w) begin
                write_data_r <= {row_stencil_w, write_data_r[255:16]};
                write_strobe_r <= {pixel_valid_w, write_strobe_r[31:2]};
            end else if (word64_w) begin
                write_data_r <= {plane_r == 2'd0 ? color32_w : depth24_w,
                    write_data_r[255:64]};
                write_strobe_r <= {long_strobe_w, write_strobe_r[31:8]};
            end else begin
                write_data_r <= {plane_r == 2'd0 ? color16_w : depth16_w,
                    write_data_r[255:32]};
                write_strobe_r <= {short_strobe_w, write_strobe_r[31:4]};
            end
        end
    end

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            state_r <= S_IDLE;
            store_r <= 1'b0;
            plane_r <= 2'b0;
            row_r <= 6'b0;
            pair_r <= 5'b0;
            chunk_r <= 5'b0;
            remaining_r <= 4'b0;
            segment_r <= 4'b0;
            tile_capture_r <= 1'b0;
            done_o <= 1'b0;
        end else if (soft_reset_i) begin
            state_r <= S_IDLE;
            store_r <= 1'b0;
            plane_r <= 2'b0;
            row_r <= 6'b0;
            pair_r <= 5'b0;
            chunk_r <= 5'b0;
            remaining_r <= 4'b0;
            segment_r <= 4'b0;
            tile_capture_r <= 1'b0;
            done_o <= 1'b0;
        end else begin
            done_o <= 1'b0;
            tile_capture_r <= tile_rd_en_o;
            if (stop_i && state_r != S_AR && state_r != S_R &&
                state_r != S_AW && state_r != S_PACK && state_r != S_W &&
                state_r != S_B) begin
                // Only accepted/held bus transactions survive stop; RAM payload is discarded.
                state_r <= state_r == S_UNPACK && !last_read_r ? S_R : S_IDLE;
            end else begin
                case (state_r)
                    S_IDLE: if (start_i && !stop_i) begin
                        store_r <= store_i;
                        row_r <= 6'b0;
                        if (empty_w) done_o <= 1'b1;
                        else state_r <= S_ORIGIN;
                    end
                    S_ORIGIN: if (&origin_done_w) state_r <= S_ROW;
                    S_ROW: begin
                        plane_r <= 2'b0;
                        pair_r <= 5'b0;
                        state_r <= store_r ? S_READ : S_PLANE;
                    end
                    S_PLANE: begin
                        pair_r <= 5'b0;
                        remaining_r <= row_beats_w;
                        chunk_r <= 5'b0;
                        if (plane_r == 2'd3) begin
                            if (!store_r) state_r <= S_FLUSH;
                            else if (row_last_w) begin
                                state_r <= S_IDLE;
                                done_o <= 1'b1;
                            end else begin
                                row_r <= row_r + 6'd1;
                                state_r <= S_ROW;
                            end
                        end else if (plane_enabled_w) state_r <= store_r ? S_AW : S_AR;
                        else plane_r <= plane_r + 2'd1;
                    end
                    S_AR: if (prd_arready_i) state_r <= S_R;
                    S_R: if (prd_rvalid_i) begin
                        remaining_r <= remaining_r - 4'd1;
                        chunk_r <= pairs_per_beat_w - 5'd1;
                        if (stop_i) begin
                            if (prd_rlast_i) state_r <= S_IDLE;
                        end else state_r <= S_UNPACK;
                    end
                    S_UNPACK: begin
                        pair_r <= pair_r + 5'd1;
                        chunk_r <= chunk_r - 5'd1;
                        if (chunk_r == 5'b0) begin
                            if (!last_read_r) state_r <= S_R;
                            else if (remaining_r != 4'b0) state_r <= S_AR;
                            else begin
                                plane_r <= plane_r + 2'd1;
                                state_r <= S_PLANE;
                            end
                        end
                    end
                    S_FLUSH: begin
                        pair_r <= pair_r + 5'd1;
                        if (pair_last_w) begin
                            if (row_last_w) begin
                                state_r <= S_IDLE;
                                done_o <= 1'b1;
                            end else begin
                                row_r <= row_r + 6'd1;
                                state_r <= S_ROW;
                            end
                        end
                    end
                    S_READ: begin
                        pair_r <= pair_r + 5'd1;
                        if (pair_last_w) state_r <= S_READ_TAIL;
                    end
                    S_READ_TAIL: state_r <= S_PLANE;
                    S_AW: if (pwr_awready_i) begin
                        segment_r <= burst_beats_w;
                        state_r <= S_PACK;
                    end
                    S_PACK: begin
                        pair_r <= pair_r + 5'd1;
                        chunk_r <= chunk_r + 5'd1;
                        if (chunk_r + 5'd1 == pairs_per_beat_w) begin
                            chunk_r <= 5'b0;
                            state_r <= S_W;
                        end
                    end
                    S_W: if (pwr_wready_i) begin
                        remaining_r <= remaining_r - 4'd1;
                        segment_r <= segment_r - 4'd1;
                        state_r <= segment_r == 4'd1 ? S_B : S_PACK;
                    end
                    S_B: if (pwr_bvalid_i) begin
                        if (stop_i) state_r <= S_IDLE;
                        else if (remaining_r != 4'b0) state_r <= S_AW;
                        else begin
                            plane_r <= plane_r + 2'd1;
                            state_r <= S_PLANE;
                        end
                    end
                    default: begin end
                endcase
            end
        end
    end
endmodule
