// File: edrv32_cpu3_icache.v
// Spec: cpu-v3-spec 2.2, 5.5.6 (cpu-v2-spec 5.5, 6.4; cache-spec 2.3, 5.3, 6);
// design 2026-12-02-cpu3-3wide section 2.
// Description: 32 KiB 2-way I$ with 16-byte fetch groups. The frontend addresses the
// arrays in F0 and compares in F1; one miss at a time is filled from F2. A line arrives
// in four 64-bit beats and is written two beats at a time. Uncached ROM groups are
// fetched as two beats. FENCE.I invalidation scans all sets. Clock domain: clk_sys.
module edrv32_cpu3_icache (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,
    output wire ready_o,

    // F0 read and F1 compare.
    input wire rd_en_i,
    input wire [31:0] rd_addr_i,
    input wire [31:0] f1_addr_i,
    input wire f1_use_i,
    output wire hit_o,
    output wire [127:0] data_o,

    // F2 miss.
    input wire miss_req_i,
    input wire [31:0] miss_addr_i,
    input wire miss_cacheable_i,
    output wire miss_accept_o,
    output wire miss_done_o,
    output wire miss_err_o,
    output wire [127:0] miss_data_o,
    output wire miss_event_o,

    // FENCE.I invalidation.
    input wire inv_req_i,
    output wire inv_done_o,

    // AXI64 read master.
    output wire [3:0] axi_arid_o,
    output wire [31:0] axi_araddr_o,
    output wire [7:0] axi_arlen_o,
    output wire [2:0] axi_arsize_o,
    output wire [1:0] axi_arburst_o,
    output wire axi_arvalid_o,
    input wire axi_arready_i,
    input wire [3:0] axi_rid_i,
    input wire [63:0] axi_rdata_i,
    input wire [1:0] axi_rresp_i,
    input wire axi_rlast_i,
    input wire axi_rvalid_i,
    output wire axi_rready_o
);
    localparam S_INIT = 3'd0;
    localparam S_IDLE = 3'd1;
    localparam S_LOOK = 3'd2;
    localparam S_VICTIM = 3'd3;
    localparam S_AR = 3'd4;
    localparam S_R = 3'd5;
    localparam S_DONE = 3'd6;
    localparam S_INV = 3'd7;
    reg [2:0] state_r;
    reg [8:0] scan_r;
    reg [31:0] addr_r;
    reg cacheable_r;
    reg victim_r;
    reg [1:0] beat_r;
    reg err_r;
    reg [127:0] data_r;
    reg [63:0] low_r;
    reg done_r;
    reg inv_done_r;
    reg event_r;
    reg lru_upd_r;
    reg [8:0] lru_upd_idx_r;
    reg lru_upd_way_r;
    wire rd_fsm_w;
    wire ram_rd_en_w;
    wire [31:0] ram_rd_addr_w;
    wire [127:0] data_rd_w [0:1];
    wire [18:0] tag_rd_w [0:1];
    wire lru_rd_w;
    wire [1:0] way_hit_w;
    reg [1:0] data_we_w;
    reg [1:0] tag_we_w;
    reg [8:0] tag_wa_w;
    reg [18:0] tag_wd_w;
    reg lru_we_w;
    reg [8:0] lru_wa_w;
    reg lru_wd_w;

    assign ready_o = state_r != S_INIT;
    assign rd_fsm_w = state_r == S_LOOK;
    assign ram_rd_en_w = rd_en_i || rd_fsm_w;
    assign ram_rd_addr_w = rd_fsm_w ? addr_r : rd_addr_i;
    genvar g;
    generate
        for (g = 0; g < 2; g = g + 1) begin : g_way
            edrv32_ram_cpu3_icache_data128 u_data (
                .clk_i(clk_i),
                .wr_en_i(data_we_w[g]),
                .wr_addr_i({addr_r[13:5], beat_r[1]}),
                .wr_data_i({axi_rdata_i, low_r}),
                .rd_en_i(ram_rd_en_w),
                .rd_addr_i(ram_rd_addr_w[13:4]),
                .rd_data_o(data_rd_w[g])
            );
            edrv32_ram_cpu2_cache_tag u_tag (
                .clk_i(clk_i),
                .wr_en_i(tag_we_w[g]),
                .wr_addr_i(tag_wa_w),
                .wr_data_i(tag_wd_w),
                .rd_en_i(ram_rd_en_w),
                .rd_addr_i(ram_rd_addr_w[13:5]),
                .rd_data_o(tag_rd_w[g])
            );
        end
    endgenerate
    edrv32_ram_cpu2_cache_lru u_lru (
        .clk_i(clk_i),
        .wr_en_i(lru_we_w),
        .wr_addr_i(lru_wa_w),
        .wr_data_i(lru_wd_w),
        .rd_en_i(ram_rd_en_w),
        .rd_addr_i(ram_rd_addr_w[13:5]),
        .rd_data_o(lru_rd_w)
    );

    // F1: tag equality per way; uncached addresses never match a valid tag.
    assign way_hit_w[0] = tag_rd_w[0][18] && tag_rd_w[0][17:0] == f1_addr_i[31:14];
    assign way_hit_w[1] = tag_rd_w[1][18] && tag_rd_w[1][17:0] == f1_addr_i[31:14];
    assign hit_o = |way_hit_w;
    assign data_o = way_hit_w[1] ? data_rd_w[1] : data_rd_w[0];

    // A miss is accepted only when no invalidation takes the idle FSM first.
    assign miss_accept_o = state_r == S_IDLE && !(inv_req_i && !inv_done_r) && miss_req_i &&
        !done_r;
    assign miss_done_o = done_r;
    assign miss_err_o = err_r;
    assign miss_data_o = data_r;
    assign miss_event_o = event_r;
    assign inv_done_o = inv_done_r;

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            state_r <= S_INIT;
            scan_r <= 9'd0;
            done_r <= 1'b0;
            inv_done_r <= 1'b0;
            event_r <= 1'b0;
        end else begin
            done_r <= 1'b0;
            inv_done_r <= 1'b0;
            event_r <= 1'b0;
            case (state_r)
                S_INIT, S_INV: begin
                    scan_r <= scan_r + 9'd1;
                    if (scan_r == 9'd511) begin
                        inv_done_r <= state_r == S_INV;
                        state_r <= S_IDLE;
                    end
                end
                S_IDLE: begin
                    if (inv_req_i && !inv_done_r) begin
                        scan_r <= 9'd0;
                        state_r <= S_INV;
                    end else if (miss_accept_o) begin
                        addr_r <= miss_addr_i;
                        cacheable_r <= miss_cacheable_i;
                        err_r <= 1'b0;
                        event_r <= miss_cacheable_i;
                        state_r <= miss_cacheable_i ? S_LOOK : S_AR;
                    end
                end
                S_LOOK: state_r <= S_VICTIM;
                S_VICTIM: begin
                    victim_r <= !tag_rd_w[0][18] ? 1'b0 : !tag_rd_w[1][18] ? 1'b1 : !lru_rd_w;
                    state_r <= S_AR;
                end
                S_AR: if (axi_arready_i) begin
                    beat_r <= 2'd0;
                    state_r <= S_R;
                end
                S_R: if (axi_rvalid_i) begin
                    beat_r <= beat_r + 2'd1;
                    if (axi_rresp_i != 2'b00)
                        err_r <= 1'b1;
                    // The group of the miss: both beats of its half of the line.
                    if (!cacheable_r || beat_r[1] == addr_r[4])
                        data_r[beat_r[0]*64 +: 64] <= axi_rdata_i;
                    if (axi_rlast_i)
                        state_r <= S_DONE;
                end
                S_DONE: begin
                    done_r <= 1'b1;
                    state_r <= S_IDLE;
                end
                default: state_r <= S_IDLE;
            endcase
        end
    end

    // The even beat waits for the odd one; the two are written together.
    always @(posedge clk_i) begin
        if (state_r == S_R && axi_rvalid_i && !beat_r[0])
            low_r <= axi_rdata_i;
    end

    // LRU: the most recently used way per set.
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            lru_upd_r <= 1'b0;
        else
            lru_upd_r <= f1_use_i && hit_o;
    end
    always @(posedge clk_i) begin
        lru_upd_idx_r <= f1_addr_i[13:5];
        lru_upd_way_r <= way_hit_w[1];
    end

    always @(*) begin
        data_we_w[0] = 1'b0;
        data_we_w[1] = 1'b0;
        tag_we_w[0] = 1'b0;
        tag_we_w[1] = 1'b0;
        tag_wa_w = scan_r;
        tag_wd_w = 19'b0;
        lru_we_w = lru_upd_r;
        lru_wa_w = lru_upd_idx_r;
        lru_wd_w = lru_upd_way_r;
        if (state_r == S_INIT || state_r == S_INV) begin
            tag_we_w[0] = 1'b1;
            tag_we_w[1] = 1'b1;
            lru_we_w = 1'b1;
            lru_wa_w = scan_r;
            lru_wd_w = 1'b0;
        end else if (state_r == S_R && cacheable_r) begin
            data_we_w[victim_r] = axi_rvalid_i && beat_r[0];
        end else if (state_r == S_AR && cacheable_r) begin
            // Fetch may still look up lines after a redirect: the victim must be invalid
            // before the first beat overwrites its data.
            tag_we_w[victim_r] = 1'b1;
            tag_wa_w = addr_r[13:5];
        end else if (state_r == S_DONE && cacheable_r) begin
            // spec 6.4: an erroneous fill does not become valid.
            tag_we_w[victim_r] = !err_r;
            tag_wa_w = addr_r[13:5];
            tag_wd_w = {1'b1, addr_r[31:14]};
            lru_we_w = !err_r;
            lru_wa_w = addr_r[13:5];
            lru_wd_w = victim_r;
        end
    end

    assign axi_arid_o = 4'd0;
    assign axi_araddr_o = cacheable_r ? {addr_r[31:5], 5'b0} : {addr_r[31:4], 4'b0};
    assign axi_arlen_o = cacheable_r ? 8'd3 : 8'd1;
    assign axi_arsize_o = 3'd3;
    assign axi_arburst_o = 2'b01;
    assign axi_arvalid_o = state_r == S_AR;
    assign axi_rready_o = state_r == S_R;

    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_w = ^{axi_rid_i, rd_addr_i[3:0], f1_addr_i[4:0], miss_addr_i[3:0],
        ram_rd_addr_w[31:14], ram_rd_addr_w[3:0]};
    /* verilator lint_on UNUSEDSIGNAL */
endmodule
