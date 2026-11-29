// File: tb.sv
// Spec: gpu-v2-spec 2.9; VT14/VT15.
// Description: Python v2 vectors, full-rate input stream and exact target comparison.
// Clock domain: clk_gpu.
module tb;
    reg clk = 0;
    always #5 clk = ~clk;
    reg rst_n = 0;
    reg valid = 0;
    reg [31:0] color;
    reg enable;
    reg [12:0] factor;
    reg [23:0] fog;
    reg [7:0] coverage;
    wire result_valid;
    wire [31:0] result_color;
    reg [31:0] expected [0:16383];
    integer sent = 0;
    integer received = 0;
    integer fd;
    integer fields;
    reg [31:0] reference_color;
    string vector_path;
    edrv32_gpu2_pix_fog u_dut (
        .clk_i(clk),
        .rst_n_i(rst_n),
        .flush_i(1'b0),
        .valid_i(valid),
        .valid_o(result_valid),
        .color_i(color),
        .enable_i(enable),
        .factor_i(factor),
        .fog_i(fog),
        .coverage_i(coverage),
        .color_o(result_color)
    );
    always @(posedge clk) begin
        #1;
        if (result_valid) begin
            if (received >= sent || result_color !== expected[received])
                $fatal(1, "FAIL fog vector=%0d expected=%08x got=%08x time=%0t",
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
            fields = $fscanf(fd, "%h %h %h %h %h %h\n", color, enable, factor, fog, coverage, reference_color);
            if (fields != 6) $fatal(1, "invalid vector fields=%0d", fields);
            expected[sent] = reference_color;
            sent = sent + 1;
            valid = 1;
            @(negedge clk);
        end
        valid = 0;
        repeat (7) @(negedge clk);
        if (received != sent) $fatal(1, "FAIL fog sent=%0d received=%0d", sent, received);
        $display("PASS fog vectors=%0d II=1 latency=5 sampling edges", received);
        $finish;
    end
endmodule
