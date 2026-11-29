module backend_tb;
    logic clk_i;
    logic rst_n_i;
    logic soft_reset_i;
    logic stop_i;
    logic work_valid_i;
    logic work_ready_o;
    logic work_kind_i;
    logic [31:0] work_desc_i;
    logic [19:0] work_range_i;
    logic work_done_o;
    logic quiet_o;
    logic pixel_busy_o;
    logic dma_busy_o;
    logic [1:0] passed_o;
    logic tjob_valid_o;
    logic tjob_ready_i;
    logic tjob_kind_o;
    logic [4:0] tjob_tile_x_o;
    logic [4:0] tjob_tile_y_o;
    logic [31:0] tjob_bin_base_o;
    logic [11:0] tjob_target_w_o;
    logic [11:0] tjob_target_h_o;
    logic tjob_depth24_o;
    logic frag_valid_i;
    logic frag_ready_o;
    logic [2:0] frag_kind_i;
    logic [1:0] frag_lane_valid_i;
    logic [11:0] frag_x_i;
    logic [11:0] frag_y_i;
    logic [47:0] frag_depth_i;
    logic [63:0] frag_primary_i;
    logic [63:0] frag_tex0_i;
    logic [63:0] frag_tex1_i;
    logic [25:0] frag_fog_i;
    logic [15:0] frag_coverage_i;
    logic prd_arvalid_o;
    logic prd_arready_i;
    logic [31:0] prd_araddr_o;
    logic [3:0] prd_arlen_o;
    logic prd_rvalid_i;
    logic prd_rready_o;
    logic [255:0] prd_rdata_i;
    logic prd_rlast_i;
    logic pwr_awvalid_o;
    logic pwr_awready_i;
    logic [31:0] pwr_awaddr_o;
    logic [3:0] pwr_awlen_o;
    logic pwr_wvalid_o;
    logic pwr_wready_i;
    logic [255:0] pwr_wdata_o;
    logic [31:0] pwr_wstrb_o;
    logic pwr_wlast_o;
    logic pwr_bvalid_i;
    logic pwr_bready_o;
    always #5 clk_i=~clk_i;
    edrv32_gpu2_pix_backend #(.COLOR_BITS(32), .DEPTH_BITS(24)) dut (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .soft_reset_i(soft_reset_i),
        .stop_i(stop_i),
        .work_valid_i(work_valid_i),
        .work_ready_o(work_ready_o),
        .work_kind_i(work_kind_i),
        .work_desc_i(work_desc_i),
        .work_range_i(work_range_i),
        .work_done_o(work_done_o),
        .quiet_o(quiet_o),
        .pixel_busy_o(pixel_busy_o),
        .dma_busy_o(dma_busy_o),
        .passed_o(passed_o),
        .tjob_valid_o(tjob_valid_o),
        .tjob_ready_i(tjob_ready_i),
        .tjob_kind_o(tjob_kind_o),
        .tjob_tile_x_o(tjob_tile_x_o),
        .tjob_tile_y_o(tjob_tile_y_o),
        .tjob_bin_base_o(tjob_bin_base_o),
        .tjob_target_w_o(tjob_target_w_o),
        .tjob_target_h_o(tjob_target_h_o),
        .tjob_depth24_o(tjob_depth24_o),
        .frag_valid_i(frag_valid_i),
        .frag_ready_o(frag_ready_o),
        .frag_kind_i(frag_kind_i),
        .frag_lane_valid_i(frag_lane_valid_i),
        .frag_x_i(frag_x_i),
        .frag_y_i(frag_y_i),
        .frag_depth_i(frag_depth_i),
        .frag_primary_i(frag_primary_i),
        .frag_tex0_i(frag_tex0_i),
        .frag_tex1_i(frag_tex1_i),
        .frag_fog_i(frag_fog_i),
        .frag_coverage_i(frag_coverage_i),
        .prd_arvalid_o(prd_arvalid_o),
        .prd_arready_i(prd_arready_i),
        .prd_araddr_o(prd_araddr_o),
        .prd_arlen_o(prd_arlen_o),
        .prd_rvalid_i(prd_rvalid_i),
        .prd_rready_o(prd_rready_o),
        .prd_rdata_i(prd_rdata_i),
        .prd_rlast_i(prd_rlast_i),
        .pwr_awvalid_o(pwr_awvalid_o),
        .pwr_awready_i(pwr_awready_i),
        .pwr_awaddr_o(pwr_awaddr_o),
        .pwr_awlen_o(pwr_awlen_o),
        .pwr_wvalid_o(pwr_wvalid_o),
        .pwr_wready_i(pwr_wready_i),
        .pwr_wdata_o(pwr_wdata_o),
        .pwr_wstrb_o(pwr_wstrb_o),
        .pwr_wlast_o(pwr_wlast_o),
        .pwr_bvalid_i(pwr_bvalid_i),
        .pwr_bready_o(pwr_bready_o)
    );
    logic [255:0] memory [logic [31:0]];
    logic read_active, write_active, response_pending;
    logic hold_ar, hold_aw;
    logic [31:0] read_address, write_address;
    integer read_left, write_left, response_delay;
    integer cycles, reads, writes, responses, splits, cases, pairs, records;
    integer file, count, mode;
    integer job_count, invalidations, fragments, work_count;
    integer perf_pixels, perf_passed, perf_first, perf_last, perf_write_first, perf_write_last;
    logic performance_active;
    logic [255:0] expected_target;
    logic [31:0] saved_descriptor;
    logic [19:0] rectangle;
    logic [4:0] expected_x, expected_y;
    logic kind;
    string filename, op;
    logic [31:0] address;
    logic [255:0] word_value;
    assign prd_arready_i=!hold_ar && !read_active && cycles%5!=0;
    assign pwr_awready_i=!hold_aw && !write_active && cycles%7!=0;
    assign pwr_wready_i=write_active && !response_pending && cycles%4!=0;
    always @(posedge clk_i) begin
        if(rst_n_i) begin
            cycles<=cycles+1;
            if(cycles>10000000) $fatal(1,"DMA timeout state=%0d record=%0d",dut.state_r,records);
            if(prd_arvalid_o && prd_arready_i) begin
                if(prd_araddr_o[4:0]!=0 || int'(prd_araddr_o[11:0])+32*(int'(prd_arlen_o)+1)>4096)
                    $fatal(1,"AR alignment/4K addr=%h len=%0d",prd_araddr_o,prd_arlen_o);
                read_active<=1; read_address<=prd_araddr_o; read_left<=int'(prd_arlen_o);
                reads<=reads+1;
                if(prd_araddr_o[11:0]==0) splits<=splits+1;
            end
            if(prd_rvalid_i && prd_rready_o) begin
                prd_rvalid_i<=0;
                if(prd_rlast_i) read_active<=0;
                else begin read_address<=read_address+32; read_left<=read_left-1; end
            end
            if(read_active && !prd_rvalid_i && cycles%3!=0) begin
                if(!memory.exists(read_address)) $fatal(1,"read outside image %h",read_address);
                prd_rvalid_i<=1; prd_rdata_i<=memory[read_address]; prd_rlast_i<=read_left==0;
            end
            if(pwr_awvalid_o && pwr_awready_i) begin
                if(pwr_awaddr_o[4:0]!=0 || int'(pwr_awaddr_o[11:0])+32*(int'(pwr_awlen_o)+1)>4096)
                    $fatal(1,"AW alignment/4K addr=%h len=%0d",pwr_awaddr_o,pwr_awlen_o);
                write_active<=1; write_address<=pwr_awaddr_o; write_left<=int'(pwr_awlen_o);
                writes<=writes+1;
            end
            if(pwr_wvalid_o && pwr_wready_i) begin
                if(pwr_wlast_o!==(write_left==0)) $fatal(1,"WLAST/length");
                for(integer b=0;b<32;b=b+1)
                    if(pwr_wstrb_o[b]) memory[write_address][b*8+:8]=pwr_wdata_o[b*8+:8];
                if(pwr_wlast_o) begin response_pending<=1; response_delay<=7; end
                else begin write_address<=write_address+32; write_left<=write_left-1; end
            end
            if(response_pending && !pwr_bvalid_i) begin
                if(response_delay==0) pwr_bvalid_i<=1;
                else response_delay<=response_delay-1;
            end
            if(pwr_bvalid_i && pwr_bready_o) begin
                pwr_bvalid_i<=0; response_pending<=0; write_active<=0;
                responses<=responses+1;
            end
            if(performance_active && frag_valid_i && frag_ready_o && frag_kind_i==0) begin
                if(perf_pixels==0) perf_first<=cycles;
                perf_last<=cycles;
                perf_pixels<=perf_pixels+int'(frag_lane_valid_i[0])+int'(frag_lane_valid_i[1]);
            end
            if(performance_active && passed_o!=0) begin
                if(perf_passed==0) perf_write_first<=cycles;
                perf_write_last<=cycles;
                perf_passed<=perf_passed+int'(passed_o);
            end
            if(work_done_o && (write_active || read_active || prd_rvalid_i || pwr_bvalid_i))
                $fatal(1,"DMA done before bus drain");
        end
    end

    task tick(input integer n);
        repeat(n) @(negedge clk_i);
    endtask
    task launch(input logic work_kind, input logic [31:0] descriptor,
                input logic [19:0] range_bits);
        work_valid_i=1; work_kind_i=work_kind; work_desc_i=descriptor; work_range_i=range_bits;
        if(!work_kind) begin
            expected_target=memory[descriptor]; saved_descriptor=descriptor;
        end
        do @(posedge clk_i); while(!work_ready_o);
        @(negedge clk_i); work_valid_i=0;
    endtask
    task job(input logic [4:0] x, input logic [4:0] y);
        tjob_ready_i=1;
        do @(posedge clk_i); while(!tjob_valid_o);
        if(tjob_kind_o!==work_kind_i) $fatal(1,"job kind");
        if(!tjob_kind_o && (tjob_tile_x_o!==x || tjob_tile_y_o!==y ||
            tjob_bin_base_o!==expected_target[255:224] ||
            tjob_target_w_o!==expected_target[171:160] ||
            tjob_target_h_o!==expected_target[183:172] || tjob_depth24_o!==expected_target[185]))
            $fatal(1,"job shape/order job=%0d xy=%0d,%0d expected=%0d,%0d",job_count,
                   tjob_tile_x_o,tjob_tile_y_o,x,y);
        if(tjob_kind_o) invalidations++;
        else job_count++;
        @(negedge clk_i); tjob_ready_i=0;
    endtask
    task send_packet;
        frag_valid_i=1;
        do @(posedge clk_i); while(!frag_ready_o);
        @(negedge clk_i); frag_valid_i=0;
        fragments++;
    endtask
    task header(input logic [2:0] header_kind, input logic [31:0] header_address);
        frag_kind_i=header_kind; frag_primary_i={32'b0,header_address}; frag_lane_valid_i=0;
        frag_x_i=0; frag_y_i=0; frag_depth_i=0; frag_tex0_i=0; frag_tex1_i=0;
        frag_fog_i=0; frag_coverage_i=0;
        send_packet();
    endtask
    task wait_work;
        wait(work_done_o); tick(1);
        if(!quiet_o) $fatal(1,"work done without quiet");
        if(writes!=responses) $fatal(1,"work done before all B");
        tjob_ready_i=0; work_count++;
    endtask
    task abort_case(input integer which, input logic [31:0] descriptor,
                    input logic [31:0] state_address);
        if(which==0) hold_ar=1;
        if(which==3) hold_aw=1;
        launch(0,descriptor,0);
        if(which==0) begin
            wait(prd_arvalid_o); tick(1); stop_i=1; tick(3);
            if(!prd_arvalid_o || quiet_o) $fatal(1,"held metadata AR lost");
            hold_ar=0;
        end else begin
            job(0,0);
            if(which==4) begin
                hold_ar=1; wait(dma_busy_o && prd_arvalid_o); tick(1);
                stop_i=1; tick(3); hold_ar=0;
            end else if(which==1) begin
                wait(frag_ready_o); tick(1);
                hold_ar=1; header(1,state_address);
                wait(prd_arvalid_o && prd_arlen_o==3); tick(1);
                stop_i=1; tick(3); hold_ar=0;
            end else if(which==2) begin
                header(2,state_address); wait(pixel_busy_o); tick(3); stop_i=1;
            end else begin
                header(3,0); wait(pwr_awvalid_o); tick(1);
                stop_i=1; tick(3);
                if(!pwr_awvalid_o || quiet_o) $fatal(1,"held target AW lost");
                hold_aw=0;
            end
        end
        wait(quiet_o); tick(2);
        if(work_done_o || read_active || write_active || frag_ready_o)
            $fatal(1,"ABORT backend drain mode=%0d",which);
        stop_i=0; tick(2);
    endtask
    initial begin
        clk_i=0; rst_n_i=0; soft_reset_i=0; stop_i=0;
        work_valid_i=0; work_kind_i=0; work_desc_i=0; work_range_i=0; tjob_ready_i=0;
        frag_valid_i=0; frag_kind_i=0; frag_lane_valid_i=0;
        frag_x_i=0; frag_y_i=0; frag_depth_i=0; frag_primary_i=0;
        frag_tex0_i=0; frag_tex1_i=0; frag_fog_i=0; frag_coverage_i=0;
        read_active=0; write_active=0; response_pending=0;
        prd_rvalid_i=0; prd_rdata_i=0; prd_rlast_i=0; pwr_bvalid_i=0;
        hold_ar=0; hold_aw=0; cycles=0; reads=0; writes=0; responses=0; splits=0;
        cases=0; pairs=0; records=0; job_count=0; invalidations=0; fragments=0; work_count=0;
        performance_active=0; perf_pixels=0; perf_passed=0;
        tick(4); rst_n_i=1; tick(2);
        if(!$value$plusargs("VECTORS=%s",filename)) $fatal(1,"VECTORS missing");
        file=$fopen(filename,"r"); if(file==0) $fatal(1,"open vectors");
        while(!$feof(file)) begin
            count=$fscanf(file,"%s",op); if(count!=1) break;
            records++;
            case(op)
                "M": begin
                    count=$fscanf(file,"%h %h",address,word_value);
                    if(count!=2) $fatal(1,"image");
                    memory[address]=word_value;
                end
                "W": begin
                    count=$fscanf(file,"%h %h %h",kind,address,rectangle);
                    if(count!=3) $fatal(1,"work");
                    launch(kind,address,rectangle);
                end
                "J": begin
                    count=$fscanf(file,"%h %h",expected_x,expected_y);
                    if(count!=2) $fatal(1,"job");
                    job(expected_x,expected_y);
                end
                "F": begin
                    count=$fscanf(file,"%h %h %h %h %h %h %h %h %h %h",
                        frag_kind_i,frag_lane_valid_i,frag_x_i,frag_y_i,frag_depth_i,
                        frag_primary_i,frag_tex0_i,frag_tex1_i,frag_fog_i,frag_coverage_i);
                    if(count!=10) $fatal(1,"packet");
                    send_packet();
                end
                "V": begin
                    tick(7);
                    if(work_done_o || quiet_o) $fatal(1,"invalidate completed before ready");
                    tjob_ready_i=1;
                end
                "P": begin
                    count=$fscanf(file,"%h",address);
                    // Observe the state read transaction; sampling starts after its last R.
                    do @(posedge clk_i); while(!(prd_arvalid_o && prd_arready_i && prd_araddr_o==address));
                    do @(posedge clk_i); while(!(prd_rvalid_i && prd_rready_o && prd_rlast_i));
                    tick(2);
                    performance_active=1; perf_pixels=0; perf_passed=0;
                end
                "R": begin
                    wait(perf_passed==1024); tick(1);
                    if(perf_pixels!=1024 || perf_last-perf_first+1!=512 ||
                        perf_write_last-perf_write_first+1!=512)
                        $fatal(1,"backend II1 pixels=%0d inputspan=%0d outputspan=%0d",perf_pixels,
                               perf_last-perf_first+1,perf_write_last-perf_write_first+1);
                    $display("PERF backend: input/output 2.000000 pixel/cycle, pair span512");
                    performance_active=0;
                end
                "D": wait_work();
                "E": begin
                    count=$fscanf(file,"%h %h",address,word_value);
                    if(count!=2) $fatal(1,"expected");
                    if(memory[address]!==word_value)
                        $fatal(1,"backend frame=%0d record=%0d addr=%h actual=%h expected=%h",
                               work_count,records,address,memory[address],word_value);
                end
                "A": begin
                    count=$fscanf(file,"%h %h %h",mode,address,word_value);
                    if(count!=3) $fatal(1,"abort record");
                    abort_case(mode,address,word_value[31:0]);
                end
                "Q": break;
                default: $fatal(1,"unknown vector %s",op);
            endcase
        end
        $fclose(file);
        if(writes!=responses || invalidations!=4 || splits==0) $fatal(1,"backend coverage");
        $display("PASS backend frames/invalidate=%0d jobs=%0d packets=%0d reads=%0d writes=%0d",
                 work_count,job_count,fragments,reads,writes);
        $finish;
    end
endmodule
