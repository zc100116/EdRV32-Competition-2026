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
    reg write_r;
    reg read_r;
    wire push_w;
    wire pop_w;
    reg [2:0] kind_r [0:1];
    reg [1:0] lane_valid_r [0:1];
    reg [11:0] x_r [0:1];
    reg [11:0] y_r [0:1];
    reg [47:0] depth_r [0:1];
    reg [63:0] primary_r [0:1];
    reg [63:0] tex0_r [0:1];
    reg [63:0] tex1_r [0:1];
    reg [25:0] fog_r [0:1];
    reg [15:0] coverage_r [0:1];
    assign frag_ready_o = count_r < 2'd2 && receive_i && !stop_i;
    assign head_valid_o = count_r != 2'd0 && !stop_i;
    assign quiet_o = count_r == 2'd0;
    assign push_w = frag_valid_i && frag_ready_o;
    assign pop_w = head_valid_o && head_ready_i;
    assign head_kind_o = kind_r[read_r];
    assign head_lane_valid_o = lane_valid_r[read_r];
    assign head_x_o = x_r[read_r];
    assign head_y_o = y_r[read_r];
    assign head_depth_o = depth_r[read_r];
    assign head_primary_o = primary_r[read_r];
    assign head_tex0_o = tex0_r[read_r];
    assign head_tex1_o = tex1_r[read_r];
    assign head_fog_o = fog_r[read_r];
    assign head_coverage_o = coverage_r[read_r];
    always @(posedge clk_i) begin
        if (push_w) begin
            kind_r[write_r] <= frag_kind_i;
            lane_valid_r[write_r] <= frag_lane_valid_i;
            x_r[write_r] <= frag_x_i;
            y_r[write_r] <= frag_y_i;
            depth_r[write_r] <= frag_depth_i;
            primary_r[write_r] <= frag_primary_i;
            tex0_r[write_r] <= frag_tex0_i;
            tex1_r[write_r] <= frag_tex1_i;
            fog_r[write_r] <= frag_fog_i;
            coverage_r[write_r] <= frag_coverage_i;
        end
    end
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            count_r <= 2'b0;
            write_r <= 1'b0;
            read_r <= 1'b0;
        end else if (stop_i) begin
            count_r <= 2'b0;
            write_r <= 1'b0;
            read_r <= 1'b0;
        end else begin
            if (push_w) write_r <= ~write_r;
            if (pop_w) read_r <= ~read_r;
            case ({push_w, pop_w})
                2'b10: count_r <= count_r + 2'd1;
                2'b01: count_r <= count_r - 2'd1;
                default: begin end
            endcase
        end
    end
endmodule
