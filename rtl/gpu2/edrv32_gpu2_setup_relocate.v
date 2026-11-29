// File: edrv32_gpu2_setup_relocate.v
// Spec: gpu-v2-spec v0.30 2.6.6-7, hardware viewport bound 4096.
// Description: Exact signed62 relocation with unsigned7 relative tile offsets.
//              Four II1 stages combine S plus fourteen conditional shift terms.
// Clock domain: clk_gpu.
module edrv32_gpu2_setup_relocate (
    // Clock and validity.
    input wire clk_i,
    input wire rst_n_i,
    input wire valid_i,

    // Source48 coefficients; relative offsets count 64-pixel tiles.
    input wire [47:0] start_i,
    input wire [47:0] gx_i,
    input wire [47:0] gy_i,
    input wire [6:0] tile_x_i,
    input wire [6:0] tile_y_i,
    output wire valid_o,
    output wire [61:0] start_o
);
    reg [3:0] valid_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) valid_r <= 4'b0;
        else valid_r <= {valid_r[2:0], valid_i};
    end
    wire [61:0] terms_w [0:15];
    assign terms_w[0] = {{14{start_i[47]}}, start_i};
    assign terms_w[15] = 62'b0;
    genvar bit_idx;
    generate
        for (bit_idx = 0; bit_idx < 7; bit_idx = bit_idx+1) begin : g_term
            assign terms_w[1+bit_idx] = tile_x_i[bit_idx] ?
                {{(8-bit_idx){gx_i[47]}}, gx_i, {(6+bit_idx){1'b0}}} : 62'b0;
            assign terms_w[8+bit_idx] = tile_y_i[bit_idx] ?
                {{(8-bit_idx){gy_i[47]}}, gy_i, {(6+bit_idx){1'b0}}} : 62'b0;
        end
    endgenerate
    reg [61:0] s1_0_r;
    reg [61:0] s1_1_r;
    reg [61:0] s1_2_r;
    reg [61:0] s1_3_r;
    reg [61:0] s1_4_r;
    reg [61:0] s1_5_r;
    reg [61:0] s1_6_r;
    reg [61:0] s1_7_r;
    always @(posedge clk_i) begin
        s1_0_r <= terms_w[0] + terms_w[1];
        s1_1_r <= terms_w[2] + terms_w[3];
        s1_2_r <= terms_w[4] + terms_w[5];
        s1_3_r <= terms_w[6] + terms_w[7];
        s1_4_r <= terms_w[8] + terms_w[9];
        s1_5_r <= terms_w[10] + terms_w[11];
        s1_6_r <= terms_w[12] + terms_w[13];
        s1_7_r <= terms_w[14];
    end
    reg [61:0] s2_0_r;
    reg [61:0] s2_1_r;
    reg [61:0] s2_2_r;
    reg [61:0] s2_3_r;
    always @(posedge clk_i) begin
        s2_0_r <= s1_0_r + s1_1_r;
        s2_1_r <= s1_2_r + s1_3_r;
        s2_2_r <= s1_4_r + s1_5_r;
        s2_3_r <= s1_6_r + s1_7_r;
    end
    reg [61:0] s3_0_r;
    reg [61:0] s3_1_r;
    always @(posedge clk_i) begin
        s3_0_r <= s2_0_r + s2_1_r;
        s3_1_r <= s2_2_r + s2_3_r;
    end
    reg [61:0] s4_0_r;
    always @(posedge clk_i) begin
        s4_0_r <= s3_0_r + s3_1_r;
    end
    assign start_o = s4_0_r;
    assign valid_o = valid_r[3];
endmodule
