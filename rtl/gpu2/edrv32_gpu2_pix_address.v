// File: edrv32_gpu2_pix_address.v
// Spec: gpu-v2-spec 2.2 target address equation.
// Description: One shared 32-bit adder forms base+x_offset+tile_y*64*pitch in six edges.
//              Five shift/add steps replace a general multiplier; step advances one row.
// Clock domain: clk_gpu.
module edrv32_gpu2_pix_address (
    input wire clk_i,
    input wire rst_n_i,
    input wire soft_reset_i,
    input wire stop_i,
    input wire start_i,
    input wire step_i,
    input wire [31:0] base_i,
    input wire [12:0] x_offset_i,
    input wire [15:0] pitch_i,
    input wire [4:0] tile_y_i,
    output wire [31:0] address_o,
    output reg done_o
);
    reg [31:0] address_r;
    reg [26:0] addend_r;
    reg [4:0] y_r;
    reg [2:0] left_r;
    wire [31:0] lhs_w;
    wire [31:0] rhs_w;
    assign lhs_w = start_i ? base_i : address_r;
    assign rhs_w = start_i ? {19'b0, x_offset_i} : step_i ? {16'b0, pitch_i} :
        y_r[0] ? {5'b0, addend_r} : 32'b0;
    assign address_o = address_r;
    always @(posedge clk_i) begin
        if (start_i || step_i || left_r != 3'b0) address_r <= lhs_w + rhs_w;
        if (start_i) begin
            addend_r <= {5'b0, pitch_i, 6'b0};
            y_r <= tile_y_i;
        end else if (left_r != 3'b0) begin
            addend_r <= {addend_r[25:0], 1'b0};
            y_r <= {1'b0, y_r[4:1]};
        end
    end
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            left_r <= 3'b0;
            done_o <= 1'b0;
        end else if (soft_reset_i || stop_i) begin
            left_r <= 3'b0;
            done_o <= 1'b0;
        end else begin
            done_o <= left_r == 3'd1;
            if (start_i) left_r <= 3'd5;
            else if (left_r != 3'b0) left_r <= left_r - 3'd1;
        end
    end
endmodule
