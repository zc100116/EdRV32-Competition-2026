// File: tb.sv
// Spec: cpu-v3-spec 2.1, 5.3.2; cpu-v3-testplan CW01.
// Description: Compares every 16-bit encoding with rvc_ref.py, once with each value of
// the upper halfword, and checks that 32-bit instructions pass unchanged.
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
    edrv32_cpu3_rvc u_rvc (
        .instr_i(instr),
        .instr_o(out),
        .illegal_o(illegal)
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
                if (code[1:0] != 2'b11)
                    checks = checks + 1;
            end
        end
        $display("PASS %0d 16-bit checks", checks);
        $finish;
    end
endmodule
