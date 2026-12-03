// File: tb_gpu2_tile_tex_tagram.sv
// Spec: gpu2-codex-c08-testplan C08; tagram enabled one-edge old-data contract.
// Description: Representative partition boundaries, independent ports, collisions,
//              disabled-read hold and continuous one-read-per-edge operation.
// Clock domain: clk_gpu.
module tb_gpu2_tile_tex_tagram;
    reg clk;
    reg wr_en = 0;
    reg [7:0] wr_addr = 0;
    reg [31:0] wr_data = 0;
    reg rd_en = 0;
    reg [7:0] rd_addr = 0;
    wire [31:0] rd_data;
    reg known = 0;
    reg [31:0] previous_data = 0;
    integer checks = 0;
    integer cycles = 0;

    initial begin
        clk = 0;
        forever #5 clk = ~clk;
    end

    edrv32_gpu2_tile_tex_tagram u_dut (
        .clk_i(clk),
        .wr_en_i(wr_en),
        .wr_addr_i(wr_addr),
        .wr_data_i(wr_data),
        .rd_en_i(rd_en),
        .rd_addr_i(rd_addr),
        .rd_data_o(rd_data)
    );

    task automatic step(
        input reg write_enable,
        input reg [7:0] write_address,
        input reg [31:0] write_data,
        input reg read_enable,
        input reg [7:0] read_address,
        input reg [31:0] expected
    );
        @(negedge clk);
        wr_en = write_enable;
        wr_addr = write_address;
        wr_data = write_data;
        rd_en = read_enable;
        rd_addr = read_address;
        #1;
        if (known && rd_data !== previous_data)
            $fatal(1, "FAIL before edge time=%0t expected=%h actual=%h",
                   $time, previous_data, rd_data);
        @(posedge clk);
        cycles = cycles + 1;
        #1;
        if (read_enable) known = 1;
        if (known) begin
            checks = checks + 1;
            if (rd_data !== expected)
                $fatal(1, "FAIL cycle=%0d time=%0t expected=%h actual=%h",
                       cycles, $time, expected, rd_data);
            previous_data = expected;
        end
    endtask

    initial begin
        // Only explicitly written words are read; no reset or memory initialization.
        step(1,   0, 32'h01234567, 0,   0, 0);
        step(1,  63, 32'h89abcdef, 0,   0, 0);
        step(1,  64, 32'hfedcba98, 0,   0, 0);
        step(1, 127, 32'h76543210, 0,   0, 0);
        step(1, 128, 32'h80000001, 0,   0, 0);
        step(1, 255, 32'h55aa55aa, 0,   0, 0);

        // Six consecutive read edges cross each former 64-word partition.
        step(0,   0, 0, 1,   0, 32'h01234567);
        step(0,   0, 0, 1,  63, 32'h89abcdef);
        step(0,   0, 0, 1,  64, 32'hfedcba98);
        step(0,   0, 0, 1, 127, 32'h76543210);
        step(0,   0, 0, 1, 128, 32'h80000001);
        step(0,   0, 0, 1, 255, 32'h55aa55aa);

        // Independent addresses, then a same-address write returns the old word.
        step(1,  64, 32'h10203040, 1,  63, 32'h89abcdef);
        step(0,   0, 0, 1,  64, 32'h10203040);
        step(1, 128, 32'ha5a5a5a5, 1, 128, 32'h80000001);
        step(0,   0, 0, 1, 128, 32'ha5a5a5a5);

        // Disabled reads hold through address changes and an independent write.
        step(0,   0, 0, 0, 255, 32'ha5a5a5a5);
        step(1, 255, 32'hffffffff, 0,   0, 32'ha5a5a5a5);
        step(0,   0, 0, 0,  64, 32'ha5a5a5a5);
        step(0,   0, 0, 1, 255, 32'hffffffff);
        step(1,   0, 32'h00000000, 1,   0, 32'h01234567);
        step(0,   0, 0, 1,   0, 32'h00000000);
        $display("PASS tagram cycles=%0d checks=%0d", cycles, checks);
        $finish;
    end
endmodule
