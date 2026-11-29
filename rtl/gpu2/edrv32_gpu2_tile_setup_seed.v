// File: edrv32_gpu2_tile_setup_seed.v
// Spec: gpu-v2-spec 2.6.2; unit-interfaces 5, T-local RCP64 copy.
// Description: Frozen SFU RCP64 FP32 significands converted exactly to Q31.
//              All seeds have FP exponent -1; no cross-package seed port.
// Clock domain: combinational clk_gpu datapath.
module edrv32_gpu2_tile_setup_seed (
    // Normalized area fraction selects one of 64 seed constants.
    input wire [5:0] index_i,
    output wire [31:0] seed_o
);
    reg [23:0] mantissa_w;
    always @(*) begin
        mantissa_w = 24'b0;
        case (index_i)
            6'd0: mantissa_w = 24'hfe03f8;
            6'd1: mantissa_w = 24'hfa232d;
            6'd2: mantissa_w = 24'hf6603e;
            6'd3: mantissa_w = 24'hf2b9d6;
            6'd4: mantissa_w = 24'hef2eb7;
            6'd5: mantissa_w = 24'hebbdb3;
            6'd6: mantissa_w = 24'he865ac;
            6'd7: mantissa_w = 24'he52598;
            6'd8: mantissa_w = 24'he1fc78;
            6'd9: mantissa_w = 24'hdee95c;
            6'd10: mantissa_w = 24'hdbeb62;
            6'd11: mantissa_w = 24'hd901b2;
            6'd12: mantissa_w = 24'hd62b81;
            6'd13: mantissa_w = 24'hd3680d;
            6'd14: mantissa_w = 24'hd0b6a0;
            6'd15: mantissa_w = 24'hce168a;
            6'd16: mantissa_w = 24'hcb8728;
            6'd17: mantissa_w = 24'hc907da;
            6'd18: mantissa_w = 24'hc6980c;
            6'd19: mantissa_w = 24'hc43730;
            6'd20: mantissa_w = 24'hc1e4bc;
            6'd21: mantissa_w = 24'hbfa030;
            6'd22: mantissa_w = 24'hbd6910;
            6'd23: mantissa_w = 24'hbb3ee7;
            6'd24: mantissa_w = 24'hb92144;
            6'd25: mantissa_w = 24'hb70fbb;
            6'd26: mantissa_w = 24'hb509e7;
            6'd27: mantissa_w = 24'hb30f63;
            6'd28: mantissa_w = 24'hb11fd4;
            6'd29: mantissa_w = 24'haf3ade;
            6'd30: mantissa_w = 24'had602b;
            6'd31: mantissa_w = 24'hab8f6a;
            6'd32: mantissa_w = 24'ha9c84a;
            6'd33: mantissa_w = 24'ha80a81;
            6'd34: mantissa_w = 24'ha655c4;
            6'd35: mantissa_w = 24'ha4a9cf;
            6'd36: mantissa_w = 24'ha3065e;
            6'd37: mantissa_w = 24'ha16b31;
            6'd38: mantissa_w = 24'h9fd80a;
            6'd39: mantissa_w = 24'h9e4cad;
            6'd40: mantissa_w = 24'h9cc8e1;
            6'd41: mantissa_w = 24'h9b4c70;
            6'd42: mantissa_w = 24'h99d723;
            6'd43: mantissa_w = 24'h9868c8;
            6'd44: mantissa_w = 24'h97012e;
            6'd45: mantissa_w = 24'h95a025;
            6'd46: mantissa_w = 24'h944581;
            6'd47: mantissa_w = 24'h92f114;
            6'd48: mantissa_w = 24'h91a2b4;
            6'd49: mantissa_w = 24'h905a38;
            6'd50: mantissa_w = 24'h8f177a;
            6'd51: mantissa_w = 24'h8dda52;
            6'd52: mantissa_w = 24'h8ca29c;
            6'd53: mantissa_w = 24'h8b7034;
            6'd54: mantissa_w = 24'h8a42f8;
            6'd55: mantissa_w = 24'h891ac7;
            6'd56: mantissa_w = 24'h87f781;
            6'd57: mantissa_w = 24'h86d905;
            6'd58: mantissa_w = 24'h85bf37;
            6'd59: mantissa_w = 24'h84a9fa;
            6'd60: mantissa_w = 24'h839930;
            6'd61: mantissa_w = 24'h828cc0;
            6'd62: mantissa_w = 24'h81848e;
            6'd63: mantissa_w = 24'h808081;
            default: begin end
        endcase
    end
    assign seed_o = {1'b0, mantissa_w, 7'b0};
endmodule
