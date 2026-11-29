module dma_tb #(parameter COLOR_BITS=16, DEPTH_BITS=16);
    logic clk_i;
    logic rst_n_i;
    logic soft_reset_i;
    logic stop_i;
    logic start_i;
    logic store_i;
    logic [31:0] color_base_i;
    logic [31:0] depth_base_i;
    logic [31:0] stencil_base_i;
    logic [15:0] color_pitch_i;
    logic [15:0] depth_pitch_i;
    logic [15:0] stencil_pitch_i;
    logic [11:0] width_i;
    logic [11:0] height_i;
    logic [4:0] tile_x_i;
    logic [4:0] tile_y_i;
    logic rgba8_i;
    logic depth24_i;
    logic [2:0] load_fields_i;
    logic [2:0] store_fields_i;
    logic quiet_o;
    logic done_o;
    logic tile_wr_en_o;
    logic [10:0] tile_wr_addr_o;
    logic [2*COLOR_BITS-1:0] tile_wr_color_o;
    logic [2*DEPTH_BITS-1:0] tile_wr_depth_o;
    logic [15:0] tile_wr_stencil_o;
    logic tile_rd_en_o;
    logic [10:0] tile_rd_addr_o;
    logic [2*COLOR_BITS-1:0] tile_rd_color_i;
    logic [2*DEPTH_BITS-1:0] tile_rd_depth_i;
    logic [15:0] tile_rd_stencil_i;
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
    edrv32_gpu2_pix_dma #(.COLOR_BITS(COLOR_BITS), .DEPTH_BITS(DEPTH_BITS)) dut (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .soft_reset_i(soft_reset_i),
        .stop_i(stop_i),
        .start_i(start_i),
        .store_i(store_i),
        .color_base_i(color_base_i),
        .depth_base_i(depth_base_i),
        .stencil_base_i(stencil_base_i),
        .color_pitch_i(color_pitch_i),
        .depth_pitch_i(depth_pitch_i),
        .stencil_pitch_i(stencil_pitch_i),
        .width_i(width_i),
        .height_i(height_i),
        .tile_x_i(tile_x_i),
        .tile_y_i(tile_y_i),
        .rgba8_i(rgba8_i),
        .depth24_i(depth24_i),
        .load_fields_i(load_fields_i),
        .store_fields_i(store_fields_i),
        .quiet_o(quiet_o),
        .done_o(done_o),
        .tile_wr_en_o(tile_wr_en_o),
        .tile_wr_addr_o(tile_wr_addr_o),
        .tile_wr_color_o(tile_wr_color_o),
        .tile_wr_depth_o(tile_wr_depth_o),
        .tile_wr_stencil_o(tile_wr_stencil_o),
        .tile_rd_en_o(tile_rd_en_o),
        .tile_rd_addr_o(tile_rd_addr_o),
        .tile_rd_color_i(tile_rd_color_i),
        .tile_rd_depth_i(tile_rd_depth_i),
        .tile_rd_stencil_i(tile_rd_stencil_i),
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

    logic manual_write, manual_read;
    logic [10:0] manual_address;
    logic [2*COLOR_BITS-1:0] manual_color;
    logic [2*DEPTH_BITS-1:0] manual_depth;
    logic [15:0] manual_stencil;
    edrv32_gpu2_pix_buffer #(.COLOR_BITS(COLOR_BITS), .DEPTH_BITS(DEPTH_BITS)) buffer_dut (
        .clk_i(clk_i),
        .wr_en_i(manual_write || tile_wr_en_o),
        .wr_addr_i(manual_write ? manual_address : tile_wr_addr_o),
        .wr_color_i(manual_write ? manual_color : tile_wr_color_o),
        .wr_depth_i(manual_write ? manual_depth : tile_wr_depth_o),
        .wr_stencil_i(manual_write ? manual_stencil : tile_wr_stencil_o),
        .rd_en_i(manual_read || tile_rd_en_o),
        .rd_addr_i(manual_read ? manual_address : tile_rd_addr_o),
        .rd_color_o(tile_rd_color_i),
        .rd_depth_o(tile_rd_depth_i),
        .rd_stencil_o(tile_rd_stencil_i)
    );
    logic [255:0] memory [logic [31:0]];
    logic read_active, write_active, response_pending;
    logic hold_ar, hold_aw;
    logic [31:0] read_address, write_address;
    integer read_left, write_left, response_delay;
    integer cycles, reads, writes, responses, splits, cases, pairs, records;
    integer file, count, tmp[0:10];
    string filename, op;
    logic [31:0] address;
    logic [255:0] word_value;
    logic [63:0] cvalue, dvalue;
    logic [15:0] svalue;
    logic [1:0] lanes;
    logic [2*COLOR_BITS-1:0] cmask;
    logic [2*DEPTH_BITS-1:0] dmask;
    logic [15:0] smask;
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
            if(done_o && (write_active || read_active || prd_rvalid_i || pwr_bvalid_i))
                $fatal(1,"DMA done before bus drain");
        end
    end
    task tick(input integer n);
        repeat(n) @(negedge clk_i);
    endtask
    task launch(input logic store_bit);
        store_i=store_bit; start_i=1; tick(1); start_i=0;
    endtask
    task wait_done;
        wait(done_o); tick(1);
        if(!quiet_o) $fatal(1,"done without quiet");
    endtask
    task abort_case(input integer mode);
        if(mode==0) begin
            hold_ar=1; launch(0); wait(prd_arvalid_o); tick(1);
            stop_i=1; tick(3);
            if(!prd_arvalid_o || quiet_o) $fatal(1,"stop dropped held AR");
            hold_ar=0;
        end else if(mode==1) begin
            hold_aw=1; launch(1); wait(pwr_awvalid_o); tick(1);
            stop_i=1; tick(3);
            if(!pwr_awvalid_o || quiet_o) $fatal(1,"stop dropped held AW");
            hold_aw=0;
        end else begin
            launch(1); wait(response_pending); tick(1); stop_i=1;
        end
        wait(quiet_o); tick(2);
        if(done_o || read_active || write_active) $fatal(1,"stop drain");
        stop_i=0; tick(2);
    endtask
    initial begin
        clk_i=0; rst_n_i=0; soft_reset_i=0; stop_i=0; start_i=0; store_i=0;
        color_base_i=32'hfc0; depth_base_i=32'h100fc0; stencil_base_i=32'h200fc0;
        color_pitch_i=0; depth_pitch_i=0; stencil_pitch_i=0;
        width_i=0; height_i=0; tile_x_i=0; tile_y_i=0;
        rgba8_i=0; depth24_i=0; load_fields_i=0; store_fields_i=0;
        manual_write=0; manual_read=0; manual_address=0;
        manual_color=0; manual_depth=0; manual_stencil=0;
        read_active=0; write_active=0; response_pending=0;
        prd_rvalid_i=0; prd_rdata_i=0; prd_rlast_i=0; pwr_bvalid_i=0;
        hold_ar=0; hold_aw=0; cycles=0; reads=0; writes=0; responses=0; splits=0;
        cases=0; pairs=0; records=0;
        tick(4); rst_n_i=1; tick(2);
        if(!$value$plusargs("VECTORS=%s",filename)) $fatal(1,"VECTORS missing");
        file=$fopen(filename,"r"); if(file==0) $fatal(1,"open vectors");
        while(!$feof(file)) begin
            count=$fscanf(file,"%s",op); if(count!=1) break;
            records++;
            case(op)
                "H": begin
                    count=$fscanf(file,"%d %d %d %d %d %d %d %d %d %d %d",
                        tmp[0],tmp[1],tmp[2],tmp[3],tmp[4],tmp[5],tmp[6],tmp[7],tmp[8],tmp[9],tmp[10]);
                    if(count!=11) $fatal(1,"header");
                    rgba8_i=1'(tmp[0]); depth24_i=1'(tmp[1]);
                    load_fields_i=3'(tmp[2]); store_fields_i=3'(tmp[3]);
                    width_i=12'(tmp[4]); height_i=12'(tmp[5]);
                    tile_x_i=5'(tmp[6]); tile_y_i=5'(tmp[7]);
                    color_pitch_i=16'(tmp[8]); depth_pitch_i=16'(tmp[9]); stencil_pitch_i=16'(tmp[10]);
                    cases++;
                end
                "M": begin
                    count=$fscanf(file,"%h %h",address,word_value);
                    if(count!=2) $fatal(1,"image");
                    memory[address]=word_value;
                end
                "B": begin launch(0); wait_done(); end
                "L": begin
                    count=$fscanf(file,"%h %h %h %h %h",address,cvalue,dvalue,svalue,lanes);
                    if(count!=5) $fatal(1,"load check");
                    manual_read=1; manual_address=address[10:0]; tick(1); manual_read=0;
                    cmask={{COLOR_BITS{lanes[1]}},{COLOR_BITS{lanes[0]}}};
                    dmask={{DEPTH_BITS{lanes[1]}},{DEPTH_BITS{lanes[0]}}};
                    smask={{8{lanes[1]}},{8{lanes[0]}}};
                    if((tile_rd_color_i&cmask)!==(cvalue[2*COLOR_BITS-1:0]&cmask) ||
                       (tile_rd_depth_i&dmask)!==(dvalue[2*DEPTH_BITS-1:0]&dmask) ||
                       (tile_rd_stencil_i&smask)!==(svalue&smask))
                        $fatal(1,"load case=%0d pair=%h C=%h/%h D=%h/%h S=%h/%h",
                               cases,address,tile_rd_color_i,cvalue,tile_rd_depth_i,dvalue,tile_rd_stencil_i,svalue);
                    pairs++;
                end
                "T": begin
                    count=$fscanf(file,"%h %h %h %h",address,cvalue,dvalue,svalue);
                    if(count!=4) $fatal(1,"tile replace");
                    manual_write=1; manual_address=address[10:0];
                    manual_color=cvalue[2*COLOR_BITS-1:0]; manual_depth=dvalue[2*DEPTH_BITS-1:0];
                    manual_stencil=svalue; tick(1); manual_write=0;
                end
                "W": begin launch(1); wait_done(); end
                "E": begin
                    count=$fscanf(file,"%h %h",address,word_value);
                    if(count!=2) $fatal(1,"store expected");
                    if(memory[address]!==word_value)
                        $fatal(1,"store case=%0d addr=%h actual=%h expected=%h",
                               cases,address,memory[address],word_value);
                end
                "A": begin count=$fscanf(file,"%d",tmp[0]); abort_case(tmp[0]); end
                "Q": break;
                default: $fatal(1,"unknown vector %s",op);
            endcase
        end
        $fclose(file);
        if(writes!=responses || splits==0) $fatal(1,"response/split coverage");
        $display("PASS target DMA C=%0d D=%0d cases=%0d pairs=%0d reads=%0d writes=%0d 4K=%0d",
                 COLOR_BITS,DEPTH_BITS,cases,pairs,reads,writes,splits);
        $finish;
    end
endmodule
