// File: tb.sv
// Spec: gpu-v2-spec 2.9 steps 2-8; VT15.
// Description: Direct Python v2 comparisons for ordered tests, stencil and all logic ops.
// Clock domain: combinational.
module tb;
    reg [7:0] alpha;
    reg [23:0] depth;
    reg [23:0] stored_depth;
    reg [7:0] stored_stencil;
    reg [31:0] flags;
    reg [7:0] alpha_reference;
    reg [31:0] stencil_state;
    reg [31:0] operations;
    reg [31:0] source_color;
    reg [31:0] destination_color;
    wire color_pass;
    wire [23:0] depth_result;
    wire [7:0] stencil_result;
    wire [31:0] logic_result;
    reg expected_pass;
    reg [23:0] expected_depth;
    reg [7:0] expected_stencil;
    reg [31:0] expected_logic;
    integer fd;
    integer fields;
    integer count = 0;
    string vector_path;

    edrv32_gpu2_pix_tests u_tests (
        .alpha_i(alpha),
        .depth_i(depth),
        .stored_depth_i(stored_depth),
        .stored_stencil_i(stored_stencil),
        .alpha_enable_i(flags[11]),
        .alpha_function_i(flags[24:22]),
        .alpha_reference_i(alpha_reference),
        .stencil_enable_i(flags[14]),
        .stencil_function_i(stencil_state[2:0]),
        .stencil_reference_i(stencil_state[10:3]),
        .stencil_read_mask_i(stencil_state[18:11]),
        .stencil_write_mask_i(stencil_state[26:19]),
        .stencil_fail_i(stencil_state[29:27]),
        .depth_fail_i(operations[2:0]),
        .depth_pass_i(operations[5:3]),
        .depth_enable_i(flags[12]),
        .depth_function_i(flags[27:25]),
        .depth_mask_i(flags[13]),
        .color_pass_o(color_pass),
        .depth_o(depth_result),
        .stencil_o(stencil_result)
    );
    edrv32_gpu2_pix_logic u_logic (
        .source_i(source_color),
        .destination_i(destination_color),
        .operation_i(flags[31:28]),
        .value_o(logic_result)
    );
    initial begin
        if (!$value$plusargs("VECTORS=%s", vector_path)) $fatal(1, "VECTORS required");
        fd = $fopen(vector_path, "r");
        if (fd == 0) $fatal(1, "cannot open vectors");
        while (!$feof(fd)) begin
            fields = $fscanf(fd, "%h %h %h %h %h %h %h %h %h %h %h %h %h %h\n",
                alpha, depth, stored_depth, stored_stencil, flags, alpha_reference,
                stencil_state, operations, source_color, destination_color,
                expected_pass, expected_depth, expected_stencil, expected_logic);
            if (fields != 14) $fatal(1, "invalid vector fields=%0d", fields);
            #1;
            if ({color_pass, depth_result, stencil_result, logic_result} !==
                {expected_pass, expected_depth, expected_stencil, expected_logic})
                $fatal(1, "FAIL ops vector=%0d expected=%h/%h/%h/%h got=%h/%h/%h/%h",
                    count, expected_pass, expected_depth, expected_stencil, expected_logic,
                    color_pass, depth_result, stencil_result, logic_result);
            count = count + 1;
        end
        $display("PASS ops vectors=%0d compares=8 stencil_ops=6 logic=16", count);
        $finish;
    end
endmodule
