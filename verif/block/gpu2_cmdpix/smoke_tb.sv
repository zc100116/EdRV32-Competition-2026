module smoke_tb;
    logic clk_i;
    logic rst_n_i;
    logic [31:0] s_apb_paddr_i;
    logic [31:0] s_apb_pwdata_i;
    logic s_apb_psel_i;
    logic s_apb_penable_i;
    logic s_apb_pwrite_i;
    logic [31:0] s_apb_prdata_o;
    logic s_apb_pready_o;
    logic s_apb_pslverr_o;
    logic irq_o;
    logic [31:0] m_axi_araddr_o;
    logic [7:0] m_axi_arlen_o;
    logic [2:0] m_axi_arsize_o;
    logic [1:0] m_axi_arburst_o;
    logic m_axi_arid_o;
    logic m_axi_arvalid_o;
    logic m_axi_arready_i;
    logic [31:0] m_axi_awaddr_o;
    logic [7:0] m_axi_awlen_o;
    logic [2:0] m_axi_awsize_o;
    logic [1:0] m_axi_awburst_o;
    logic m_axi_awid_o;
    logic m_axi_awvalid_o;
    logic m_axi_awready_i;
    logic m_axi_rid_i;
    logic [255:0] m_axi_rdata_i;
    logic [1:0] m_axi_rresp_i;
    logic m_axi_rlast_i;
    logic m_axi_rvalid_i;
    logic m_axi_rready_o;
    logic [255:0] m_axi_wdata_o;
    logic [31:0] m_axi_wstrb_o;
    logic m_axi_wlast_o;
    logic m_axi_wvalid_o;
    logic m_axi_wready_i;
    logic m_axi_bid_i;
    logic [1:0] m_axi_bresp_i;
    logic m_axi_bvalid_i;
    logic m_axi_bready_o;
    always #5 clk_i=~clk_i;
    edrv32_gpu2_top dut (
        .clk_gpu_i(clk_i),
        .rst_gpu_n_i(rst_n_i),
        .s_apb_paddr_i(s_apb_paddr_i),
        .s_apb_pwdata_i(s_apb_pwdata_i),
        .s_apb_psel_i(s_apb_psel_i),
        .s_apb_penable_i(s_apb_penable_i),
        .s_apb_pwrite_i(s_apb_pwrite_i),
        .s_apb_prdata_o(s_apb_prdata_o),
        .s_apb_pready_o(s_apb_pready_o),
        .s_apb_pslverr_o(s_apb_pslverr_o),
        .irq_o(irq_o),
        .m_axi_araddr_o(m_axi_araddr_o),
        .m_axi_arlen_o(m_axi_arlen_o),
        .m_axi_arsize_o(m_axi_arsize_o),
        .m_axi_arburst_o(m_axi_arburst_o),
        .m_axi_arid_o(m_axi_arid_o),
        .m_axi_arvalid_o(m_axi_arvalid_o),
        .m_axi_arready_i(m_axi_arready_i),
        .m_axi_awaddr_o(m_axi_awaddr_o),
        .m_axi_awlen_o(m_axi_awlen_o),
        .m_axi_awsize_o(m_axi_awsize_o),
        .m_axi_awburst_o(m_axi_awburst_o),
        .m_axi_awid_o(m_axi_awid_o),
        .m_axi_awvalid_o(m_axi_awvalid_o),
        .m_axi_awready_i(m_axi_awready_i),
        .m_axi_rid_i(m_axi_rid_i),
        .m_axi_rdata_i(m_axi_rdata_i),
        .m_axi_rresp_i(m_axi_rresp_i),
        .m_axi_rlast_i(m_axi_rlast_i),
        .m_axi_rvalid_i(m_axi_rvalid_i),
        .m_axi_rready_o(m_axi_rready_o),
        .m_axi_wdata_o(m_axi_wdata_o),
        .m_axi_wstrb_o(m_axi_wstrb_o),
        .m_axi_wlast_o(m_axi_wlast_o),
        .m_axi_wvalid_o(m_axi_wvalid_o),
        .m_axi_wready_i(m_axi_wready_i),
        .m_axi_bid_i(m_axi_bid_i),
        .m_axi_bresp_i(m_axi_bresp_i),
        .m_axi_bvalid_i(m_axi_bvalid_i),
        .m_axi_bready_o(m_axi_bready_o)
    );
    logic [255:0] memory [logic [31:0]];
    logic read_active, write_active, response_pending;
    logic [31:0] read_address, write_address, write_origin;
    logic read_id, write_id;
    integer read_left, write_left, response_delay;
    integer cycles, reads, writes, responses, records, file, count;
    integer submit_cycle, frame_cycle, done_cycle, last_target_b;
    integer geometry_commands, tile_jobs, texture_reads, fragments, states, clears, ends;
    integer reg_checks, irq_checks, stats_checks, byte_checks;
    logic [31:0] address, expected_value, apb_value;
    logic [255:0] word_value;
    logic [31:0] expected_perf [0:14];
    logic [3:0] delayed_event [0:14];
    logic [3:0] observed_event [0:14];
    string filename, op;
    assign m_axi_arready_i=!read_active && cycles%5!=0;
    assign m_axi_awready_i=!write_active && cycles%7!=0;
    assign m_axi_wready_i=write_active && !response_pending && cycles%4!=0;
    always @(posedge clk_i) begin
        if(rst_n_i) begin
            cycles<=cycles+1;
            if(cycles>2000000) $fatal(1,"GPU timeout G=%0d P=%0d fetch=%0d decode=%0d Tquiet=%b setup=%b raster=%b tex=%b pixels=%0d",
                dut.u_geom.state_r,dut.u_cmdpix.u_backend.state_r,
                dut.u_cmdpix.u_control.fetch_r,dut.u_cmdpix.u_control.decode_r,
                dut.tile_quiet_w,dut.u_tile.setup_busy_w,dut.u_tile.raster_busy_w,
                dut.u_tile.texture_busy_w,fragments);
            if(s_apb_psel_i && s_apb_penable_i && s_apb_pwrite_i && s_apb_paddr_i==32'h28)
                submit_cycle<=cycles;
            if(dut.u_cmdpix.frame_done_w) frame_cycle<=cycles;
            if(dut.u_cmdpix.list_done_w) done_cycle<=cycles;
            if(dut.gcmd_valid_w && dut.gcmd_ready_w) geometry_commands<=geometry_commands+1;
            if(dut.tjob_valid_w && dut.tjob_ready_w) tile_jobs<=tile_jobs+1;
            if(dut.ttex_arvalid_w && dut.ttex_arready_w) texture_reads<=texture_reads+1;
            if(dut.frag_valid_w && dut.frag_ready_w) begin
                case(dut.frag_kind_w)
                    0: fragments<=fragments+int'(dut.frag_lane_valid_w[0])+int'(dut.frag_lane_valid_w[1]);
                    1: states<=states+1;
                    2: clears<=clears+1;
                    3: ends<=ends+1;
                    default: $fatal(1,"reserved fragment kind");
                endcase
            end
            if(m_axi_arvalid_o && m_axi_arready_i) begin
                if(m_axi_araddr_o[4:0]!=0 || int'(m_axi_araddr_o[11:0])+32*(int'(m_axi_arlen_o)+1)>4096)
                    $fatal(1,"AR alignment/4K addr=%h len=%0d",m_axi_araddr_o,m_axi_arlen_o);
                if(m_axi_arsize_o!=5 || m_axi_arburst_o!=1) $fatal(1,"AR attributes");
                read_active<=1; read_id<=m_axi_arid_o; read_address<=m_axi_araddr_o;
                read_left<=int'(m_axi_arlen_o); reads<=reads+1;
            end
            if(m_axi_rvalid_i && m_axi_rready_o) begin
                m_axi_rvalid_i<=0;
                if(m_axi_rlast_i) read_active<=0;
                else begin read_address<=read_address+32; read_left<=read_left-1; end
            end
            if(read_active && !m_axi_rvalid_i && cycles%3!=0) begin
                // Ddr defines unwritten sparse bytes as zero.
                m_axi_rdata_i<=memory.exists(read_address) ? memory[read_address] : 256'b0;
                m_axi_rvalid_i<=1; m_axi_rid_i<=read_id;
                m_axi_rlast_i<=read_left==0; m_axi_rresp_i<=0;
            end
            if(m_axi_awvalid_o && m_axi_awready_i) begin
                if(m_axi_awaddr_o[4:0]!=0 || int'(m_axi_awaddr_o[11:0])+32*(int'(m_axi_awlen_o)+1)>4096)
                    $fatal(1,"AW alignment/4K addr=%h len=%0d",m_axi_awaddr_o,m_axi_awlen_o);
                if(m_axi_awsize_o!=5 || m_axi_awburst_o!=1) $fatal(1,"AW attributes");
                write_active<=1; write_id<=m_axi_awid_o;
                write_address<=m_axi_awaddr_o; write_origin<=m_axi_awaddr_o;
                write_left<=int'(m_axi_awlen_o); writes<=writes+1;
            end
            if(m_axi_wvalid_o && m_axi_wready_i) begin
                if(m_axi_wlast_o!==(write_left==0)) $fatal(1,"WLAST/length");
                if(!memory.exists(write_address)) memory[write_address]=0;
                for(integer b=0;b<32;b=b+1)
                    if(m_axi_wstrb_o[b]) memory[write_address][b*8+:8]=m_axi_wdata_o[b*8+:8];
                if(m_axi_wlast_o) begin response_pending<=1; response_delay<=7; end
                else begin write_address<=write_address+32; write_left<=write_left-1; end
            end
            if(response_pending && !m_axi_bvalid_i) begin
                if(response_delay==0) begin
                    m_axi_bvalid_i<=1; m_axi_bid_i<=write_id; m_axi_bresp_i<=0;
                end else response_delay<=response_delay-1;
            end
            if(m_axi_bvalid_i && m_axi_bready_o) begin
                m_axi_bvalid_i<=0; response_pending<=0; write_active<=0;
                responses<=responses+1;
                if(write_origin>=32'h10000 && write_origin<32'h20000) last_target_b<=cycles;
            end
            if(dut.u_cmdpix.frame_done_w && write_active) $fatal(1,"retired before B drain");
        end
    end
    assign observed_event[0]={3'b0,dut.u_cmdpix.busy_w};
    assign observed_event[1]=dut.perf_geom_w[3:0];
    assign observed_event[2]=dut.perf_geom_w[7:4];
    assign observed_event[3]=dut.perf_geom_w[11:8];
    assign observed_event[4]={2'b0,dut.u_cmdpix.passed_w};
    assign observed_event[5]=dut.perf_tile_w[3:0];
    assign observed_event[6]={3'b0,((m_axi_arvalid_o && !m_axi_arready_i) ||
        ((read_active || m_axi_arvalid_o) && m_axi_rready_o && !m_axi_rvalid_i))};
    assign observed_event[7]={3'b0,((m_axi_awvalid_o && !m_axi_awready_i) ||
        (m_axi_wvalid_o && !m_axi_wready_i) || (m_axi_bready_o && !m_axi_bvalid_i))};
    assign observed_event[8]=dut.perf_geom_w[15:12];
    assign observed_event[9]=dut.perf_tile_w[7:4];
    assign observed_event[10]=dut.perf_tile_w[11:8];
    assign observed_event[11]=dut.perf_tile_w[15:12];
    assign observed_event[12]={3'b0,dut.u_cmdpix.target_dma_busy_w};
    assign observed_event[13]=dut.perf_geom_w[19:16];
    assign observed_event[14]=dut.perf_tile_w[19:16];
    always @(posedge clk_i) begin
        if(!rst_n_i || !dut.u_cmdpix.rst_cmd_n_w || (s_apb_psel_i && s_apb_penable_i &&
            s_apb_pwrite_i && s_apb_paddr_i[11:0]==4 && s_apb_pwdata_i[3])) begin
            for(integer p=0;p<15;p=p+1) begin expected_perf[p]<=0; delayed_event[p]<=0; end
        end else begin
            for(integer p=0;p<15;p=p+1) begin
                expected_perf[p]<=expected_perf[p]+{28'b0,delayed_event[p]};
                delayed_event[p]<=observed_event[p];
            end
        end
    end

    task tick(input integer n);
        repeat(n) @(negedge clk_i);
    endtask
    task apb_write(input logic [31:0] offset, input logic [31:0] value);
        s_apb_psel_i=1; s_apb_penable_i=0; s_apb_pwrite_i=1;
        s_apb_paddr_i=offset; s_apb_pwdata_i=value; tick(1);
        s_apb_penable_i=1; tick(1); s_apb_psel_i=0; s_apb_penable_i=0;
    endtask
    task apb_read(input logic [31:0] offset, output logic [31:0] value);
        s_apb_psel_i=1; s_apb_penable_i=0; s_apb_pwrite_i=0;
        s_apb_paddr_i=offset; s_apb_pwdata_i=0; tick(1);
        s_apb_penable_i=1; @(posedge clk_i); #1;
        if(!s_apb_pready_o || s_apb_pslverr_o) $fatal(1,"APB response");
        value=s_apb_prdata_o;
        @(negedge clk_i); s_apb_psel_i=0; s_apb_penable_i=0;
    endtask
    initial begin
        clk_i=0; rst_n_i=0;
        s_apb_paddr_i=0; s_apb_pwdata_i=0; s_apb_psel_i=0; s_apb_penable_i=0; s_apb_pwrite_i=0;
        read_active=0; write_active=0; response_pending=0;
        m_axi_rvalid_i=0; m_axi_rdata_i=0; m_axi_rlast_i=0; m_axi_rid_i=0; m_axi_rresp_i=0;
        m_axi_bvalid_i=0; m_axi_bid_i=0; m_axi_bresp_i=0;
        cycles=0; reads=0; writes=0; responses=0; records=0;
        submit_cycle=-1; frame_cycle=-1; done_cycle=-1; last_target_b=-1;
        geometry_commands=0; tile_jobs=0; texture_reads=0; fragments=0; states=0; clears=0; ends=0;
        reg_checks=0; irq_checks=0; stats_checks=0; byte_checks=0;
        tick(4); rst_n_i=1; tick(4);
        if(!$value$plusargs("VECTORS=%s",filename)) $fatal(1,"VECTORS missing");
        file=$fopen(filename,"r"); if(file==0) $fatal(1,"open smoke vectors");
        while(!$feof(file)) begin
            count=$fscanf(file,"%s",op); if(count!=1) break;
            records++;
            case(op)
                "M": begin count=$fscanf(file,"%h %h",address,word_value); memory[address]=word_value; end
                "WR": begin count=$fscanf(file,"%h %h",address,expected_value); apb_write(address,expected_value); end
                "RD": begin
                    count=$fscanf(file,"%h %h",address,expected_value); apb_read(address,apb_value);
                    if(apb_value!==expected_value) $fatal(1,"register record=%0d addr=%h actual=%h expected=%h",
                                                         records,address,apb_value,expected_value);
                    reg_checks++;
                end
                "IRQ": begin count=$fscanf(file,"%h",expected_value);
                    if(irq_o!==expected_value[0]) $fatal(1,"IRQ record=%0d",records); irq_checks++; end
                "STATS": begin
                    for(integer p=0;p<16;p=p+1) begin
                        apb_read(32'h40+32'(p)*4,apb_value);
                        if(p==15) begin if(apb_value!=0) $fatal(1,"PERF15"); end
                        else if(apb_value!==expected_perf[p])
                            $fatal(1,"PERF%0d actual=%0d expected=%0d",p,apb_value,expected_perf[p]);
                        stats_checks++;
                    end
                end
                "DONE": begin
                    do begin
                        apb_read(20,apb_value); if(apb_value!=0) $fatal(1,"GPU ERR_CODE=%0d",apb_value);
                        apb_read(44,apb_value);
                    end while(apb_value!=1);
                    if(writes!=responses || write_active || read_active) $fatal(1,"DONE before bus drain");
                end
                "E": begin
                    count=$fscanf(file,"%h %h",address,word_value);
                    if(!memory.exists(address) || memory[address]!==word_value)
                        $fatal(1,"DDR record=%0d addr=%h actual=%h expected=%h",records,address,memory[address],word_value);
                    byte_checks+=32;
                end
                "COVER": begin count=$fscanf(file,"%h",expected_value);
                    if(fragments!=int'(expected_value))
                        $fatal(1,"pixel coverage actual=%0d pass=%0d expected=%0d",fragments,expected_perf[4],expected_value);
                end
                "Q": break;
                default: $fatal(1,"unknown smoke record %s",op);
            endcase
        end
        $fclose(file);
        if(geometry_commands!=7 || tile_jobs!=1 || texture_reads==0 ||
            states!=1 || clears!=1 || ends!=1 || frame_cycle<=last_target_b || submit_cycle<0)
            $fatal(1,"missing package work G=%0d T=%0d tex=%0d state/clear/end=%0d/%0d/%0d",
                   geometry_commands,tile_jobs,texture_reads,states,clears,ends);
        $display("PASS GPU textured triangle: frame_cycles=%0d list_cycles=%0d last_B_cycles=%0d pixels=%0d bytes=%0d regs=%0d perf=%0d IRQ=%0d reads=%0d writes=%0d",
                 frame_cycle-submit_cycle,done_cycle-submit_cycle,last_target_b-submit_cycle,
                 fragments,byte_checks,reg_checks,stats_checks,irq_checks,reads,writes);
        $finish;
    end
endmodule
