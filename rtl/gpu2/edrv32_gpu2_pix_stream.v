// File: edrv32_gpu2_pix_stream.v
// Spec: gpu-v2-spec 2.9/5; unit-interfaces 4.3.
// Description: Two-entry elastic fragment packet FIFO; ready uses only registered occupancy.
//              A state/clear packet can wait for quiet while the second packet is retained.
// Clock domain: clk_gpu. Payload fields are separate FF arrays and have no reset.
module edrv32_gpu2_pix_stream (
    input wire clk_i,
    input wire rst_n_i,
    input wire stop_i,
    input wire receive_i,
    input wire clear_begin_i,
    input wire clear_end_i,
    input wire [31:0] clear_primary_i,
    input wire [23:0] clear_depth_i,
    input wire frag_valid_i,
    output wire frag_ready_o,
    input wire [2:0] frag_kind_i,
    input wire [1:0] frag_lane_valid_i,
    input wire [11:0] frag_x_i,
    input wire [11:0] frag_y_i,
    input wire [47:0] frag_depth_i,
    input wire [63:0] frag_primary_i,
    input wire [63:0] frag_tex0_i,
    input wire [63:0] frag_tex1_i,
    input wire [25:0] frag_fog_i,
    input wire [15:0] frag_coverage_i,
    output wire head_valid_o,
    input wire head_ready_i,
    output wire [2:0] head_kind_o,
    output wire [1:0] head_lane_valid_o,
    output wire [11:0] head_x_o,
    output wire [11:0] head_y_o,
    output wire [47:0] head_depth_o,
    output wire [63:0] head_primary_o,
    output wire [63:0] head_tex0_o,
    output wire [63:0] head_tex1_o,
    output wire [25:0] head_fog_o,
    output wire [15:0] head_coverage_o,
    output wire quiet_o
);
    reg [1:0] count_r;
    wire head_load_w;
    wire tail_load_w;
    wire from_tail_w;
    wire clear_header_pop_w;
    wire push_w;
    wire pop_w;
    reg [2:0] kind_head_r;
    reg [2:0] kind_tail_r;
    reg [1:0] lane_valid_head_r;
    reg [1:0] lane_valid_tail_r;
    reg [11:0] x_head_r;
    reg [11:0] x_tail_r;
    reg [11:0] y_head_r;
    reg [11:0] y_tail_r;
    reg [47:0] depth_head_r;
    reg [47:0] depth_tail_r;
    reg [63:0] primary_head_r;
    reg [63:0] primary_tail_r;
    reg [63:0] tex0_head_r;
    reg [63:0] tex0_tail_r;
    reg [63:0] tex1_head_r;
    reg [63:0] tex1_tail_r;
    reg [25:0] fog_head_r;
    reg [25:0] fog_tail_r;
    reg [15:0] coverage_head_r;
    reg [15:0] coverage_tail_r;
    assign frag_ready_o = count_r < 2'd2 && receive_i && !stop_i;
    assign head_valid_o = count_r != 2'd0 && !stop_i;
    assign quiet_o = count_r == 2'd0;
    assign push_w = frag_valid_i && frag_ready_o;
    assign pop_w = head_valid_o && head_ready_i;
    assign head_kind_o = kind_head_r;
    assign head_lane_valid_o = lane_valid_head_r;
    assign head_x_o = x_head_r;
    assign head_y_o = y_head_r;
    assign head_depth_o = depth_head_r;
    assign head_primary_o = primary_head_r;
    assign head_tex0_o = tex0_head_r;
    assign head_tex1_o = tex1_head_r;
    assign head_fog_o = fog_head_r;
    assign head_coverage_o = coverage_head_r;
    // Fixed head FFs remove the read-pointer mux from the color operand path.
    // This is the same two-entry capacity and the same accepted-edge latency.
    assign clear_header_pop_w = pop_w && kind_head_r == 3'd2;
    assign from_tail_w = (pop_w && count_r == 2'd2) || clear_end_i;
    assign head_load_w = clear_end_i || (!clear_header_pop_w &&
        ((pop_w && count_r == 2'd2) || (push_w && (count_r == 2'd0 || pop_w))));
    assign tail_load_w = push_w && (clear_header_pop_w || (count_r == 2'd1 && !pop_w));
    always @(posedge clk_i) begin
        if (head_load_w) begin
            kind_head_r <= from_tail_w ? kind_tail_r : frag_kind_i;
            lane_valid_head_r <= from_tail_w ? lane_valid_tail_r : frag_lane_valid_i;
            x_head_r <= from_tail_w ? x_tail_r : frag_x_i;
            y_head_r <= from_tail_w ? y_tail_r : frag_y_i;
            tex0_head_r <= from_tail_w ? tex0_tail_r : frag_tex0_i;
            tex1_head_r <= from_tail_w ? tex1_tail_r : frag_tex1_i;
            fog_head_r <= from_tail_w ? fog_tail_r : frag_fog_i;
        end
        if (tail_load_w) begin
            kind_tail_r <= frag_kind_i;
            lane_valid_tail_r <= frag_lane_valid_i;
            x_tail_r <= frag_x_i;
            y_tail_r <= frag_y_i;
            tex0_tail_r <= frag_tex0_i;
            tex1_tail_r <= frag_tex1_i;
            fog_tail_r <= frag_fog_i;
        end
        // Popping a clear header leaves its successor in the existing tail.
        // The free head serves clear until clear_end restores that successor.
        if (head_load_w || clear_begin_i || clear_end_i)
            primary_head_r <= clear_begin_i ? {clear_primary_i, clear_primary_i} :
                from_tail_w ? primary_tail_r : frag_primary_i;
        if (tail_load_w) primary_tail_r <= frag_primary_i;
        if (head_load_w || clear_begin_i || clear_end_i)
            depth_head_r <= clear_begin_i ? {clear_depth_i, clear_depth_i} :
                from_tail_w ? depth_tail_r : frag_depth_i;
        if (tail_load_w) depth_tail_r <= frag_depth_i;
        if (head_load_w || clear_begin_i || clear_end_i)
            coverage_head_r <= clear_begin_i ? 16'hffff :
                from_tail_w ? coverage_tail_r : frag_coverage_i;
        if (tail_load_w) coverage_tail_r <= frag_coverage_i;
    end
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            count_r <= 2'b0;
        end else if (stop_i) begin
            count_r <= 2'b0;
        end else begin
            case ({push_w, pop_w})
                2'b10: count_r <= count_r + 2'd1;
                2'b01: count_r <= count_r - 2'd1;
                default: begin end
            endcase
        end
    end
endmodule
