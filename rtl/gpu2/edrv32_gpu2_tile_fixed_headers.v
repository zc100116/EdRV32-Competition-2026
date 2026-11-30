// File: edrv32_gpu2_tile_fixed_headers.v
// Spec: gpu-v2-spec 2.6/2.7; G2-08 B1 compact raster header storage.
// Description: Three 72-bit words per context, head/next prefetch, one shared DRM.
//              The 197-bit payload holds three edges, four deltas and relative tile.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_fixed_headers (
    input wire clk_i,
    input wire rst_n_i,
    input wire write_i,
    input wire [3:0] write_context_i,
    input wire [196:0] header_i,
    input wire [3:0] head_context_i,
    input wire head_available_i,
    input wire next_available_i,
    input wire head_retire_i,
    output wire head_cached_o,
    output wire [196:0] header_o,
    output wire busy_o,
    input wire gpu_stop_i
);
    reg [1:0] write_phase_r;
    reg [3:0] write_context_r;
    reg [196:0] write_data_r;
    reg read_busy_r;
    reg [1:0] read_issue_r;
    reg [3:0] read_context_r;
    reg return_valid_r;
    reg return_last_r;
    reg return_bank_r;
    reg [1:0] cached_r;
    wire [3:0] next_context_w;
    wire head_missing_w;
    wire next_missing_w;
    wire read_start_w;
    wire read_enable_w;
    wire [3:0] read_context_w;
    wire [1:0] read_word_w;
    wire [1:0] write_word_w;
    wire [71:0] read_data_w;
    wire [393:0] headers_w;
    wire [1:0] completed_w;
    wire [1:0] retired_w;
    assign next_context_w = head_context_i == 4'd9 ? 4'b0 : head_context_i+4'd1;
    assign head_missing_w = head_available_i && !cached_r[head_context_i[0]];
    assign next_missing_w = next_available_i && !cached_r[next_context_w[0]];
    assign read_start_w = !read_busy_r && (head_missing_w || next_missing_w) && !gpu_stop_i;
    assign read_enable_w = (read_start_w || (read_busy_r && read_issue_r != 2'd3))
        && !gpu_stop_i;
    assign read_context_w = read_start_w ?
        (head_missing_w ? head_context_i : next_context_w) : read_context_r;
    assign read_word_w = read_start_w ? 2'd2 : 2'd2-read_issue_r;
    assign write_word_w = write_phase_r-2'd1;
    assign completed_w = return_valid_r && return_last_r ?
        (return_bank_r ? 2'b10 : 2'b01) : 2'b0;
    assign retired_w = head_retire_i ? (head_context_i[0] ? 2'b10 : 2'b01) : 2'b0;
    assign head_cached_o = cached_r[head_context_i[0]];
    assign header_o = head_context_i[0] ? headers_w[393:197] : headers_w[196:0];
    assign busy_o = write_phase_r != 2'b0 || read_busy_r || return_valid_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            write_phase_r <= 2'b0;
            read_busy_r <= 1'b0;
            read_issue_r <= 2'b0;
            return_valid_r <= 1'b0;
            return_last_r <= 1'b0;
            return_bank_r <= 1'b0;
            cached_r <= 2'b0;
        end else if (gpu_stop_i) begin
            write_phase_r <= 2'b0;
            read_busy_r <= 1'b0;
            read_issue_r <= 2'b0;
            return_valid_r <= 1'b0;
            return_last_r <= 1'b0;
            return_bank_r <= 1'b0;
            cached_r <= 2'b0;
        end else begin
            if (write_i) write_phase_r <= 2'd1;
            else if (write_phase_r == 2'd3) write_phase_r <= 2'b0;
            else if (write_phase_r != 2'b0) write_phase_r <= write_phase_r+2'd1;
            if (read_start_w) begin read_busy_r <= 1'b1; read_issue_r <= 2'd1; end
            else if (read_busy_r && read_issue_r != 2'd3) read_issue_r <= read_issue_r+2'd1;
            if (return_valid_r && return_last_r) read_busy_r <= 1'b0;
            return_valid_r <= read_enable_w;
            return_last_r <= read_word_w == 2'b0;
            return_bank_r <= read_context_w[0];
            cached_r <= (cached_r | completed_w) & ~retired_w;
        end
    end
    always @(posedge clk_i) begin
        if (write_i) begin write_data_r <= header_i; write_context_r <= write_context_i; end
        else if (write_phase_r != 2'b0) write_data_r <= {72'b0,write_data_r[196:72]};
        if (read_start_w) read_context_r <= read_context_w;
    end
    edrv32_ram_gpu2_sdp72 u_storage (
        .clk_i(clk_i),
        .wr_en_i(write_phase_r != 2'b0 && !gpu_stop_i),
        .wr_addr_i({3'b0,write_context_r,write_word_w}),
        .wr_data_i(write_data_r[71:0]),
        .rd_en_i(read_enable_w),
        .rd_addr_i({3'b0,read_context_w,read_word_w}),
        .rd_data_o(read_data_w)
    );
    genvar bank;
    generate for (bank = 0; bank < 2; bank = bank+1) begin : g_header
        localparam [0:0] BANK = bank;
        reg [196:0] data_r;
        always @(posedge clk_i) begin
            if (return_valid_r && return_bank_r == BANK)
                data_r <= {data_r[124:0],read_data_w};
        end
        assign headers_w[bank*197 +:197] = data_r;
    end endgenerate
endmodule
