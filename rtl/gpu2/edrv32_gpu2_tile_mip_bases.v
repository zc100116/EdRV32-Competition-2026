// File: edrv32_gpu2_tile_mip_bases.v
// Spec: gpu-v2-spec 2.2 mip block arrangement and 2.8 POT level dimensions.
// Description: Build contiguous 64-byte-aligned level bases once per texture state.
//              One stored level per edge; synchronous one-edge query after config_done.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_mip_bases (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Texture state; caller drains sampling before replacing this state.
    input wire config_valid_i,
    output wire config_ready_o,
    input wire [31:0] base_i,
    input wire [3:0] log_width_i,
    input wire [3:0] log_height_i,
    input wire [3:0] last_level_i,
    input wire [2:0] format_i,
    output wire config_done_o,

    // Read one level per edge, starting after config_done.
    input wire [3:0] level_i,
    output wire [31:0] level_base_o,
    output wire [3:0] level_log_width_o,
    output wire [3:0] level_log_height_o,

    // Abort cancels unfinished preparation; a subsequent state rebuilds the table.
    input wire gpu_stop_i
);
    reg busy_r;
    reg ready_r;
    reg done_r;
    reg [3:0] index_r;
    reg [3:0] last_r;
    reg [31:0] current_base_r;
    reg [3:0] current_width_r;
    reg [3:0] current_height_r;
    reg [3:0] base_width_r;
    reg [3:0] base_height_r;
    reg [3:0] block_width_r;
    reg [3:0] block_height_r;
    wire accept_w;
    wire [3:0] columns_w;
    wire [3:0] rows_w;
    wire [4:0] size_power_w;
    wire [31:0] level_size_w;
    assign config_ready_o = ready_r;
    assign config_done_o = done_r;
    assign accept_w = config_valid_i && config_ready_o;
    assign columns_w = current_width_r > block_width_r ?
        current_width_r - block_width_r : 4'b0;
    assign rows_w = current_height_r > block_height_r ?
        current_height_r - block_height_r : 4'b0;
    assign size_power_w = {1'b0, columns_w} + {1'b0, rows_w};
    assign level_size_w = 32'd64 << size_power_w;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            busy_r <= 1'b0;
            ready_r <= 1'b1;
            done_r <= 1'b0;
            index_r <= 4'b0;
        end else if (gpu_stop_i) begin
            busy_r <= 1'b0;
            ready_r <= 1'b0;
            done_r <= 1'b0;
            index_r <= 4'b0;
        end else begin
            done_r <= 1'b0;
            if (!busy_r) ready_r <= 1'b1;
            if (accept_w) begin
                busy_r <= 1'b1;
                ready_r <= 1'b0;
                index_r <= 4'b0;
            end else if (busy_r) begin
                index_r <= index_r + 4'd1;
                if (index_r == last_r) begin
                    busy_r <= 1'b0;
                    ready_r <= 1'b1;
                    done_r <= 1'b1;
                end
            end
        end
    end
    always @(posedge clk_i) begin
        if (accept_w) begin
            last_r <= last_level_i;
            current_base_r <= base_i;
            current_width_r <= log_width_i;
            current_height_r <= log_height_i;
            base_width_r <= log_width_i;
            base_height_r <= log_height_i;
            block_width_r <= format_i == 3'd0 || format_i == 3'd1 ? 4'd2 : 4'd3;
            block_height_r <= format_i == 3'd3 || format_i == 3'd4 ? 4'd3 : 4'd2;
        end else if (busy_r) begin
            current_base_r <= current_base_r + level_size_w;
            if (current_width_r != 4'b0) current_width_r <= current_width_r - 4'd1;
            if (current_height_r != 4'b0) current_height_r <= current_height_r - 4'd1;
        end
    end
    edrv32_ram_gpu2_tile_16x32 u_bases (
        .clk_i(clk_i),
        .wr_en_i(busy_r),
        .wr_addr_i(index_r),
        .wr_data_i(current_base_r),
        .rd_en_i(1'b1),
        .rd_addr_i(level_i),
        .rd_data_o(level_base_o)
    );
    reg [3:0] query_width_r;
    reg [3:0] query_height_r;
    always @(posedge clk_i) begin
        query_width_r <= base_width_r > level_i ? base_width_r - level_i : 4'b0;
        query_height_r <= base_height_r > level_i ? base_height_r - level_i : 4'b0;
    end
    assign level_log_width_o = query_width_r;
    assign level_log_height_o = query_height_r;
endmodule
