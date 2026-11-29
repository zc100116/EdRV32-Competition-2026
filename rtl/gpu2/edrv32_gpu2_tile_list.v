// File: edrv32_gpu2_tile_list.v
// Spec: gpu-v2-spec 2.3 and 5; unit-interfaces 4.2, 4.4 and 4.5.
// Description: Traverse five-entry 64-byte bin blocks, preserving list order.
//              One outstanding read; stop cancels unsent work and drains issued reads.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_list (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Tile task; the package separately captures target and depth state.
    input wire tjob_valid_i,
    output wire tjob_ready_o,
    input wire tjob_kind_i,
    input wire [4:0] tjob_tile_x_i,
    input wire [4:0] tjob_tile_y_i,
    input wire [31:0] tjob_bin_base_i,
    input wire [11:0] tjob_target_w_i,

    // Ordered internal entries: DDR kinds 0..4, tile end 5, invalidate 6.
    output wire entry_valid_o,
    input wire entry_ready_i,
    output wire [2:0] entry_kind_o,
    output wire [1:0] entry_provoking_o,
    output wire [31:0] entry_addr0_o,
    output wire [31:0] entry_addr1_o,
    output wire [31:0] entry_addr2_o,

    // Internal list read requests. A package arbiter also serves state/vertex fetches.
    output wire tlist_arvalid_o,
    input wire tlist_arready_i,
    output wire [31:0] tlist_araddr_o,
    output wire [3:0] tlist_arlen_o,
    input wire tlist_rvalid_i,
    output wire tlist_rready_o,
    input wire [255:0] tlist_rdata_i,
    input wire [1:0] tlist_rresp_i,
    input wire tlist_rlast_i,

    // No new work after stop; issued bursts must reach RLAST before quiet.
    input wire gpu_stop_i,
    output wire tile_quiet_o
);
    localparam S_IDLE = 4'd0;
    localparam S_ADDRESS0 = 4'd1;
    localparam S_ADDRESS1 = 4'd2;
    localparam S_ADDRESS2 = 4'd3;
    localparam S_AR = 4'd4;
    localparam S_READ0 = 4'd5;
    localparam S_READ1 = 4'd6;
    localparam S_ENTRY = 4'd7;
    localparam S_NEXT = 4'd8;
    localparam S_DONE = 4'd9;
    localparam S_INVALIDATE = 4'd10;
    localparam S_DRAIN = 4'd11;
    localparam S_STOP = 4'd12;
    reg [3:0] state_r;
    reg pending_r;
    reg [2:0] count_r;
    reg [2:0] index_r;
    reg [4:0] tile_x_r;
    reg [4:0] tile_y_r;
    reg [6:0] tile_columns_r;
    reg [31:0] bin_base_r;
    reg [11:0] partial0_r;
    reg [11:0] partial1_r;
    reg [11:0] partial2_r;
    reg [11:0] tile_index_r;
    reg [31:0] address_r;
    reg [25:0] next_block_r;
    reg [95:0] entry0_r;
    reg [95:0] entry1_r;
    reg [63:0] entry2_prefix_r;
    reg [95:0] entry2_r;
    reg [95:0] entry3_r;
    reg [95:0] entry4_r;
    reg [95:0] selected_w;
    wire ar_fire_w;
    wire read_fire_w;
    wire last_fire_w;
    wire [12:0] rounded_width_w;
    assign rounded_width_w = {1'b0, tjob_target_w_i} + 13'd63;
    assign tjob_ready_o = state_r == S_IDLE;
    assign entry_valid_o = state_r == S_ENTRY || state_r == S_DONE ||
        state_r == S_INVALIDATE;
    assign tlist_arvalid_o = state_r == S_AR;
    assign tlist_araddr_o = address_r;
    assign tlist_arlen_o = 4'd1;
    assign tlist_rready_o = state_r == S_READ0 || state_r == S_READ1 || state_r == S_DRAIN;
    assign ar_fire_w = tlist_arvalid_o && tlist_arready_i;
    assign read_fire_w = tlist_rvalid_i && tlist_rready_o;
    assign last_fire_w = read_fire_w && tlist_rlast_i;
    assign tile_quiet_o = !pending_r;
    always @(*) begin
        selected_w = entry0_r;
        case (index_r)
            3'd0: selected_w = entry0_r;
            3'd1: selected_w = entry1_r;
            3'd2: selected_w = entry2_r;
            3'd3: selected_w = entry3_r;
            3'd4: selected_w = entry4_r;
            default: selected_w = entry0_r;
        endcase
    end
    assign entry_kind_o = state_r == S_DONE ? 3'd5 :
        state_r == S_INVALIDATE ? 3'd6 : selected_w[29:27];
    assign entry_provoking_o = selected_w[31:30];
    assign entry_addr0_o = {selected_w[26:0], 5'b0};
    assign entry_addr1_o = {selected_w[58:32], 5'b0};
    assign entry_addr2_o = {selected_w[90:64], 5'b0};

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) pending_r <= 1'b0;
        else begin
            if (ar_fire_w) pending_r <= 1'b1;
            if (last_fire_w) pending_r <= 1'b0;
        end
    end
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            state_r <= S_IDLE;
            count_r <= 3'b0;
            index_r <= 3'b0;
        end else if (gpu_stop_i) begin
            if (ar_fire_w || (pending_r && !last_fire_w)) state_r <= S_DRAIN;
            else state_r <= S_STOP;
        end else begin
            case (state_r)
                S_IDLE: begin
                    if (tjob_valid_i) begin
                        if (tjob_kind_i) state_r <= S_INVALIDATE;
                        else state_r <= S_ADDRESS0;
                    end
                end
                S_ADDRESS0: state_r <= S_ADDRESS1;
                S_ADDRESS1: state_r <= S_ADDRESS2;
                S_ADDRESS2: state_r <= S_AR;
                S_AR: if (ar_fire_w) state_r <= S_READ0;
                S_READ0: if (read_fire_w) state_r <= S_READ1;
                S_READ1: begin
                    if (read_fire_w) begin
                        count_r <= tlist_rdata_i[252:250];
                        index_r <= 3'b0;
                        state_r <= tlist_rdata_i[252:250] == 3'b0 ? S_NEXT : S_ENTRY;
                    end
                end
                S_ENTRY: begin
                    if (entry_ready_i) begin
                        index_r <= index_r + 3'd1;
                        if (index_r + 3'd1 == count_r) state_r <= S_NEXT;
                    end
                end
                S_NEXT: state_r <= next_block_r == 26'b0 ? S_DONE : S_AR;
                S_DONE: if (entry_ready_i) state_r <= S_IDLE;
                S_INVALIDATE: if (entry_ready_i) state_r <= S_IDLE;
                S_DRAIN: if (last_fire_w) state_r <= S_STOP;
                S_STOP: state_r <= S_IDLE;
                default: state_r <= S_IDLE;
            endcase
        end
    end
    // Five 12-bit partial-sum adders replace a tile-row multiplier.
    // The width round, two-level sum and final byte-address sum have separate boundaries.
    always @(posedge clk_i) begin
        if (state_r == S_IDLE && tjob_valid_i) begin
            tile_x_r <= tjob_tile_x_i;
            tile_y_r <= tjob_tile_y_i;
            tile_columns_r <= rounded_width_w[12:6];
            bin_base_r <= tjob_bin_base_i;
        end
        if (state_r == S_ADDRESS0) begin
            partial0_r <= (tile_y_r[0] ? {5'b0, tile_columns_r} : 12'b0) +
                (tile_y_r[1] ? {4'b0, tile_columns_r, 1'b0} : 12'b0);
            partial1_r <= (tile_y_r[2] ? {3'b0, tile_columns_r, 2'b0} : 12'b0) +
                (tile_y_r[3] ? {2'b0, tile_columns_r, 3'b0} : 12'b0);
            partial2_r <= (tile_y_r[4] ? {1'b0, tile_columns_r, 4'b0} : 12'b0) +
                {7'b0, tile_x_r};
        end
        if (state_r == S_ADDRESS1) tile_index_r <= partial0_r + partial1_r + partial2_r;
        if (state_r == S_ADDRESS2) address_r <= bin_base_r + {14'b0, tile_index_r, 6'b0};
        if (state_r == S_NEXT) address_r <= {next_block_r, 6'b0};
        if (state_r == S_READ0 && read_fire_w) begin
            entry0_r <= tlist_rdata_i[95:0];
            entry1_r <= tlist_rdata_i[191:96];
            entry2_prefix_r <= tlist_rdata_i[255:192];
        end
        if (state_r == S_READ1 && read_fire_w) begin
            entry2_r <= {tlist_rdata_i[31:0], entry2_prefix_r};
            entry3_r <= tlist_rdata_i[127:32];
            entry4_r <= tlist_rdata_i[223:128];
            next_block_r <= tlist_rdata_i[249:224];
        end
    end
    // AXI errors are retired by P's global error/stop path, per spec 6.
    wire unused_w;
    assign unused_w = ^{tlist_rresp_i, selected_w[63:59], selected_w[95:91],
        tlist_rdata_i[255:253], rounded_width_w[5:0]};
endmodule
