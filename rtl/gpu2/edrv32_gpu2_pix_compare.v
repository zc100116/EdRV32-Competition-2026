// File: edrv32_gpu2_pix_compare.v
// Spec: gpu-v2-spec 2.9 steps 2-5.
// Description: One 24-bit ordered comparator shared by alpha, stencil and depth instances.
// Clock domain: combinational in clk_gpu.
module edrv32_gpu2_pix_compare (
    // Comparison operands and function.
    input wire [2:0] function_i,
    input wire [23:0] source_i,
    input wire [23:0] destination_i,
    output reg pass_o
);
    always @(*) begin
        pass_o = 1'b0;
        case (function_i)
            3'd0: pass_o = 1'b0;
            3'd1: pass_o = source_i < destination_i;
            3'd2: pass_o = source_i == destination_i;
            3'd3: pass_o = source_i <= destination_i;
            3'd4: pass_o = source_i > destination_i;
            3'd5: pass_o = source_i != destination_i;
            3'd6: pass_o = source_i >= destination_i;
            3'd7: pass_o = 1'b1;
            default: pass_o = 1'b0;
        endcase
    end
endmodule
