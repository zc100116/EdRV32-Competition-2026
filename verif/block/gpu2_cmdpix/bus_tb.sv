module bus_tb;
    logic clk_i;
    logic rst_n_i;
    logic soft_reset_i;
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
    logic prd_arvalid_i;
    logic prd_arready_o;
    logic [31:0] prd_araddr_i;
    logic [3:0] prd_arlen_i;
    logic prd_rvalid_o;
    logic prd_rready_i;
    logic [255:0] prd_rdata_o;
    logic [1:0] prd_rresp_o;
    logic prd_rlast_o;
    logic cmd_arvalid_i;
    logic cmd_arready_o;
    logic [31:0] cmd_araddr_i;
    logic [3:0] cmd_arlen_i;
    logic cmd_rvalid_o;
    logic cmd_rready_i;
    logic [255:0] cmd_rdata_o;
    logic [1:0] cmd_rresp_o;
    logic cmd_rlast_o;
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
    logic pwr_awvalid_i;
    logic pwr_awready_o;
    logic [31:0] pwr_awaddr_i;
    logic [3:0] pwr_awlen_i;
    logic pwr_wvalid_i;
    logic pwr_wready_o;
    logic [255:0] pwr_wdata_i;
    logic [31:0] pwr_wstrb_i;
    logic pwr_wlast_i;
    logic pwr_bvalid_o;
    logic pwr_bready_i;
    logic [1:0] pwr_bresp_o;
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
    logic read_wait_o;
    logic write_wait_o;
    logic fault_o;
    logic quiet_o;
    always #5 clk_i=~clk_i;
    edrv32_gpu2_bus_arb dut (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .soft_reset_i(soft_reset_i),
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
        .prd_arvalid_i(prd_arvalid_i),
        .prd_arready_o(prd_arready_o),
        .prd_araddr_i(prd_araddr_i),
        .prd_arlen_i(prd_arlen_i),
        .prd_rvalid_o(prd_rvalid_o),
        .prd_rready_i(prd_rready_i),
        .prd_rdata_o(prd_rdata_o),
        .prd_rresp_o(prd_rresp_o),
        .prd_rlast_o(prd_rlast_o),
        .cmd_arvalid_i(cmd_arvalid_i),
        .cmd_arready_o(cmd_arready_o),
        .cmd_araddr_i(cmd_araddr_i),
        .cmd_arlen_i(cmd_arlen_i),
        .cmd_rvalid_o(cmd_rvalid_o),
        .cmd_rready_i(cmd_rready_i),
        .cmd_rdata_o(cmd_rdata_o),
        .cmd_rresp_o(cmd_rresp_o),
        .cmd_rlast_o(cmd_rlast_o),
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
        .pwr_awvalid_i(pwr_awvalid_i),
        .pwr_awready_o(pwr_awready_o),
        .pwr_awaddr_i(pwr_awaddr_i),
        .pwr_awlen_i(pwr_awlen_i),
        .pwr_wvalid_i(pwr_wvalid_i),
        .pwr_wready_o(pwr_wready_o),
        .pwr_wdata_i(pwr_wdata_i),
        .pwr_wstrb_i(pwr_wstrb_i),
        .pwr_wlast_i(pwr_wlast_i),
        .pwr_bvalid_o(pwr_bvalid_o),
        .pwr_bready_i(pwr_bready_i),
        .pwr_bresp_o(pwr_bresp_o),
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
        .read_wait_o(read_wait_o),
        .write_wait_o(write_wait_o),
        .fault_o(fault_o),
        .quiet_o(quiet_o)
    );
    integer cycle, faults, expected_faults;
    logic [4:0] ar_valid, ar_ready, r_valid, r_ready, r_last;
    wire [31:0] ar_addr [0:4];
    wire [3:0] ar_len [0:4];
    wire [255:0] r_data [0:4];
    wire [1:0] r_resp [0:4];
    integer submitted [0:4];
    integer completed [0:4];
    integer consumed [0:4];
    integer read_beats;
    logic [1:0] aw_valid, aw_ready, w_valid, w_ready, w_last, b_valid, b_ready;
    wire [31:0] aw_addr [0:1];
    wire [3:0] aw_len [0:1];
    wire [255:0] w_data [0:1];
    wire [31:0] w_strb [0:1];
    wire [1:0] b_resp [0:1];
    integer w_sent [0:1];
    integer w_completed [0:1];
    integer w_beats [0:1];
    logic [1:0] w_state [0:1];
    logic [1:0] read_active;
    logic [31:0] read_address [0:1];
    integer read_left [0:1];
    integer read_index [0:1];
    logic write_active;
    logic write_id;
    logic [31:0] write_address;
    integer write_index, write_length;
    logic held_ar, held_aw, held_w, held_r;
    logic [45:0] saved_ar, saved_aw;
    logic [288:0] saved_w;
    logic [259:0] saved_r;
    integer selected_id;

    function automatic [3:0] length(input integer n);
        case(n % 3)
            0: length=0;
            1: length=1;
            default: length=15;
        endcase
    endfunction
    function automatic [31:0] read_base(input integer port_num, input integer n);
        read_base=32'h100000 + 32'(port_num)*32'h10000 + 32'(n)*32'h200;
    endfunction
    function automatic [31:0] write_base(input integer port_num, input integer n);
        write_base=32'h800000 + 32'(port_num)*32'h10000 + 32'(n)*32'h200;
    endfunction
    function automatic [31:0] strobe(input integer n);
        strobe=32'ha55a3cc3 ^ (32'(n)*32'h01010101);
    endfunction
    function automatic [1:0] read_response(input logic [31:0] addr, input integer beat);
        read_response=(addr[12:9]==4'd7 && beat==0) ? 2'b10 : 2'b00;
    endfunction
    function automatic [1:0] write_response(input logic [31:0] addr);
        write_response=addr[12:9]==4'd9 ? 2'b11 : 2'b00;
    endfunction

    assign grd_arvalid_i = ar_valid[0];
    assign grd_araddr_i = ar_addr[0];
    assign grd_arlen_i = ar_len[0];
    assign grd_rready_i = r_ready[0];
    assign ar_ready[0] = grd_arready_o;
    assign r_valid[0] = grd_rvalid_o;
    assign r_data[0] = grd_rdata_o;
    assign r_resp[0] = grd_rresp_o;
    assign r_last[0] = grd_rlast_o;
    assign tlist_arvalid_i = ar_valid[1];
    assign tlist_araddr_i = ar_addr[1];
    assign tlist_arlen_i = ar_len[1];
    assign tlist_rready_i = r_ready[1];
    assign ar_ready[1] = tlist_arready_o;
    assign r_valid[1] = tlist_rvalid_o;
    assign r_data[1] = tlist_rdata_o;
    assign r_resp[1] = tlist_rresp_o;
    assign r_last[1] = tlist_rlast_o;
    assign ttex_arvalid_i = ar_valid[2];
    assign ttex_araddr_i = ar_addr[2];
    assign ttex_arlen_i = ar_len[2];
    assign ttex_rready_i = r_ready[2];
    assign ar_ready[2] = ttex_arready_o;
    assign r_valid[2] = ttex_rvalid_o;
    assign r_data[2] = ttex_rdata_o;
    assign r_resp[2] = ttex_rresp_o;
    assign r_last[2] = ttex_rlast_o;
    assign prd_arvalid_i = ar_valid[3];
    assign prd_araddr_i = ar_addr[3];
    assign prd_arlen_i = ar_len[3];
    assign prd_rready_i = r_ready[3];
    assign ar_ready[3] = prd_arready_o;
    assign r_valid[3] = prd_rvalid_o;
    assign r_data[3] = prd_rdata_o;
    assign r_resp[3] = prd_rresp_o;
    assign r_last[3] = prd_rlast_o;
    assign gwr_awvalid_i = aw_valid[0];
    assign gwr_awaddr_i = aw_addr[0];
    assign gwr_awlen_i = aw_len[0];
    assign gwr_wvalid_i = w_valid[0];
    assign gwr_wdata_i = w_data[0];
    assign gwr_wstrb_i = w_strb[0];
    assign gwr_wlast_i = w_last[0];
    assign gwr_bready_i = b_ready[0];
    assign aw_ready[0] = gwr_awready_o;
    assign w_ready[0] = gwr_wready_o;
    assign b_valid[0] = gwr_bvalid_o;
    assign b_resp[0] = gwr_bresp_o;
    assign pwr_awvalid_i = aw_valid[1];
    assign pwr_awaddr_i = aw_addr[1];
    assign pwr_awlen_i = aw_len[1];
    assign pwr_wvalid_i = w_valid[1];
    assign pwr_wdata_i = w_data[1];
    assign pwr_wstrb_i = w_strb[1];
    assign pwr_wlast_i = w_last[1];
    assign pwr_bready_i = b_ready[1];
    assign aw_ready[1] = pwr_awready_o;
    assign w_ready[1] = pwr_wready_o;
    assign b_valid[1] = pwr_bvalid_o;
    assign b_resp[1] = pwr_bresp_o;

    assign cmd_arvalid_i = ar_valid[4];
    assign cmd_araddr_i = ar_addr[4];
    assign cmd_arlen_i = ar_len[4];
    assign cmd_rready_i = r_ready[4];
    assign ar_ready[4] = cmd_arready_o;
    assign r_valid[4] = cmd_rvalid_o;
    assign r_data[4] = cmd_rdata_o;
    assign r_resp[4] = cmd_rresp_o;
    assign r_last[4] = cmd_rlast_o;
    generate
        for(genvar p=0;p<5;p=p+1) begin : g_read
            assign ar_valid[p]=submitted[p]<24 && submitted[p]==completed[p];
            assign ar_addr[p]=read_base(p,submitted[p]);
            assign ar_len[p]=length(submitted[p]);
            assign r_ready[p]=cycle%(p+3)!=0;
            always @(posedge clk_i) begin
                if(rst_n_i) begin
                    if(ar_valid[p] && ar_ready[p]) submitted[p]<=submitted[p]+1;
                    if(r_valid[p] && r_ready[p]) begin
                        if(r_data[p]!=={224'b0,read_base(p,completed[p])+32'(consumed[p])*32'd32}
                            || r_resp[p]!==read_response(read_base(p,completed[p]),consumed[p])
                            || r_last[p] !== (consumed[p]==int'(length(completed[p]))))
                            $fatal(1,"read port=%0d list=%0d beat=%0d data=%h",
                                   p,completed[p],consumed[p],r_data[p]);
                        if(r_last[p]) begin
                            completed[p]<=completed[p]+1; consumed[p]<=0;
                        end else consumed[p]<=consumed[p]+1;
                    end
                end
            end
        end
        for(genvar p=0;p<2;p=p+1) begin : g_write
            assign aw_valid[p]=w_state[p]==0 && w_sent[p]<18;
            assign aw_addr[p]=write_base(p,w_sent[p]);
            assign aw_len[p]=length(w_sent[p]);
            assign w_valid[p]=w_state[p]==1;
            assign w_data[p]={224'b0,write_base(p,w_sent[p])+32'(w_beats[p])*32'd32};
            assign w_strb[p]=strobe(w_beats[p]);
            assign w_last[p]=w_beats[p]==int'(length(w_sent[p]));
            assign b_ready[p]=cycle%(p+4)!=0;
            always @(posedge clk_i) begin
                if(rst_n_i) begin
                    if(aw_valid[p] && aw_ready[p]) w_state[p]<=1;
                    if(w_valid[p] && w_ready[p]) begin
                        if(w_last[p]) w_state[p]<=2;
                        else w_beats[p]<=w_beats[p]+1;
                    end
                    if(b_valid[p] && b_ready[p]) begin
                        if(b_resp[p]!==write_response(write_base(p,w_completed[p])))
                            $fatal(1,"B response owner=%0d",p);
                        w_state[p]<=0; w_beats[p]<=0;
                        w_completed[p]<=w_completed[p]+1; w_sent[p]<=w_sent[p]+1;
                    end
                end
            end
        end
    endgenerate
    assign m_axi_arready_i=cycle%5!=0;
    assign m_axi_awready_i=cycle%7!=0;
    assign m_axi_wready_i=cycle%4!=0;
    always @(posedge clk_i) begin
        if(rst_n_i) begin
            cycle<=cycle+1;
            if(cycle>20000) $fatal(1,"bus timeout");
            if(fault_o) faults<=faults+1;
            if((m_axi_rvalid_i && m_axi_rready_o && m_axi_rresp_i!=0) ||
                (m_axi_bvalid_i && m_axi_bready_o && m_axi_bresp_i!=0))
                expected_faults<=expected_faults+1;
            if(m_axi_arvalid_o && m_axi_arready_i) begin
                if(read_active[m_axi_arid_o]) $fatal(1,"ID reused before last R");
                if(m_axi_arsize_o!=5 || m_axi_arburst_o!=1 || m_axi_arlen_o>15)
                    $fatal(1,"AR attributes");
                read_active[m_axi_arid_o]<=1;
                read_address[m_axi_arid_o]<=m_axi_araddr_o;
                read_index[m_axi_arid_o]<=0;
                read_left[m_axi_arid_o]<=int'(m_axi_arlen_o);
            end
            if(m_axi_rvalid_i && m_axi_rready_o) begin
                m_axi_rvalid_i<=0;
                read_beats<=read_beats+1;
                if(m_axi_rlast_i) read_active[m_axi_rid_i]<=0;
                else begin
                    read_left[m_axi_rid_i]<=read_left[m_axi_rid_i]-1;
                    read_index[m_axi_rid_i]<=read_index[m_axi_rid_i]+1;
                end
            end
            if(!m_axi_rvalid_i && cycle%3!=0 && read_active!=0) begin
                // Prefer the higher ID on alternating cycles to interleave/reorder responses.
                selected_id=read_active[1] && (cycle%2==0 || !read_active[0]) ? 1 : 0;
                m_axi_rvalid_i<=1;
                m_axi_rid_i<=1'(selected_id);
                m_axi_rdata_i<={224'b0,read_address[selected_id]+32'(read_index[selected_id])*32'd32};
                m_axi_rresp_i<=read_response(read_address[selected_id],read_index[selected_id]);
                m_axi_rlast_i<=read_left[selected_id]==0;
            end
            if(m_axi_awvalid_o && m_axi_awready_i) begin
                if(write_active || m_axi_awsize_o!=5 || m_axi_awburst_o!=1)
                    $fatal(1,"AW ownership/attributes");
                write_active<=1;
                write_id<=m_axi_awid_o;
                write_address<=m_axi_awaddr_o;
                write_length<=int'(m_axi_awlen_o);
                write_index<=0;
            end
            if(m_axi_wvalid_o && m_axi_wready_i) begin
                if(!write_active || m_axi_wdata_o!=={224'b0,write_address+32'(write_index)*32'd32}
                    || m_axi_wstrb_o!==strobe(write_index)
                    || m_axi_wlast_o!==(write_index==write_length))
                    $fatal(1,"W data/strobe/order index=%0d addr=%h",write_index,write_address);
                write_index<=write_index+1;
                if(m_axi_wlast_o) begin
                    m_axi_bvalid_i<=1;
                    m_axi_bid_i<=write_id;
                    m_axi_bresp_i<=write_response(write_address);
                end
            end
            if(m_axi_bvalid_i && m_axi_bready_o) begin
                m_axi_bvalid_i<=0; write_active<=0;
            end
            // Hold checks apply to all external payloads under backpressure.
            if(held_ar && {m_axi_araddr_o,m_axi_arlen_o,m_axi_arid_o,
                          m_axi_arsize_o,m_axi_arburst_o}!==saved_ar)
                $fatal(1,"AR changed under stall");
            if(held_aw && {m_axi_awaddr_o,m_axi_awlen_o,m_axi_awid_o,
                          m_axi_awsize_o,m_axi_awburst_o}!==saved_aw)
                $fatal(1,"AW changed under stall");
            if(held_w && {m_axi_wdata_o,m_axi_wstrb_o,m_axi_wlast_o}!==saved_w)
                $fatal(1,"W changed under stall");
            if(held_r && {m_axi_rdata_i,m_axi_rresp_i,m_axi_rlast_i,m_axi_rid_i}!==saved_r)
                $fatal(1,"R BFM changed under stall");
            held_ar<=m_axi_arvalid_o && !m_axi_arready_i;
            held_aw<=m_axi_awvalid_o && !m_axi_awready_i;
            held_w<=m_axi_wvalid_o && !m_axi_wready_i;
            held_r<=m_axi_rvalid_i && !m_axi_rready_o;
            saved_ar<={m_axi_araddr_o,m_axi_arlen_o,m_axi_arid_o,m_axi_arsize_o,m_axi_arburst_o};
            saved_aw<={m_axi_awaddr_o,m_axi_awlen_o,m_axi_awid_o,m_axi_awsize_o,m_axi_awburst_o};
            saved_w<={m_axi_wdata_o,m_axi_wstrb_o,m_axi_wlast_o};
            saved_r<={m_axi_rdata_i,m_axi_rresp_i,m_axi_rlast_i,m_axi_rid_i};
        end
    end
    initial begin
        clk_i=0; rst_n_i=0; soft_reset_i=0;
        cycle=0; faults=0; expected_faults=0; read_beats=0;
        m_axi_rvalid_i=0; m_axi_rid_i=0; m_axi_rdata_i=0;
        m_axi_rresp_i=0; m_axi_rlast_i=0;
        m_axi_bvalid_i=0; m_axi_bid_i=0; m_axi_bresp_i=0;
        read_active=0; write_active=0;
        held_ar=0; held_aw=0; held_w=0; held_r=0;
        for(integer p=0;p<5;p=p+1) begin
            submitted[p]=0; completed[p]=0; consumed[p]=0;
        end
        for(integer p=0;p<2;p=p+1) begin
            w_sent[p]=0; w_completed[p]=0; w_beats[p]=0; w_state[p]=0;
        end
        repeat(4) @(negedge clk_i);
        rst_n_i=1;
        wait(completed[0]==24 && completed[1]==24 && completed[2]==24 && completed[3]==24 && completed[4]==24
             && w_completed[0]==18 && w_completed[1]==18);
        repeat(6) @(negedge clk_i);
        if(!quiet_o || faults!=expected_faults || expected_faults==0 || read_beats!=760)
            $fatal(1,"quiet/faults/beats q=%b faults=%0d/%0d beats=%0d",
                   quiet_o,faults,expected_faults,read_beats);
        soft_reset_i=1; @(negedge clk_i); soft_reset_i=0;
        repeat(2) @(negedge clk_i);
        if(!quiet_o || fault_o) $fatal(1,"SOFT_RST bus state");
        $display("PASS bus arbiter: 120 reads/760 beats, 36 writes, ID reorder, stalls, ERR2");
        $finish;
    end
endmodule
