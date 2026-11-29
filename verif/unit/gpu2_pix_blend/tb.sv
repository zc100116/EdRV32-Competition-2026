// File: tb.sv
// Spec: gpu-v2-spec 2.9; VT14/VT15.
// Description: Python v2 vectors, full-rate input stream and exact target comparison.
// Clock domain: clk_gpu.
module tb;
    reg clk = 0;
    always #5 clk = ~clk;
    reg rst_n = 0;
    reg valid = 0;
    reg [31:0] source;
    reg [31:0] destination;
    reg rgba8;
    reg enable;
    reg [3:0] source_factor;
    reg [3:0] destination_factor;
    wire result_valid;
    wire [31:0] result_color;
    reg [31:0] expected [0:16383];
    integer sent = 0;
    integer received = 0;
    integer fd;
    integer fields;
    reg [31:0] reference_color;
    string vector_path;
    edrv32_gpu2_pix_blend u_dut (
        .clk_i(clk),
        .rst_n_i(rst_n),
        .valid_i(valid),
        .valid_o(result_valid),
        .source_i(source),
        .destination_i(destination),
        .rgba8_i(rgba8),
        .enable_i(enable),
        .source_factor_i(source_factor),
        .destination_factor_i(destination_factor),
        .color_o(result_color)
    );
    always @(posedge clk) begin
        #1;
        if (result_valid) begin
            if (received >= sent || result_color !== expected[received])
                $fatal(1, "FAIL blend vector=%0d expected=%08x got=%08x time=%0t",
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
            fields = $fscanf(fd, "%h %h %h %h %h %h %h\n", source, destination, rgba8, enable, source_factor, destination_factor,
                              reference_color);
            if (fields != 7) $fatal(1, "invalid vector fields=%0d", fields);
            expected[sent] = reference_color;
            sent = sent + 1;
            valid = 1;
            @(negedge clk);
        end
        valid = 0;
        repeat (10) @(negedge clk);
        if (received != sent) $fatal(1, "FAIL blend sent=%0d received=%0d", sent, received);
        $display("PASS blend vectors=%0d II=1 latency=8 sampling edges", received);
        $finish;
    end
endmodule
