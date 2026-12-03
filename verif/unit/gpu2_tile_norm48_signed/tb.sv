// File: tb.sv
// Spec: gpu-v2-spec 2.6; C10 testplan N10/S10.
// Description: Original integer-model vectors, continuous input, exact 2/4-edge checking.
// Clock domain: clk_gpu test clock.
module tb;
    reg clk;
    always #5 clk = ~clk;

    reg frame_sign = 1'b0;
    reg signed [80:0] coeff = 81'd0;
    reg [11:0] exp = 12'd0;
    wire norm_sign;
    wire [46:0] norm_mag;
    wire [11:0] norm_exp;
    edrv32_gpu2_tile_norm48_signed u_norm (
        .clk_i(clk),
        .frame_sign_i(frame_sign),
        .coeff_i(coeff),
        .exp_i(exp),
        .sign_o(norm_sign),
        .mag_o(norm_mag),
        .exp_o(norm_exp)
    );
    reg a_sign = 1'b0;
    reg [46:0] a_mag = 47'd0;
    reg [11:0] a_exp = 12'd0;
    reg b_sign = 1'b0;
    reg [46:0] b_mag = 47'd0;
    reg [11:0] b_exp = 12'd0;
    wire plus_sign;
    wire [46:0] plus_mag;
    wire [11:0] plus_exp;
    wire [5:0] plus_len;
    edrv32_gpu2_tile_plus48 u_plus (
        .clk_i(clk),
        .a_sign_i(a_sign),
        .a_mag_i(a_mag),
        .a_exp_i(a_exp),
        .b_sign_i(b_sign),
        .b_mag_i(b_mag),
        .b_exp_i(b_exp),
        .sign_o(plus_sign),
        .mag_o(plus_mag),
        .exp_o(plus_exp),
        .len_o(plus_len)
    );

    // N10 has a frozen finite set; each entry includes its independently computed result.
    reg [80:0] coeffs [0:255];
    reg [11:0] exps [0:255];
    reg frames [0:255];
    reg norm_signs [0:255];
    reg [46:0] norm_mags [0:255];
    reg [11:0] norm_exps [0:255];
    reg a_signs [0:15];
    reg [46:0] a_mags [0:15];
    reg [11:0] a_exps [0:15];
    reg b_signs [0:15];
    reg [46:0] b_mags [0:15];
    reg [11:0] b_exps [0:15];
    reg plus_signs [0:15];
    reg [46:0] plus_mags [0:15];
    reg [11:0] plus_exps [0:15];
    reg [5:0] plus_lens [0:15];
    string dir;
    integer fd;
    integer fields;
    integer norm_count;
    integer plus_count;
    integer i;
    integer j;
    initial begin
        clk = 1'b0;
        if (!$value$plusargs("DIR=%s", dir)) $fatal(1, "FAIL missing DIR");
        fd = $fopen({dir, "/norm.txt"}, "r");
        if (fd == 0) $fatal(1, "FAIL open norm vectors");
        fields = $fscanf(fd, "%d\n", norm_count);
        if (fields != 1) $fatal(1, "FAIL norm header");
        for (i = 0; i < norm_count; i = i + 1) begin
            fields = $fscanf(fd, "%h %h %h %h %h %h\n",
                coeffs[i], exps[i], frames[i], norm_signs[i], norm_mags[i], norm_exps[i]);
            if (fields != 6) $fatal(1, "FAIL norm vector %0d", i);
        end
        $fclose(fd);
        fd = $fopen({dir, "/plus.txt"}, "r");
        if (fd == 0) $fatal(1, "FAIL open plus vectors");
        fields = $fscanf(fd, "%d\n", plus_count);
        if (fields != 1) $fatal(1, "FAIL plus header");
        for (i = 0; i < plus_count; i = i + 1) begin
            fields = $fscanf(fd, "%h %h %h %h %h %h %h %h %h %h\n",
                a_signs[i], a_mags[i], a_exps[i], b_signs[i], b_mags[i], b_exps[i],
                plus_signs[i], plus_mags[i], plus_exps[i], plus_lens[i]);
            if (fields != 10) $fatal(1, "FAIL plus vector %0d", i);
        end
        $fclose(fd);

        for (i = 0; i < norm_count + 1; i = i + 1) begin
            @(negedge clk);
            if (i < norm_count) begin
                coeff = coeffs[i];
                exp = exps[i];
                frame_sign = frames[i];
            end
            @(posedge clk);
            #1;
            if (i >= 1) begin
                j = i - 1;
                if ({norm_sign, norm_mag, norm_exp} !==
                    {norm_signs[j], norm_mags[j], norm_exps[j]})
                    $fatal(1, "FAIL N10 vector=%0d time=%0t got=%h expected=%h",
                        j, $time, {norm_sign, norm_mag, norm_exp},
                        {norm_signs[j], norm_mags[j], norm_exps[j]});
            end
        end
        for (i = 0; i < plus_count + 3; i = i + 1) begin
            @(negedge clk);
            if (i < plus_count) begin
                a_sign = a_signs[i];
                a_mag = a_mags[i];
                a_exp = a_exps[i];
                b_sign = b_signs[i];
                b_mag = b_mags[i];
                b_exp = b_exps[i];
            end
            @(posedge clk);
            #1;
            if (i >= 3) begin
                j = i - 3;
                if ({plus_sign, plus_mag, plus_exp, plus_len} !==
                    {plus_signs[j], plus_mags[j], plus_exps[j], plus_lens[j]})
                    $fatal(1, "FAIL S10 vector=%0d time=%0t got=%h expected=%h",
                        j, $time, {plus_sign, plus_mag, plus_exp, plus_len},
                        {plus_signs[j], plus_mags[j], plus_exps[j], plus_lens[j]});
            end
        end
        $display("PASS N10=%0d latency=2 II1 S10=%0d latency=4 II1", norm_count, plus_count);
        $finish;
    end
endmodule
