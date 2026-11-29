// File: tb.sv
// Spec: gpu-v2-testplan VT12/VT22, mip layout and texel addresses.
// Description: All internal formats, rectangular POT chains, block edges and state abort.
// Clock domain: simulated clk_gpu.
module tb;
    reg clk_i = 1'b0;
    always #5 clk_i = !clk_i;
    reg rst_n_i = 1'b0;
    reg config_valid_i = 1'b0;
    wire config_ready_o;
    reg [31:0] base_i;
    reg [3:0] log_width_i;
    reg [3:0] log_height_i;
    reg [3:0] last_level_i;
    reg [2:0] format_i;
    wire config_done_o;
    reg [3:0] level_i;
    wire [31:0] level_base_o;
    wire [3:0] level_log_width_o;
    wire [3:0] level_log_height_o;
    reg gpu_stop_i = 1'b0;
    edrv32_gpu2_tile_mip_bases u_bases (.*);
    reg query_valid_r = 1'b0;
    reg [15:0] x0_i;
    reg [15:0] x1_i;
    reg [15:0] y0_i;
    reg [15:0] y1_i;
    reg [15:0] x0_r;
    reg [15:0] x1_r;
    reg [15:0] y0_r;
    reg [15:0] y1_r;
    reg valid_r = 1'b0;
    always @(posedge clk_i) begin
        x0_r <= x0_i;
        x1_r <= x1_i;
        y0_r <= y0_i;
        y1_r <= y1_i;
        valid_r <= query_valid_r;
    end
    wire valid_o;
    wire [127:0] addresses_o;
    edrv32_gpu2_tile_texel_address u_address (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .valid_i(valid_r),
        .level_base_i(level_base_o),
        .level_log_width_i(level_log_width_o),
        .format_i(format_i),
        .x0_i(x0_r),
        .x1_i(x1_r),
        .y0_i(y0_r),
        .y1_i(y1_r),
        .valid_o(valid_o),
        .addresses_o(addresses_o)
    );
    reg [127:0] expected_r [0:65535];
    reg [31:0] expected_base_r [0:65535];
    reg [3:0] expected_width_r [0:65535];
    reg [3:0] expected_height_r [0:65535];
    reg [2:0] expected_valid_r = 3'b0;
    integer cycle = 0;
    integer sent = 0;
    integer queries = 0;
    integer received = 0;
    always @(posedge clk_i) begin
        cycle = cycle+1;
        if (cycle > 200000) $fatal(1, "texture address timeout");
        if (rst_n_i) begin
            expected_valid_r = {expected_valid_r[1:0], query_valid_r};
            #1;
            if (query_valid_r) begin
                if ({level_base_o, level_log_width_o, level_log_height_o} !==
                    {expected_base_r[queries], expected_width_r[queries], expected_height_r[queries]})
                    $fatal(1, "mip index=%0d got=%h/%h/%h expected=%h/%h/%h t=%0t", queries,
                        level_base_o, level_log_width_o, level_log_height_o, expected_base_r[queries],
                        expected_width_r[queries], expected_height_r[queries], $time);
                queries = queries+1;
            end
            if (valid_o !== expected_valid_r[2]) $fatal(1, "texture address latency");
            if (valid_o) begin
                if (addresses_o !== expected_r[received])
                    $fatal(1, "addresses index=%0d got=%h expected=%h t=%0t", received,
                        addresses_o, expected_r[received], $time);
                received = received+1;
            end
        end
    end
    integer fd;
    integer fields;
    integer config_count;
    integer query_count;
    task load_config;
        begin
            fields = $fscanf(fd, "%h %h %h %h %h %d", base_i, log_width_i,
                log_height_i, format_i, last_level_i, query_count);
            if (fields != 6) $fatal(1, "missing mip config");
        end
    endtask
    task start_config;
        begin
            while (!config_ready_o) @(negedge clk_i);
            config_valid_i = 1'b1;
            @(negedge clk_i);
            config_valid_i = 1'b0;
        end
    endtask
    task run_config;
        begin
            start_config();
            while (!config_done_o) @(negedge clk_i);
            for (integer query = 0; query < query_count; query = query+1) begin
                fields = $fscanf(fd, "%h %h %h %h %h %h %h %h %h", level_i,
                    x0_i, x1_i, y0_i, y1_i, expected_base_r[sent], expected_width_r[sent],
                    expected_height_r[sent], expected_r[sent]);
                if (fields != 9) $fatal(1, "missing mip query %0d", query);
                query_valid_r = 1'b1;
                sent = sent+1;
                @(negedge clk_i);
            end
            query_valid_r = 1'b0;
            while (received != sent) @(negedge clk_i);
        end
    endtask
    initial begin
        fd = $fopen("build/grt/texture_address/vectors.txt", "r");
        if (fd == 0) $fatal(1, "missing texture layout vectors");
        fields = $fscanf(fd, "%d", config_count);
        if (fields != 1) $fatal(1, "missing texture config count");
        repeat (3) @(negedge clk_i);
        rst_n_i = 1'b1;
        for (integer config_index = 0; config_index < config_count; config_index = config_index+1) begin
            load_config();
            run_config();
        end
        $fclose(fd);
        // Abort a partially prepared long chain and rebuild from the first model state.
        base_i = 32'h02000000;
        log_width_i = 4'd8;
        log_height_i = 4'd8;
        last_level_i = 4'd8;
        format_i = 3'd0;
        start_config();
        repeat (2) @(negedge clk_i);
        gpu_stop_i = 1'b1;
        repeat (3) @(negedge clk_i);
        if (config_done_o || config_ready_o) $fatal(1, "mip preparation ignored stop");
        gpu_stop_i = 1'b0;
        repeat (2) @(negedge clk_i);
        fd = $fopen("build/grt/texture_address/vectors.txt", "r");
        fields = $fscanf(fd, "%d", config_count);
        load_config();
        run_config();
        $fclose(fd);
        if (queries != received) $fatal(1, "mip/address completion count mismatch");
        $display("PASS texture_address configs=%0d taps=%0d query_latency=1+2 II=1 stop/rebuild=1",
            config_count+1, received*4);
        $finish;
    end
endmodule
