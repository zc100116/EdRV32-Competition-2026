// File: edrv32_gpu2_pix_env_args.v
// Spec: gpu-v2-spec 2.9; immutable environment state.
// Description: Normalize legacy modes and COMBINE to three byte arguments per channel.
//              Source selectors are compact codes for the independent byte-pick network.
// Clock domain: combinational.
module edrv32_gpu2_pix_env_args (
    input wire [31:0] previous_i,
    input wire [31:0] texture_i,
    input wire [31:0] primary_i,
    input wire [31:0] constant_i,
    input wire enable_i,
    input wire [2:0] base_format_i,
    input wire [2:0] mode_i,
    input wire [30:0] combine_i,
    output wire [95:0] arguments_o,
    output wire [11:0] functions_o,
    output wire dot_o,
    output wire [3:0] scale_o
);
    genvar c;
    assign dot_o = enable_i && mode_i == 3'd5 && combine_i[2:1] == 2'b11;
    assign scale_o = enable_i && mode_i == 3'd5 ?
        {combine_i[30:29], combine_i[28:27]} : 4'b0;
    generate
        for (c = 0; c < 4; c = c + 1) begin : g_channel
            wire [11:0] selectors_w;
            wire [2:0] invert_w;
            edrv32_gpu2_pix_env_config #(.CHANNEL(c)) u_config (
                .enable_i(enable_i),
                .base_format_i(base_format_i),
                .mode_i(mode_i),
                .combine_i(combine_i),
                .selectors_o(selectors_w),
                .invert_o(invert_w),
                .functions_o(functions_o[c*3 +: 3])
            );
            edrv32_gpu2_pix_env_pick u_pick (
                .previous_i({previous_i[31:24], previous_i[c*8 +: 8]}),
                .texture_i({texture_i[31:24], texture_i[c*8 +: 8]}),
                .primary_i({primary_i[31:24], primary_i[c*8 +: 8]}),
                .constant_i({constant_i[31:24], constant_i[c*8 +: 8]}),
                .selectors_i(selectors_w),
                .invert_i(invert_w),
                .arguments_o(arguments_o[c*24 +: 24])
            );
        end
    endgenerate
endmodule
