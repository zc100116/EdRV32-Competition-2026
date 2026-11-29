// File: tb.sv
// Spec: gpu-v2-testplan VT09, G2-08 A arithmetic result register absorption.
// Description: N48 result must write scratch on edge four, with old-data reads.
// Clock domain: simulated clk_gpu.
module tb;
    reg clk_i = 1'b0;
    always #5 clk_i = !clk_i;
    reg rst_n_i = 1'b0;
    reg valid_i = 1'b0;
    reg passthrough_i = 1'b0;
    reg [81:0] mantissa_i;
    reg [9:0] exponent_i;
    wire write_valid_o;
    wire [47:0] write_mantissa_o;
    wire [9:0] write_exponent_o;
    wire [9:0] write_key_o;
    edrv32_gpu2_tile_normalize48 u_dut (.*);
    reg [3:0] addr_i;
    reg [3:0] addr0_r;
    reg [3:0] addr1_r;
    reg [3:0] addr2_r;
    wire [91:0] write_data_w;
    wire [91:0] read_data_w;
    assign write_data_w = {34'b0, write_exponent_o, write_mantissa_o};
    edrv32_ram_gpu2_setup_lut92 u_scratch (
        .clk_i(clk_i),
        .wr_en_i(write_valid_o),
        .wr_addr_i(addr2_r),
        .wr_data_i(write_data_w),
        .rd_en_i(1'b1),
        .rd_addr_i(addr2_r),
        .rd_data_o(read_data_w)
    );
    always @(posedge clk_i) begin
        addr0_r <= addr_i;
        addr1_r <= addr0_r;
        addr2_r <= addr1_r;
    end
    reg [57:0] expected_r [0:8191];
    integer issue_cycle_r [0:8191];
    reg [9:0] expected_key_r [0:8191];
    reg [57:0] expected_memory_r [0:15];
    reg [15:0] known_r = 16'b0;
    reg expected_known_r;
    reg [57:0] expected_read_r;
    integer cycle_r = 0;
    integer issued_r = 0;
    integer written_r = 0;
    integer collisions_r = 0;
    integer fd;
    integer fields;
    integer count;
    integer loaded_r = 0;
    always @(posedge clk_i) begin
        cycle_r = cycle_r+1;
        if (rst_n_i) begin
            if (valid_i) begin
                issue_cycle_r[issued_r] = cycle_r;
                issued_r = issued_r+1;
            end
            expected_known_r = known_r[addr2_r];
            expected_read_r = expected_memory_r[addr2_r];
            if (write_valid_o) begin
                if (cycle_r - issue_cycle_r[written_r] != 3)
                    $fatal(1, "N48 write not on edge four, index=%0d age=%0d",
                        written_r, cycle_r-issue_cycle_r[written_r]);
                if (write_data_w !== {34'b0, expected_r[written_r]})
                    $fatal(1, "N48 write index=%0d got=%h expected=%h t=%0t",
                        written_r, write_data_w, expected_r[written_r], $time);
                if (write_key_o !== expected_key_r[written_r])
                    $fatal(1,"source key index=%0d got=%h expected=%h",written_r,
                        write_key_o,expected_key_r[written_r]);
                if (expected_known_r) collisions_r = collisions_r+1;
                expected_memory_r[addr2_r] = expected_r[written_r];
                known_r[addr2_r] = 1'b1;
                written_r = written_r+1;
            end
            #1;
            if (expected_known_r && read_data_w !== {34'b0, expected_read_r})
                $fatal(1, "scratch must read old data got=%h expected=%h t=%0t",
                    read_data_w, expected_read_r, $time);
        end
    end
    initial begin
        repeat (3) @(negedge clk_i);
        rst_n_i = 1'b1;
        fd = $fopen("build/grt/normalize48/vectors.txt", "r");
        if (fd == 0) $fatal(1, "missing N48 scratch vectors");
        fields = $fscanf(fd, "%d", count);
        if (fields != 1) $fatal(1, "missing N48 scratch count");
        for (integer k = 0; k < count; k = k+1) begin
            fields = $fscanf(fd, "%h %h %h %h %h", mantissa_i, exponent_i,
                passthrough_i, expected_r[loaded_r],expected_key_r[loaded_r]);
            if (fields != 5) $fatal(1, "missing N48 scratch vector index=%0d", k);
            addr_i = loaded_r[3:0];
            valid_i = 1'b1;
            loaded_r = loaded_r+1;
            @(negedge clk_i);
            if (k % 17 == 16) begin
                valid_i = 1'b0;
                @(negedge clk_i);
            end
        end
        valid_i = 1'b0;
        repeat (5) @(negedge clk_i);
        if (written_r != count || issued_r != count || collisions_r != count-16)
            $fatal(1, "N48 counts written=%0d issued=%0d collisions=%0d count=%0d",
                written_r, issued_r, collisions_r, count);
        $fclose(fd);
        $display("PASS N48 scratch=%0d edge=4 II=1 old-data-collisions=%0d",
            written_r, collisions_r);
        $finish;
    end
endmodule
