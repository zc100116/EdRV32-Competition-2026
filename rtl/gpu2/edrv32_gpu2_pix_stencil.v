// File: edrv32_gpu2_pix_stencil.v
// Spec: gpu-v2-spec 2.9 steps 3-5.
// Description: Saturating stencil operation and bitwise write-mask merge.
// Clock domain: combinational in clk_gpu.
module edrv32_gpu2_pix_stencil (
    // Stored value, selected operation and captured state.
    input wire [7:0] stored_i,
    input wire [2:0] operation_i,
    input wire [7:0] reference_i,
    input wire [7:0] mask_i,
    output wire [7:0] value_o
);
    reg [7:0] operation_w;
    always @(*) begin
        operation_w = stored_i;
        case (operation_i)
            3'd0: operation_w = stored_i;
            3'd1: operation_w = 8'b0;
            3'd2: operation_w = reference_i;
            3'd3: operation_w = stored_i == 8'hff ? stored_i : stored_i + 8'd1;
            3'd4: operation_w = stored_i == 8'b0 ? stored_i : stored_i - 8'd1;
            3'd5: operation_w = ~stored_i;
            default: operation_w = stored_i;
        endcase
    end
    assign value_o = (stored_i & ~mask_i) | (operation_w & mask_i);
endmodule
