// File: edrv32_gpu2_geom_clip.v
// Spec: gpu-v2-spec 2.5 (Sutherland-Hodgman per plane in plane order, line clipping,
//       intersection mul(add(mul(x, db), -mul(y, da)), rcp(db - da)) with canonical zero,
//       final W > 0 check); design 2026-12-08-gpu2-geom-rewrite section 4.
// Description: Clip sequencer. Vertices are ids: 0-2 the primitive's originals, 3-16 pool
//              entries 0-13 created by intersections (at most two per plane). Polygons are
//              id lists, so inside vertices are never copied. Rows are read through post
//              (one request at a time); arithmetic uses post's FMA lane (tagged results) and
//              the SFU RCP. Intersection words run in three passes over a scratch store:
//              products, differences, scaling.
// Clock domain: clk_gpu.
module edrv32_gpu2_geom_clip (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Start: line (2 originals) or triangle (3); done with the final id list.
    input wire start_valid_i,
    output wire start_ready_o,
    input wire start_line_i,
    input wire planes7_i,
    input wire [6:0] out_mask_i,
    output reg done_o,
    output wire [3:0] count_o,
    output wire [49:0] list_o,

    // Row reads by vertex id and output key; responses in request order.
    output wire rd_valid_o,
    input wire rd_ready_i,
    output wire [4:0] rd_vertex_o,
    output wire [2:0] rd_key_o,
    input wire rs_valid_i,
    input wire [127:0] rs_data_i,

    // Pool word writes.
    output wire wr_valid_o,
    output wire [3:0] wr_entry_o,
    output wire [2:0] wr_key_o,
    output wire [1:0] wr_comp_o,
    output wire [31:0] wr_data_o,

    // FMA lane (accepted when ln_gnt_i) and tagged results.
    output wire ln_valid_o,
    input wire ln_gnt_i,
    output reg [31:0] ln_a_o,
    output reg [31:0] ln_b_o,
    output reg [31:0] ln_c_o,
    output reg [7:0] ln_tag_o,
    input wire lr_valid_i,
    input wire [7:0] lr_tag_i,
    input wire [31:0] lr_data_i,

    // SFU RCP.
    output wire sf_valid_o,
    input wire sf_ready_i,
    output wire [31:0] sf_data_o,
    input wire sr_valid_i,
    input wire [31:0] sr_data_i
);
    localparam [31:0] ONE = 32'h3f800000;
    localparam [31:0] SIGN = 32'h80000000;
    // Lane tag phases.
    localparam [1:0] T_DIST = 2'd0;
    localparam [1:0] T_PROD = 2'd1;
    localparam [1:0] T_DIFF = 2'd2;
    localparam [1:0] T_SCALE = 2'd3;

    localparam [4:0] S_IDLE = 5'd0;
    localparam [4:0] S_PLANE = 5'd1;
    localparam [4:0] S_DREAD = 5'd2;
    localparam [4:0] S_DWAIT = 5'd3;
    localparam [4:0] S_DISSUE = 5'd4;
    localparam [4:0] S_DDRAIN = 5'd5;
    localparam [4:0] S_EDGE = 5'd6;
    localparam [4:0] S_I_DIFF = 5'd7;
    localparam [4:0] S_I_KEY = 5'd8;
    localparam [4:0] S_I_RDA = 5'd9;
    localparam [4:0] S_I_RDB = 5'd10;
    localparam [4:0] S_I_PROD = 5'd11;
    localparam [4:0] S_I_PWAIT = 5'd12;
    localparam [4:0] S_I_SREAD = 5'd13;
    localparam [4:0] S_I_SISSUE = 5'd14;
    localparam [4:0] S_I_SWAIT = 5'd15;
    localparam [4:0] S_I_RREAD = 5'd16;
    localparam [4:0] S_I_RISSUE = 5'd17;
    localparam [4:0] S_I_RWAIT = 5'd18;
    localparam [4:0] S_I_END = 5'd19;
    localparam [4:0] S_FREAD = 5'd20;
    localparam [4:0] S_FWAIT = 5'd21;
    localparam [4:0] S_DONE = 5'd22;
    localparam [4:0] S_I_SHOLD = 5'd23;
    localparam [4:0] S_I_RHOLD = 5'd24;
    localparam [4:0] S_I_LDA = 5'd25;
    localparam [4:0] S_I_LDB = 5'd26;
    localparam [4:0] S_I_LDC = 5'd27;

    integer k;

    reg [4:0] state_r;
    reg line_r;
    reg [2:0] plane_r;
    reg [49:0] list_r;
    reg [49:0] next_r;
    reg [3:0] n_r;
    reg [3:0] o_r;
    reg [3:0] pool_r;
    reg [3:0] i_r;
    reg [3:0] a_r;
    reg [3:0] b_r;
    reg [9:0] in_r;
    reg [4:0] pend_r;
    reg rd_wait_r;
    reg w_ok_r;
    wire [2:0] last_plane_w = planes7_i ? 3'd6 : 3'd5;

    // List helpers.
    reg [4:0] id_i_w;
    reg [4:0] id_a_w;
    reg [4:0] id_b_w;
    always @(*) begin
        id_i_w = 5'd0;
        id_a_w = 5'd0;
        id_b_w = 5'd0;
        for (k = 0; k < 10; k = k + 1) begin
            if (i_r == k[3:0]) id_i_w = list_r[k*5 +: 5];
            if (a_r == k[3:0]) id_a_w = list_r[k*5 +: 5];
            if (b_r == k[3:0]) id_b_w = list_r[k*5 +: 5];
        end
    end
    wire in_a_w = in_r[a_r];
    wire in_b_w = in_r[b_r];

    // Distances by list position (LUTRAM); inside bits (nonnegative: +0, -0 or sign
    // clear) kept in flops. The ends of a crossing edge are read back in S_I_LDA..LDC.
    wire lr_dist_w = lr_valid_i && (lr_tag_i[7:6] == T_DIST);
    wire d_wr_en_w = lr_dist_w || (state_r == S_DREAD && rs_valid_i && plane_r == 3'd6);
    wire [3:0] d_wr_addr_w = lr_dist_w ? lr_tag_i[3:0] : i_r;
    wire [31:0] d_wr_data_w = lr_dist_w ? lr_data_i : rs_data_i[31:0];
    wire d_wr_in_w = !d_wr_data_w[31] || (d_wr_data_w[30:0] == 31'd0);
    reg [3:0] d_rd_r;
    wire [31:0] d_q_w;
    edrv32_ram_gpu2_tile_16x32 u_dist (
        .clk_i(clk_i),
        .wr_en_i(d_wr_en_w),
        .wr_addr_i(d_wr_addr_w),
        .wr_data_i(d_wr_data_w),
        .rd_en_i(1'b1),
        .rd_addr_i(d_rd_r),
        .rd_data_o(d_q_w)
    );

    // ------------------------------------------------------------------
    // Intersection operands and word walk over present keys (pos always).
    // ------------------------------------------------------------------
    reg [4:0] ia_r;
    reg [4:0] ib_r;
    reg [31:0] da_r;
    reg [31:0] db_r;
    reg [31:0] rcp_r;
    reg rcp_ok_r;
    reg rcp_sent_r;
    reg [31:0] diff_r;
    reg diff_ok_r;
    reg diff_sent_r;
    reg [2:0] key_r;
    reg [1:0] comp_r;
    reg sel_r;
    reg [127:0] row_a_r;
    reg [127:0] row_b_r;
    wire [6:0] keys_w = out_mask_i | 7'd1;
    // Next present key after key_r (7 = none).
    reg [2:0] key_next_w;
    always @(*) begin
        key_next_w = 3'd7;
        for (k = 6; k >= 0; k = k - 1) begin
            if (keys_w[k] && k[2:0] > key_r) key_next_w = k[2:0];
        end
    end

    // Scratch: products m1 (x * db) and m2 (y * da) by word {key, comp}; m1 reused for the
    // difference.
    reg [4:0] s_rd_r;
    wire [31:0] m1_q_w;
    wire [31:0] m2_q_w;
    wire lr_prod_w = lr_valid_i && (lr_tag_i[7:6] == T_PROD);
    wire lr_diff_w = lr_valid_i && (lr_tag_i[7:6] == T_DIFF);
    edrv32_ram_gpu2_tile_32x32 u_m1 (
        .clk_i(clk_i),
        .wr_en_i((lr_prod_w && !lr_tag_i[5]) || (lr_diff_w && lr_tag_i[5:0] != 6'd63)),
        .wr_addr_i(lr_tag_i[4:0]),
        .wr_data_i(lr_data_i),
        .rd_en_i(1'b1),
        .rd_addr_i(s_rd_r),
        .rd_data_o(m1_q_w)
    );
    edrv32_ram_gpu2_tile_32x32 u_m2 (
        .clk_i(clk_i),
        .wr_en_i(lr_prod_w && lr_tag_i[5]),
        .wr_addr_i(lr_tag_i[4:0]),
        .wr_data_i(lr_data_i),
        .rd_en_i(1'b1),
        .rd_addr_i(s_rd_r),
        .rd_data_o(m2_q_w)
    );

    // ------------------------------------------------------------------
    // Requests.
    // ------------------------------------------------------------------
    reg [4:0] rd_vertex_w;
    reg [2:0] rd_key_w;
    reg rd_req_w;
    always @(*) begin
        rd_req_w = 1'b0;
        rd_vertex_w = id_i_w;
        rd_key_w = 3'd0;
        case (state_r)
            S_DREAD: begin
                rd_req_w = !rd_wait_r;
                rd_key_w = (plane_r == 3'd6) ? 3'd6 : 3'd0;
            end
            S_FREAD: rd_req_w = !rd_wait_r;
            S_I_RDA: begin
                rd_req_w = !rd_wait_r;
                rd_vertex_w = ia_r;
                rd_key_w = key_r;
            end
            S_I_RDB: begin
                rd_req_w = !rd_wait_r;
                rd_vertex_w = ib_r;
                rd_key_w = key_r;
            end
            default: rd_req_w = 1'b0;
        endcase
    end
    assign rd_valid_o = rd_req_w;
    assign rd_vertex_o = rd_vertex_w;
    assign rd_key_o = rd_key_w;
    wire rd_fire_w = rd_req_w && rd_ready_i;

    // Distance of the read vertex: W + (+-)position[plane / 2] (model geometry.distance).
    reg [31:0] pos_comp_w;
    always @(*) begin
        case (plane_r[2:1])
            2'd0: pos_comp_w = rs_data_i[31:0];
            2'd1: pos_comp_w = rs_data_i[63:32];
            default: pos_comp_w = rs_data_i[95:64];
        endcase
    end
    reg [31:0] dist_a_r;
    reg [31:0] dist_c_r;

    // Lane requests.
    reg ln_req_w;
    always @(*) begin
        ln_req_w = 1'b0;
        ln_a_o = 32'd0;
        ln_b_o = ONE;
        ln_c_o = 32'd0;
        ln_tag_o = 8'd0;
        case (state_r)
            S_DISSUE: begin
                ln_req_w = 1'b1;
                ln_a_o = dist_a_r;
                ln_c_o = dist_c_r;
                ln_tag_o = {T_DIST, 2'd0, i_r};
            end
            S_I_DIFF: begin
                // db - da.
                ln_req_w = !diff_sent_r;
                ln_a_o = db_r;
                ln_c_o = da_r ^ SIGN;
                ln_tag_o = {T_DIFF, 6'd63};
            end
            S_I_PROD: begin
                ln_req_w = 1'b1;
                ln_a_o = sel_r ? row_b_r[comp_r*32 +: 32] : row_a_r[comp_r*32 +: 32];
                ln_b_o = sel_r ? da_r : db_r;
                ln_c_o = {ln_a_o[31] ^ ln_b_o[31], 31'd0};
                ln_tag_o = {T_PROD, sel_r, key_r, comp_r};
            end
            S_I_SISSUE: begin
                ln_req_w = 1'b1;
                ln_a_o = m1_q_w;
                ln_c_o = m2_q_w ^ SIGN;
                ln_tag_o = {T_DIFF, 1'b0, s_rd_r};
            end
            S_I_RISSUE: begin
                ln_req_w = 1'b1;
                ln_a_o = m1_q_w;
                ln_b_o = rcp_r;
                ln_c_o = {m1_q_w[31] ^ rcp_r[31], 31'd0};
                ln_tag_o = {T_SCALE, 1'b0, s_rd_r};
            end
            default: ln_req_w = 1'b0;
        endcase
    end
    assign ln_valid_o = ln_req_w;
    wire ln_fire_w = ln_req_w && ln_gnt_i;

    // SFU RCP of the difference.
    assign sf_valid_o = diff_ok_r && !rcp_sent_r;
    assign sf_data_o = diff_r;

    // Pool writes from the scaling pass; canonical zero.
    wire lr_scale_w = lr_valid_i && (lr_tag_i[7:6] == T_SCALE);
    assign wr_valid_o = lr_scale_w;
    assign wr_entry_o = pool_r;
    assign wr_key_o = lr_tag_i[4:2];
    assign wr_comp_o = lr_tag_i[1:0];
    assign wr_data_o = (lr_data_i[30:0] == 31'd0) ? 32'd0 : lr_data_i;

    assign start_ready_o = state_r == S_IDLE;
    assign count_o = n_r;
    assign list_o = list_r;

    // Next word {key, comp} over present keys.
    wire [4:0] word_w = {key_r, comp_r};
    wire word_last_w = (comp_r == 2'd3) && (key_next_w == 3'd7);
    wire [4:0] word_next_w = (comp_r == 2'd3) ? {key_next_w, 2'd0} : word_w + 5'd1;

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            state_r <= S_IDLE;
            done_o <= 1'b0;
            pend_r <= 5'd0;
            rd_wait_r <= 1'b0;
        end else begin
            done_o <= 1'b0;
            if (rd_fire_w) rd_wait_r <= 1'b1;
            else if (rs_valid_i) rd_wait_r <= 1'b0;
            pend_r <= pend_r + {4'd0, ln_fire_w} - {4'd0, lr_valid_i};
            case (state_r)
                S_IDLE: if (start_valid_i) state_r <= S_PLANE;
                S_PLANE: begin
                    if (n_r == 4'd0) state_r <= S_DONE;
                    else if (plane_r > last_plane_w) state_r <= S_FREAD;
                    else state_r <= S_DREAD;
                end
                S_DREAD: begin
                    if (rs_valid_i) state_r <= (plane_r == 3'd6) ? S_DWAIT : S_DISSUE;
                end
                S_DISSUE: if (ln_fire_w) state_r <= S_DWAIT;
                S_DWAIT: state_r <= (i_r + 4'd1 == n_r) ? S_DDRAIN : S_DREAD;
                S_DDRAIN: if (pend_r == 5'd0) state_r <= S_EDGE;
                S_EDGE: begin
                    if (line_r) begin
                        if (!in_r[0] && !in_r[1]) state_r <= S_DONE;
                        else if (in_r[0] != in_r[1]) state_r <= S_I_LDA;
                        else state_r <= S_PLANE;
                    end else if (b_r == n_r) begin
                        state_r <= S_PLANE;
                    end else if (in_a_w != in_b_w) begin
                        state_r <= S_I_LDA;
                    end
                end
                S_I_LDA: state_r <= S_I_LDB;
                S_I_LDB: state_r <= S_I_LDC;
                S_I_LDC: state_r <= S_I_DIFF;
                S_I_DIFF: if (diff_ok_r) state_r <= S_I_KEY;
                S_I_KEY: state_r <= S_I_RDA;
                S_I_RDA: if (rs_valid_i) state_r <= S_I_RDB;
                S_I_RDB: if (rs_valid_i) state_r <= S_I_PROD;
                S_I_PROD: begin
                    if (ln_fire_w && sel_r && comp_r == 2'd3) begin
                        state_r <= (key_next_w == 3'd7) ? S_I_PWAIT : S_I_RDA;
                    end
                end
                S_I_PWAIT: if (pend_r == 5'd0) state_r <= S_I_SREAD;
                S_I_SREAD: state_r <= S_I_SHOLD;
                S_I_SHOLD: state_r <= S_I_SISSUE;
                S_I_SISSUE: begin
                    if (ln_fire_w) state_r <= word_last_w ? S_I_SWAIT : S_I_SREAD;
                end
                S_I_SWAIT: if (pend_r == 5'd0 && rcp_ok_r) state_r <= S_I_RREAD;
                S_I_RREAD: state_r <= S_I_RHOLD;
                S_I_RHOLD: state_r <= S_I_RISSUE;
                S_I_RISSUE: begin
                    if (ln_fire_w) state_r <= word_last_w ? S_I_RWAIT : S_I_RREAD;
                end
                S_I_RWAIT: if (pend_r == 5'd0) state_r <= S_I_END;
                S_I_END: state_r <= line_r ? S_PLANE : S_EDGE;
                S_FREAD: if (rs_valid_i) state_r <= S_FWAIT;
                S_FWAIT: state_r <= (i_r + 4'd1 == n_r) ? S_DONE : S_FREAD;
                default: begin
                    state_r <= S_IDLE;
                    done_o <= 1'b1;
                end
            endcase
        end
    end

    // Scratch reads: address register, then the LUTRAM output register (S/R HOLD states).
    always @(posedge clk_i) begin
        case (state_r)
            S_IDLE: begin
                if (start_valid_i) begin
                    line_r <= start_line_i;
                    plane_r <= 3'd0;
                    list_r <= {35'd0, start_line_i ? 5'd0 : 5'd2, 5'd1, 5'd0};
                    n_r <= start_line_i ? 4'd2 : 4'd3;
                    pool_r <= 4'd0;
                end
            end
            S_PLANE: begin
                i_r <= 4'd0;
                w_ok_r <= 1'b1;
            end
            S_DREAD: begin
                if (rs_valid_i) begin
                    dist_a_r <= rs_data_i[127:96];
                    dist_c_r <= pos_comp_w ^ {plane_r[0], 31'd0};
                end
            end
            S_DWAIT: i_r <= i_r + 4'd1;
            S_DDRAIN: begin
                a_r <= n_r - 4'd1;
                b_r <= 4'd0;
                o_r <= 4'd0;
                next_r <= 50'd0;
            end
            S_EDGE: begin
                // Read address of the first end (lines: positions 0 and 1).
                d_rd_r <= line_r ? 4'd0 : a_r;
                if (line_r) begin
                    ia_r <= list_r[4:0];
                    ib_r <= list_r[9:5];
                    plane_r <= (in_r[0] == in_r[1]) ? plane_r + 3'd1 : plane_r;
                    if (!in_r[0] && !in_r[1]) n_r <= 4'd0;
                end else if (b_r == n_r) begin
                    list_r <= next_r;
                    n_r <= o_r;
                    plane_r <= plane_r + 3'd1;
                end else if (in_a_w != in_b_w) begin
                    ia_r <= id_a_w;
                    ib_r <= id_b_w;
                end else begin
                    // No crossing: keep b when inside, advance.
                    if (in_b_w) begin
                        for (k = 0; k < 10; k = k + 1) begin
                            if (o_r == k[3:0]) next_r[k*5 +: 5] <= id_b_w;
                        end
                        o_r <= o_r + {3'd0, in_b_w};
                    end
                    a_r <= b_r;
                    b_r <= b_r + 4'd1;
                end
            end
            S_I_LDA: d_rd_r <= line_r ? 4'd1 : b_r;
            S_I_LDB: da_r <= d_q_w;
            S_I_LDC: db_r <= d_q_w;
            S_I_KEY: begin
                key_r <= 3'd0;
                comp_r <= 2'd0;
                sel_r <= 1'b0;
            end
            S_I_RDA: if (rs_valid_i) row_a_r <= rs_data_i;
            S_I_RDB: if (rs_valid_i) row_b_r <= rs_data_i;
            S_I_PROD: begin
                if (ln_fire_w) begin
                    sel_r <= !sel_r;
                    if (sel_r) begin
                        comp_r <= comp_r + 2'd1;
                        if (comp_r == 2'd3) key_r <= key_next_w;
                    end
                end
            end
            S_I_PWAIT: begin
                key_r <= 3'd0;
                comp_r <= 2'd0;
            end
            S_I_SREAD, S_I_RREAD: s_rd_r <= word_w;
            S_I_SISSUE, S_I_RISSUE: begin
                if (ln_fire_w) begin
                    comp_r <= word_next_w[1:0];
                    key_r <= word_next_w[4:2];
                end
            end
            S_I_SWAIT: begin
                key_r <= 3'd0;
                comp_r <= 2'd0;
            end
            S_I_END: begin
                // The new pool vertex (id 3 + entry) joins the output list.
                if (line_r) begin
                    if (in_r[0]) list_r[9:5] <= 5'd3 + {1'b0, pool_r};
                    else list_r[4:0] <= 5'd3 + {1'b0, pool_r};
                    plane_r <= plane_r + 3'd1;
                end else begin
                    for (k = 0; k < 10; k = k + 1) begin
                        if (o_r == k[3:0]) next_r[k*5 +: 5] <= 5'd3 + {1'b0, pool_r};
                        if (o_r + 4'd1 == k[3:0] && in_b_w) next_r[k*5 +: 5] <= id_b_w;
                    end
                    o_r <= o_r + 4'd1 + {3'd0, in_b_w};
                    a_r <= b_r;
                    b_r <= b_r + 4'd1;
                end
                pool_r <= pool_r + 4'd1;
            end
            S_FREAD: begin
                if (rs_valid_i) begin
                    w_ok_r <= w_ok_r && !rs_data_i[127] && (rs_data_i[126:96] != 31'd0);
                end
            end
            S_FWAIT: i_r <= i_r + 4'd1;
            S_DONE: if (!w_ok_r) n_r <= 4'd0;
            default: i_r <= i_r;
        endcase
        if (d_wr_en_w) begin
            for (k = 0; k < 10; k = k + 1) begin
                if (d_wr_addr_w == k[3:0]) in_r[k] <= d_wr_in_w;
            end
        end
        if (state_r == S_I_DIFF && lr_diff_w && lr_tag_i[5:0] == 6'd63) diff_r <= lr_data_i;
        if (sr_valid_i) rcp_r <= sr_data_i;
    end
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            diff_ok_r <= 1'b0;
            diff_sent_r <= 1'b0;
            rcp_sent_r <= 1'b0;
            rcp_ok_r <= 1'b0;
        end else begin
            if (state_r == S_I_DIFF && ln_fire_w) diff_sent_r <= 1'b1;
            if (state_r == S_EDGE) begin
                diff_ok_r <= 1'b0;
                diff_sent_r <= 1'b0;
                rcp_sent_r <= 1'b0;
                rcp_ok_r <= 1'b0;
            end
            if (lr_diff_w && lr_tag_i[5:0] == 6'd63) diff_ok_r <= 1'b1;
            if (sf_valid_o && sf_ready_i) rcp_sent_r <= 1'b1;
            if (sr_valid_i) rcp_ok_r <= 1'b1;
        end
    end

endmodule
