// File: edrv32_gpu2_tile_rect_walk.v
// Spec: gpu-v2-spec 2.11 (affine rectangle sampling), 7 (two pixels per clock nearest).
// Description: Loads rectangle jobs A/B, walks one even-aligned pixel pair per request,
//              and emits one payload per pair. Two texture units use consecutive requests.
//              A pair register separates coordinate/coverage generation from sending.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_rect_walk (
    input wire clk_i,
    input wire rst_n_i,
    input wire flush_i,

    input wire job_valid_i,
    output wire job_ready_o,
    input wire [319:0] job_data_i,
    input wire [1:0] tex_en_i,
    input wire fog_en_i,
    input wire [10:0] width0_i,
    input wire [10:0] height0_i,

    output wire req_valid_o,
    input wire req_ready_i,
    output wire req_unit_o,
    output wire [32:0] req_s0_o,
    output wire [32:0] req_t0_o,
    output wire [32:0] req_s1_o,
    output wire [32:0] req_t1_o,
    output wire [12:0] req_lod_o,

    input wire pay_ready_i,
    output wire pay_we_o,
    output wire [319:0] pay_data_o,
    output wire busy_o
);
    localparam S_IDLE = 2'd0;
    localparam S_UNIT1 = 2'd1;
    localparam S_RUN = 2'd2;
    reg [1:0] state_r;
    reg second_r;
    reg pair_valid_r;
    wire load0_w;
    wire load1_w;
    assign job_ready_o = (state_r == S_UNIT1 || (state_r == S_IDLE && !pair_valid_r)) &&
        !flush_i;
    assign load0_w = job_valid_i && job_ready_o && state_r == S_IDLE;
    assign load1_w = job_valid_i && job_ready_o && state_r == S_UNIT1;
    assign busy_o = state_r != S_IDLE || pair_valid_r;

    reg [5:0] x0_r;
    reg [5:0] x1_r;
    reg [5:0] y1_r;
    reg [5:0] x_r;
    reg [5:0] y_r;
    reg [23:0] z_r;
    reg [31:0] primary_r;
    reg [12:0] fog_r;
    reg discard_r;
    wire row_last_w;
    wire last_w;
    assign row_last_w = x_r[5:1] == x1_r[5:1];
    assign last_w = row_last_w && y_r == y1_r;

    // Three 33-bit additions per axis/unit: neighbor, next pair, next row.
    wire [65:0] s0_w;
    wire [65:0] t0_w;
    wire [65:0] s1_w;
    wire [65:0] t1_w;
    wire [25:0] lod_w;
    wire step_w;
    genvar u;
    generate
        for (u = 0; u < 2; u = u + 1) begin : g_unit
            reg [32:0] s_r;
            reg [32:0] t_r;
            reg [32:0] row_s_r;
            reg [32:0] row_t_r;
            reg [31:0] dx_s_r;
            reg [31:0] dx_t_r;
            reg [31:0] dy_s_r;
            reg [31:0] dy_t_r;
            reg [12:0] lod_r;
            wire [32:0] next_row_s_w;
            wire [32:0] next_row_t_w;
            assign next_row_s_w = row_s_r + {dy_s_r[31], dy_s_r};
            assign next_row_t_w = row_t_r + {dy_t_r[31], dy_t_r};
            wire load_w;
            assign load_w = (u == 0) ? load0_w : load1_w;
            always @(posedge clk_i) begin
                if (load_w) begin
                    s_r <= job_data_i[129:97];
                    t_r <= job_data_i[162:130];
                    row_s_r <= job_data_i[129:97];
                    row_t_r <= job_data_i[162:130];
                    dx_s_r <= job_data_i[194:163];
                    dx_t_r <= job_data_i[226:195];
                    dy_s_r <= job_data_i[258:227];
                    dy_t_r <= job_data_i[290:259];
                    lod_r <= job_data_i[303:291];
                end else if (step_w) begin
                    s_r <= row_last_w ? next_row_s_w : s_r + {dx_s_r, 1'b0};
                    t_r <= row_last_w ? next_row_t_w : t_r + {dx_t_r, 1'b0};
                    if (row_last_w) begin
                        row_s_r <= next_row_s_w;
                        row_t_r <= next_row_t_w;
                    end
                end
            end
            assign s0_w[u*33 +: 33] = s_r;
            assign t0_w[u*33 +: 33] = t_r;
            assign s1_w[u*33 +: 33] = s_r + {dx_s_r[31], dx_s_r};
            assign t1_w[u*33 +: 33] = t_r + {dx_t_r[31], dx_t_r};
            assign lod_w[u*13 +: 13] = lod_r;
        end
    endgenerate

    wire outside0_w;
    wire outside1_w;
    assign outside0_w = s0_w[32] || t0_w[32] ||
        s0_w[32:0] >= {6'b0, width0_i, 16'b0} || t0_w[32:0] >= {6'b0, height0_i, 16'b0};
    assign outside1_w = s1_w[32] || t1_w[32] ||
        s1_w[32:0] >= {6'b0, width0_i, 16'b0} || t1_w[32:0] >= {6'b0, height0_i, 16'b0};
    wire [1:0] mask_w;
    assign mask_w = {{x_r[5:1], 1'b1} <= x1_r && (!discard_r || !outside1_w),
        x_r >= x0_r && (!discard_r || !outside0_w)};
    wire any_tex_w;
    wire both_tex_w;
    assign any_tex_w = |tex_en_i;
    assign both_tex_w = &tex_en_i;

    // The single pair slot can retire and refill on the same edge. Job constants stay
    // live until it drains; only coordinates, position and mask need another register.
    reg [65:0] pair_s0_r;
    reg [65:0] pair_t0_r;
    reg [65:0] pair_s1_r;
    reg [65:0] pair_t1_r;
    reg [4:0] pair_x_r;
    reg [5:0] pair_y_r;
    reg [1:0] pair_mask_r;
    wire sent_w;
    assign req_valid_o = pair_valid_r && any_tex_w &&
        (second_r || pay_ready_i) && !flush_i;
    wire take_w;
    assign take_w = req_valid_o && req_ready_i;
    assign sent_w = pair_valid_r && !flush_i &&
        ((!any_tex_w && pay_ready_i) || (take_w && (!both_tex_w || second_r)));
    assign step_w = state_r == S_RUN && !flush_i && (!pair_valid_r || sent_w);
    assign pay_we_o = pair_valid_r && !second_r && pay_ready_i &&
        (!any_tex_w || req_ready_i) && !flush_i;
    assign req_unit_o = second_r || !tex_en_i[0];
    assign req_s0_o = req_unit_o ? pair_s0_r[65:33] : pair_s0_r[32:0];
    assign req_t0_o = req_unit_o ? pair_t0_r[65:33] : pair_t0_r[32:0];
    assign req_s1_o = req_unit_o ? pair_s1_r[65:33] : pair_s1_r[32:0];
    assign req_t1_o = req_unit_o ? pair_t1_r[65:33] : pair_t1_r[32:0];
    assign req_lod_o = req_unit_o ? lod_w[25:13] : lod_w[12:0];

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            pair_valid_r <= 1'b0;
        end else if (flush_i) begin
            pair_valid_r <= 1'b0;
        end else if (step_w) begin
            pair_valid_r <= mask_w != 2'b0;
        end else if (sent_w) begin
            pair_valid_r <= 1'b0;
        end
    end
    always @(posedge clk_i) begin
        if (step_w) begin
            pair_s0_r <= s0_w;
            pair_t0_r <= t0_w;
            pair_s1_r <= s1_w;
            pair_t1_r <= t1_w;
            pair_x_r <= x_r[5:1];
            pair_y_r <= y_r;
            pair_mask_r <= mask_w;
        end
    end

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            state_r <= S_IDLE;
            second_r <= 1'b0;
        end else if (flush_i) begin
            state_r <= S_IDLE;
            second_r <= 1'b0;
        end else begin
            if (load0_w) state_r <= tex_en_i[1] ? S_UNIT1 : S_RUN;
            if (load1_w) state_r <= S_RUN;
            if (step_w && last_w) state_r <= S_IDLE;
            if (sent_w) second_r <= 1'b0;
            else if (take_w && both_tex_w) second_r <= 1'b1;
        end
    end
    always @(posedge clk_i) begin
        if (load0_w) begin
            x0_r <= job_data_i[8:3];
            x1_r <= job_data_i[20:15];
            y1_r <= job_data_i[26:21];
            x_r <= {job_data_i[8:4], 1'b0};
            y_r <= job_data_i[14:9];
            z_r <= job_data_i[50:27];
            primary_r <= job_data_i[82:51];
            fog_r <= fog_en_i ? job_data_i[95:83] : 13'd0;
            discard_r <= job_data_i[96];
        end else if (step_w) begin
            x_r <= row_last_w ? {x0_r[5:1], 1'b0} : x_r + 6'd2;
            if (row_last_w) y_r <= y_r + 6'd1;
        end
    end

    // Reuse the quad payload's first row. Bit 294 marks a pair, bit 295 carries y[0].
    wire [68:0] pixel_w;
    assign pixel_w = {fog_r, primary_r, z_r};
    assign pay_data_o = {24'b0, pair_y_r[0], 1'b1, 138'b0, pixel_w, pixel_w, tex_en_i,
        2'b0, pair_mask_r, pair_y_r[5:1], pair_x_r, 2'b0};
    wire [18:0] unused_job_w;
    assign unused_job_w = {job_data_i[319:304], job_data_i[2:0]};
endmodule
