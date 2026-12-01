// File: tb.sv
// Spec: cpu-v3-spec 2.1, 5.3.2; cpu-v3-testplan CW01.
// Description: Compares every 16-bit encoding with rvc_ref.py, once with each value of
// the upper halfword, and checks that 32-bit instructions pass unchanged. The decode of
// every legal C instruction must equal the decode of its 32-bit expansion, except its
// length and the register numbers of a serial instruction (C.EBREAK).
// Clock domain: none.
module tb;
    reg [31:0] instr;
    wire [31:0] out;
    wire illegal;
    reg want_illegal;
    reg [31:0] want;
    integer file;
    integer code;
    integer half;
    integer checks;
    integer words;
    wire dec_bad;
    edrv32_cpu3_rvc u_rvc (
        .instr_i(instr),
        .instr_o(out),
        .illegal_o(illegal)
    );
    wire [61:0] dec_c;
    wire [61:0] dec_x;
    edrv32_cpu3_predecode u_pre_c (
        .half_i(instr[15:0]),
        .class_o(dec_c[58:53])
    );
    edrv32_cpu3_decode u_dec_c (
        .instr_i(instr),
        .class_i(dec_c[56:53]),
        .instr_o(dec_c[31:0]),
        .rd_o(dec_c[36:32]),
        .rs1_o(dec_c[41:37]),
        .rs2_o(dec_c[46:42]),
        .rd_v_o(dec_c[59]),
        .rs1_v_o(dec_c[60]),
        .rs2_v_o(dec_c[61]),
        .load_o(dec_c[47]),
        .store_o(dec_c[48]),
        .alu0_o(dec_c[49]),
        .alu1_o(dec_c[50]),
        .three_o(dec_c[51]),
        .long_o(dec_c[52]),
        .illegal_o(dec_bad)
    );
    edrv32_cpu3_predecode u_pre_x (
        .half_i(out[15:0]),
        .class_o(dec_x[58:53])
    );
    edrv32_cpu3_decode u_dec_x (
        .instr_i(out),
        .class_i(dec_x[56:53]),
        .instr_o(dec_x[31:0]),
        .rd_o(dec_x[36:32]),
        .rs1_o(dec_x[41:37]),
        .rs2_o(dec_x[46:42]),
        .rd_v_o(dec_x[59]),
        .rs1_v_o(dec_x[60]),
        .rs2_v_o(dec_x[61]),
        .load_o(dec_x[47]),
        .store_o(dec_x[48]),
        .alu0_o(dec_x[49]),
        .alu1_o(dec_x[50]),
        .three_o(dec_x[51]),
        .long_o(dec_x[52]),
        .illegal_o()
    );
    reg [1023:0] name;
    initial begin
        checks = 0;
        if (!$value$plusargs("REF=%s", name)) begin
            $display("FAIL no +REF");
            $fatal(1);
        end
        file = $fopen(name, "r");
        for (code = 0; code < 65536; code = code + 1) begin
            if ($fscanf(file, "%b %h", want_illegal, want) != 2) begin
                $display("FAIL reference ends at %h", code);
                $fatal(1);
            end
            for (half = 0; half < 2; half = half + 1) begin
                instr = {half == 0 ? 16'h0000 : 16'hffff, code[15:0]};
                #1;
                if (code[1:0] == 2'b11) begin
                    want_illegal = 1'b0;
                    want = instr;
                end
                if (illegal !== want_illegal || (!want_illegal && out !== want)) begin
                    $display("FAIL instr=%h want=%b %h got=%b %h t=%0t", instr, want_illegal,
                        want, illegal, out, $time);
                    $fatal(1);
                end
                if (code[1:0] != 2'b11 && !illegal && (dec_c[31:0] !== dec_x[31:0] ||
                    dec_c[52:47] !== dec_x[52:47] || dec_c[58:54] !== dec_x[58:54] ||
                    (!dec_c[58] && (dec_c[61:59] !== dec_x[61:59] ||
                    (dec_x[59] && dec_c[36:32] !== dec_x[36:32]) ||
                    (dec_x[60] && dec_c[41:37] !== dec_x[41:37]) ||
                    (dec_x[61] && dec_c[46:42] !== dec_x[46:42]))))) begin
                    $display("FAIL decode instr=%h want=%h got=%h t=%0t", instr, dec_x,
                        dec_c, $time);
                    $fatal(1);
                end
                // spec 5.3.6: an illegal encoding must not use memory or redirect.
                if (code[1:0] != 2'b11 && illegal &&
                    (dec_c[52:47] !== 6'd0 || dec_c[57:54] !== 4'd0)) begin
                    $display("FAIL illegal instr=%h got=%h t=%0t", instr, dec_c, $time);
                    $fatal(1);
                end
                if (code[1:0] != 2'b11)
                    checks = checks + 1;
            end
        end
        // Every funct7, rs2 and funct3 of OP and OP-IMM: a legal instruction uses ALU1
        // exactly when it takes more than one cycle.
        words = 0;
        for (code = 0; code < 65536; code = code + 1) begin
            instr = {code[14:3], 5'd1, code[2:0], 5'd1, code[15] ? 7'h33 : 7'h13};
            #1;
            if (!dec_bad && dec_c[50] !== (dec_c[51] || dec_c[52])) begin
                $display("FAIL alu1 instr=%h got=%h t=%0t", instr, dec_c, $time);
                $fatal(1);
            end
            if (!dec_bad)
                words = words + 1;
        end
        $display("PASS %0d legal OP and OP-IMM words", words);
        $display("PASS %0d 16-bit checks", checks);
        $finish;
    end
endmodule
