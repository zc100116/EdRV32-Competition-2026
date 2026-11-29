module package_tb;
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
    logic grd_arvalid_i;
    logic grd_arready_o;
    logic [31:0] grd_araddr_i;
    logic [3:0] grd_arlen_i;
    logic grd_rvalid_o;
    logic grd_rready_i;
    logic [255:0] grd_rdata_o;
    logic [1:0] grd_rresp_o;
    logic grd_rlast_o;
    logic tlist_arvalid_i;
    logic tlist_arready_o;
    logic [31:0] tlist_araddr_i;
    logic [3:0] tlist_arlen_i;
    logic tlist_rvalid_o;
    logic tlist_rready_i;
    logic [255:0] tlist_rdata_o;
    logic [1:0] tlist_rresp_o;
    logic tlist_rlast_o;
    logic ttex_arvalid_i;
    logic ttex_arready_o;
    logic [31:0] ttex_araddr_i;
    logic [3:0] ttex_arlen_i;
    logic ttex_rvalid_o;
    logic ttex_rready_i;
    logic [255:0] ttex_rdata_o;
    logic [1:0] ttex_rresp_o;
    logic ttex_rlast_o;
    logic gwr_awvalid_i;
    logic gwr_awready_o;
    logic [31:0] gwr_awaddr_i;
    logic [3:0] gwr_awlen_i;
    logic gwr_wvalid_i;
    logic gwr_wready_o;
    logic [255:0] gwr_wdata_i;
    logic [31:0] gwr_wstrb_i;
    logic gwr_wlast_i;
    logic gwr_bvalid_o;
    logic gwr_bready_i;
    logic [1:0] gwr_bresp_o;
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
    logic gcmd_valid_o;
    logic gcmd_ready_i;
    logic [255:0] gcmd_data_o;
    logic geom_idle_i;
    logic geom_quiet_i;
    logic geom_slot_ready_valid_i;
    logic geom_slot_ready_slot_i;
    logic tile_quiet_i;
    logic gpu_stop_o;
    logic [19:0] perf_geom_i;
    logic [19:0] perf_tile_i;
    always #5 clk_i=~clk_i;
    edrv32_gpu2_cmdpix #(.COLOR_BITS(32), .DEPTH_BITS(24)) dut (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .s_apb_paddr_i(s_apb_paddr_i),
        .s_apb_pwdata_i(s_apb_pwdata_i),
        .s_apb_psel_i(s_apb_psel_i),
        .s_apb_penable_i(s_apb_penable_i),
        .s_apb_pwrite_i(s_apb_pwrite_i),
        .s_apb_prdata_o(s_apb_prdata_o),
        .s_apb_pready_o(s_apb_pready_o),
        .s_apb_pslverr_o(s_apb_pslverr_o),
        .irq_o(irq_o),
        .grd_arvalid_i(grd_arvalid_i),
        .grd_arready_o(grd_arready_o),
        .grd_araddr_i(grd_araddr_i),
        .grd_arlen_i(grd_arlen_i),
        .grd_rvalid_o(grd_rvalid_o),
        .grd_rready_i(grd_rready_i),
        .grd_rdata_o(grd_rdata_o),
        .grd_rresp_o(grd_rresp_o),
        .grd_rlast_o(grd_rlast_o),
        .tlist_arvalid_i(tlist_arvalid_i),
        .tlist_arready_o(tlist_arready_o),
        .tlist_araddr_i(tlist_araddr_i),
        .tlist_arlen_i(tlist_arlen_i),
        .tlist_rvalid_o(tlist_rvalid_o),
        .tlist_rready_i(tlist_rready_i),
        .tlist_rdata_o(tlist_rdata_o),
        .tlist_rresp_o(tlist_rresp_o),
        .tlist_rlast_o(tlist_rlast_o),
        .ttex_arvalid_i(ttex_arvalid_i),
        .ttex_arready_o(ttex_arready_o),
        .ttex_araddr_i(ttex_araddr_i),
        .ttex_arlen_i(ttex_arlen_i),
        .ttex_rvalid_o(ttex_rvalid_o),
        .ttex_rready_i(ttex_rready_i),
        .ttex_rdata_o(ttex_rdata_o),
        .ttex_rresp_o(ttex_rresp_o),
        .ttex_rlast_o(ttex_rlast_o),
        .gwr_awvalid_i(gwr_awvalid_i),
        .gwr_awready_o(gwr_awready_o),
        .gwr_awaddr_i(gwr_awaddr_i),
        .gwr_awlen_i(gwr_awlen_i),
        .gwr_wvalid_i(gwr_wvalid_i),
        .gwr_wready_o(gwr_wready_o),
        .gwr_wdata_i(gwr_wdata_i),
        .gwr_wstrb_i(gwr_wstrb_i),
        .gwr_wlast_i(gwr_wlast_i),
        .gwr_bvalid_o(gwr_bvalid_o),
        .gwr_bready_i(gwr_bready_i),
        .gwr_bresp_o(gwr_bresp_o),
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
        .m_axi_bready_o(m_axi_bready_o),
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
        .gcmd_valid_o(gcmd_valid_o),
        .gcmd_ready_i(gcmd_ready_i),
        .gcmd_data_o(gcmd_data_o),
        .geom_idle_i(geom_idle_i),
        .geom_quiet_i(geom_quiet_i),
        .geom_slot_ready_valid_i(geom_slot_ready_valid_i),
        .geom_slot_ready_slot_i(geom_slot_ready_slot_i),
        .tile_quiet_i(tile_quiet_i),
        .gpu_stop_o(gpu_stop_o),
        .perf_geom_i(perf_geom_i),
        .perf_tile_i(perf_tile_i)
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
    logic read_id, write_id;
    logic bad_read;
    logic [31:0] bad_read_address;
    logic bad_write;
    logic [1:0] bad_read_response, bad_write_response;
    logic hold_geometry;
    logic relaxed_geometry;
    logic [1:0] geometry_delay;
    logic geometry_slot;
    logic publish_ready;
    logic [255:0] expected_commands [$];
    logic [255:0] expected_command;
    logic [255:0] seen_ops;
    logic [31:0] apb_value, expected_value;
    logic [31:0] wanted_done;
    logic [31:0] expected_perf [0:14];
    logic [3:0] delayed_event [0:14];
    logic [3:0] observed_event [0:14];
    integer stats_checks, reg_checks, irq_checks;
    string filename, op;
    logic [31:0] address;
    logic [255:0] word_value;
    assign m_axi_arready_i=!hold_ar && !read_active && cycles%5!=0;
    assign m_axi_awready_i=!hold_aw && !write_active && cycles%7!=0;
    assign m_axi_wready_i=write_active && !response_pending && cycles%4!=0;
    always @(posedge clk_i) begin
        if(rst_n_i) begin
            cycles<=cycles+1;
            if(cycles>10000000) $fatal(1,"DMA timeout state=%0d record=%0d",dut.u_backend.state_r,records);
            if(m_axi_arvalid_o && m_axi_arready_i) begin
                if(m_axi_araddr_o[4:0]!=0 || int'(m_axi_araddr_o[11:0])+32*(int'(m_axi_arlen_o)+1)>4096)
                    $fatal(1,"AR alignment/4K addr=%h len=%0d",m_axi_araddr_o,m_axi_arlen_o);
                read_active<=1; read_id<=m_axi_arid_o; read_address<=m_axi_araddr_o; read_left<=int'(m_axi_arlen_o);
                reads<=reads+1;
                if(m_axi_araddr_o[11:0]==0) splits<=splits+1;
            end
            if(m_axi_rvalid_i && m_axi_rready_o) begin
                m_axi_rvalid_i<=0;
                if(m_axi_rlast_i) read_active<=0;
                else begin read_address<=read_address+32; read_left<=read_left-1; end
            end
            if(read_active && !m_axi_rvalid_i && cycles%3!=0) begin
                if(!memory.exists(read_address)) $fatal(1,"read outside image %h",read_address);
                m_axi_rvalid_i<=1; m_axi_rid_i<=read_id;
                m_axi_rdata_i<=memory[read_address]; m_axi_rlast_i<=read_left==0;
                m_axi_rresp_i<=bad_read && read_address==bad_read_address ? bad_read_response : 2'b0;
            end
            if(m_axi_awvalid_o && m_axi_awready_i) begin
                if(m_axi_awaddr_o[4:0]!=0 || int'(m_axi_awaddr_o[11:0])+32*(int'(m_axi_awlen_o)+1)>4096)
                    $fatal(1,"AW alignment/4K addr=%h len=%0d",m_axi_awaddr_o,m_axi_awlen_o);
                write_active<=1; write_id<=m_axi_awid_o; write_address<=m_axi_awaddr_o; write_left<=int'(m_axi_awlen_o);
                writes<=writes+1;
            end
            if(m_axi_wvalid_o && m_axi_wready_i) begin
                if(m_axi_wlast_o!==(write_left==0)) $fatal(1,"WLAST/length");
                for(integer b=0;b<32;b=b+1)
                    if(m_axi_wstrb_o[b]) memory[write_address][b*8+:8]=m_axi_wdata_o[b*8+:8];
                if(m_axi_wlast_o) begin response_pending<=1; response_delay<=7; end
                else begin write_address<=write_address+32; write_left<=write_left-1; end
            end
            if(response_pending && !m_axi_bvalid_i) begin
                if(response_delay==0) begin
                    m_axi_bvalid_i<=1; m_axi_bid_i<=write_id;
                    m_axi_bresp_i<=bad_write ? bad_write_response : 2'b0;
                end
                else response_delay<=response_delay-1;
            end
            if(m_axi_bvalid_i && m_axi_bready_o) begin
                m_axi_bvalid_i<=0; response_pending<=0; write_active<=0;
                responses<=responses+1;
            end
            if(performance_active && frag_valid_i && frag_ready_o && frag_kind_i==0) begin
                if(perf_pixels==0) perf_first<=cycles;
                perf_last<=cycles;
                perf_pixels<=perf_pixels+int'(frag_lane_valid_i[0])+int'(frag_lane_valid_i[1]);
            end
            if(performance_active && dut.passed_w!=0) begin
                if(perf_passed==0) perf_write_first<=cycles;
                perf_write_last<=cycles;
                perf_passed<=perf_passed+int'(dut.passed_w);
            end
            if(dut.frame_done_w && write_active)
                $fatal(1,"DMA done before bus drain");
        end
    end



    assign observed_event[0]={3'b0,dut.busy_w};
    assign observed_event[1]=perf_geom_i[3:0];
    assign observed_event[2]=perf_geom_i[7:4];
    assign observed_event[3]=perf_geom_i[11:8];
    assign observed_event[4]={2'b0,dut.passed_w};
    assign observed_event[5]=perf_tile_i[3:0];
    assign observed_event[6]={3'b0,((m_axi_arvalid_o && !m_axi_arready_i) ||
        ((read_active || m_axi_arvalid_o) && m_axi_rready_o && !m_axi_rvalid_i))};
    assign observed_event[7]={3'b0,((m_axi_awvalid_o && !m_axi_awready_i) ||
        (m_axi_wvalid_o && !m_axi_wready_i) || (m_axi_bready_o && !m_axi_bvalid_i))};
    assign observed_event[8]=perf_geom_i[15:12];
    assign observed_event[9]=perf_tile_i[7:4];
    assign observed_event[10]=perf_tile_i[11:8];
    assign observed_event[11]=perf_tile_i[15:12];
    assign observed_event[12]={3'b0,dut.target_dma_busy_w};
    assign observed_event[13]=perf_geom_i[19:16];
    assign observed_event[14]=perf_tile_i[19:16];
    always @(posedge clk_i) begin
        if(!rst_n_i || !dut.rst_cmd_n_w || (s_apb_psel_i && s_apb_penable_i &&
            s_apb_pwrite_i && s_apb_paddr_i[11:0]==4 && s_apb_pwdata_i[3])) begin
            for(integer p=0;p<15;p=p+1) begin expected_perf[p]<=0; delayed_event[p]<=0; end
        end else begin
            for(integer p=0;p<15;p=p+1) begin
                expected_perf[p]<=expected_perf[p]+{28'b0,delayed_event[p]};
                delayed_event[p]<=observed_event[p];
            end
        end
    end

    // Geometry service substitute: accepts exact command words and publishes a slot
    // only after its bounded service delay. It issues no memory transactions.
    assign grd_arvalid_i=0;
    assign grd_araddr_i=0;
    assign grd_arlen_i=0;
    assign grd_rready_i=1;
    assign gwr_awvalid_i=0;
    assign gwr_awaddr_i=0;
    assign gwr_awlen_i=0;
    assign gwr_wvalid_i=0;
    assign gwr_wdata_i=0;
    assign gwr_wstrb_i=0;
    assign gwr_wlast_i=0;
    assign gwr_bready_i=1;
    assign tlist_arvalid_i=0;
    assign tlist_araddr_i=0;
    assign tlist_arlen_i=0;
    assign tlist_rready_i=1;
    assign ttex_arvalid_i=0;
    assign ttex_araddr_i=0;
    assign ttex_arlen_i=0;
    assign ttex_rready_i=1;
    always @(posedge clk_i) begin
        if(!rst_n_i) begin
            gcmd_ready_i<=1; geom_idle_i<=1; geom_quiet_i<=1; tile_quiet_i<=1;
            geom_slot_ready_valid_i<=0; geom_slot_ready_slot_i<=0;
            geometry_delay<=0; geometry_slot<=0; publish_ready<=0;
        end else begin
            geom_slot_ready_valid_i<=0;
            geom_quiet_i<=1; tile_quiet_i<=1;
            if(gpu_stop_o) begin
                geometry_delay<=0; gcmd_ready_i<=0; geom_idle_i<=1; publish_ready<=0;
            end else begin
                gcmd_ready_i<=geometry_delay<=1;
                geom_idle_i<=geometry_delay<=1 && !hold_geometry;
                if(geometry_delay!=0) geometry_delay<=geometry_delay-1;
                if(geometry_delay==1 && publish_ready) begin
                    geom_slot_ready_valid_i<=1; geom_slot_ready_slot_i<=geometry_slot;
                    publish_ready<=0;
                end
                if(gcmd_valid_o && gcmd_ready_i) begin
                    geometry_delay<=2; gcmd_ready_i<=0; geom_idle_i<=0;
                    seen_ops[gcmd_data_o[7:0]]<=1;
                    if(!relaxed_geometry) begin
                        if(expected_commands.size()==0) $fatal(1,"unexpected G opcode %h",gcmd_data_o[7:0]);
                        expected_command=expected_commands.pop_front();
                        if(gcmd_data_o!==expected_command) $fatal(1,"G command payload/order");
                    end
                    if(gcmd_data_o[7:0]==8'h10) geometry_slot<=gcmd_data_o[8];
                    if(gcmd_data_o[7:0]==8'h41) publish_ready<=1;
                end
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
    task bell(input logic [31:0] base, input logic [31:0] n);
        do apb_read(32'h110,apb_value); while(!apb_value[0]);
        apb_write(32'h20,base); apb_write(32'h24,n); apb_write(32'h28,32'hffffffff);
    endtask
    task wait_done(input logic [31:0] n);
        do apb_read(32'h2c,apb_value); while(apb_value!=n);
        tjob_ready_i=0; work_count++;
        if(writes!=responses || expected_commands.size()!=0) $fatal(1,"list retired before services drained");
    endtask
    task abort_all;
        apb_write(4,5);
        // The caller releases any intentionally held address before polling completion.
    endtask
    task wait_abort;
        do apb_read(8,apb_value); while(!apb_value[1]);
        tick(2);
        if(read_active || write_active || gpu_stop_o) $fatal(1,"ABORT external drain");
    endtask
    task job(input logic [4:0] x, input logic [4:0] y);
        tjob_ready_i=1;
        do @(posedge clk_i); while(!tjob_valid_o);
        if(tjob_kind_o!==kind) $fatal(1,"job kind");
        if(!kind && (tjob_tile_x_o!==x || tjob_tile_y_o!==y ||
            tjob_bin_base_o!==expected_target[255:224] ||
            tjob_target_w_o!==expected_target[171:160] ||
            tjob_target_h_o!==expected_target[183:172] || tjob_depth24_o!==expected_target[185]))
            $fatal(1,"job shape/order xy=%0d,%0d expected=%0d,%0d",tjob_tile_x_o,tjob_tile_y_o,x,y);
        if(kind) invalidations++; else job_count++;
        @(negedge clk_i); tjob_ready_i=0;
    endtask
    task send_packet;
        frag_valid_i=1;
        do @(posedge clk_i); while(!frag_ready_o);
        @(negedge clk_i); frag_valid_i=0; fragments++;
    endtask
    task header(input logic [2:0] k, input logic [31:0] addr);
        frag_kind_i=k; frag_primary_i={32'b0,addr}; frag_lane_valid_i=0;
        frag_x_i=0; frag_y_i=0; frag_depth_i=0; frag_tex0_i=0; frag_tex1_i=0;
        frag_fog_i=0; frag_coverage_i=0; send_packet();
    endtask
    task abort_case(input integer which, input logic [31:0] list_address,
                    input logic [31:0] state_address);
        relaxed_geometry=1; kind=0;
        expected_target=memory[memory[list_address][95:64]];
        if(which==0) hold_ar=1;
        if(which==3) hold_aw=1;
        bell(list_address,2);
        if(which==0) begin
            wait(m_axi_arvalid_o); tick(1); abort_all();
            wait(gpu_stop_o); tick(3);
            if(!m_axi_arvalid_o) $fatal(1,"held command AR lost");
            hold_ar=0;
        end else begin
            job(0,0);
            if(which==4) begin
                hold_ar=1; wait(dut.target_dma_busy_w && m_axi_arvalid_o); tick(1);
                abort_all(); wait(gpu_stop_o); tick(3); hold_ar=0;
            end else if(which==1) begin
                wait(frag_ready_o); tick(1); hold_ar=1; header(1,state_address);
                wait(m_axi_arvalid_o && m_axi_araddr_o==state_address); tick(1);
                abort_all(); wait(gpu_stop_o); tick(3); hold_ar=0;
            end else if(which==2) begin
                header(2,state_address); wait(dut.unused_pixel_busy_w); tick(3); abort_all();
            end else begin
                header(3,0); wait(m_axi_awvalid_o); tick(1);
                abort_all(); wait(gpu_stop_o); tick(3);
                if(!m_axi_awvalid_o) $fatal(1,"held target AW lost");
                hold_aw=0;
            end
        end
        wait_abort(); relaxed_geometry=0;
    endtask
    initial begin
        clk_i=0; rst_n_i=0;
        s_apb_paddr_i=0; s_apb_pwdata_i=0; s_apb_psel_i=0; s_apb_penable_i=0; s_apb_pwrite_i=0;
        tjob_ready_i=0; perf_geom_i=0; perf_tile_i=0;
        frag_valid_i=0; frag_kind_i=0; frag_lane_valid_i=0;
        frag_x_i=0; frag_y_i=0; frag_depth_i=0; frag_primary_i=0;
        frag_tex0_i=0; frag_tex1_i=0; frag_fog_i=0; frag_coverage_i=0;
        read_active=0; write_active=0; response_pending=0;
        m_axi_rvalid_i=0; m_axi_rdata_i=0; m_axi_rlast_i=0; m_axi_rid_i=0; m_axi_rresp_i=0;
        m_axi_bvalid_i=0; m_axi_bid_i=0; m_axi_bresp_i=0;
        hold_ar=0; hold_aw=0; hold_geometry=0; relaxed_geometry=0;
        bad_read=0; bad_read_address=0; bad_write=0; bad_read_response=0; bad_write_response=0; seen_ops=0;
        cycles=0; reads=0; writes=0; responses=0; splits=0;
        cases=0; pairs=0; records=0; job_count=0; invalidations=0; fragments=0; work_count=0;
        performance_active=0; perf_pixels=0; perf_passed=0; stats_checks=0; reg_checks=0; irq_checks=0;
        tick(4); rst_n_i=1; tick(4);
        if(!$value$plusargs("VECTORS=%s",filename)) $fatal(1,"VECTORS missing");
        file=$fopen(filename,"r"); if(file==0) $fatal(1,"open vectors");
        while(!$feof(file)) begin
            count=$fscanf(file,"%s",op); if(count!=1) break;
            records++;
            case(op)
                "M": begin
                    count=$fscanf(file,"%h %h",address,word_value); if(count!=2) $fatal(1,"image");
                    memory[address]=word_value;
                end
                "G": begin
                    count=$fscanf(file,"%h",word_value); if(count!=1) $fatal(1,"expected G");
                    expected_commands.push_back(word_value);
                end
                "WR": begin
                    count=$fscanf(file,"%h %h",address,expected_value); if(count!=2) $fatal(1,"write");
                    apb_write(address,expected_value);
                end
                "RD": begin
                    count=$fscanf(file,"%h %h",address,expected_value); if(count!=2) $fatal(1,"read");
                    apb_read(address,apb_value);
                    if(apb_value!==expected_value) $fatal(1,"register record=%0d addr=%h actual=%h expected=%h",
                                                         records,address,apb_value,expected_value);
                    reg_checks++;
                end
                "IRQ": begin
                    count=$fscanf(file,"%h",expected_value);
                    if(irq_o!==expected_value[0]) $fatal(1,"IRQ record=%0d",records);
                    irq_checks++;
                end
                "BELL": begin
                    count=$fscanf(file,"%h %h",address,wanted_done); if(count!=2) $fatal(1,"bell");
                    kind=memory[address][7:0]==8'h43;
                    if(memory[address][7:0]==8'h10) begin
                        saved_descriptor=memory[address][95:64]; expected_target=memory[saved_descriptor];
                    end
                    bell(address,wanted_done);
                end
                "EMPTY": begin count=$fscanf(file,"%h",address); bell(address,0); end
                "FULL": begin
                    apb_read(32'h110,apb_value); if(apb_value!=0) $fatal(1,"two lists ready");
                    apb_read(8,apb_value); if(apb_value!=1) $fatal(1,"two lists not busy");
                end
                "J": begin count=$fscanf(file,"%h %h %h",expected_x,expected_y,address);
                    if(!kind) expected_target=memory[address]; job(expected_x,expected_y); end
                "F": begin
                    count=$fscanf(file,"%h %h %h %h %h %h %h %h %h %h",frag_kind_i,frag_lane_valid_i,
                        frag_x_i,frag_y_i,frag_depth_i,frag_primary_i,frag_tex0_i,frag_tex1_i,frag_fog_i,frag_coverage_i);
                    if(count!=10) $fatal(1,"packet"); send_packet();
                end
                "V": begin
                    tick(7); if(!dut.busy_w) $fatal(1,"invalidate completed early"); tjob_ready_i=1;
                end
                "P": begin
                    count=$fscanf(file,"%h",address);
                    do @(posedge clk_i); while(!(m_axi_arvalid_o && m_axi_arready_i && m_axi_araddr_o==address));
                    do @(posedge clk_i); while(!(m_axi_rvalid_i && m_axi_rready_o && m_axi_rlast_i));
                    tick(3); performance_active=1; perf_pixels=0; perf_passed=0;
                end
                "R": begin
                    wait(perf_passed==1024); tick(1);
                    if(perf_pixels!=1024 || perf_last-perf_first+1!=512 ||
                       perf_write_last-perf_write_first+1!=512) $fatal(1,"package pixel II1");
                    $display("PERF package: input/output 2pixel/cycle, span512"); performance_active=0;
                end
                "D": begin count=$fscanf(file,"%h",wanted_done); wait_done(wanted_done); end
                "E": begin
                    count=$fscanf(file,"%h %h",address,word_value); if(count!=2) $fatal(1,"expected bytes");
                    if(memory[address]!==word_value) $fatal(1,"target frame=%0d addr=%h actual=%h expected=%h",
                                                           work_count,address,memory[address],word_value);
                end
                "A": begin
                    count=$fscanf(file,"%h %h %h",mode,address,word_value);
                    abort_case(mode,address,word_value[31:0]);
                end
                "ABORT": begin abort_all(); wait_abort(); bad_read=0; bad_write=0; end
                "HOLDG": begin count=$fscanf(file,"%h",mode); hold_geometry=mode!=0; end
                "BLOCKF": begin
                    count=$fscanf(file,"%h",expected_value); tick(10); apb_read(32'h108,apb_value);
                    if(apb_value!==expected_value) $fatal(1,"FENCE published before services quiet");
                end
                "FAULT": begin
                    count=$fscanf(file,"%h",expected_value);
                    do apb_read(16,apb_value); while(!apb_value[1]);
                    apb_read(20,apb_value); if(apb_value!==expected_value) $fatal(1,"fault code");
                end
                "BADR": begin count=$fscanf(file,"%h %h",bad_read_address,bad_read_response); bad_read=1; end
                "BADB": begin count=$fscanf(file,"%h",bad_write_response); bad_write=1; end
                "SETTLE": tick(4);
                "EVENTS": begin perf_geom_i=20'h54321; perf_tile_i=20'ha9876; tick(1);
                                perf_geom_i=0; perf_tile_i=0; tick(3); end
                "STATS": begin
                    for(integer p=0;p<16;p=p+1) begin
                        apb_read(32'h40+32'(p)*4,apb_value);
                        if(p==15) begin
                            if(apb_value!=0) $fatal(1,"PERF15");
                        end else if(apb_value!==expected_perf[p])
                            $fatal(1,"PERF%0d actual=%0d expected=%0d record=%0d",p,apb_value,expected_perf[p],records);
                        stats_checks++;
                    end
                end
                "Q": break;
                default: $fatal(1,"unknown package vector %s",op);
            endcase
        end
        $fclose(file);
        if(writes!=responses || expected_commands.size()!=0 || !seen_ops[1] || !seen_ops[2] ||
            !seen_ops[3] || !seen_ops[8'h10] || !seen_ops[8'h11] || !seen_ops[8'h20] ||
            !seen_ops[8'h21] || !seen_ops[8'h41]) $fatal(1,"package command/drain coverage");
        $display("PASS cmdpix package: checkpoints=%0d reg=%0d perf=%0d IRQ=%0d packets=%0d G/T opcodes/errors/abort",
                 work_count,reg_checks,stats_checks,irq_checks,fragments);
        $finish;
    end
endmodule
