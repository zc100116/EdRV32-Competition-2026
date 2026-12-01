// File: tb.sv
// Spec: cpu-v2-spec 5.2 (Zbb); testplan CV01.
// Description: Compares the E-stage shifter and the M-stage Zbb result select with
// results computed bit by bit, for every amount over directed and random operands.
// Clock domain: none.
module tb;
    reg [31:0] a;
    reg [31:0] b;
    reg [4:0] amt;
    reg en;
    reg ext;
    reg [31:0] instr;
    wire [31:0] shift_o;
    reg [1:0] sel;
    reg count;
    reg ctz;
    reg cpop;
    wire [31:0] zbb_o;
    reg [31:0] want;
    reg [31:0] values [0:71];
    integer i;
    integer j;
    integer k;
    integer n;
    integer checks;
    edrv32_cpu2_shift u_shift (
        .a_i(a),
        .amt_i(amt),
        .en_i(en),
        .ext_i(ext),
        .instr_i(instr),
        .result_o(shift_o)
    );
    edrv32_cpu2_zbb u_zbb (
        .a_i(a),
        .b_i(b),
        .sel_i(sel),
        .count_i(count),
        .ctz_i(ctz),
        .cpop_i(cpop),
        .result_o(zbb_o)
    );

    task check(input [8*8-1:0] name);
        begin
            #1;
            checks = checks + 1;
            if ((name == "shift" ? shift_o : zbb_o) !== want) begin
                $display("FAIL %0s instr=%h a=%h b=%h amt=%0d want=%h got=%h t=%0t", name,
                    instr, a, b, amt, want, name == "shift" ? shift_o : zbb_o, $time);
                $fatal(1);
            end
        end
    endtask

    // Encodings as they reach E: operation words with rs1 = x1, rd = x2.
    function [31:0] op_word(input [6:0] f7, input [4:0] rs2, input [2:0] f3,
            input imm_op);
        op_word = {f7, rs2, 5'd1, f3, 5'd2, 1'b0, !imm_op, 5'b10011};
    endfunction

    initial begin
        checks = 0;
        values[0] = 32'h0;
        values[1] = 32'hffffffff;
        values[2] = 32'h80000000;
        values[3] = 32'h7fffffff;
        values[4] = 32'h00008000;
        values[5] = 32'h00000080;
        values[6] = 32'h12345678;
        values[7] = 32'h00ff0080;
        for (i = 0; i < 32; i = i + 1)
            values[8 + i] = 32'h1 << i;
        for (i = 40; i < 72; i = i + 1)
            values[i] = $urandom;

        for (i = 0; i < 72; i = i + 1) begin
            a = values[i];
            // Shifts and rotates, register and immediate forms.
            for (j = 0; j < 32; j = j + 1) begin
                for (n = 0; n < 5; n = n + 1) begin
                    amt = j[4:0];
                    en = 1'b1;
                    ext = 1'b0;
                    instr = n == 0 ? op_word(7'h00, 5'd3, 3'd1, 1'b0) :
                        n == 1 ? op_word(7'h00, j[4:0], 3'd5, 1'b1) :
                        n == 2 ? op_word(7'h20, j[4:0], 3'd5, 1'b1) :
                        n == 3 ? op_word(7'h30, 5'd3, 3'd1, 1'b0) :
                        op_word(7'h30, j[4:0], 3'd5, 1'b1);
                    for (k = 0; k < 32; k = k + 1)
                        want[k] = n == 0 ? (k >= j && a[(k - j) & 31]) :
                            n == 1 ? (k + j < 32 && a[(k + j) & 31]) :
                            n == 2 ? (k + j < 32 ? a[(k + j) & 31] : a[31]) :
                            n == 3 ? a[(k - j) & 31] : a[(k + j) & 31];
                    check("shift");
                end
            end
            en = 1'b0;
            want = 32'd0;
            check("shift");
            // Extensions: SEXT.B, SEXT.H, ZEXT.H.
            en = 1'b1;
            ext = 1'b1;
            amt = 5'd0;
            instr = op_word(7'h30, 5'd4, 3'd1, 1'b1);
            want = {{24{a[7]}}, a[7:0]};
            check("shift");
            instr = op_word(7'h30, 5'd5, 3'd1, 1'b1);
            want = {{16{a[15]}}, a[15:0]};
            check("shift");
            instr = op_word(7'h04, 5'd0, 3'd4, 1'b0);
            want = {16'd0, a[15:0]};
            check("shift");

            // M-stage select.
            b = values[(i * 7 + 3) % 72];
            count = 1'b0;
            ctz = 1'b0;
            cpop = 1'b0;
            sel = 2'd0;
            want = a;
            check("zbb");
            sel = 2'd1;
            want = b;
            check("zbb");
            sel = 2'd2;
            for (k = 0; k < 32; k = k + 1)
                want[k] = a[(3 - k / 8) * 8 + k % 8];
            check("zbb");
            sel = 2'd3;
            for (k = 0; k < 4; k = k + 1)
                want[k*8 +: 8] = a[k*8 +: 8] == 8'd0 ? 8'h00 : 8'hff;
            check("zbb");
            count = 1'b1;
            want = 32'd0;
            for (k = 0; k < 32; k = k + 1)
                if (a == 32'd0 || (want == k && !a[31 - k]))
                    want = k + 1;
            check("zbb");
            ctz = 1'b1;
            want = 32'd0;
            for (k = 0; k < 32; k = k + 1)
                if (a == 32'd0 || (want == k && !a[k]))
                    want = k + 1;
            check("zbb");
            ctz = 1'b0;
            cpop = 1'b1;
            want = 32'd0;
            for (k = 0; k < 32; k = k + 1)
                want = want + {31'd0, a[k]};
            check("zbb");
        end
        $display("PASS cpu2_zbb checks=%0d", checks);
        $finish;
    end
endmodule
