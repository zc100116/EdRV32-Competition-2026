// File: edrv32_gpu2_pix_logic.v
// Spec: gpu-v2-spec 2.9 steps 7-8.
// Description: Sixteen bitwise operations on the stored target representation.
// Clock domain: combinational in clk_gpu.
module edrv32_gpu2_pix_logic (
    // Quantized source, stored destination and GL opcode.
    input wire [31:0] source_i,
    input wire [31:0] destination_i,
    input wire [3:0] operation_i,
    output reg [31:0] value_o
);
    always @(*) begin
        value_o = source_i;
        case (operation_i)
            4'd0: value_o = 32'b0;
            4'd1: value_o = source_i & destination_i;
            4'd2: value_o = source_i & ~destination_i;
            4'd3: value_o = source_i;
            4'd4: value_o = ~source_i & destination_i;
            4'd5: value_o = destination_i;
            4'd6: value_o = source_i ^ destination_i;
            4'd7: value_o = source_i | destination_i;
            4'd8: value_o = ~(source_i | destination_i);
            4'd9: value_o = ~(source_i ^ destination_i);
            4'd10: value_o = ~destination_i;
            4'd11: value_o = source_i | ~destination_i;
            4'd12: value_o = ~source_i;
            4'd13: value_o = ~source_i | destination_i;
            4'd14: value_o = ~(source_i & destination_i);
            4'd15: value_o = 32'hffffffff;
            default: value_o = source_i;
        endcase
    end
endmodule
