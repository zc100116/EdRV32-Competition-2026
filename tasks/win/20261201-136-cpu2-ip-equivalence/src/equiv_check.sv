// File: equiv_check.sv
// Spec: fpu-testplan FV16; cpu-v2-testplan 2.
// Description: Compare every CPU2 RAM and FPU multiplier wrapper in FPGA_MODE (vendor IP or
// primitive) with its behavioral model. run_equiv.do compiles the behavioral copies with
// the prefix ref_. Both get the same inputs; outputs are compared before and after every
// clock edge. Every wrapper has its own error count.
// Clock domain: clk.
`timescale 1ns/1ps
module equiv_check;
    localparam int RANDOM_STEPS = 200000;

    GTP_GRS GRS_INST (.GRS_N(1'b1));

    bit clk;
    bit wr_en;
    bit rd_en;
    bit [11:0] wr_addr;
    bit [11:0] rd_addr;
    bit [63:0] wr_data;
    bit [7:0] wr_mask;
    bit load;
    bit load_a;
    bit load_b;
    bit [23:0] a24;
    bit [23:0] b24;
    bit [52:0] a53;
    bit [13:0] b14;
    // Initialized RAMs are compared from the first read, the others once every word is
    // written; the multipliers once their pipelines hold loaded operands.
    bit read_seen;
    bit filled;
    bit read_filled;
    int apm_steps;
    int collisions;
    int errors [string];
    int checks [string];

    initial forever #5 clk = !clk;

    `define SYNC_RAM(NAME, AW, DW) \
        wire [DW-1:0] NAME``_dut; \
        wire [DW-1:0] NAME``_ref; \
        edrv32_ram_cpu2_``NAME u_``NAME``_dut ( \
            .clk_i(clk), \
            .wr_en_i(wr_en), \
            .wr_addr_i(wr_addr[AW-1:0]), \
            .wr_data_i(wr_data[DW-1:0]), \
            .rd_en_i(rd_en), \
            .rd_addr_i(rd_addr[AW-1:0]), \
            .rd_data_o(NAME``_dut) \
        ); \
        ref_ram_cpu2_``NAME u_``NAME``_ref ( \
            .clk_i(clk), \
            .wr_en_i(wr_en), \
            .wr_addr_i(wr_addr[AW-1:0]), \
            .wr_data_i(wr_data[DW-1:0]), \
            .rd_en_i(rd_en), \
            .rd_addr_i(rd_addr[AW-1:0]), \
            .rd_data_o(NAME``_ref) \
        );
    `define ASYNC_RAM(NAME, AW, DW) \
        wire [DW-1:0] NAME``_dut; \
        wire [DW-1:0] NAME``_ref; \
        edrv32_ram_cpu2_``NAME u_``NAME``_dut ( \
            .clk_i(clk), \
            .wr_en_i(wr_en), \
            .wr_addr_i(wr_addr[AW-1:0]), \
            .wr_data_i(wr_data[DW-1:0]), \
            .rd_addr_i(rd_addr[AW-1:0]), \
            .rd_data_o(NAME``_dut) \
        ); \
        ref_ram_cpu2_``NAME u_``NAME``_ref ( \
            .clk_i(clk), \
            .wr_en_i(wr_en), \
            .wr_addr_i(wr_addr[AW-1:0]), \
            .wr_data_i(wr_data[DW-1:0]), \
            .rd_addr_i(rd_addr[AW-1:0]), \
            .rd_data_o(NAME``_ref) \
        );

    `ASYNC_RAM(rf, 5, 32)
    `ASYNC_RAM(btb, 6, 59)
    `SYNC_RAM(base, 11, 2)
    `SYNC_RAM(cache_tag, 9, 19)
    `SYNC_RAM(cache_dtag, 9, 20)
    `SYNC_RAM(cache_lru, 9, 1)
    `SYNC_RAM(tage, 8, 16)
    `SYNC_RAM(tage_train, 9, 16)
    `SYNC_RAM(base_train, 12, 2)

    wire [63:0] cache_data64_dut;
    wire [63:0] cache_data64_ref;
    edrv32_ram_cpu2_cache_data64 u_cache_data64_dut (
        .clk_i(clk),
        .wr_en_i(wr_en),
        .wr_addr_i(wr_addr[10:0]),
        .wr_data_i(wr_data),
        .wr_mask_i(wr_mask),
        .rd_en_i(rd_en),
        .rd_addr_i(rd_addr[10:0]),
        .rd_data_o(cache_data64_dut)
    );
    ref_ram_cpu2_cache_data64 u_cache_data64_ref (
        .clk_i(clk),
        .wr_en_i(wr_en),
        .wr_addr_i(wr_addr[10:0]),
        .wr_data_i(wr_data),
        .wr_mask_i(wr_mask),
        .rd_en_i(rd_en),
        .rd_addr_i(rd_addr[10:0]),
        .rd_data_o(cache_data64_ref)
    );

    wire [47:0] u24xu24_dut;
    wire [47:0] u24xu24_ref;
    edrv32_apm_cpu2_u24xu24 u_u24xu24_dut (
        .clk_i(clk),
        .load_i(load),
        .a_i(a24),
        .b_i(b24),
        .product_o(u24xu24_dut)
    );
    ref_apm_cpu2_u24xu24 u_u24xu24_ref (
        .clk_i(clk),
        .load_i(load),
        .a_i(a24),
        .b_i(b24),
        .product_o(u24xu24_ref)
    );

    wire [94:0] u53xu14_dut;
    wire [94:0] u53xu14_ref;
    edrv32_apm_cpu2_u53xu14 u_u53xu14_dut (
        .clk_i(clk),
        .load_a_i(load_a),
        .load_b_i(load_b),
        .a_i(a53),
        .b_i(b14),
        .p0_o(u53xu14_dut[37:0]),
        .p1_o(u53xu14_dut[75:38]),
        .p2_o(u53xu14_dut[94:76])
    );
    ref_apm_cpu2_u53xu14 u_u53xu14_ref (
        .clk_i(clk),
        .load_a_i(load_a),
        .load_b_i(load_b),
        .a_i(a53),
        .b_i(b14),
        .p0_o(u53xu14_ref[37:0]),
        .p1_o(u53xu14_ref[75:38]),
        .p2_o(u53xu14_ref[94:76])
    );

    task automatic check(input string name, input bit active, input logic [94:0] dut,
                         input logic [94:0] expected);
        if (!active) return;
        checks[name]++;
        if (dut !== expected) begin
            if (errors[name] == 0) begin
                $display("FAIL %s time=%0t expected=%h actual=%h", name, $time, expected, dut);
                $display("  wr_en=%b wr_addr=%h wr_data=%h wr_mask=%h rd_en=%b rd_addr=%h",
                    wr_en, wr_addr, wr_data, wr_mask, rd_en, rd_addr);
                $display("  load=%b a24=%h b24=%h load_a=%b load_b=%b a53=%h b14=%h",
                    load, a24, b24, load_a, load_b, a53, b14);
            end
            errors[name]++;
        end
    endtask

    task automatic check_all();
        check("rf", filled, 95'(rf_dut), 95'(rf_ref));
        check("btb", filled, 95'(btb_dut), 95'(btb_ref));
        check("base", read_seen, 95'(base_dut), 95'(base_ref));
        check("base_train", read_seen, 95'(base_train_dut), 95'(base_train_ref));
        check("tage", read_seen, 95'(tage_dut), 95'(tage_ref));
        check("tage_train", read_seen, 95'(tage_train_dut), 95'(tage_train_ref));
        check("cache_tag", read_filled, 95'(cache_tag_dut), 95'(cache_tag_ref));
        check("cache_dtag", read_filled, 95'(cache_dtag_dut), 95'(cache_dtag_ref));
        check("cache_lru", read_filled, 95'(cache_lru_dut), 95'(cache_lru_ref));
        check("cache_data64", read_filled, 95'(cache_data64_dut), 95'(cache_data64_ref));
        check("u24xu24", apm_steps >= 10, 95'(u24xu24_dut), 95'(u24xu24_ref));
        check("u53xu14", apm_steps >= 10, u53xu14_dut, u53xu14_ref);
    endtask

    // Inputs change on the falling edge.
    task automatic step();
        #3 check_all();
        @(posedge clk);
        if (rd_en) read_seen = 1;
        if (rd_en && filled) read_filled = 1;
        if (wr_en && rd_en && wr_addr == rd_addr) collisions++;
        apm_steps++;
        #3 check_all();
        @(negedge clk);
    endtask

    function automatic bit [52:0] operand(input int width);
        bit [52:0] mask;
        mask = {53{1'b1}} >> (53 - width);
        case ($urandom_range(7))
            0: operand = 0;
            1: operand = mask;
            2: operand = 53'b1 << (width - 1);
            3: operand = 1;
            default: operand = 53'({$urandom, $urandom}) & mask;
        endcase
    endfunction

    task automatic drive_operands();
        a24 = 24'(operand(24));
        b24 = 24'(operand(24));
        a53 = operand(53);
        b14 = 14'(operand(14));
    endtask

    task automatic report(input string name);
        if (checks[name] == 0)
            $display("RESULT FAIL %s checks=0", name);
        else if (errors[name] != 0)
            $display("RESULT FAIL %s checks=%0d errors=%0d", name, checks[name], errors[name]);
        else
            $display("RESULT PASS %s checks=%0d", name, checks[name]);
    endtask

    initial begin
        load = 1;
        load_a = 1;
        load_b = 1;
        wr_mask = 8'hff;
        @(negedge clk);
        // Initial contents of the predictor RAMs.
        rd_en = 1;
        for (int n = 0; n < 4096; n++) begin
            rd_addr = 12'(n);
            drive_operands();
            step();
        end
        // Write every word.
        rd_en = 0;
        wr_en = 1;
        for (int n = 0; n < 4096; n++) begin
            wr_addr = 12'(n);
            wr_data = {$urandom, $urandom};
            drive_operands();
            step();
        end
        filled = 1;
        // Random traffic: half of the addresses come from eight words, and half of the
        // reads use the write address.
        for (int n = 0; n < RANDOM_STEPS; n++) begin
            wr_en = $urandom_range(1) != 0;
            rd_en = $urandom_range(3) != 0;
            wr_addr = $urandom_range(1) != 0 ? 12'($urandom) : 12'($urandom_range(7));
            rd_addr = $urandom_range(1) != 0 ? wr_addr :
                $urandom_range(1) != 0 ? 12'($urandom) : 12'($urandom_range(7));
            wr_data = {$urandom, $urandom};
            wr_mask = $urandom_range(1) != 0 ? 8'hff : 8'($urandom);
            load = $urandom_range(3) != 0;
            load_a = $urandom_range(3) == 0;
            load_b = $urandom_range(3) != 0;
            drive_operands();
            step();
        end
        $display("COLLISIONS %0d", collisions);
        report("rf");
        report("btb");
        report("base");
        report("base_train");
        report("tage");
        report("tage_train");
        report("cache_tag");
        report("cache_dtag");
        report("cache_lru");
        report("cache_data64");
        report("u24xu24");
        report("u53xu14");
        $display("DONE");
        $finish;
    end
endmodule
