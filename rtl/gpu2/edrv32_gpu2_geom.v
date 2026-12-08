// File: edrv32_gpu2_geom.v
// Spec: gpu-v2-spec 2.2/2.3/5/6; unit-interfaces 4.1/4.4/4.5/4.6/4.7.
// Description: Ordered geometry commands, immutable draw loads, one building frame's bin tails.
// Clock domain: clk_gpu. Completion/slot publication follows all geometry B responses.
module edrv32_gpu2_geom (
    input wire clk_i,
    input wire rst_n_i,

    input wire gcmd_valid_i,
    output reg gcmd_ready_o,
    input wire [255:0] gcmd_data_i,
    output reg geom_slot_ready_valid_o,
    output reg geom_slot_ready_slot_o,
    output reg geom_idle_o,

    output wire grd_arvalid_o,
    input wire grd_arready_i,
    output wire [31:0] grd_araddr_o,
    output wire [3:0] grd_arlen_o,
    input wire grd_rvalid_i,
    output wire grd_rready_o,
    input wire [255:0] grd_rdata_i,
    input wire [1:0] grd_rresp_i,
    input wire grd_rlast_i,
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
    output reg geom_quiet_o,
    output reg [19:0] perf_geom_o
);
    localparam S_IDLE = 4'd0;
    localparam S_DECODE = 4'd1;
    localparam S_AR = 4'd2;
    localparam S_R = 4'd3;
    localparam S_CFG_WAIT = 4'd4;
    localparam S_FRAME_COUNT = 4'd5;
    localparam S_FRAME_BEGIN = 4'd6;
    localparam S_FRAME_WAIT = 4'd7;
    localparam S_CLEAR_BBOX = 4'd8;
    localparam S_CLEAR_ROW = 4'd10;
    localparam S_CLEAR_APPEND = 4'd11;
    localparam S_CLEAR_WAIT = 4'd12;
    localparam S_DRAW = 4'd13;
    localparam S_END = 4'd14;
    localparam S_END_WAIT = 4'd15;
    reg [3:0] state_r;
    reg [255:0] command_r;
    reg [31:0] address_r;
    reg [10:0] remaining_r;
    reg [9:0] load_index_r;
    reg [1:0] beat_r;
    reg slot_r;
    reg [11:0] width_r;
    reg [11:0] height_r;
    reg [31:0] vertex_base_r;
    reg [31:0] bin_base_r;
    reg [4:0] columns_r;
    reg [5:0] rows_r;
    reg [7:0] tiles_r;
    reg [5:0] count_rows_r;
    reg [31:0] clear_ctrl_r;
    reg [31:0] clear_origin_r;
    reg [31:0] clear_size_r;
    reg [4:0] clear_x0_r;
    reg [4:0] clear_y0_r;
    reg [4:0] clear_x1_r;
    reg [4:0] clear_y1_r;
    reg [4:0] clear_x_r;
    reg [4:0] clear_y_r;
    reg [4:0] row_count_r;
    reg [7:0] row_base_r;
    reg read_pending_r;
    reg write_pending_r;
    wire [7:0] opcode_w;
    wire [12:0] rounded_width_w;
    wire [12:0] rounded_height_w;
    wire command_accept_w;
    wire payload_write_w;
    wire draw_cfg_done_w;
    wire draw_ready_w;
    wire draw_done_w;
    wire draw_idle_w;
    wire draw_quiet_w;
    wire [19:0] draw_perf_w;
    wire draw_bin_valid_w;
    wire [7:0] draw_bin_tile_w;
    wire [95:0] draw_bin_item_w;
    wire [31:0] draw_bin_pixel_w;
    wire draw_arvalid_w;
    wire [31:0] draw_araddr_w;
    wire [3:0] draw_arlen_w;
    wire draw_rready_w;
    wire draw_awvalid_w;
    wire [31:0] draw_awaddr_w;
    wire [3:0] draw_awlen_w;
    wire draw_wvalid_w;
    wire [255:0] draw_wdata_w;
    wire [31:0] draw_wstrb_w;
    wire draw_wlast_w;
    wire draw_bready_w;
    wire draw_write_active_w;
    // Four local owner roots feed at most five sixteen-bit data selector leaves.
    (* keep = "true", syn_preserve = 1 *) reg [7:0] write_owner_r;
    (* keep = "true", syn_preserve = 1 *) reg [18:0] write_draw_leaf_r;
    reg write_bin_leaf_r;
    wire [7:0] write_owner_next_w;
    wire write_draw_w;
    wire write_bin_w;
    wire bin_begin_ready_w;
    wire bin_append_ready_w;
    wire bin_seal_ready_w;
    wire bin_done_w;
    wire bin_quiet_w;
    wire bin_idle_w;
    wire bin_awvalid_w;
    wire [31:0] bin_awaddr_w;
    wire [3:0] bin_awlen_w;
    wire bin_wvalid_w;
    wire [255:0] bin_wdata_w;
    wire [31:0] bin_wstrb_w;
    wire bin_wlast_w;
    wire bin_bready_w;
    // CLEAR covers pixels [min, end) per axis: target, intersected with the scissor if enabled.
    wire clear_scissor_w;
    wire [12:0] clear_scissor_end_x_w;
    wire [12:0] clear_scissor_end_y_w;
    wire [11:0] clear_min_x_w;
    wire [11:0] clear_min_y_w;
    wire [12:0] clear_end_x_w;
    wire [12:0] clear_end_y_w;
    wire [12:0] clear_max_x_w;
    wire [12:0] clear_max_y_w;
    wire clear_empty_w;
    assign clear_scissor_w = clear_ctrl_r[16];
    assign clear_scissor_end_x_w = {1'b0, clear_origin_r[11:0]} + {1'b0, clear_size_r[11:0]};
    assign clear_scissor_end_y_w = {1'b0, clear_origin_r[23:12]} + {1'b0, clear_size_r[23:12]};
    assign clear_min_x_w = clear_scissor_w ? clear_origin_r[11:0] : 12'b0;
    assign clear_min_y_w = clear_scissor_w ? clear_origin_r[23:12] : 12'b0;
    assign clear_end_x_w = clear_scissor_w && clear_scissor_end_x_w < {1'b0, width_r}
        ? clear_scissor_end_x_w : {1'b0, width_r};
    assign clear_end_y_w = clear_scissor_w && clear_scissor_end_y_w < {1'b0, height_r}
        ? clear_scissor_end_y_w : {1'b0, height_r};
    assign clear_max_x_w = clear_end_x_w - 13'd1;
    assign clear_max_y_w = clear_end_y_w - 13'd1;
    assign clear_empty_w = {1'b0, clear_min_x_w} >= clear_end_x_w
        || {1'b0, clear_min_y_w} >= clear_end_y_w;
    assign opcode_w = command_r[7:0];
    assign rounded_width_w = {1'b0, width_r} + 13'd63;
    assign rounded_height_w = {1'b0, height_r} + 13'd63;
    assign command_accept_w = gcmd_valid_i && gcmd_ready_o && !gpu_stop_i;
    assign payload_write_w = state_r == S_R && grd_rvalid_i && !gpu_stop_i;
    assign grd_arvalid_o = state_r == S_DRAW ? draw_arvalid_w
        : state_r == S_AR && !gpu_stop_i;
    assign grd_araddr_o = state_r == S_DRAW ? draw_araddr_w : {address_r[31:5], 5'b0};
    assign grd_arlen_o = state_r == S_DRAW ? draw_arlen_w : opcode_w == 8'h01 ? 4'd3 : 4'd0;
    assign grd_rready_o = state_r == S_DRAW ? draw_rready_w : 1'b1;
    assign write_draw_w = write_draw_leaf_r[18];
    assign write_bin_w = write_bin_leaf_r;
    assign gwr_awvalid_o = (write_draw_w && draw_awvalid_w) || (write_bin_w && bin_awvalid_w);
    genvar write_region;
    generate
        for (write_region = 0; write_region < 16; write_region = write_region + 1) begin : g_wdata
            assign gwr_wdata_o[write_region*16 +: 16] = write_draw_leaf_r[write_region]
                ? draw_wdata_w[write_region*16 +: 16] : bin_wdata_w[write_region*16 +: 16];
        end
        for (write_region = 16; write_region < 18; write_region = write_region + 1) begin : g_awaddr
            assign gwr_awaddr_o[(write_region-16)*16 +: 16] = write_draw_leaf_r[write_region]
                ? draw_awaddr_w[(write_region-16)*16 +: 16]
                : bin_awaddr_w[(write_region-16)*16 +: 16];
        end
    endgenerate
    assign gwr_awlen_o = write_draw_w ? draw_awlen_w : bin_awlen_w;
    assign gwr_wvalid_o = (write_draw_w && draw_wvalid_w) || (write_bin_w && bin_wvalid_w);
    assign gwr_wstrb_o = write_draw_w ? draw_wstrb_w : bin_wstrb_w;
    assign gwr_wlast_o = write_draw_w ? draw_wlast_w : bin_wlast_w;
    assign gwr_bready_o = (write_draw_w && draw_bready_w) || (write_bin_w && bin_bready_w);
    genvar owner_region;
    generate
        for (owner_region = 0; owner_region < 4; owner_region = owner_region + 1) begin : g_owner
            wire [1:0] owner_w;
            assign owner_w = write_owner_r[owner_region*2 +: 2];
            assign write_owner_next_w[owner_region*2 +: 2] = gpu_stop_i && !write_pending_r
                ? 2'd0 : owner_w == 0
                    ? (draw_awvalid_w && draw_write_active_w ? 2'd1
                        : bin_awvalid_w ? 2'd2 : 2'd0)
                    : gwr_bvalid_i && gwr_bready_o ? 2'd0 : owner_w;
        end
    endgenerate
    integer owner_leaf;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            write_owner_r <= 8'b0;
            write_draw_leaf_r <= 19'b0;
            write_bin_leaf_r <= 1'b0;
        end else begin
            write_owner_r <= write_owner_next_w;
            for (owner_leaf = 0; owner_leaf < 19; owner_leaf = owner_leaf + 1)
                write_draw_leaf_r[owner_leaf] <= write_owner_next_w[(owner_leaf/5)*2 +: 2] == 1;
            write_bin_leaf_r <= write_owner_next_w[7:6] == 2;
        end
    end
    edrv32_gpu2_geom_draw u_draw (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .cfg_valid_i(payload_write_w && opcode_w == 8'h01),
        .cfg_beat_i(beat_r),
        .cfg_data_i(grd_rdata_i),
        .cfg_pixel_i(command_r[127:96]),
        .cfg_done_o(draw_cfg_done_w),
        .program_write_i(payload_write_w && opcode_w == 8'h02),
        .program_addr_i(load_index_r),
        .program_data_i(grd_rdata_i[175:0]),
        .constant_write_i(payload_write_w && opcode_w == 8'h03),
        .constant_addr_i(load_index_r[6:0]),
        .constant_data_i(address_r[4] ? grd_rdata_i[255:128] : grd_rdata_i[127:0]),
        .frame_valid_i(state_r == S_FRAME_BEGIN && bin_begin_ready_w),
        .frame_width_i(width_r),
        .frame_height_i(height_r),
        .frame_columns_i(columns_r),
        .frame_vertex_i(vertex_base_r),
        .frame_clip_i(command_r[127:96]),
        .draw_valid_i(state_r == S_DECODE && (opcode_w == 8'h20 || opcode_w == 8'h21)),
        .draw_ready_o(draw_ready_w),
        .draw_kind_i(command_r[98:96]),
        .draw_indexed_i(opcode_w == 8'h21),
        .draw_index_base_i(command_r[95:64]),
        .draw_first_i(command_r[159:128]),
        .draw_count_i(command_r[191:160]),
        .done_o(draw_done_w),
        .idle_o(draw_idle_w),
        .bin_valid_o(draw_bin_valid_w),
        .bin_ready_i(bin_append_ready_w),
        .bin_tile_o(draw_bin_tile_w),
        .bin_item_o(draw_bin_item_w),
        .bin_pixel_o(draw_bin_pixel_w),
        .bin_done_i(bin_done_w),
        .grd_arvalid_o(draw_arvalid_w),
        .grd_arready_i(grd_arready_i && state_r == S_DRAW),
        .grd_araddr_o(draw_araddr_w),
        .grd_arlen_o(draw_arlen_w),
        .grd_rvalid_i(grd_rvalid_i && state_r == S_DRAW),
        .grd_rready_o(draw_rready_w),
        .grd_rdata_i(grd_rdata_i),
        .grd_rresp_i(grd_rresp_i),
        .grd_rlast_i(grd_rlast_i),
        .gwr_awvalid_o(draw_awvalid_w),
        .gwr_awready_i(gwr_awready_i && write_draw_w),
        .gwr_awaddr_o(draw_awaddr_w),
        .gwr_awlen_o(draw_awlen_w),
        .gwr_wvalid_o(draw_wvalid_w),
        .gwr_wready_i(gwr_wready_i && write_draw_w),
        .gwr_wdata_o(draw_wdata_w),
        .gwr_wstrb_o(draw_wstrb_w),
        .gwr_wlast_o(draw_wlast_w),
        .gwr_bvalid_i(gwr_bvalid_i && write_draw_w),
        .gwr_bready_o(draw_bready_w),
        .gwr_bresp_i(gwr_bresp_i),
        .write_active_o(draw_write_active_w),
        .gpu_stop_i(gpu_stop_i),
        .quiet_o(draw_quiet_w),
        .perf_o(draw_perf_w)
    );
    edrv32_gpu2_geom_bin u_bin (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .begin_valid_i(state_r == S_FRAME_BEGIN),
        .begin_ready_o(bin_begin_ready_w),
        .begin_base_i(bin_base_r),
        .begin_tiles_i(tiles_r),
        .append_valid_i(state_r == S_DRAW ? draw_bin_valid_w : state_r == S_CLEAR_APPEND),
        .append_ready_o(bin_append_ready_w),
        .append_tile_i(state_r == S_DRAW ? draw_bin_tile_w : row_base_r + {3'b0, clear_x_r}),
        .append_item_i(state_r == S_DRAW ? draw_bin_item_w
            : {64'b0, 2'b0, 3'd4, command_r[95:69]}),
        .append_pixel_i(state_r == S_DRAW ? draw_bin_pixel_w : 32'b0),
        .seal_valid_i(state_r == S_END),
        .seal_ready_o(bin_seal_ready_w),
        .done_o(bin_done_w),
        .gwr_awvalid_o(bin_awvalid_w),
        .gwr_awready_i(gwr_awready_i && write_bin_w),
        .gwr_awaddr_o(bin_awaddr_w),
        .gwr_awlen_o(bin_awlen_w),
        .gwr_wvalid_o(bin_wvalid_w),
        .gwr_wready_i(gwr_wready_i && write_bin_w),
        .gwr_wdata_o(bin_wdata_w),
        .gwr_wstrb_o(bin_wstrb_w),
        .gwr_wlast_o(bin_wlast_w),
        .gwr_bvalid_i(gwr_bvalid_i && write_bin_w),
        .gwr_bready_o(bin_bready_w),
        .gwr_bresp_i(gwr_bresp_i),
        .gpu_stop_i(gpu_stop_i),
        .quiet_o(bin_quiet_w),
        .idle_o(bin_idle_w)
    );
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            state_r <= S_IDLE;
            gcmd_ready_o <= 1'b1;
            geom_idle_o <= 1'b1;
            geom_quiet_o <= 1'b1;
            geom_slot_ready_valid_o <= 1'b0;
            geom_slot_ready_slot_o <= 1'b0;
            perf_geom_o <= 20'b0;
            remaining_r <= 11'b0;
            load_index_r <= 10'b0;
            beat_r <= 2'b0;
            slot_r <= 1'b0;
            columns_r <= 5'b0;
            rows_r <= 6'b0;
            tiles_r <= 8'b0;
            count_rows_r <= 6'b0;
            clear_x_r <= 5'b0;
            clear_y_r <= 5'b0;
            row_count_r <= 5'b0;
            row_base_r <= 8'b0;
            read_pending_r <= 1'b0;
            write_pending_r <= 1'b0;
        end else begin
            geom_slot_ready_valid_o <= 1'b0;
            perf_geom_o <= draw_perf_w;
            if (grd_arvalid_o && grd_arready_i) read_pending_r <= 1'b1;
            if (grd_rvalid_i && grd_rready_o && grd_rlast_i) read_pending_r <= 1'b0;
            if (gwr_awvalid_o && gwr_awready_i) write_pending_r <= 1'b1;
            if (gwr_bvalid_i && gwr_bready_o) write_pending_r <= 1'b0;
            geom_quiet_o <= !read_pending_r && !write_pending_r
                && !grd_arvalid_o && !gwr_awvalid_o && draw_quiet_w && bin_quiet_w;
            geom_idle_o <= state_r == S_IDLE && !command_accept_w && !read_pending_r
                && !write_pending_r && draw_idle_w && bin_idle_w;
            if (gpu_stop_i) begin
                gcmd_ready_o <= 1'b0;
                if (!read_pending_r && !write_pending_r && draw_quiet_w && bin_quiet_w)
                    state_r <= S_IDLE;
            end else begin
                case (state_r)
                    S_IDLE: begin
                        gcmd_ready_o <= 1'b1;
                        if (command_accept_w) begin
                            gcmd_ready_o <= 1'b0;
                            beat_r <= 2'b0;
                            state_r <= S_DECODE;
                        end
                    end
                    S_DECODE: begin
                        case (opcode_w)
                            8'h01, 8'h02, 8'h03, 8'h10, 8'h11: begin
                                state_r <= S_AR;
                                if (opcode_w == 8'h02) begin
                                    load_index_r <= command_r[105:96];
                                    remaining_r <= command_r[116:106];
                                end else if (opcode_w == 8'h03) begin
                                    load_index_r <= {3'b0, command_r[102:96]};
                                    remaining_r <= {3'b0, command_r[110:103]};
                                end
                                if (opcode_w == 8'h10) slot_r <= command_r[8];
                            end
                            8'h20, 8'h21: if (draw_ready_w) state_r <= S_DRAW;
                            8'h41: state_r <= S_END;
                            default: state_r <= S_IDLE;
                        endcase
                    end
                    S_AR: if (grd_arready_i) state_r <= S_R;
                    S_R: begin
                        if (grd_rvalid_i) begin
                            beat_r <= beat_r + 2'd1;
                            if (opcode_w == 8'h01) begin
                                if (grd_rlast_i) state_r <= S_CFG_WAIT;
                            end else if (opcode_w == 8'h10) begin
                                tiles_r <= 8'b0;
                                count_rows_r <= 6'b0;
                                state_r <= S_FRAME_COUNT;
                            end else if (opcode_w == 8'h11) state_r <= S_CLEAR_BBOX;
                            else begin
                                remaining_r <= remaining_r - 11'd1;
                                load_index_r <= load_index_r + 10'd1;
                                if (remaining_r == 11'd1) begin
                                    gcmd_ready_o <= 1'b1;
                                    state_r <= S_IDLE;
                                end else state_r <= S_AR;
                            end
                        end
                    end
                    S_CFG_WAIT: begin
                        if (draw_cfg_done_w) begin
                            gcmd_ready_o <= 1'b1;
                            state_r <= S_IDLE;
                        end
                    end
                    S_FRAME_COUNT: begin
                        columns_r <= rounded_width_w[10:6];
                        rows_r <= rounded_height_w[11:6];
                        if (count_rows_r == rounded_height_w[11:6]) state_r <= S_FRAME_BEGIN;
                        else begin
                            tiles_r <= tiles_r + {3'b0, rounded_width_w[10:6]};
                            count_rows_r <= count_rows_r + 6'd1;
                        end
                    end
                    S_FRAME_BEGIN: if (bin_begin_ready_w) state_r <= S_FRAME_WAIT;
                    S_FRAME_WAIT: begin
                        if (bin_done_w) begin
                            gcmd_ready_o <= 1'b1;
                            state_r <= S_IDLE;
                        end
                    end
                    S_CLEAR_BBOX: begin
                        clear_x_r <= clear_min_x_w[10:6];
                        clear_y_r <= clear_min_y_w[10:6];
                        row_count_r <= 5'd0;
                        row_base_r <= 8'b0;
                        state_r <= clear_empty_w ? S_IDLE : S_CLEAR_ROW;
                    end
                    S_CLEAR_ROW: begin
                        if (row_count_r == clear_y0_r) state_r <= S_CLEAR_APPEND;
                        else begin
                            row_count_r <= row_count_r + 5'd1;
                            row_base_r <= row_base_r + {3'b0, columns_r};
                        end
                    end
                    S_CLEAR_APPEND: if (bin_append_ready_w) state_r <= S_CLEAR_WAIT;
                    S_CLEAR_WAIT: begin
                        if (bin_done_w) begin
                            if (clear_x_r == clear_x1_r) begin
                                clear_x_r <= clear_x0_r;
                                clear_y_r <= clear_y_r + 5'd1;
                                row_base_r <= row_base_r + {3'b0, columns_r};
                                if (clear_y_r == clear_y1_r) begin
                                    gcmd_ready_o <= 1'b1;
                                    state_r <= S_IDLE;
                                end else state_r <= S_CLEAR_APPEND;
                            end else begin
                                clear_x_r <= clear_x_r + 5'd1;
                                state_r <= S_CLEAR_APPEND;
                            end
                        end
                    end
                    S_DRAW: begin
                        if (draw_done_w) begin
                            gcmd_ready_o <= 1'b1;
                            state_r <= S_IDLE;
                        end
                    end
                    S_END: if (bin_seal_ready_w) state_r <= S_END_WAIT;
                    S_END_WAIT: begin
                        if (bin_done_w) begin
                            geom_slot_ready_valid_o <= 1'b1;
                            geom_slot_ready_slot_o <= slot_r;
                            gcmd_ready_o <= 1'b1;
                            state_r <= S_IDLE;
                        end
                    end
                    default: state_r <= S_IDLE;
                endcase
            end
        end
    end
    always @(posedge clk_i) begin
        if (command_accept_w) command_r <= gcmd_data_i;
        if (state_r == S_DECODE) address_r <= command_r[95:64];
        else if (payload_write_w && (opcode_w == 8'h02 || opcode_w == 8'h03))
            address_r <= address_r + (opcode_w == 8'h02 ? 32'd32 : 32'd16);
        if (payload_write_w && opcode_w == 8'h10) begin
            width_r <= grd_rdata_i[171:160];
            height_r <= grd_rdata_i[183:172];
            vertex_base_r <= grd_rdata_i[223:192];
            bin_base_r <= grd_rdata_i[255:224];
        end
        if (payload_write_w && opcode_w == 8'h11) begin
            clear_ctrl_r <= grd_rdata_i[95:64];
            clear_origin_r <= grd_rdata_i[127:96];
            clear_size_r <= grd_rdata_i[159:128];
        end
        if (state_r == S_CLEAR_BBOX) begin
            clear_x0_r <= clear_min_x_w[10:6];
            clear_y0_r <= clear_min_y_w[10:6];
            clear_x1_r <= clear_max_x_w[10:6];
            clear_y1_r <= clear_max_y_w[10:6];
        end
    end
    wire unused_payload_w;
    assign unused_payload_w = ^{command_r[255:192], command_r[63:9], command_r[7:0],
        rows_r, rounded_width_w[12:11], rounded_width_w[5:0], rounded_height_w[12],
        rounded_height_w[5:0], clear_ctrl_r[31:17], clear_ctrl_r[15:0],
        clear_origin_r[31:24], clear_size_r[31:24], clear_min_x_w[11], clear_min_y_w[11],
        clear_max_x_w[12:11], clear_max_y_w[12:11], clear_max_x_w[5:0], clear_max_y_w[5:0],
        clear_min_x_w[5:0], clear_min_y_w[5:0]};
endmodule
