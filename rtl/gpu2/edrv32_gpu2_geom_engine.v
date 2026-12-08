// File: edrv32_gpu2_geom_engine.v
// Spec: gpu-v2-spec 2.2 (program entry, attribute use), 2.4 (vertex microcode ISA and
//       arithmetic); design 2026-12-08-gpu2-geom-rewrite section 2.
// Description: Vertex microcode engine. Twelve contexts, one vertex each, each with its own
//              PC and at most one instruction in flight; a round-robin pick issues one vec4
//              instruction per clock to four FMA lanes and four short-operation lanes. A
//              context is selectable again 13 clocks after issue, when its RF write has
//              landed, so dependences need no comparators (spec 2.4 interlock).
//              RF rows ctx*32+reg and constants 384+index share 3 read copies x 4 components.
// Clock domain: clk_gpu.
module edrv32_gpu2_geom_engine (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Program and constant loads; the command side writes them only while idle_o.
    input wire prog_wr_valid_i,
    input wire [9:0] prog_wr_addr_i,
    input wire [63:0] prog_wr_data_i,
    input wire const_wr_valid_i,
    input wire [6:0] const_wr_addr_i,
    input wire [127:0] const_wr_data_i,

    // Attribute-use scan from a program entry row up to END (spec 2.2).
    input wire scan_valid_i,
    input wire [9:0] scan_pc_i,
    output wire scan_done_o,
    output wire [5:0] scan_attr_o,
    output wire [6:0] scan_out_o,

    // Attribute buffer, row = load slot * 8 + attribute; written before start.
    input wire attr_wr_valid_i,
    input wire [5:0] attr_wr_aslot_i,
    input wire [2:0] attr_wr_index_i,
    input wire [127:0] attr_wr_data_i,

    // Vertex start.
    input wire start_valid_i,
    output wire start_ready_o,
    input wire [5:0] start_aslot_i,
    input wire [6:0] start_vslot_i,
    input wire [9:0] start_pc_i,

    // STORE_VERTEX rows (output slot, output index) and vertex completion.
    output wire store_valid_o,
    output wire [6:0] store_vslot_o,
    output wire [2:0] store_out_o,
    output wire [127:0] store_data_o,
    output wire done_valid_o,
    output wire [5:0] done_aslot_o,
    output wire [6:0] done_vslot_o,

    // SFU: requests are never refused (SFU queue holds one per context).
    output wire sfu_req_valid_o,
    output wire [1:0] sfu_req_op_o,
    output wire [31:0] sfu_req_data_o,
    output wire [3:0] sfu_req_tag_o,
    input wire sfu_resp_valid_i,
    input wire [3:0] sfu_resp_tag_i,
    input wire [31:0] sfu_resp_data_i,

    // No context active and no instruction in flight.
    output wire idle_o
);
    localparam CTX = 12;
    // Selection at clock t loads ISSUE_WAIT at t+1: selectable again at t+13.
    localparam [3:0] ISSUE_WAIT = 4'd11;
    // STORE_VERTEX and flow control set SHORT_WAIT at P4: selectable again at t+6.
    localparam [3:0] SHORT_WAIT = 4'd1;

    localparam [4:0] OP_END = 5'd0;
    localparam [4:0] OP_MOV = 5'd1;
    localparam [4:0] OP_ADD = 5'd2;
    localparam [4:0] OP_MUL = 5'd3;
    localparam [4:0] OP_FMA = 5'd4;
    localparam [4:0] OP_MIN = 5'd5;
    localparam [4:0] OP_MAX = 5'd6;
    localparam [4:0] OP_SELECT = 5'd7;
    localparam [4:0] OP_DP3 = 5'd8;
    localparam [4:0] OP_DP4 = 5'd9;
    localparam [4:0] OP_LOAD_ATTR = 5'd14;
    localparam [4:0] OP_STORE = 5'd15;
    localparam [4:0] OP_LOOP = 5'd16;
    localparam [4:0] OP_ENDLOOP = 5'd17;
    localparam [4:0] OP_LOAD_CONST_REL = 5'd18;

    // Short-lane operations (edrv32_gpu2_geom_short).
    localparam [2:0] SH_MOV = 3'd0;
    localparam [2:0] SH_SELECT = 3'd1;
    localparam [2:0] SH_MIN = 3'd2;
    localparam [2:0] SH_MAX = 3'd3;
    localparam [2:0] SH_ATTR = 3'd4;
    localparam [2:0] SH_SFU = 3'd5;

    // FMA lane operand modes.
    localparam [1:0] AM_SRC0 = 2'd0;
    localparam [1:0] AM_TEMP = 2'd1;
    localparam [1:0] AM_ZERO = 2'd2;
    localparam [1:0] BM_SRC1 = 2'd0;
    localparam [1:0] BM_ONE = 2'd1;
    localparam [1:0] BM_ZERO = 2'd2;
    localparam [1:0] CM_SRC2 = 2'd0;
    localparam [1:0] CM_SRC1 = 2'd1;
    localparam [1:0] CM_PZERO = 2'd2;
    localparam [1:0] CM_TEMP = 2'd3;

    integer c;
    integer k;

    function [3:0] encode12;
        input [CTX-1:0] hot_i;
        integer i;
        begin
            encode12 = 4'd0;
            for (i = 0; i < CTX; i = i + 1) begin
                if (hot_i[i]) encode12 = encode12 | i[3:0];
            end
        end
    endfunction

    // One 32-bit component of a 4x32 RF copy output.
    function [31:0] pick4;
        input [127:0] q_i;
        input [1:0] sel_i;
        begin
            case (sel_i)
                2'd1: pick4 = q_i[63:32];
                2'd2: pick4 = q_i[95:64];
                2'd3: pick4 = q_i[127:96];
                default: pick4 = q_i[31:0];
            endcase
        end
    endfunction

    // ------------------------------------------------------------------
    // Context state. Control state is reset; PC, loop and entry fields are written at start
    // or LOOP before they are read.
    // ------------------------------------------------------------------
    reg [CTX-1:0] active_r;
    reg [CTX-1:0] sleep_r;
    reg [CTX-1:0] ready_r;
    reg [CTX*4-1:0] cnt_r;
    reg [CTX*10-1:0] pc_r;
    reg [CTX*2-1:0] pass_r;
    reg [CTX*3-1:0] lamp_r;
    reg [CTX*3-1:0] ltot_r;
    reg [CTX*10-1:0] lpc_r;
    reg [CTX*13-1:0] entry_r;

    // ------------------------------------------------------------------
    // P0: round-robin pick among ready contexts. A context picked last clock is still
    // marked ready this clock (its counter loads one clock later), so it is masked.
    // ------------------------------------------------------------------
    reg [CTX-1:0] sel_hot_r;
    reg [CTX-1:0] above_r;
    reg scan_hold_r;
    wire [CTX-1:0] cand_w = ready_r & ~sel_hot_r & {CTX{~scan_hold_r}};
    wire [CTX-1:0] upper_w = cand_w & above_r;
    wire [CTX-1:0] upper_low_w = upper_w & (~upper_w + 1'b1);
    wire [CTX-1:0] cand_low_w = cand_w & (~cand_w + 1'b1);
    wire [CTX-1:0] sel_hot_w = (|upper_w) ? upper_low_w : cand_low_w;
    reg [CTX-1:0] above_n_w;
    always @(*) begin
        above_n_w = {CTX{1'b0}};
        for (c = 1; c < CTX; c = c + 1) begin
            above_n_w[c] = |(sel_hot_w & ((1 << c) - 1));
        end
    end
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            sel_hot_r <= {CTX{1'b0}};
            above_r <= {CTX{1'b0}};
        end else begin
            sel_hot_r <= sel_hot_w;
            if (|sel_hot_w) above_r <= above_n_w;
        end
    end

    // ------------------------------------------------------------------
    // P1: read the picked context's PC and fields; program RAM address (or scan address).
    // ------------------------------------------------------------------
    reg scan_run_r;
    reg [9:0] scan_addr_r;
    wire scan_issue_w = scan_run_r && !(|sel_hot_r);
    // END reached: rows read after it are dropped from the pipeline.
    wire scan_end_w;
    reg [9:0] mux_pc_w;
    reg [1:0] mux_pass_w;
    reg [2:0] mux_lamp_w;
    reg [2:0] mux_ltot_w;
    reg [9:0] mux_lpc_w;
    reg [12:0] mux_entry_w;
    always @(*) begin
        mux_pc_w = 10'd0;
        mux_pass_w = 2'd0;
        mux_lamp_w = 3'd0;
        mux_ltot_w = 3'd0;
        mux_lpc_w = 10'd0;
        mux_entry_w = 13'd0;
        for (c = 0; c < CTX; c = c + 1) begin
            mux_pc_w = mux_pc_w | (pc_r[c*10 +: 10] & {10{sel_hot_r[c]}});
            mux_pass_w = mux_pass_w | (pass_r[c*2 +: 2] & {2{sel_hot_r[c]}});
            mux_lamp_w = mux_lamp_w | (lamp_r[c*3 +: 3] & {3{sel_hot_r[c]}});
            mux_ltot_w = mux_ltot_w | (ltot_r[c*3 +: 3] & {3{sel_hot_r[c]}});
            mux_lpc_w = mux_lpc_w | (lpc_r[c*10 +: 10] & {10{sel_hot_r[c]}});
            mux_entry_w = mux_entry_w | (entry_r[c*13 +: 13] & {13{sel_hot_r[c]}});
        end
    end

    reg p2_valid_r;
    reg p2_scan_r;
    reg [3:0] p2_ctx_r;
    reg [9:0] p2_pc_r;
    reg [1:0] p2_pass_r;
    reg [2:0] p2_lamp_r;
    reg [2:0] p2_ltot_r;
    reg [9:0] p2_lpc_r;
    reg [12:0] p2_entry_r;
    reg [9:0] prog_rd_addr_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            p2_valid_r <= 1'b0;
            p2_scan_r <= 1'b0;
        end else begin
            p2_valid_r <= |sel_hot_r;
            p2_scan_r <= scan_issue_w && !scan_end_w;
        end
    end
    always @(posedge clk_i) begin
        p2_ctx_r <= encode12(sel_hot_r);
        p2_pc_r <= mux_pc_w;
        p2_pass_r <= mux_pass_w;
        p2_lamp_r <= mux_lamp_w;
        p2_ltot_r <= mux_ltot_w;
        p2_lpc_r <= mux_lpc_w;
        p2_entry_r <= mux_entry_w;
        prog_rd_addr_r <= scan_issue_w ? scan_addr_r : mux_pc_w;
    end

    // ------------------------------------------------------------------
    // P2: program RAM (two 1024x36 SDP, 64 bits used); P3: instruction register.
    // ------------------------------------------------------------------
    reg prog_wr_en_r;
    reg [9:0] prog_wr_addr_r;
    reg [63:0] prog_wr_data_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) prog_wr_en_r <= 1'b0;
        else prog_wr_en_r <= prog_wr_valid_i;
    end
    always @(posedge clk_i) begin
        prog_wr_addr_r <= prog_wr_addr_i;
        prog_wr_data_r <= prog_wr_data_i;
    end
    wire [71:0] prog_rd_data_w;
    edrv32_ram_gpu2_sdp36 u_prog_lo (
        .clk_i(clk_i),
        .wr_en_i(prog_wr_en_r),
        .wr_addr_i(prog_wr_addr_r),
        .wr_data_i({4'd0, prog_wr_data_r[31:0]}),
        .rd_en_i(1'b1),
        .rd_addr_i(prog_rd_addr_r),
        .rd_data_o(prog_rd_data_w[35:0])
    );
    edrv32_ram_gpu2_sdp36 u_prog_hi (
        .clk_i(clk_i),
        .wr_en_i(prog_wr_en_r),
        .wr_addr_i(prog_wr_addr_r),
        .wr_data_i({4'd0, prog_wr_data_r[63:32]}),
        .rd_en_i(1'b1),
        .rd_addr_i(prog_rd_addr_r),
        .rd_data_o(prog_rd_data_w[71:36])
    );

    reg p3_valid_r;
    reg p3_scan_r;
    reg [3:0] p3_ctx_r;
    reg [9:0] p3_pc_r;
    reg [1:0] p3_pass_r;
    reg [2:0] p3_lamp_r;
    reg [2:0] p3_ltot_r;
    reg [9:0] p3_lpc_r;
    reg [12:0] p3_entry_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            p3_valid_r <= 1'b0;
            p3_scan_r <= 1'b0;
        end else begin
            p3_valid_r <= p2_valid_r;
            p3_scan_r <= p2_scan_r && !scan_end_w;
        end
    end
    always @(posedge clk_i) begin
        p3_ctx_r <= p2_ctx_r;
        p3_pc_r <= p2_pc_r;
        p3_pass_r <= p2_pass_r;
        p3_lamp_r <= p2_lamp_r;
        p3_ltot_r <= p2_ltot_r;
        p3_lpc_r <= p2_lpc_r;
        p3_entry_r <= p2_entry_r;
    end

    reg p4_valid_r;
    reg p4_scan_r;
    reg [63:0] p4_instr_r;
    reg [3:0] p4_ctx_r;
    reg [9:0] p4_pc_r;
    reg [1:0] p4_pass_r;
    reg [2:0] p4_lamp_r;
    reg [2:0] p4_ltot_r;
    reg [9:0] p4_lpc_r;
    reg [12:0] p4_entry_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            p4_valid_r <= 1'b0;
            p4_scan_r <= 1'b0;
        end else begin
            p4_valid_r <= p3_valid_r;
            p4_scan_r <= p3_scan_r && !scan_end_w;
        end
    end
    always @(posedge clk_i) begin
        p4_instr_r <= {prog_rd_data_w[67:36], prog_rd_data_w[31:0]};
        p4_ctx_r <= p3_ctx_r;
        p4_pc_r <= p3_pc_r;
        p4_pass_r <= p3_pass_r;
        p4_lamp_r <= p3_lamp_r;
        p4_ltot_r <= p3_ltot_r;
        p4_lpc_r <= p3_lpc_r;
        p4_entry_r <= p3_entry_r;
    end

    // ------------------------------------------------------------------
    // P4: decode, context update, scan accumulation.
    // ------------------------------------------------------------------
    wire [4:0] op_w = p4_instr_r[4:0];
    wire is_dp_w = (op_w == OP_DP3) || (op_w == OP_DP4);
    wire is_sfu_w = (op_w >= 5'd10) && (op_w <= 5'd13);
    wire is_store_w = op_w == OP_STORE;
    wire is_loop_w = op_w == OP_LOOP;
    wire is_endloop_w = op_w == OP_ENDLOOP;
    wire is_end_w = op_w == OP_END;
    wire is_lcr_w = op_w == OP_LOAD_CONST_REL;
    wire dp_first_w = is_dp_w && (p4_pass_r == 2'd0);
    wire dp_mid_w = is_dp_w && (p4_pass_r == 2'd1);
    wire dp_last_w = is_dp_w && (p4_pass_r == 2'd2);
    wire sfu_send_w = is_sfu_w && (p4_pass_r == 2'd0);
    wire sfu_back_w = is_sfu_w && (p4_pass_r == 2'd1);
    wire again_w = dp_first_w || dp_mid_w || sfu_send_w;
    wire loop_back_w = is_endloop_w && (p4_lamp_r < p4_ltot_r);
    wire [9:0] pc_inc_w = p4_pc_r + 10'd1;
    wire p4_go_w = p4_valid_r;
    wire p4_short_w = is_store_w || is_loop_w || is_endloop_w || is_end_w;
    wire is_fma_class_w = (op_w == OP_ADD) || (op_w == OP_MUL) || (op_w == OP_FMA) || is_dp_w;
    wire is_short_class_w = (op_w == OP_MOV) || (op_w == OP_MIN) || (op_w == OP_MAX) ||
        (op_w == OP_SELECT) || (op_w == OP_LOAD_ATTR) || is_lcr_w || sfu_back_w;
    wire wb_rf_w = (is_fma_class_w && !dp_first_w && !dp_mid_w) || is_short_class_w;
    wire wb_temp_w = dp_first_w || dp_mid_w;

    reg [2:0] sh_op_w;
    always @(*) begin
        case (op_w)
            OP_SELECT: sh_op_w = SH_SELECT;
            OP_MIN: sh_op_w = SH_MIN;
            OP_MAX: sh_op_w = SH_MAX;
            OP_LOAD_ATTR: sh_op_w = SH_ATTR;
            default: sh_op_w = sfu_back_w ? SH_SFU : SH_MOV;
        endcase
    end

    // FMA lane operand modes: ADD = FMA(a, 1, b); MUL and DP products = FMA(a, b, +-0 with
    // the product sign); DP sums read the context's DP temporaries. DP3's fourth product is
    // +0 (model fp32.dot), from lane 3 with all operands zero.
    reg [7:0] am_w;
    reg [7:0] bm_w;
    reg [7:0] cm_w;
    always @(*) begin
        for (k = 0; k < 4; k = k + 1) begin
            am_w[k*2 +: 2] = AM_SRC0;
            bm_w[k*2 +: 2] = BM_SRC1;
            cm_w[k*2 +: 2] = CM_SRC2;
            if (op_w == OP_ADD) begin
                bm_w[k*2 +: 2] = BM_ONE;
                cm_w[k*2 +: 2] = CM_SRC1;
            end else if (op_w == OP_MUL || dp_first_w) begin
                cm_w[k*2 +: 2] = CM_PZERO;
            end else if (dp_mid_w || dp_last_w) begin
                am_w[k*2 +: 2] = AM_TEMP;
                bm_w[k*2 +: 2] = BM_ONE;
                cm_w[k*2 +: 2] = CM_TEMP;
            end
        end
        if (dp_first_w && op_w == OP_DP3) begin
            am_w[7:6] = AM_ZERO;
            bm_w[7:6] = BM_ZERO;
        end
    end

    // STORE_VERTEX: fog, user plane distance and point size keep only x (spec 2.4).
    wire [2:0] slot_w = p4_instr_r[7:5];
    wire [3:0] mask_w = p4_instr_r[13:10];
    wire [3:0] store_mask_w = (slot_w >= 3'd5) ? {3'b000, mask_w[0]} : mask_w;
    // LOAD_CONST_REL copies a constant row unmodified.
    wire [7:0] swz1_w = is_lcr_w ? 8'he4 : p4_instr_r[44:37];
    wire neg1_w = is_lcr_w ? 1'b0 : p4_instr_r[45];

    // Context state transitions selected by P4.
    wire [CTX-1:0] p4_hot_w = p4_go_w ? ({{(CTX-1){1'b0}}, 1'b1} << p4_ctx_r) : {CTX{1'b0}};

    // Attribute-use scan.
    assign scan_end_w = p4_scan_r && is_end_w;
    reg [5:0] scan_acc_r;
    reg scan_done_r;
    reg [5:0] scan_attr_r;
    reg [6:0] scan_out_acc_r;
    reg [6:0] scan_out_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            scan_hold_r <= 1'b0;
            scan_run_r <= 1'b0;
            scan_done_r <= 1'b0;
        end else begin
            scan_done_r <= 1'b0;
            if (scan_valid_i) begin
                scan_hold_r <= 1'b1;
                scan_run_r <= 1'b1;
            end else if (scan_end_w) begin
                scan_hold_r <= 1'b0;
                scan_run_r <= 1'b0;
                scan_done_r <= 1'b1;
            end
        end
    end
    always @(posedge clk_i) begin
        if (scan_valid_i) begin
            scan_addr_r <= scan_pc_i;
            scan_acc_r <= 6'd0;
            scan_out_acc_r <= 7'd0;
        end else begin
            if (scan_issue_w) scan_addr_r <= scan_addr_r + 10'd1;
            if (p4_scan_r && op_w == OP_LOAD_ATTR && p4_instr_r[32:30] <= 3'd5) begin
                scan_acc_r <= scan_acc_r | (6'd1 << p4_instr_r[32:30]);
            end
            // Outputs the program stores (model vertex.execute: key present).
            if (p4_scan_r && is_store_w && slot_w != 3'd7) begin
                scan_out_acc_r <= scan_out_acc_r | (7'd1 << slot_w);
            end
        end
        scan_attr_r <= scan_acc_r;
        scan_out_r <= scan_out_acc_r;
    end
    assign scan_done_o = scan_done_r;
    assign scan_attr_o = scan_attr_r;
    assign scan_out_o = scan_out_r;

    // ------------------------------------------------------------------
    // Context control (reset) and context fields (no reset).
    // ------------------------------------------------------------------
    reg [CTX-1:0] free_r;
    reg [CTX-1:0] start_hot_w;
    always @(*) begin
        start_hot_w = free_r & (~free_r + 1'b1);
        if (!start_valid_i) start_hot_w = {CTX{1'b0}};
    end
    assign start_ready_o = |free_r;

    reg [CTX-1:0] active_n_w;
    reg [CTX-1:0] sleep_n_w;
    reg [CTX*4-1:0] cnt_n_w;
    reg [CTX-1:0] sfu_hot_w;
    always @(*) begin
        sfu_hot_w = {CTX{1'b0}};
        for (c = 0; c < CTX; c = c + 1) begin
            sfu_hot_w[c] = sfu_resp_valid_i && (sfu_resp_tag_i == c[3:0]);
        end
        active_n_w = active_r;
        sleep_n_w = sleep_r;
        for (c = 0; c < CTX; c = c + 1) begin
            if (sel_hot_r[c]) cnt_n_w[c*4 +: 4] = ISSUE_WAIT;
            else if (p4_hot_w[c] && p4_short_w) cnt_n_w[c*4 +: 4] = SHORT_WAIT;
            else if (cnt_r[c*4 +: 4] != 4'd0) cnt_n_w[c*4 +: 4] = cnt_r[c*4 +: 4] - 4'd1;
            else cnt_n_w[c*4 +: 4] = 4'd0;
            if (start_hot_w[c]) active_n_w[c] = 1'b1;
            else if (p4_hot_w[c] && is_end_w) active_n_w[c] = 1'b0;
            if (p4_hot_w[c] && sfu_send_w) sleep_n_w[c] = 1'b1;
            else if (sfu_hot_w[c] || start_hot_w[c]) sleep_n_w[c] = 1'b0;
        end
    end
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            active_r <= {CTX{1'b0}};
            sleep_r <= {CTX{1'b0}};
            cnt_r <= {CTX*4{1'b0}};
            ready_r <= {CTX{1'b0}};
            free_r <= {CTX{1'b0}};
        end else begin
            active_r <= active_n_w;
            sleep_r <= sleep_n_w;
            cnt_r <= cnt_n_w;
            for (c = 0; c < CTX; c = c + 1) begin
                ready_r[c] <= active_n_w[c] && !sleep_n_w[c] && (cnt_n_w[c*4 +: 4] == 4'd0);
            end
            free_r <= ~active_n_w;
        end
    end
    always @(posedge clk_i) begin
        for (c = 0; c < CTX; c = c + 1) begin
            if (start_hot_w[c]) begin
                pc_r[c*10 +: 10] <= start_pc_i;
                pass_r[c*2 +: 2] <= 2'd0;
                entry_r[c*13 +: 13] <= {start_aslot_i, start_vslot_i};
            end else if (p4_hot_w[c]) begin
                pass_r[c*2 +: 2] <= again_w ? p4_pass_r + 2'd1 : 2'd0;
                if (again_w) pc_r[c*10 +: 10] <= p4_pc_r;
                else if (loop_back_w) pc_r[c*10 +: 10] <= p4_lpc_r;
                else pc_r[c*10 +: 10] <= pc_inc_w;
                if (is_loop_w) begin
                    lpc_r[c*10 +: 10] <= pc_inc_w;
                    ltot_r[c*3 +: 3] <= p4_instr_r[32:30];
                    lamp_r[c*3 +: 3] <= 3'd0;
                end else if (loop_back_w) begin
                    lamp_r[c*3 +: 3] <= p4_lamp_r + 3'd1;
                end
            end
        end
    end

    reg done_valid_r;
    reg [12:0] done_entry_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) done_valid_r <= 1'b0;
        else done_valid_r <= p4_go_w && is_end_w;
    end
    always @(posedge clk_i) begin
        done_entry_r <= p4_entry_r;
    end
    assign done_valid_o = done_valid_r;
    assign done_aslot_o = done_entry_r[12:7];
    assign done_vslot_o = done_entry_r[6:0];

    // ------------------------------------------------------------------
    // P5: decoded fields; LOAD_CONST_REL product lamp*stride.
    // ------------------------------------------------------------------
    reg p5_valid_r;
    reg p5_fma_r;
    reg p5_short_r;
    reg p5_store_r;
    reg p5_sfu_r;
    reg p5_wb_rf_r;
    reg p5_wb_temp_r;
    reg p5_dp_last_r;
    reg p5_lcr_r;
    reg [3:0] p5_ctx_r;
    reg [12:0] p5_entry_r;
    reg [8:0] p5_addr0_r;
    reg [8:0] p5_addr1_r;
    reg [8:0] p5_addr2_r;
    reg [6:0] p5_lcr_base_r;
    reg [6:0] p5_lcr_step_r;
    reg [2:0] p5_attr_r;
    reg [7:0] p5_swz0_r;
    reg [7:0] p5_swz1_r;
    reg [7:0] p5_swz2_r;
    reg [3:0] p5_mod_r;
    reg [4:0] p5_dst_r;
    reg [3:0] p5_mask_r;
    reg [2:0] p5_slot_r;
    reg [1:0] p5_sfu_op_r;
    reg [2:0] p5_sh_op_r;
    reg [7:0] p5_am_r;
    reg [7:0] p5_bm_r;
    reg [7:0] p5_cm_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) p5_valid_r <= 1'b0;
        else p5_valid_r <= p4_go_w;
    end
    always @(posedge clk_i) begin
        p5_fma_r <= is_fma_class_w;
        p5_short_r <= is_short_class_w;
        p5_store_r <= is_store_w;
        p5_sfu_r <= sfu_send_w;
        p5_wb_rf_r <= wb_rf_w;
        p5_wb_temp_r <= wb_temp_w;
        p5_dp_last_r <= dp_last_w;
        p5_lcr_r <= is_lcr_w;
        p5_ctx_r <= p4_ctx_r;
        p5_entry_r <= p4_entry_r;
        // Rows: context registers ctx*32+reg, constants 384+index.
        p5_addr0_r <= {p4_ctx_r, p4_instr_r[18:14]};
        p5_addr1_r <= p4_instr_r[29] ? {2'b11, p4_instr_r[36:30]} :
            {p4_ctx_r, p4_instr_r[34:30]};
        p5_addr2_r <= p4_instr_r[46] ? {2'b11, p4_instr_r[53:47]} :
            {p4_ctx_r, p4_instr_r[51:47]};
        p5_lcr_base_r <= p4_instr_r[36:30];
        p5_lcr_step_r <= {4'd0, p4_lamp_r} * {3'd0, p4_instr_r[50:47]};
        p5_attr_r <= p4_instr_r[32:30];
        p5_swz0_r <= p4_instr_r[26:19];
        p5_swz1_r <= swz1_w;
        p5_swz2_r <= p4_instr_r[61:54];
        // {src2 negate, src1 negate, src0 negate, src0 absolute}
        p5_mod_r <= {p4_instr_r[62], neg1_w, p4_instr_r[27], p4_instr_r[28]};
        p5_dst_r <= p4_instr_r[9:5];
        p5_mask_r <= is_store_w ? store_mask_w : mask_w;
        p5_slot_r <= slot_w;
        p5_sfu_op_r <= op_w[1:0] ^ 2'b10;
        p5_sh_op_r <= sh_op_w;
        p5_am_r <= am_w;
        p5_bm_r <= bm_w;
        p5_cm_r <= cm_w;
    end

    // ------------------------------------------------------------------
    // P6: RF and attribute RAM read addresses (registered).
    // ------------------------------------------------------------------
    reg p6_valid_r;
    reg p6_fma_r;
    reg p6_short_r;
    reg p6_store_r;
    reg p6_sfu_r;
    reg p6_wb_rf_r;
    reg p6_wb_temp_r;
    reg p6_dp_last_r;
    reg [3:0] p6_ctx_r;
    reg [12:0] p6_entry_r;
    reg [8:0] rf_rd_addr0_r;
    reg [8:0] rf_rd_addr1_r;
    reg [8:0] rf_rd_addr2_r;
    reg [8:0] attr_rd_addr_r;
    reg [7:0] p6_swz0_r;
    reg [7:0] p6_swz1_r;
    reg [7:0] p6_swz2_r;
    reg [3:0] p6_mod_r;
    reg [4:0] p6_dst_r;
    reg [3:0] p6_mask_r;
    reg [2:0] p6_slot_r;
    reg [1:0] p6_sfu_op_r;
    reg [2:0] p6_sh_op_r;
    reg [7:0] p6_am_r;
    reg [7:0] p6_bm_r;
    reg [7:0] p6_cm_r;
    wire [6:0] lcr_index_w = p5_lcr_base_r + p5_lcr_step_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) p6_valid_r <= 1'b0;
        else p6_valid_r <= p5_valid_r;
    end
    always @(posedge clk_i) begin
        p6_fma_r <= p5_fma_r;
        p6_short_r <= p5_short_r;
        p6_store_r <= p5_store_r;
        p6_sfu_r <= p5_sfu_r;
        p6_wb_rf_r <= p5_wb_rf_r;
        p6_wb_temp_r <= p5_wb_temp_r;
        p6_dp_last_r <= p5_dp_last_r;
        p6_ctx_r <= p5_ctx_r;
        p6_entry_r <= p5_entry_r;
        rf_rd_addr0_r <= p5_addr0_r;
        rf_rd_addr1_r <= p5_lcr_r ? {2'b11, lcr_index_w} : p5_addr1_r;
        rf_rd_addr2_r <= p5_addr2_r;
        attr_rd_addr_r <= {p5_entry_r[12:7], p5_attr_r};
        p6_swz0_r <= p5_swz0_r;
        p6_swz1_r <= p5_swz1_r;
        p6_swz2_r <= p5_swz2_r;
        p6_mod_r <= p5_mod_r;
        p6_dst_r <= p5_dst_r;
        p6_mask_r <= p5_mask_r;
        p6_slot_r <= p5_slot_r;
        p6_sfu_op_r <= p5_sfu_op_r;
        p6_sh_op_r <= p5_sh_op_r;
        p6_am_r <= p5_am_r;
        p6_bm_r <= p5_bm_r;
        p6_cm_r <= p5_cm_r;
    end

    // ------------------------------------------------------------------
    // RF and constants: 3 read copies x 4 components of 512x36, written together.
    // Write-back and constant loads share one registered write point.
    // ------------------------------------------------------------------
    reg [3:0] rf_wr_en_r;
    reg [8:0] rf_wr_addr_r;
    reg [127:0] rf_wr_data_r;
    wire [12*36-1:0] rf_q_w;
    wire [12*32-1:0] rf_d_w;
    wire [26:0] rf_rd_addr_w = {rf_rd_addr2_r, rf_rd_addr1_r, rf_rd_addr0_r};
    genvar gi;
    generate
        // Instance gi: read copy gi/4 (src0, src1, src2), component gi%4.
        for (gi = 0; gi < 12; gi = gi + 1) begin : g_rf
            edrv32_ram_gpu2_geom_rf512 u_rf (
                .clk_i(clk_i),
                .wr_en_i(rf_wr_en_r[gi%4]),
                .wr_addr_i(rf_wr_addr_r),
                .wr_data_i({4'd0, rf_wr_data_r[(gi%4)*32 +: 32]}),
                .rd_addr_i(rf_rd_addr_w[(gi/4)*9 +: 9]),
                .rd_data_o(rf_q_w[gi*36 +: 36])
            );
            assign rf_d_w[gi*32 +: 32] = rf_q_w[gi*36 +: 32];
        end
    endgenerate

    // Attribute buffer: two 512x72 SDP (xy, zw); captured one clock after the RAM read.
    reg attr_wr_en_r;
    reg [8:0] attr_wr_addr_r;
    reg [127:0] attr_wr_data_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) attr_wr_en_r <= 1'b0;
        else attr_wr_en_r <= attr_wr_valid_i;
    end
    always @(posedge clk_i) begin
        attr_wr_addr_r <= {attr_wr_aslot_i, attr_wr_index_i};
        attr_wr_data_r <= attr_wr_data_i;
    end
    wire [143:0] attr_q_w;
    edrv32_ram_gpu2_sdp72 u_attr_xy (
        .clk_i(clk_i),
        .wr_en_i(attr_wr_en_r),
        .wr_addr_i(attr_wr_addr_r),
        .wr_data_i({8'd0, attr_wr_data_r[63:0]}),
        .rd_en_i(1'b1),
        .rd_addr_i(attr_rd_addr_r),
        .rd_data_o(attr_q_w[71:0])
    );
    edrv32_ram_gpu2_sdp72 u_attr_zw (
        .clk_i(clk_i),
        .wr_en_i(attr_wr_en_r),
        .wr_addr_i(attr_wr_addr_r),
        .wr_data_i({8'd0, attr_wr_data_r[127:64]}),
        .rd_en_i(1'b1),
        .rd_addr_i(attr_rd_addr_r),
        .rd_data_o(attr_q_w[143:72])
    );

    // ------------------------------------------------------------------
    // P7: LUTRAM read addresses (DP temporaries, SFU results) one clock later than the
    // DRM addresses so that all sources are registered at the end of P7.
    // ------------------------------------------------------------------
    reg p7_valid_r;
    reg p7_fma_r;
    reg p7_short_r;
    reg p7_store_r;
    reg p7_sfu_r;
    reg p7_wb_rf_r;
    reg p7_wb_temp_r;
    reg p7_dp_last_r;
    reg [3:0] p7_ctx_r;
    reg [12:0] p7_entry_r;
    reg [7:0] p7_swz0_r;
    reg [7:0] p7_swz1_r;
    reg [7:0] p7_swz2_r;
    reg [3:0] p7_mod_r;
    reg [4:0] p7_dst_r;
    reg [3:0] p7_mask_r;
    reg [2:0] p7_slot_r;
    reg [1:0] p7_sfu_op_r;
    reg [2:0] p7_sh_op_r;
    reg [7:0] p7_am_r;
    reg [7:0] p7_bm_r;
    reg [7:0] p7_cm_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) p7_valid_r <= 1'b0;
        else p7_valid_r <= p6_valid_r;
    end
    always @(posedge clk_i) begin
        p7_fma_r <= p6_fma_r;
        p7_short_r <= p6_short_r;
        p7_store_r <= p6_store_r;
        p7_sfu_r <= p6_sfu_r;
        p7_wb_rf_r <= p6_wb_rf_r;
        p7_wb_temp_r <= p6_wb_temp_r;
        p7_dp_last_r <= p6_dp_last_r;
        p7_ctx_r <= p6_ctx_r;
        p7_entry_r <= p6_entry_r;
        p7_swz0_r <= p6_swz0_r;
        p7_swz1_r <= p6_swz1_r;
        p7_swz2_r <= p6_swz2_r;
        p7_mod_r <= p6_mod_r;
        p7_dst_r <= p6_dst_r;
        p7_mask_r <= p6_mask_r;
        p7_slot_r <= p6_slot_r;
        p7_sfu_op_r <= p6_sfu_op_r;
        p7_sh_op_r <= p6_sh_op_r;
        p7_am_r <= p6_am_r;
        p7_bm_r <= p6_bm_r;
        p7_cm_r <= p6_cm_r;
    end

    reg [127:0] attr_cap_r;
    always @(posedge clk_i) begin
        attr_cap_r <= {attr_q_w[135:72], attr_q_w[63:0]};
    end

    // DP temporaries (4 lanes) and SFU results, one 16x32 LUTRAM each, indexed by context.
    reg temp_wr_en_r;
    reg [3:0] temp_wr_addr_r;
    reg [127:0] temp_wr_data_r;
    wire [127:0] temp_q_w;
    generate
        for (gi = 0; gi < 4; gi = gi + 1) begin : g_temp
            edrv32_ram_gpu2_tile_16x32 u_temp (
                .clk_i(clk_i),
                .wr_en_i(temp_wr_en_r),
                .wr_addr_i(temp_wr_addr_r),
                .wr_data_i(temp_wr_data_r[gi*32 +: 32]),
                .rd_en_i(1'b1),
                .rd_addr_i(p7_ctx_r),
                .rd_data_o(temp_q_w[gi*32 +: 32])
            );
        end
    endgenerate
    reg sfu_wr_en_r;
    reg [3:0] sfu_wr_addr_r;
    reg [31:0] sfu_wr_data_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) sfu_wr_en_r <= 1'b0;
        else sfu_wr_en_r <= sfu_resp_valid_i;
    end
    always @(posedge clk_i) begin
        sfu_wr_addr_r <= sfu_resp_tag_i;
        sfu_wr_data_r <= sfu_resp_data_i;
    end
    wire [31:0] sfu_q_w;
    edrv32_ram_gpu2_tile_16x32 u_sfu_res (
        .clk_i(clk_i),
        .wr_en_i(sfu_wr_en_r),
        .wr_addr_i(sfu_wr_addr_r),
        .wr_data_i(sfu_wr_data_r),
        .rd_en_i(1'b1),
        .rd_addr_i(p7_ctx_r),
        .rd_data_o(sfu_q_w)
    );

    // ------------------------------------------------------------------
    // P8: operand fields registered next to the RAM outputs; per-lane copies of the
    // selects keep each select's fanout at one lane.
    // ------------------------------------------------------------------
    reg p8_valid_r;
    reg p8_fma_r;
    reg p8_store_r;
    reg p8_sfu_r;
    reg p8_wb_rf_r;
    reg p8_wb_temp_r;
    reg p8_dp_last_r;
    reg p8_short_r;
    reg [3:0] p8_ctx_r;
    reg [12:0] p8_entry_r;
    (* keep = "true", syn_preserve = 1 *) reg [7:0] p8_swz0_r;
    (* keep = "true", syn_preserve = 1 *) reg [7:0] p8_swz1_r;
    (* keep = "true", syn_preserve = 1 *) reg [7:0] p8_swz2_r;
    reg [3:0] p8_mod_r;
    reg [4:0] p8_dst_r;
    reg [3:0] p8_mask_r;
    reg [2:0] p8_slot_r;
    reg [1:0] p8_sfu_op_r;
    reg [2:0] p8_sh_op_r;
    (* keep = "true", syn_preserve = 1 *) reg [7:0] p8_am_r;
    (* keep = "true", syn_preserve = 1 *) reg [7:0] p8_bm_r;
    (* keep = "true", syn_preserve = 1 *) reg [7:0] p8_cm_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) p8_valid_r <= 1'b0;
        else p8_valid_r <= p7_valid_r;
    end
    always @(posedge clk_i) begin
        p8_fma_r <= p7_fma_r;
        p8_store_r <= p7_store_r;
        p8_sfu_r <= p7_sfu_r;
        p8_wb_rf_r <= p7_wb_rf_r;
        p8_wb_temp_r <= p7_wb_temp_r;
        p8_dp_last_r <= p7_dp_last_r;
        p8_short_r <= p7_short_r;
        p8_ctx_r <= p7_ctx_r;
        p8_entry_r <= p7_entry_r;
        p8_swz0_r <= p7_swz0_r;
        p8_swz1_r <= p7_swz1_r;
        p8_swz2_r <= p7_swz2_r;
        p8_mod_r <= p7_mod_r;
        p8_dst_r <= p7_dst_r;
        p8_mask_r <= p7_mask_r;
        p8_slot_r <= p7_slot_r;
        p8_sfu_op_r <= p7_sfu_op_r;
        p8_sh_op_r <= p7_sh_op_r;
        p8_am_r <= p7_am_r;
        p8_bm_r <= p7_bm_r;
        p8_cm_r <= p7_cm_r;
    end

    // Swizzle and source modifiers: absolute (src0) before negate, model vertex.execute.
    reg [127:0] v0_w;
    reg [127:0] v1_w;
    reg [127:0] v2_w;
    reg [127:0] lane_a_w;
    reg [127:0] lane_b_w;
    reg [127:0] lane_c_w;
    reg [127:0] store_w;
    always @(*) begin
        for (k = 0; k < 4; k = k + 1) begin
            v0_w[k*32 +: 32] = pick4(rf_d_w[127:0], p8_swz0_r[k*2 +: 2]);
            v1_w[k*32 +: 32] = pick4(rf_d_w[255:128], p8_swz1_r[k*2 +: 2]);
            v2_w[k*32 +: 32] = pick4(rf_d_w[383:256], p8_swz2_r[k*2 +: 2]);
            v0_w[k*32+31] = (v0_w[k*32+31] && !p8_mod_r[0]) ^ p8_mod_r[1];
            v1_w[k*32+31] = v1_w[k*32+31] ^ p8_mod_r[2];
            v2_w[k*32+31] = v2_w[k*32+31] ^ p8_mod_r[3];
            store_w[k*32 +: 32] = p8_mask_r[k] ? v1_w[k*32 +: 32] : 32'd0;
            case (p8_am_r[k*2 +: 2])
                AM_TEMP: lane_a_w[k*32 +: 32] = temp_q_w[(k[0] ? 2 : 0)*32 +: 32];
                AM_ZERO: lane_a_w[k*32 +: 32] = 32'd0;
                default: lane_a_w[k*32 +: 32] = v0_w[k*32 +: 32];
            endcase
            case (p8_bm_r[k*2 +: 2])
                BM_ONE: lane_b_w[k*32 +: 32] = 32'h3f800000;
                BM_ZERO: lane_b_w[k*32 +: 32] = 32'd0;
                default: lane_b_w[k*32 +: 32] = v1_w[k*32 +: 32];
            endcase
            case (p8_cm_r[k*2 +: 2])
                CM_SRC1: lane_c_w[k*32 +: 32] = v1_w[k*32 +: 32];
                CM_PZERO: lane_c_w[k*32 +: 32] = {lane_a_w[k*32+31] ^ lane_b_w[k*32+31], 31'd0};
                CM_TEMP: lane_c_w[k*32 +: 32] = temp_q_w[(k[0] ? 3 : 1)*32 +: 32];
                default: lane_c_w[k*32 +: 32] = v2_w[k*32 +: 32];
            endcase
        end
    end

    // Four FMA lanes and four short lanes, both nine clocks to write-back.
    wire [127:0] fma_q_w;
    wire [3:0] fma_valid_w;
    wire [127:0] short_q_w;
    generate
        for (gi = 0; gi < 4; gi = gi + 1) begin : g_lane
            edrv32_gpu2_geom_fma u_fma (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .in_valid_i(p8_valid_r && p8_fma_r),
                .in_a_i(lane_a_w[gi*32 +: 32]),
                .in_b_i(lane_b_w[gi*32 +: 32]),
                .in_c_i(lane_c_w[gi*32 +: 32]),
                .out_valid_o(fma_valid_w[gi]),
                .out_data_o(fma_q_w[gi*32 +: 32])
            );
            edrv32_gpu2_geom_short u_short (
                .clk_i(clk_i),
                .op_i(p8_sh_op_r),
                .a_i(v0_w[gi*32 +: 32]),
                .b_i(v1_w[gi*32 +: 32]),
                .c_i(v2_w[gi*32 +: 32]),
                .attr_i(attr_cap_r[gi*32 +: 32]),
                .sfu_i(sfu_q_w),
                .res_o(short_q_w[gi*32 +: 32])
            );
        end
    endgenerate

    // STORE_VERTEX and SFU requests leave from P8 registers.
    reg store_valid_r;
    reg [6:0] store_vslot_r;
    reg [2:0] store_out_r;
    reg [127:0] store_data_r;
    reg sfu_req_valid_r;
    reg [1:0] sfu_req_op_r;
    reg [31:0] sfu_req_data_r;
    reg [3:0] sfu_req_tag_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            store_valid_r <= 1'b0;
            sfu_req_valid_r <= 1'b0;
        end else begin
            store_valid_r <= p8_valid_r && p8_store_r;
            sfu_req_valid_r <= p8_valid_r && p8_sfu_r;
        end
    end
    always @(posedge clk_i) begin
        store_vslot_r <= p8_entry_r[6:0];
        store_out_r <= p8_slot_r;
        store_data_r <= store_w;
        sfu_req_op_r <= p8_sfu_op_r;
        sfu_req_data_r <= v1_w[31:0];
        sfu_req_tag_r <= p8_ctx_r;
    end
    assign store_valid_o = store_valid_r;
    assign store_vslot_o = store_vslot_r;
    assign store_out_o = store_out_r;
    assign store_data_o = store_data_r;
    assign sfu_req_valid_o = sfu_req_valid_r;
    assign sfu_req_op_o = sfu_req_op_r;
    assign sfu_req_data_o = sfu_req_data_r;
    assign sfu_req_tag_o = sfu_req_tag_r;

    // ------------------------------------------------------------------
    // Write-back information delayed alongside the lanes: valid bits {rf, temp} in a reset
    // shift register, fields {short, dp_last, ctx[3:0], dst[4:0], mask[3:0]} without reset.
    // ------------------------------------------------------------------
    localparam WBI = 15;
    localparam WB_DELAY = 9;
    reg [2*WB_DELAY-1:0] wbv_r;
    reg [WBI*WB_DELAY-1:0] wbi_r;
    wire [WBI-1:0] wbi_in_w = {p8_short_r, p8_dp_last_r, p8_ctx_r, p8_dst_r, p8_mask_r};
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) wbv_r <= {2*WB_DELAY{1'b0}};
        else wbv_r <= {wbv_r[2*(WB_DELAY-1)-1:0], p8_valid_r && p8_wb_rf_r,
            p8_valid_r && p8_wb_temp_r};
    end
    always @(posedge clk_i) begin
        wbi_r <= {wbi_r[WBI*(WB_DELAY-1)-1:0], wbi_in_w};
    end
    wire [WBI-1:0] wbi_w = wbi_r[WBI*WB_DELAY-1 -: WBI];
    wire wb_rf_w2 = wbv_r[2*WB_DELAY-1];
    wire wb_temp_w2 = wbv_r[2*WB_DELAY-2];
    wire wb_short_w = wbi_w[14];
    wire wb_dp_last_w = wbi_w[13];
    wire [3:0] wb_ctx_w = wbi_w[12:9];
    wire [4:0] wb_dst_w = wbi_w[8:4];
    wire [3:0] wb_mask_w = wbi_w[3:0];

    // P17: write-back select. DP's last pass writes the sum to x and zero to y, z, w.
    reg [127:0] wb_data_w;
    always @(*) begin
        for (k = 0; k < 4; k = k + 1) begin
            if (wb_short_w) wb_data_w[k*32 +: 32] = short_q_w[k*32 +: 32];
            else if (wb_dp_last_w && k != 0) wb_data_w[k*32 +: 32] = 32'd0;
            else wb_data_w[k*32 +: 32] = fma_q_w[k*32 +: 32];
        end
    end
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            rf_wr_en_r <= 4'd0;
            temp_wr_en_r <= 1'b0;
        end else begin
            rf_wr_en_r <= const_wr_valid_i ? 4'hf : wb_rf_w2 ? wb_mask_w : 4'd0;
            temp_wr_en_r <= wb_temp_w2;
        end
    end
    always @(posedge clk_i) begin
        rf_wr_addr_r <= const_wr_valid_i ? {2'b11, const_wr_addr_i} : {wb_ctx_w, wb_dst_w};
        rf_wr_data_r <= const_wr_valid_i ? const_wr_data_i : wb_data_w;
        temp_wr_addr_r <= wb_ctx_w;
        temp_wr_data_r <= fma_q_w;
    end

    // ------------------------------------------------------------------
    // Idle: no active context and nothing in the issue pipeline or lanes.
    // ------------------------------------------------------------------
    reg [WB_DELAY-1:0] busy_sr_r;
    reg idle_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            busy_sr_r <= {WB_DELAY{1'b0}};
            idle_r <= 1'b0;
        end else begin
            busy_sr_r <= {busy_sr_r[WB_DELAY-2:0], p8_valid_r};
            idle_r <= !(|active_r) && !(|sel_hot_r) && !p2_valid_r && !p3_valid_r &&
                !p4_valid_r && !p5_valid_r && !p6_valid_r && !p7_valid_r && !p8_valid_r &&
                !(|busy_sr_r) && !(|rf_wr_en_r) && !temp_wr_en_r && !scan_hold_r;
        end
    end
    assign idle_o = idle_r;

    wire unused_w = ^{p8_entry_r[12:7],
        prog_rd_data_w[71:68], prog_rd_data_w[35:32], attr_q_w[143:136],
        attr_q_w[71:64], p4_instr_r[63], rf_q_w[35:32], rf_q_w[71:68], rf_q_w[107:104],
        rf_q_w[143:140], rf_q_w[179:176], rf_q_w[215:212], rf_q_w[251:248],
        rf_q_w[287:284], rf_q_w[323:320], rf_q_w[359:356], rf_q_w[395:392],
        rf_q_w[431:428], fma_valid_w};
endmodule
