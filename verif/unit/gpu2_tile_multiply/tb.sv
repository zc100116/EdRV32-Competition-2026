// File: tb.sv
// Spec: gpu-v2-testplan VT09, G2-08 A arithmetic result register absorption.
// Description: multiply result must write scratch on edge six, with old-data reads.
// Clock domain: simulated clk_gpu.
module tb;
    reg clk_i = 1'b0;
    always #5 clk_i = !clk_i;
    reg rst_n_i = 1'b0;
    reg valid_i = 1'b0;
    reg [48:0] a_i;
    reg [32:0] b_i;
    reg [9:0] exponent_a_i;
    reg [9:0] exponent_b_i;
    wire write_valid_o;
    wire [81:0] write_product_o;
    wire [9:0] write_exponent_o;
    wire [32:0] write_q31_o;
    edrv32_gpu2_tile_multiply u_dut (.*);
    reg [3:0] addr_i;
    reg [3:0] addr0_r;
    reg [3:0] addr1_r;
    reg [3:0] addr2_r;
    reg [3:0] addr3_r;
    reg [3:0] addr4_r;
    wire [91:0] write_data_w;
    wire [91:0] read_data_w;
    assign write_data_w = {write_exponent_o, write_product_o};
    edrv32_ram_gpu2_setup_lut92 u_scratch (
        .clk_i(clk_i),
        .wr_en_i(write_valid_o),
        .wr_addr_i(addr4_r),
        .wr_data_i(write_data_w),
        .rd_en_i(1'b1),
        .rd_addr_i(addr4_r),
        .rd_data_o(read_data_w)
    );
    always @(posedge clk_i) begin
        addr0_r <= addr_i;
        addr1_r <= addr0_r;
        addr2_r <= addr1_r;
        addr3_r <= addr2_r;
        addr4_r <= addr3_r;
    end
    reg [91:0] expected_r [0:16383];
    reg expected_q31_valid_r [0:16383];
    reg [32:0] expected_q31_r [0:16383];
    integer issue_cycle_r [0:16383];
    reg [91:0] expected_memory_r [0:15];
    reg [15:0] known_r = 16'b0;
    reg expected_known_r;
    reg [91:0] expected_read_r;
    integer cycle_r = 0;
    integer issued_r = 0;
    integer written_r = 0;
    integer collisions_r = 0;
    integer q31_checked_r = 0;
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
            expected_known_r = known_r[addr4_r];
            expected_read_r = expected_memory_r[addr4_r];
            if (write_valid_o) begin
                if (cycle_r - issue_cycle_r[written_r] != 5)
                    $fatal(1, "multiply write not on edge six, index=%0d age=%0d",
                        written_r, cycle_r-issue_cycle_r[written_r]);
                if (write_data_w !== expected_r[written_r])
                    $fatal(1, "multiply write index=%0d got=%h expected=%h t=%0t",
                        written_r, write_data_w, expected_r[written_r], $time);
                if (expected_q31_valid_r[written_r]) begin
                    if (write_q31_o !== expected_q31_r[written_r])
                        $fatal(1, "Q31 write index=%0d got=%h expected=%h t=%0t", written_r,
                            write_q31_o, expected_q31_r[written_r], $time);
                    q31_checked_r = q31_checked_r+1;
                end
                if (expected_known_r) collisions_r = collisions_r+1;
                expected_memory_r[addr4_r] = expected_r[written_r];
                known_r[addr4_r] = 1'b1;
                written_r = written_r+1;
            end
            #1;
            if (expected_known_r && read_data_w !== expected_read_r)
                $fatal(1, "scratch must read old data got=%h expected=%h t=%0t",
                    read_data_w, expected_read_r, $time);
        end
    end
    initial begin
        repeat (3) @(negedge clk_i);
        rst_n_i = 1'b1;
        fd = $fopen("build/grt/multiply/vectors.txt", "r");
        if (fd == 0) $fatal(1, "missing multiply scratch vectors");
        fields = $fscanf(fd, "%d", count);
        if (fields != 1) $fatal(1, "missing multiply scratch count");
        for (integer k = 0; k < count; k = k+1) begin
            fields = $fscanf(fd, "%h %h %h %h %h %h %h", a_i, b_i, exponent_a_i,
                exponent_b_i, expected_r[loaded_r], expected_q31_valid_r[loaded_r],
                expected_q31_r[loaded_r]);
            if (fields != 7) $fatal(1, "missing multiply scratch vector index=%0d", k);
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
        repeat (7) @(negedge clk_i);
        if (written_r != count || issued_r != count || collisions_r != count-16)
            $fatal(1, "multiply counts written=%0d issued=%0d collisions=%0d count=%0d",
                written_r, issued_r, collisions_r, count);
        $fclose(fd);
        $display("PASS multiply scratch=%0d Q31=%0d edge=6 II=1 old-data-collisions=%0d",
            written_r, q31_checked_r, collisions_r);
        $finish;
    end
endmodule
