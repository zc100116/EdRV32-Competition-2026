// File: edrv32_fpga_probe_gpu2_pixel_top.v
// Spec: gpu-v2-spec 2.9/2.10; G-RP full pixel path PDS calibration.
// Description: LFSR fragments, immutable state epochs, initialized tile and full readback.
//              Every output is registered before reduction to one observation pin.
// Clock domain: clk_gpu, directly supplied at clk_i; 220 MHz constraint.
module edrv32_fpga_probe_gpu2_pixel_top #(
    parameter COLOR_BITS = 16,
    parameter DEPTH_BITS = 16
) (
    // Probe clock and control/LFSR reset.
    input wire clk_i,
    input wire rst_n_i,

    // Registered observation of all path outputs.
    output reg fold_o
);
    localparam S_INIT = 3'd0;
    localparam S_STATE = 3'd1;
    localparam S_PREPARE = 3'd2;
    localparam S_RUN = 3'd3;
    localparam S_DRAIN = 3'd4;
    localparam S_READ = 3'd5;
    localparam S_READ_TAIL = 3'd6;
    reg [2:0] state_r;
    reg [10:0] maintenance_addr_r;
    reg [5:0] accepted_r;
    wire [31:0] stim_w [0:13];
    wire ready_w;
    wire valid_w;
    wire quiet_w;
    wire [1:0] passed_w;
    wire [2*COLOR_BITS-1:0] color_w;
    wire [2*DEPTH_BITS-1:0] depth_w;
    wire [15:0] stencil_w;
    wire [63:0] tex0_w;
    wire [63:0] tex1_w;
    wire [47:0] fragment_depth_w;
    wire [25:0] fog_factor_w;
    wire [15:0] coverage_w;
    wire maintenance_w;
    reg env0_enable_r;
    reg env1_enable_r;
    reg [2:0] env0_base_format_r;
    reg [2:0] env1_base_format_r;
    reg [2:0] env0_mode_r;
    reg [2:0] env1_mode_r;
    reg [31:0] env0_constant_r;
    reg [31:0] env1_constant_r;
    reg [30:0] env0_combine_r;
    reg [30:0] env1_combine_r;
    reg fog_enable_r;
    reg [23:0] fog_color_r;
    reg [31:0] unused_flags_r;
    reg [7:0] alpha_reference_r;
    reg [29:0] stencil_r;
    reg [13:0] operations_r;
    reg rgba8_r;
    reg depth24_r;
    (* keep = "true", syn_preserve = 1 *) reg [2*COLOR_BITS-1:0] color_observed_r;
    (* keep = "true", syn_preserve = 1 *) reg [2*DEPTH_BITS-1:0] depth_observed_r;
    (* keep = "true", syn_preserve = 1 *) reg [15:0] stencil_observed_r;
    (* keep = "true", syn_preserve = 1 *) reg [1:0] passed_observed_r;
    (* keep = "true", syn_preserve = 1 *) reg ready_observed_r;
    (* keep = "true", syn_preserve = 1 *) reg quiet_observed_r;
    reg fold_r;
    genvar stream;
    genvar lane;

    function [3:0] source_factor;
        input [3:0] selector_i;
        begin
            source_factor = 4'd0;
            case (selector_i)
                4'd0, 4'd1, 4'd4, 4'd5, 4'd6, 4'd7, 4'd8, 4'd9, 4'd10:
                    source_factor = selector_i;
                default: source_factor = 4'd0;
            endcase
        end
    endfunction
    function [3:0] destination_factor;
        input [3:0] selector_i;
        begin
            destination_factor = 4'd0;
            case (selector_i)
                4'd0, 4'd1, 4'd2, 4'd3, 4'd6, 4'd7, 4'd8, 4'd9:
                    destination_factor = selector_i;
                default: destination_factor = 4'd0;
            endcase
        end
    endfunction
    function [2:0] env_mode;
        input [2:0] selector_i;
        begin
            env_mode = selector_i < 3'd6 ? selector_i : 3'd0;
        end
    endfunction
    function [2:0] base_format;
        input [2:0] selector_i;
        input [2:0] mode_i;
        begin
            base_format = selector_i < 3'd5 ? selector_i : 3'd4;
            if (mode_i == 3'd1) base_format = selector_i[0] ? 3'd4 : 3'd3;
        end
    endfunction
    function [2:0] stencil_operation;
        input [2:0] selector_i;
        begin
            stencil_operation = selector_i < 3'd6 ? selector_i : 3'd0;
        end
    endfunction

    // Each probe sample is issued on a ready edge, so no unaccepted payload is pending.
    assign valid_w = state_r == S_RUN && ready_w;
    assign maintenance_w = state_r == S_INIT || state_r == S_READ || state_r == S_READ_TAIL;
    generate
        for (stream = 0; stream < 14; stream = stream + 1) begin : g_stimulus
            localparam SEED = 32'h1234abcd ^ (32'h9e3779b9 * stream);
            (* keep = "true", syn_preserve = 1 *) reg [31:0] word_r;
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) word_r <= SEED;
                else word_r <= {word_r[30:0], word_r[31] ^ word_r[21] ^ word_r[1] ^ word_r[0]};
            end
            assign stim_w[stream] = word_r;
        end
        for (lane = 0; lane < 2; lane = lane + 1) begin : g_payload
            reg [31:0] tex0_expanded_w;
            reg [31:0] tex1_expanded_w;
            reg [31:0] tex0_r;
            reg [31:0] tex1_r;
            reg [23:0] fragment_depth_r;
            reg [12:0] factor_r;
            reg [7:0] coverage_r;
            wire [31:0] raw0_w;
            wire [31:0] raw1_w;
            assign raw0_w = stim_w[lane*7+1];
            assign raw1_w = stim_w[lane*7+2];
            always @(*) begin
                tex0_expanded_w = raw0_w;
                tex1_expanded_w = raw1_w;
                case (env0_base_format_r)
                    3'd0: tex0_expanded_w = {raw0_w[31:24], 24'b0};
                    3'd1: tex0_expanded_w = {8'hff, raw0_w[7:0], raw0_w[7:0], raw0_w[7:0]};
                    3'd2: tex0_expanded_w = {raw0_w[31:24],
                        raw0_w[7:0], raw0_w[7:0], raw0_w[7:0]};
                    3'd3: tex0_expanded_w = {8'hff, raw0_w[23:0]};
                    default: tex0_expanded_w = raw0_w;
                endcase
                begin
                    case (env1_base_format_r)
                        3'd0: tex1_expanded_w = {raw1_w[31:24], 24'b0};
                        3'd1: tex1_expanded_w = {8'hff, raw1_w[7:0], raw1_w[7:0], raw1_w[7:0]};
                        3'd2: tex1_expanded_w = {raw1_w[31:24],
                            raw1_w[7:0], raw1_w[7:0], raw1_w[7:0]};
                        3'd3: tex1_expanded_w = {8'hff, raw1_w[23:0]};
                        default: tex1_expanded_w = raw1_w;
                    endcase
                end
            end
            // Legalization is captured before the path boundary; state is stable in RUN.
            always @(posedge clk_i) begin
                tex0_r <= env0_enable_r ? tex0_expanded_w : 32'b0;
                tex1_r <= env1_enable_r ? tex1_expanded_w : 32'b0;
                fragment_depth_r <= DEPTH_BITS == 24 && depth24_r ?
                    stim_w[lane*7+3][23:0] : {8'b0, stim_w[lane*7+3][15:0]};
                factor_r <= stim_w[lane*7+4][12] ? 13'd4096 :
                    {1'b0, stim_w[lane*7+4][11:0]};
                coverage_r <= stim_w[lane*7+3][31:24] == 8'b0 ?
                    8'hff : stim_w[lane*7+3][31:24];
            end
            assign tex0_w[lane*32 +: 32] = tex0_r;
            assign tex1_w[lane*32 +: 32] = tex1_r;
            assign fragment_depth_w[lane*24 +: 24] = fragment_depth_r;
            assign fog_factor_w[lane*13 +: 13] = factor_r;
            assign coverage_w[lane*8 +: 8] = coverage_r;
        end
    endgenerate

    // Capture one immutable pixel-state epoch, then arm the expanded texture inputs.
    always @(posedge clk_i) begin
        if (state_r == S_STATE) begin
            env0_enable_r <= stim_w[5][11];
            env1_enable_r <= stim_w[12][2];
            env0_mode_r <= env_mode(stim_w[5][17:15]);
            env1_mode_r <= env_mode(stim_w[12][8:6]);
            env0_base_format_r <= base_format(stim_w[5][14:12], env_mode(stim_w[5][17:15]));
            env1_base_format_r <= base_format(stim_w[12][5:3], env_mode(stim_w[12][8:6]));
            env0_constant_r <= stim_w[6];
            env1_constant_r <= stim_w[13];
            env0_combine_r <= {
                stim_w[4][30:29] == 2'd3 ? 2'd2 : stim_w[4][30:29],
                stim_w[4][28:27] == 2'd3 ? 2'd2 : stim_w[4][28:27],
                stim_w[4][26:6], env_mode(stim_w[4][5:3]), stim_w[4][2:0]};
            env1_combine_r <= {
                stim_w[11][30:29] == 2'd3 ? 2'd2 : stim_w[11][30:29],
                stim_w[11][28:27] == 2'd3 ? 2'd2 : stim_w[11][28:27],
                stim_w[11][26:6], env_mode(stim_w[11][5:3]), stim_w[11][2:0]};
            fog_enable_r <= stim_w[5][18];
            fog_color_r <= stim_w[12][31:8];
            unused_flags_r <= stim_w[6];
            alpha_reference_r <= stim_w[13][7:0];
            stencil_r <= {stencil_operation(stim_w[5][21:19]), stim_w[12][15:8],
                stim_w[12][23:16], stim_w[13][15:8], stim_w[5][24:22]};
            operations_r <= {destination_factor(stim_w[5][31:28]),
                source_factor(stim_w[13][19:16]), stencil_operation(stim_w[13][22:20]),
                stencil_operation(stim_w[13][25:23])};
            rgba8_r <= COLOR_BITS == 32 && stim_w[5][25];
            depth24_r <= DEPTH_BITS == 24 && stim_w[5][26];
        end
    end

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            state_r <= S_INIT;
            maintenance_addr_r <= 11'b0;
            accepted_r <= 6'b0;
        end else begin
            case (state_r)
                S_INIT: begin
                    if (maintenance_addr_r == 11'd2047) begin
                        maintenance_addr_r <= 11'b0;
                        state_r <= S_STATE;
                    end else maintenance_addr_r <= maintenance_addr_r + 11'd1;
                end
                S_STATE: begin
                    accepted_r <= 6'b0;
                    state_r <= S_PREPARE;
                end
                S_PREPARE: state_r <= S_RUN;
                S_RUN: if (valid_w) begin
                    accepted_r <= accepted_r + 6'd1;
                    if (accepted_r == 6'd63) state_r <= S_DRAIN;
                end
                S_DRAIN: if (quiet_w) begin
                    maintenance_addr_r <= 11'b0;
                    state_r <= S_READ;
                end
                S_READ: begin
                    if (maintenance_addr_r == 11'd2047) begin
                        maintenance_addr_r <= 11'b0;
                        state_r <= S_READ_TAIL;
                    end else maintenance_addr_r <= maintenance_addr_r + 11'd1;
                end
                S_READ_TAIL: state_r <= S_INIT;
                default: begin end
            endcase
        end
    end

    edrv32_gpu2_pix_path #(
        .COLOR_BITS(COLOR_BITS),
        .DEPTH_BITS(DEPTH_BITS)
    ) u_path (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .state_update_i(state_r == S_STATE),
        .stop_i(1'b0),
        .valid_i(valid_w),
        .ready_o(ready_w),
        .pair_addr_i(stim_w[5][10:0]),
        .lane_valid_i(stim_w[12][1:0] == 2'b00 ? 2'b11 : stim_w[12][1:0]),
        .depth_i(fragment_depth_w),
        .primary_i({stim_w[7], stim_w[0]}),
        .tex0_i(tex0_w),
        .tex1_i(tex1_w),
        .fog_factor_i(fog_factor_w),
        .coverage_i(coverage_w),
        .env0_enable_i(env0_enable_r),
        .env0_base_format_i(env0_base_format_r),
        .env0_mode_i(env0_mode_r),
        .env0_constant_i(env0_constant_r),
        .env0_combine_i(env0_combine_r),
        .env1_enable_i(env1_enable_r),
        .env1_base_format_i(env1_base_format_r),
        .env1_mode_i(env1_mode_r),
        .env1_constant_i(env1_constant_r),
        .env1_combine_i(env1_combine_r),
        .fog_enable_i(fog_enable_r),
        .fog_color_i(fog_color_r),
        .rgba8_i(rgba8_r),
        .depth24_i(depth24_r),
        .alpha_enable_i(unused_flags_r[11]),
        .alpha_function_i(unused_flags_r[24:22]),
        .alpha_reference_i(alpha_reference_r),
        .stencil_enable_i(unused_flags_r[14]),
        .stencil_function_i(stencil_r[2:0]),
        .stencil_reference_i(stencil_r[10:3]),
        .stencil_read_mask_i(stencil_r[18:11]),
        .stencil_write_mask_i(stencil_r[26:19]),
        .stencil_fail_i(stencil_r[29:27]),
        .depth_fail_i(operations_r[2:0]),
        .depth_pass_i(operations_r[5:3]),
        .depth_enable_i(unused_flags_r[12]),
        .depth_function_i(unused_flags_r[27:25]),
        .depth_mask_i(unused_flags_r[13]),
        .blend_enable_i(unused_flags_r[15]),
        .source_factor_i(operations_r[9:6]),
        .destination_factor_i(operations_r[13:10]),
        .logic_enable_i(unused_flags_r[16]),
        .logic_operation_i(unused_flags_r[31:28]),
        .color_mask_i(unused_flags_r[21:18]),
        .maintenance_i(maintenance_w),
        .maintenance_wr_en_i(state_r == S_INIT && rst_n_i),
        .maintenance_wr_addr_i(maintenance_addr_r),
        .maintenance_wr_color_i({2*COLOR_BITS{1'b0}}),
        .maintenance_wr_depth_i({2*DEPTH_BITS{1'b0}}),
        .maintenance_wr_stencil_i(16'b0),
        .maintenance_rd_en_i(state_r == S_READ),
        .maintenance_rd_addr_i(maintenance_addr_r),
        .maintenance_rd_color_o(color_w),
        .maintenance_rd_depth_o(depth_w),
        .maintenance_rd_stencil_o(stencil_w),
        .quiet_o(quiet_w),
        .passed_o(passed_w)
    );
    // Full-width registered observations preserve every RAM and status output boundary.
    always @(posedge clk_i) begin
        color_observed_r <= color_w;
        depth_observed_r <= depth_w;
        stencil_observed_r <= stencil_w;
        passed_observed_r <= passed_w;
        ready_observed_r <= ready_w;
        quiet_observed_r <= quiet_w;
        fold_r <= (^color_observed_r) ^ (^depth_observed_r) ^ (^stencil_observed_r) ^
            (^passed_observed_r) ^ ready_observed_r ^ quiet_observed_r;
        fold_o <= fold_r;
    end
endmodule
