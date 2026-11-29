// File: tb.sv
// Spec: gpu-v2-spec 2.9; VT14.
// Description: Sustained II1 stream compared against the Python v2 environment model.
// Clock domain: clk_gpu.
module tb;
    reg clk = 0;
    always #5 clk = ~clk;
    reg rst_n = 0;
    reg valid = 0;
    reg [31:0] previous_color;
    reg [31:0] texture_color;
    reg [31:0] primary_color;
    reg [31:0] constant_color;
    reg enabled;
    reg [2:0] base_format;
    reg [2:0] mode;
    reg [30:0] control;
    wire result_valid;
    wire [31:0] result_color;
    reg [31:0] expected [0:16383];
    integer sent = 0;
    integer received = 0;
    integer fd;
    integer fields;
    reg [31:0] reference_color;
    string vector_path;

    edrv32_gpu2_pix_env u_dut (
        .clk_i(clk),
        .rst_n_i(rst_n),
        .flush_i(1'b0),
        .valid_i(valid),
        .valid_o(result_valid),
        .previous_i(previous_color),
        .texture_i(texture_color),
        .primary_i(primary_color),
        .constant_i(constant_color),
        .enable_i(enabled),
        .base_format_i(base_format),
        .mode_i(mode),
        .combine_i(control),
        .color_o(result_color)
    );
    always @(posedge clk) begin
        #1;
        if (result_valid) begin
            if (received >= sent || result_color !== expected[received])
                $fatal(1, "FAIL env vector=%0d expected=%08x got=%08x time=%0t",
                       received, expected[received], result_color, $time);
            received = received + 1;
        end
    end
    initial begin
        if (!$value$plusargs("VECTORS=%s", vector_path)) $fatal(1, "VECTORS required");
        fd = $fopen(vector_path, "r");
        if (fd == 0) $fatal(1, "cannot open vectors");
        repeat (3) @(negedge clk);
        rst_n = 1;
        while (!$feof(fd)) begin
            fields = $fscanf(fd, "%h %h %h %h %h %h %h %h %h\n", previous_color,
                              texture_color, primary_color, constant_color, enabled,
                              base_format, mode, control, reference_color);
            if (fields != 9) $fatal(1, "invalid vector fields=%0d", fields);
            expected[sent] = reference_color;
            sent = sent + 1;
            valid = 1;
            @(negedge clk);
        end
        valid = 0;
        repeat (11) @(negedge clk);
        if (received != sent) $fatal(1, "FAIL env sent=%0d received=%0d", sent, received);
        $display("PASS env vectors=%0d II=1 latency=10 sampling edges", received);
        $finish;
    end
endmodule
