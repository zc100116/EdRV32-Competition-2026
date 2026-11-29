module tb;
    parameter CACHE_KIB = 64;
    reg clk = 0;
    always #5 clk = !clk;
    reg rst_n = 0;
    reg request_valid = 0;
    wire request_ready;
    reg [255:0] addresses;
    reg [7:0] request_mask;
    reg request_layout;
    reg [255:0] request_expected;
    wire response_valid;
    reg response_ready = 0;
    wire [255:0] response_words;
    wire [7:0] response_mask;
    wire response_layout;
    wire arvalid;
    reg arready = 0;
    wire [31:0] araddr;
    wire [3:0] arlen;
    reg rvalid = 0;
    wire rready;
    reg [255:0] rdata;
    reg rlast;
    reg invalidate_valid = 0;
    wire invalidate_ready;
    wire invalidate_done;
    reg stop = 0;
    wire idle;
    wire miss;
    edrv32_gpu2_tile_cache #(.CACHE_KIB(CACHE_KIB)) dut (
        .clk_i(clk), .rst_n_i(rst_n),
        .request_valid_i(request_valid), .request_ready_o(request_ready),
        .request_addresses_i(addresses), .request_mask_i(request_mask),
        .request_layout_i(request_layout), .response_valid_o(response_valid),
        .response_ready_i(response_ready), .response_words_o(response_words),
        .response_mask_o(response_mask), .response_layout_o(response_layout),
        .arvalid_o(arvalid), .arready_i(arready), .araddr_o(araddr), .arlen_o(arlen),
        .rvalid_i(rvalid), .rready_o(rready), .rdata_i(rdata), .rresp_i(2'b0), .rlast_i(rlast),
        .invalidate_valid_i(invalidate_valid), .invalidate_ready_o(invalidate_ready),
        .invalidate_done_o(invalidate_done), .gpu_stop_i(stop), .idle_o(idle), .miss_o(miss)
    );
    reg [255:0] memory [int unsigned];
    reg [255:0] expected [0:4095];
    reg [7:0] masks [0:4095];
    reg layouts [0:4095];
    integer written = 0;
    integer retired = 0;
    integer accepted = 0;
    integer checked = 0;
    integer cycles = 0;
    integer misses = 0;
    integer bursts = 0;
    integer burst_mark = 0;
    integer first_beats = 0;
    integer tag_queries = 0;
    integer tag_misses = 0;
    integer first_beats_before;
    integer start_cycles;
    integer start_checked;
    integer dense_first;
    integer dense_last;
    reg bus_busy = 0;
    reg [31:0] bus_address;
    reg bus_beat;
    integer bus_delay = 0;
    reg force_ar_stall = 0;
    reg force_response_stall = 0;
    reg dense = 0;
    integer port;
    int unsigned beat_address;
    always @(negedge clk) begin
        arready = !force_ar_stall && cycles%7 != 0;
        response_ready = !force_response_stall && (dense || cycles%5 != 0);
    end
    always @(posedge clk) begin
        if (rst_n) begin
            cycles = cycles+1;
            if (cycles > 500000) $fatal(1,"timeout cycles=%0d accepted=%0d checked=%0d",cycles,
                accepted,checked);
            if (miss) misses++;
            for (port = 0; port < 2; port++) begin
                if (!stop && dut.tag_response_valid_w[port]) begin
                    tag_queries++;
                    if (!dut.tag_response_hit_w[port]) tag_misses++;
                end
            end
            if (stop) retired = written;
            else begin
                if (request_valid && request_ready) begin
                    expected[written] = request_expected;
                    masks[written] = request_mask;
                    layouts[written] = request_layout;
                    written++;
                    accepted++;
                end
                if (response_valid && response_ready) begin
                    if (retired == written) $fatal(1,"unexpected output cycle=%0d",cycles);
                    if (response_mask !== masks[retired] || response_layout !== layouts[retired])
                        $fatal(1,"header cycle=%0d index=%0d",cycles,retired);
                    for (port = 0; port < 8; port++)
                        if (masks[retired][port] && response_words[port*32 +: 32] !==
                            expected[retired][port*32 +: 32])
                            $fatal(1,"word cycle=%0d index=%0d tap=%0d got=%x expected=%x",
                                cycles,retired,port,response_words[port*32 +: 32],
                                expected[retired][port*32 +: 32]);
                    if (checked == 48) dense_first = cycles;
                    if (checked == 559) dense_last = cycles;
                    retired++;
                    checked++;
                end
            end
            if (arvalid && arready) begin
                if (bus_busy || araddr[5:0] != 0 || arlen != 1)
                    $fatal(1,"bad line request cycle=%0d",cycles);
                bus_busy <= 1;
                bus_address <= araddr;
                bus_beat <= 0;
                bus_delay <= 2;
                bursts++;
            end
            if (rvalid && rready) begin
                rvalid <= 0;
                if (rlast) bus_busy <= 0;
                else begin
                    first_beats++;
                    bus_beat <= 1;
                    bus_delay <= 3;
                end
            end else if (bus_busy && !rvalid) begin
                if (bus_delay > 0) bus_delay <= bus_delay-1;
                else begin
                    beat_address = (bus_address >> 5)+{31'b0,bus_beat};
                    if (memory.exists(beat_address) == 0) $fatal(1,"unknown DDR beat=%x",beat_address);
                    rdata <= memory[beat_address];
                    rlast <= bus_beat;
                    rvalid <= 1;
                end
            end
        end
    end
    task drain;
        begin
            @(negedge clk);
            request_valid = 0;
            while (retired != written || !idle) @(negedge clk);
        end
    endtask
    integer file;
    integer rows;
    integer row;
    integer status;
    integer kind;
    integer control;
    reg layout;
    reg [255:0] input_addresses;
    reg [255:0] input_expected;
    int unsigned memory_address;
    reg [255:0] memory_data;
    initial begin
        file = $fopen($sformatf("build/grt/cache/memory%0d.txt",CACHE_KIB),"r");
        if (file == 0) $fatal(1,"missing memory fixture");
        while ($fscanf(file,"%h %h\n",memory_address,memory_data) == 2)
            memory[memory_address] = memory_data;
        $fclose(file);
        file = $fopen($sformatf("build/grt/cache/commands%0d.txt",CACHE_KIB),"r");
        if (file == 0) $fatal(1,"missing commands fixture");
        status = $fscanf(file,"%d\n",rows);
        if (status != 1) $fatal(1,"missing command count");
        repeat (3) @(negedge clk);
        rst_n = 1;
        for (row = 0; row < rows; row++) begin
            status = $fscanf(file,"%h %h %h %h %h\n",kind,control,layout,input_addresses,
                input_expected);
            if (status != 5) $fatal(1,"malformed command row=%0d",row);
            @(negedge clk);
            request_valid = 0;
            case (kind)
                0: begin
                    addresses = input_addresses;
                    request_mask = 8'(control);
                    request_layout = layout;
                    request_expected = input_expected;
                    request_valid = 1;
                    @(posedge clk);
                    while (!request_ready) @(posedge clk);
                end
                1: drain();
                2: begin
                    drain();
                    @(negedge clk);
                    invalidate_valid = 1;
                    @(posedge clk);
                    while (!invalidate_ready) @(posedge clk);
                    @(negedge clk);
                    invalidate_valid = 0;
                    while (!invalidate_done) @(negedge clk);
                end
                3: begin
                    if (control == 0) repeat (5) @(negedge clk);
                    if (control == 1) while (!arvalid) @(negedge clk);
                    if (control == 2) while (first_beats <= first_beats_before) @(negedge clk);
                    if (control == 3) while (!response_valid) @(negedge clk);
                    @(negedge clk);
                    stop = 1;
                    request_valid = 0;
                    @(negedge clk);
                    stop = 0;
                    force_ar_stall = 0;
                    force_response_stall = 0;
                end
                4: begin
                    if (control == 1) force_ar_stall = 1;
                    if (control == 2) first_beats_before = first_beats;
                    if (control == 3) force_response_stall = 1;
                end
                5: dense = control != 0;
                6: begin
                    if (bursts-burst_mark != control)
                        $fatal(1,"FIFO refill count row=%0d got=%0d expected=%0d",row,
                            bursts-burst_mark,control);
                    burst_mark = bursts;
                end
                7: burst_mark = bursts;
                default: $fatal(1,"unknown fixture command=%0d",kind);
            endcase
        end
        drain();
        $display("PASS cache %0dKiB accepted=%0d checked=%0d line_misses=%0d AR=%0d cycles=%0d",
            CACHE_KIB,accepted,checked,misses,bursts,cycles);
        $display("tag lookup misses=%0d / %0d (victim rereads excluded)",tag_misses,tag_queries);
        $display("dense512 first=%0d last=%0d (no output stalls)",
            dense_first,dense_last);
        $finish;
    end
endmodule
