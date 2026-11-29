module tb;
    reg clk_i = '0;
    reg rst_n_i = '0;
    reg tjob_valid_i = '0;
    wire tjob_ready_o;
    reg tjob_kind_i = '0;
    reg [4:0] tjob_tile_x_i = '0;
    reg [4:0] tjob_tile_y_i = '0;
    reg [31:0] tjob_bin_base_i = '0;
    reg [11:0] tjob_target_w_i = '0;
    reg [11:0] tjob_target_h_i = '0;
    reg tjob_depth24_i = '0;
    wire frag_valid_o;
    reg frag_ready_i = '0;
    wire [2:0] frag_kind_o;
    wire [1:0] frag_lane_valid_o;
    wire [11:0] frag_x_o;
    wire [11:0] frag_y_o;
    wire [47:0] frag_depth_o;
    wire [63:0] frag_primary_o;
    wire [63:0] frag_tex0_o;
    wire [63:0] frag_tex1_o;
    wire [25:0] frag_fog_o;
    wire [15:0] frag_coverage_o;
    reg gpu_stop_i = '0;
    wire tile_quiet_o;
    wire [19:0] perf_tile_o;
    wire tlist_arvalid_o;
    reg tlist_arready_i = '0;
    wire [31:0] tlist_araddr_o;
    wire [3:0] tlist_arlen_o;
    reg tlist_rvalid_i = '0;
    wire tlist_rready_o;
    reg [255:0] tlist_rdata_i = '0;
    reg [1:0] tlist_rresp_i = '0;
    reg tlist_rlast_i = '0;
    wire ttex_arvalid_o;
    reg ttex_arready_i = '0;
    wire [31:0] ttex_araddr_o;
    wire [3:0] ttex_arlen_o;
    reg ttex_rvalid_i = '0;
    wire ttex_rready_o;
    reg [255:0] ttex_rdata_i = '0;
    reg [1:0] ttex_rresp_i = '0;
    reg ttex_rlast_i = '0;
    always #5 clk_i = !clk_i;
    edrv32_gpu2_tile dut (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .tjob_valid_i(tjob_valid_i),
        .tjob_ready_o(tjob_ready_o),
        .tjob_kind_i(tjob_kind_i),
        .tjob_tile_x_i(tjob_tile_x_i),
        .tjob_tile_y_i(tjob_tile_y_i),
        .tjob_bin_base_i(tjob_bin_base_i),
        .tjob_target_w_i(tjob_target_w_i),
        .tjob_target_h_i(tjob_target_h_i),
        .tjob_depth24_i(tjob_depth24_i),
        .frag_valid_o(frag_valid_o),
        .frag_ready_i(frag_ready_i),
        .frag_kind_o(frag_kind_o),
        .frag_lane_valid_o(frag_lane_valid_o),
        .frag_x_o(frag_x_o),
        .frag_y_o(frag_y_o),
        .frag_depth_o(frag_depth_o),
        .frag_primary_o(frag_primary_o),
        .frag_tex0_o(frag_tex0_o),
        .frag_tex1_o(frag_tex1_o),
        .frag_fog_o(frag_fog_o),
        .frag_coverage_o(frag_coverage_o),
        .gpu_stop_i(gpu_stop_i),
        .tile_quiet_o(tile_quiet_o),
        .perf_tile_o(perf_tile_o),
        .tlist_arvalid_o(tlist_arvalid_o),
        .tlist_arready_i(tlist_arready_i),
        .tlist_araddr_o(tlist_araddr_o),
        .tlist_arlen_o(tlist_arlen_o),
        .tlist_rvalid_i(tlist_rvalid_i),
        .tlist_rready_o(tlist_rready_o),
        .tlist_rdata_i(tlist_rdata_i),
        .tlist_rresp_i(tlist_rresp_i),
        .tlist_rlast_i(tlist_rlast_i),
        .ttex_arvalid_o(ttex_arvalid_o),
        .ttex_arready_i(ttex_arready_i),
        .ttex_araddr_o(ttex_araddr_o),
        .ttex_arlen_o(ttex_arlen_o),
        .ttex_rvalid_i(ttex_rvalid_i),
        .ttex_rready_o(ttex_rready_o),
        .ttex_rdata_i(ttex_rdata_i),
        .ttex_rresp_i(ttex_rresp_i),
        .ttex_rlast_i(ttex_rlast_i)
    );

    reg [31:0] memory [0:65535];
    reg [2:0] kinds [0:16383];
    reg [1:0] lanes [0:16383];
    reg [11:0] xs [0:16383],ys [0:16383];
    reg [47:0] depths [0:16383];
    reg [63:0] primaries [0:16383],tex0 [0:16383],tex1 [0:16383];
    reg [25:0] fogs [0:16383];
    reg [15:0] coverages [0:16383];
    reg [31:0] random_state=32'h7061636b;
    reg [1:0] bus_busy=0;
    reg [31:0] bus_address [0:1];
    integer bus_length [0:1];
    integer bus_beat [0:1];
    integer bus_delay [0:1];
    integer cycles=0,received=0,tile_ends=0,list_bursts=0,texture_bursts=0;
    integer fd,fields,jobs,count,job,index,target_ends=0;
    integer first_fragment=0;
    reg compare_enabled=0;
    reg hold_list=0,hold_fragment=0;
    integer stop_phase;
    integer tag_queries=0,tag_misses=0,vertex_misses=0,vertex_references=0;
    integer dense_pairs=0,dense_start=0;
    integer stages [0:13];
    wire [1:0] arvalid={ttex_arvalid_o,tlist_arvalid_o};
    wire [1:0] arready={ttex_arready_i,tlist_arready_i};
    wire [1:0] rv={ttex_rvalid_i,tlist_rvalid_i};
    wire [1:0] rr={ttex_rready_o,tlist_rready_o};
    wire [1:0] rl={ttex_rlast_i,tlist_rlast_i};
    wire [31:0] aa [0:1];
    wire [3:0] al [0:1];
    reg [1:0] out_valid=0,out_last=0;
    reg [255:0] out_data [0:1];
    assign aa[0]=tlist_araddr_o;assign aa[1]=ttex_araddr_o;
    assign al[0]=tlist_arlen_o;assign al[1]=ttex_arlen_o;
    always @(*) begin
        tlist_rvalid_i=out_valid[0];ttex_rvalid_i=out_valid[1];
        tlist_rlast_i=out_last[0];ttex_rlast_i=out_last[1];
        tlist_rdata_i=out_data[0];ttex_rdata_i=out_data[1];
    end
    always @(posedge clk_i) if(rst_n_i) begin
        cycles++;
        if(cycles>3000000) $fatal(1,"T timeout job=%0d received=%0d/%0d",job,received,count);
        if(gpu_stop_i && (tlist_arvalid_o || ttex_arvalid_o || tjob_ready_o))
            $fatal(1,"T accepted new work during stop");
        if(compare_enabled) begin
            if(job>=5 && dense_pairs>=128 && dense_pairs<1920) begin
                stages[0]+=int'(dut.u_draw.pair_fire_w);
                stages[1]+=int'(dut.u_draw.raster_valid_w && !dut.u_draw.queue_ready_w);
                stages[2]+=int'(dut.u_draw.raster_valid_w && dut.u_draw.queue_ready_w &&
                                !dut.u_draw.perspective_ready_w);
                stages[3]+=int'(dut.u_draw.sample_valid_w && dut.u_draw.sample_ready_w);
                stages[4]+=int'(dut.u_draw.sample_valid_w && !dut.u_draw.sample_ready_w);
                stages[5]+=int'(dut.u_draw.u_sampler.u_cache.request_valid_i &&
                                dut.u_draw.u_sampler.u_cache.request_ready_o);
                stages[6]+=int'(dut.u_draw.u_sampler.u_cache.response_valid_o &&
                                dut.u_draw.u_sampler.u_cache.response_ready_i);
                stages[7]+=int'(dut.u_draw.u_sampler.u_cache.tag_valid_r);
                stages[8]+=int'(dut.u_draw.u_sampler.u_cache.tag_valid_r &&
                               ((dut.u_draw.u_sampler.u_cache.tag_mask_r &
                                 ~dut.u_draw.u_sampler.u_cache.tag_granted_w)!=0));
                stages[9]+=int'(|dut.u_draw.u_sampler.u_cache.bank_valid_w);
                stages[10]+=int'(dut.u_draw.u_sampler.u_cache.data_valid_r &&
                                ((dut.u_draw.u_sampler.u_cache.data_mask_r &
                                  ~dut.u_draw.u_sampler.u_cache.data_granted_w)!=0));
                stages[11]+=int'(dut.u_draw.u_sampler.u_cache.return_valid_r);
                stages[12]+=int'(dut.u_draw.u_sampler.u_cache.tag_response_valid_w[0])+
                            int'(dut.u_draw.u_sampler.u_cache.tag_response_valid_w[1]);
                stages[13]+=int'(dut.u_draw.texture_result_valid_w);
            end
            for(integer port=0;port<2;port++) begin
                if(dut.u_draw.u_sampler.u_cache.tag_response_valid_w[port]) begin
                    tag_queries++;
                    if(!dut.u_draw.u_sampler.u_cache.tag_response_hit_w[port]) tag_misses++;
                end
            end
            vertex_misses+=int'(perf_tile_o[16]);
            if(dut.u_vertices.reference_valid_i && dut.u_vertices.reference_ready_o)
                vertex_references+=3;
        end
        if(compare_enabled && frag_valid_o && frag_ready_i) begin
            if(received>=count || frag_kind_o!==kinds[received] || frag_lane_valid_o!==lanes[received]
               || frag_x_o!==xs[received] || frag_y_o!==ys[received] || frag_depth_o!==depths[received]
               || frag_primary_o!==primaries[received] || frag_tex0_o!==tex0[received]
               || frag_tex1_o!==tex1[received] || frag_fog_o!==fogs[received]
               || frag_coverage_o!==coverages[received])
                $fatal(1,"fragment index=%0d cycle=%0d kind=%0d/%0d lanes=%h/%h xy=%h,%h/%h,%h depth=%h/%h PRIMARY=%h/%h tex=%h,%h/%h,%h fog=%h/%h",
                       received,cycles,frag_kind_o,kinds[received],frag_lane_valid_o,lanes[received],
                       frag_x_o,frag_y_o,xs[received],ys[received],frag_depth_o,depths[received],
                       frag_primary_o,primaries[received],frag_tex0_o,frag_tex1_o,tex0[received],
                       tex1[received],frag_fog_o,fogs[received]);
            if(frag_kind_o==3) tile_ends++;
            if(frag_kind_o==0 && first_fragment==0) first_fragment=cycles;
            if(job>=5 && frag_kind_o==0) begin
                if(frag_lane_valid_o!=3) $fatal(1,"dense tile missed a lane");
                if(dense_pairs==128) dense_start=cycles;
                if(dense_pairs==1920) begin
                    $display("dense units=%0d steady_pairs=1792 clocks=%0d",job-4,cycles-dense_start);
                    $display("stages raster=%0d qstall=%0d pstall=%0d samples=%0d samplerstall=%0d cachein=%0d cacheout=%0d tagcycles=%0d tagpartial=%0d bankcycles=%0d bankpartial=%0d returns=%0d tagqueries=%0d texresults=%0d",
                             stages[0],stages[1],stages[2],stages[3],stages[4],stages[5],stages[6],
                             stages[7],stages[8],stages[9],stages[10],stages[11],stages[12],stages[13]);
                end
                dense_pairs++;
            end
            received++;
        end
        for(integer channel=0;channel<2;channel++) begin
            if(arvalid[channel] && arready[channel]) begin
                if(bus_busy[channel] || aa[channel][4:0]!=0)
                    $fatal(1,"T bad read channel=%0d addr=%h",channel,aa[channel]);
                bus_busy[channel]<=1;bus_address[channel]<=aa[channel];
                bus_length[channel]<=int'(al[channel])+1;bus_beat[channel]<=0;
                bus_delay[channel]<=2;
                if(channel==0) list_bursts++;else texture_bursts++;
            end
            if(rv[channel] && rr[channel]) begin
                out_valid[channel]<=0;
                if(rl[channel]) bus_busy[channel]<=0;
                else begin bus_beat[channel]<=bus_beat[channel]+1;bus_delay[channel]<=2;end
            end else if(bus_busy[channel] && !rv[channel]) begin
                if(bus_delay[channel]!=0) bus_delay[channel]<=bus_delay[channel]-1;
                else begin
                    for(integer word_index=0;word_index<8;word_index++)
                        out_data[channel][word_index*32 +: 32]<=memory[(bus_address[channel]>>2)+
                            32'(bus_beat[channel]*8+word_index)];
                    out_last[channel]<=bus_beat[channel]==bus_length[channel]-1;
                    out_valid[channel]<=1;
                end
            end
        end
    end
    always @(negedge clk_i) begin
        random_state={random_state[30:0],random_state[31]^random_state[21]^
                      random_state[1]^random_state[0]};
        tlist_arready_i=!hold_list && random_state[1:0]!=0;
        ttex_arready_i=random_state[3:2]!=0;
        frag_ready_i=!hold_fragment && (job>=5 || random_state[5:4]!=0);
        if(rst_n_i && tile_quiet_o && bus_busy!=0) $fatal(1,"T quiet asserted with live DDR");
    end
    initial begin
        $readmemh("build/grt/package/memory.hex",memory);
        fd=$fopen("build/grt/package/vectors.txt","r");
        if(fd==0) $fatal(1,"missing package fixture");
        fields=$fscanf(fd,"%d %d",jobs,count);
        if(fields!=2) $fatal(1,"missing package counts");
        for(index=0;index<jobs;index++) begin
            fields=$fscanf(fd,"%h %h %h %h %h %h %h",job_kinds[index],job_x[index],job_y[index],
                           job_base[index],job_w[index],job_h[index],job_depth24[index]);
            if(fields!=7) $fatal(1,"missing job");
        end
        for(index=0;index<count;index++) begin
            fields=$fscanf(fd,"%h %h %h %h %h %h %h %h %h %h",kinds[index],lanes[index],xs[index],
                           ys[index],depths[index],primaries[index],tex0[index],tex1[index],
                           fogs[index],coverages[index]);
            if(fields!=10) $fatal(1,"missing expected fragment %0d",index);
        end
        $fclose(fd);
        repeat(3) @(negedge clk_i);
        rst_n_i=1;
        for(stop_phase=0;stop_phase<4;stop_phase++) begin
            hold_list=stop_phase==0;
            while(!tjob_ready_o) @(negedge clk_i);
            tjob_kind_i=0;tjob_tile_x_i=job_x[0];tjob_tile_y_i=job_y[0];
            tjob_bin_base_i=job_base[0];tjob_target_w_i=job_w[0];
            tjob_target_h_i=job_h[0];tjob_depth24_i=job_depth24[0];tjob_valid_i=1;
            @(negedge clk_i);
            tjob_valid_i=0;
            case(stop_phase)
                0: while(!tlist_arvalid_o) @(negedge clk_i);
                1: while(!tlist_rvalid_i) @(negedge clk_i);
                2: while(!ttex_rvalid_i) @(negedge clk_i);
                3: begin
                    while(!ttex_arvalid_o) @(negedge clk_i);
                    hold_fragment=1;
                    while(!frag_valid_o || frag_kind_o!=0) @(negedge clk_i);
                end
                default: $fatal(1,"bad stop phase");
            endcase
            gpu_stop_i=1;
            hold_list=0;
            repeat(2) @(negedge clk_i);
            while(!tile_quiet_o) @(negedge clk_i);
            if(bus_busy!=0) $fatal(1,"stop failed DDR drain phase=%0d",stop_phase);
            repeat(3) @(negedge clk_i);
            if(frag_valid_o) $fatal(1,"stop left a fragment phase=%0d",stop_phase);
            gpu_stop_i=0;hold_fragment=0;
            @(negedge clk_i);
        end
        cycles=0;list_bursts=0;texture_bursts=0;compare_enabled=1;
        for(job=0;job<jobs;job++) begin
            dense_pairs=0;
            for(index=0;index<14;index++) stages[index]=0;
            while(!tjob_ready_o) @(negedge clk_i);
            if(job_kinds[job]) begin
                for(index=32768;index<65536;index++) memory[index]^=32'h00ff55aa;
            end
            tjob_kind_i=job_kinds[job];tjob_tile_x_i=job_x[job];tjob_tile_y_i=job_y[job];
            tjob_bin_base_i=job_base[job];tjob_target_w_i=job_w[job];tjob_target_h_i=job_h[job];
            tjob_depth24_i=job_depth24[job];tjob_valid_i=1;
            @(negedge clk_i);
            tjob_valid_i=0;
            if(!job_kinds[job]) begin
                target_ends++;
                while(tile_ends<target_ends) @(negedge clk_i);
            end else while(!tjob_ready_o) @(negedge clk_i);
        end
        repeat(5) @(negedge clk_i);
        if(received!=count || !tile_quiet_o || bus_busy!=0) $fatal(1,"T failed final drain");
        $display("PASS tile_package stops=4 jobs=%0d fragments=%0d first_fragment=%0d cycles=%0d listAR=%0d texAR=%0d",
                 jobs,received,first_fragment,cycles,list_bursts,texture_bursts);
        $display("tag_misses=%0d tag_queries=%0d vertex_misses=%0d vertex_references=%0d",
                 tag_misses,tag_queries,vertex_misses,vertex_references);
        $finish;
    end
    reg job_kinds [0:15];
    reg [4:0] job_x [0:15],job_y [0:15];
    reg [31:0] job_base [0:15];
    reg [11:0] job_w [0:15],job_h [0:15];
    reg job_depth24 [0:15];
endmodule
