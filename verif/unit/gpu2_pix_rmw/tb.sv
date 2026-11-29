// File: tb.sv
// Spec: gpu-v2-spec 2.9/2.10; VT15 paired RMW and native target storage.
// Description: Tile initialization, serial-model fragment stream and whole-word readback.
// Clock domain: clk_gpu.
module tb #(
    parameter COLOR_BITS = 16,
    parameter DEPTH_BITS = 16
);
    reg clk = 0;
    always #5 clk = ~clk;
    reg rst_n = 0;
    reg valid = 0;
    wire ready;
    reg [10:0] pair_addr;
    reg [1:0] lane_valid;
    reg [63:0] color;
    reg [47:0] depth;
    reg [31:0] flags;
    reg [7:0] alpha_reference;
    reg [31:0] stencil_state;
    reg [31:0] operations;
    reg rgba8;
    reg depth24;
    reg maintenance = 1;
    reg maintenance_write = 0;
    reg maintenance_read = 0;
    reg [10:0] maintenance_addr;
    reg [2*COLOR_BITS-1:0] maintenance_color;
    reg [2*DEPTH_BITS-1:0] maintenance_depth;
    reg [15:0] maintenance_stencil;
    wire rd_en;
    wire [10:0] rd_addr;
    wire [2*COLOR_BITS-1:0] rd_color;
    wire [2*DEPTH_BITS-1:0] rd_depth;
    wire [15:0] rd_stencil;
    wire wr_en;
    wire [10:0] wr_addr;
    wire [2*COLOR_BITS-1:0] wr_color;
    wire [2*DEPTH_BITS-1:0] wr_depth;
    wire [15:0] wr_stencil;
    wire quiet;
    wire [1:0] passed;
    integer fd;
    integer fields;
    integer tag;
    integer records = 0;
    integer checks = 0;
    integer cycles = 0;
    integer perf_commits = 0;
    integer perf_passed = 0;
    integer first_cycle = 0;
    integer last_cycle = 0;
    integer first_accept = 0;
    integer perf_accepted = 0;
    reg perf_active = 0;
    reg [COLOR_BITS-1:0] c0;
    reg [COLOR_BITS-1:0] c1;
    reg [DEPTH_BITS-1:0] d0;
    reg [DEPTH_BITS-1:0] d1;
    reg [7:0] s0;
    reg [7:0] s1;
    string vector_path;

    edrv32_gpu2_pix_rmw #(
        .COLOR_BITS(COLOR_BITS),
        .DEPTH_BITS(DEPTH_BITS)
    ) u_rmw (
        .clk_i(clk),
        .rst_n_i(rst_n),
        .stop_i(1'b0),
        .valid_i(valid),
        .ready_o(ready),
        .pair_addr_i(pair_addr),
        .lane_valid_i(lane_valid),
        .color_i(color),
        .depth_i(depth),
        .rgba8_i(rgba8),
        .depth24_i(depth24),
        .alpha_enable_i(flags[11]),
        .alpha_function_i(flags[24:22]),
        .alpha_reference_i(alpha_reference),
        .stencil_enable_i(flags[14]),
        .stencil_function_i(stencil_state[2:0]),
        .stencil_reference_i(stencil_state[10:3]),
        .stencil_read_mask_i(stencil_state[18:11]),
        .stencil_write_mask_i(stencil_state[26:19]),
        .stencil_fail_i(stencil_state[29:27]),
        .depth_fail_i(operations[2:0]),
        .depth_pass_i(operations[5:3]),
        .depth_enable_i(flags[12]),
        .depth_function_i(flags[27:25]),
        .depth_mask_i(flags[13]),
        .blend_enable_i(flags[15]),
        .source_factor_i(operations[9:6]),
        .destination_factor_i(operations[13:10]),
        .logic_enable_i(flags[16]),
        .logic_operation_i(flags[31:28]),
        .color_mask_i(flags[21:18]),
        .buffer_rd_en_o(rd_en),
        .buffer_rd_addr_o(rd_addr),
        .buffer_rd_color_i(rd_color),
        .buffer_rd_depth_i(rd_depth),
        .buffer_rd_stencil_i(rd_stencil),
        .buffer_wr_en_o(wr_en),
        .buffer_wr_addr_o(wr_addr),
        .buffer_wr_color_o(wr_color),
        .buffer_wr_depth_o(wr_depth),
        .buffer_wr_stencil_o(wr_stencil),
        .quiet_o(quiet),
        .passed_o(passed)
    );
    edrv32_gpu2_pix_buffer #(
        .COLOR_BITS(COLOR_BITS),
        .DEPTH_BITS(DEPTH_BITS)
    ) u_buffer (
        .clk_i(clk),
        .wr_en_i(maintenance ? maintenance_write : wr_en),
        .wr_addr_i(maintenance ? maintenance_addr : wr_addr),
        .wr_color_i(maintenance ? maintenance_color : wr_color),
        .wr_depth_i(maintenance ? maintenance_depth : wr_depth),
        .wr_stencil_i(maintenance ? maintenance_stencil : wr_stencil),
        .rd_en_i(maintenance ? maintenance_read : rd_en),
        .rd_addr_i(maintenance ? maintenance_addr : rd_addr),
        .rd_color_o(rd_color),
        .rd_depth_o(rd_depth),
        .rd_stencil_o(rd_stencil)
    );
    always @(posedge clk) begin
        cycles = cycles + 1;
        if (perf_active && valid && ready) begin
            if (perf_accepted == 0) first_accept = cycles;
            perf_accepted = perf_accepted + 1;
        end
        if (perf_active && wr_en && !maintenance) begin
            if (perf_commits == 0) first_cycle = cycles;
            last_cycle = cycles;
            perf_commits = perf_commits + 1;
            perf_passed = perf_passed + int'(passed);
        end
    end
    task drain;
        begin
            valid = 0;
            while (!quiet) @(negedge clk);
        end
    endtask
    initial begin
        if (!$value$plusargs("VECTORS=%s", vector_path)) $fatal(1, "VECTORS required");
        fd = $fopen(vector_path, "r");
        if (fd == 0) $fatal(1, "cannot open vectors");
        repeat (3) @(negedge clk);
        rst_n = 1;
        while (!$feof(fd)) begin
            fields = $fscanf(fd, "%h", tag);
            if (fields != 1) $fatal(1, "bad record tag");
            case (tag)
                0, 3: begin
                    drain();
                    maintenance = 1;
                    fields = $fscanf(fd, "%h %h %h %h %h %h %h\n",
                        maintenance_addr, c0, c1, d0, d1, s0, s1);
                    if (fields != 7) $fatal(1, "bad memory record");
                    maintenance_color = {c1, c0};
                    maintenance_depth = {d1, d0};
                    maintenance_stencil = {s1, s0};
                    maintenance_write = tag == 0;
                    maintenance_read = tag == 3;
                    @(posedge clk);
                    #1;
                    if (tag == 3) begin
                        if ({rd_color, rd_depth, rd_stencil} !==
                            {maintenance_color, maintenance_depth, maintenance_stencil})
                            $fatal(1, "FAIL RMW record=%0d pair=%0d C=%h/%h D=%h/%h S=%h/%h",
                                records, maintenance_addr, rd_color, maintenance_color,
                                rd_depth, maintenance_depth, rd_stencil, maintenance_stencil);
                        checks = checks + 1;
                    end
                    @(negedge clk);
                    maintenance_write = 0;
                    maintenance_read = 0;
                end
                1: begin
                    drain();
                    fields = $fscanf(fd, "%h %h %h %h %h %h\n", flags, alpha_reference,
                                     stencil_state, operations, rgba8, depth24);
                    if (fields != 6) $fatal(1, "bad state record");
                end
                2: begin
                    maintenance = 0;
                    fields = $fscanf(fd, "%h %h %h %h\n", pair_addr, lane_valid, color, depth);
                    if (fields != 4) $fatal(1, "bad fragment record");
                    valid = 1;
                    do @(posedge clk); while (!ready);
                    @(negedge clk);
                    valid = 0;
                end
                4: begin
                    drain();
                    perf_commits = 0;
                    perf_accepted = 0;
                    perf_passed = 0;
                    perf_active = 1;
                end
                5: begin
                    drain();
                    perf_active = 0;
                    if (perf_commits != 512 || perf_passed != 1024)
                        $fatal(1, "FAIL perf commits=%0d passed=%0d", perf_commits, perf_passed);
                    $display("PERF RMW C=%0d D=%0d rgba8=%0d depth24=%0d pairs=%0d span=%0d",
                        COLOR_BITS, DEPTH_BITS, rgba8, depth24, perf_commits,
                        last_cycle-first_cycle+1);
                    $display("PERF pixels/cycle=%f first_accept_to_commit=%0d",
                        real'(2*perf_commits)/real'(last_cycle-first_cycle+1),
                        first_cycle-first_accept);
                end
                default: $fatal(1, "bad opcode %0d", tag);
            endcase
            records = records + 1;
        end
        drain();
        $display("PASS rmw C=%0d D=%0d records=%0d checked_pairs=%0d",
            COLOR_BITS, DEPTH_BITS, records, checks);
        $finish;
    end
endmodule
