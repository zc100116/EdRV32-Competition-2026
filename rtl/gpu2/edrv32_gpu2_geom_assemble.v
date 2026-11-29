// File: edrv32_gpu2_geom_assemble.v
// Spec: gpu-v2-spec 2.2/2.5, F02.
// Description: Enumerate input positions in final winding order, before cache lookup.
// Clock domain: clk_gpu. One registered primitive is held until accepted.
module edrv32_gpu2_geom_assemble (
    input wire clk_i,
    input wire rst_n_i,

    input wire draw_valid_i,
    output wire draw_ready_o,
    input wire [2:0] draw_kind_i,
    input wire [31:0] draw_count_i,

    output reg prim_valid_o,
    input wire prim_ready_i,
    output reg [1:0] prim_size_o,
    output reg [1:0] prim_provoking_o,
    output reg [31:0] prim_pos0_o,
    output reg [31:0] prim_pos1_o,
    output reg [31:0] prim_pos2_o,
    output wire idle_o
);
    reg active_r;
    reg [2:0] kind_r;
    reg [31:0] count_r;
    reg [31:0] position_r;
    reg closing_r;
    reg [31:0] next_position_w;
    reg next_closing_w;
    reg available_w;
    reg [1:0] size_w;
    reg [1:0] provoking_w;
    reg [31:0] pos0_w;
    reg [31:0] pos1_w;
    reg [31:0] pos2_w;
    assign draw_ready_o = !active_r && !prim_valid_o;
    assign idle_o = !active_r && !prim_valid_o;
    always @(*) begin
        next_position_w = position_r;
        next_closing_w = closing_r;
        available_w = 1'b0;
        size_w = 2'd1;
        provoking_w = 2'd0;
        pos0_w = position_r;
        pos1_w = 32'b0;
        pos2_w = 32'b0;
        case (kind_r)
            3'd0: begin
                available_w = position_r < count_r;
                next_position_w = position_r + 32'd1;
            end
            3'd1, 3'd2, 3'd3: begin
                size_w = 2'd2;
                provoking_w = 2'd1;
                pos1_w = closing_r ? 32'b0 : position_r + 32'd1;
                available_w = closing_r || (count_r >= 32'd2
                    && position_r < count_r - 32'd1);
                next_position_w = position_r + (kind_r == 3'd1 ? 32'd2 : 32'd1);
                if (kind_r == 3'd2 && !closing_r && count_r >= 32'd2
                    && position_r == count_r - 32'd2) begin
                    next_closing_w = 1'b1;
                end else begin
                    next_closing_w = 1'b0;
                    if (closing_r) next_position_w = count_r;
                end
            end
            3'd4, 3'd5: begin
                size_w = 2'd3;
                provoking_w = 2'd2;
                available_w = count_r >= 32'd3 && position_r < count_r - 32'd2;
                pos0_w = position_r + {31'b0, kind_r == 3'd5 && position_r[0]};
                pos1_w = position_r + (kind_r == 3'd5 && position_r[0] ? 32'd0 : 32'd1);
                pos2_w = position_r + 32'd2;
                next_position_w = position_r + (kind_r == 3'd4 ? 32'd3 : 32'd1);
            end
            3'd6: begin
                size_w = 2'd3;
                provoking_w = 2'd2;
                available_w = count_r >= 32'd3 && position_r < count_r - 32'd2;
                pos0_w = 32'b0;
                pos1_w = position_r + 32'd1;
                pos2_w = position_r + 32'd2;
                next_position_w = position_r + 32'd1;
            end
            default: begin
                available_w = 1'b0;
            end
        endcase
    end
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            active_r <= 1'b0;
            prim_valid_o <= 1'b0;
            position_r <= 32'b0;
            closing_r <= 1'b0;
        end else begin
            if (draw_valid_i && draw_ready_o) begin
                active_r <= 1'b1;
                position_r <= 32'b0;
                closing_r <= 1'b0;
            end
            if (prim_valid_o && prim_ready_i) prim_valid_o <= 1'b0;
            if (active_r && (!prim_valid_o || prim_ready_i)) begin
                prim_valid_o <= available_w;
                active_r <= available_w;
                position_r <= next_position_w;
                closing_r <= next_closing_w;
            end
        end
    end
    always @(posedge clk_i) begin
        if (draw_valid_i && draw_ready_o) begin
            kind_r <= draw_kind_i;
            count_r <= draw_count_i;
        end
        if (active_r && (!prim_valid_o || prim_ready_i)) begin
            prim_size_o <= size_w;
            prim_provoking_o <= provoking_w;
            prim_pos0_o <= pos0_w;
            prim_pos1_o <= pos1_w;
            prim_pos2_o <= pos2_w;
        end
    end
endmodule
