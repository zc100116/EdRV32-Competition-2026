// File: edrv32_gpu2_tile_setup_area.v
// Spec: gpu-v2-spec 2.6.2, exponent-preserving positive area normalization.
// Description: Exact Q31 area mantissa and independent copy of the shared RCP64 seed.
//              Three arithmetic boundaries; scratch captures the fourth edge directly.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_setup_area (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Positive nonzero exact integer area after orientation.
    input wire valid_i,
    input wire [36:0] area_i,

    // Initial Newton state: m, y0 in Q31; reciprocal physical exponent -31-k.
    output wire write_valid_o,
    output wire [31:0] write_mantissa_o,
    output wire [31:0] write_seed_o,
    output wire [9:0] write_exponent_o
);
    wire [39:0] padded_w;
    wire [4:0] group_valid_w;
    wire [14:0] group_position_w;
    assign padded_w = {3'b0, area_i};
    genvar group;
    generate
        for (group = 0; group < 5; group = group+1) begin : g_group
            wire [7:0] bits_w;
            reg [2:0] position_w;
            assign bits_w = padded_w[group*8 +: 8];
            assign group_valid_w[group] = |bits_w;
            assign group_position_w[group*3 +: 3] = position_w;
            always @(*) begin
                position_w = 3'd0;
                casez (bits_w)
                    8'b1???????: position_w = 3'd7;
                    8'b01??????: position_w = 3'd6;
                    8'b001?????: position_w = 3'd5;
                    8'b0001????: position_w = 3'd4;
                    8'b00001???: position_w = 3'd3;
                    8'b000001??: position_w = 3'd2;
                    8'b0000001?: position_w = 3'd1;
                    default: begin end
                endcase
            end
        end
    endgenerate
    reg [2:0] group_w;
    always @(*) begin
        group_w = 3'd0;
        casez (group_valid_w)
            5'b1????: group_w = 3'd4;
            5'b01???: group_w = 3'd3;
            5'b001??: group_w = 3'd2;
            5'b0001?: group_w = 3'd1;
            default: begin end
        endcase
    end
    reg [39:0] window_w;
    reg [2:0] fine_w;
    always @(*) begin
        window_w = {area_i[7:0], 32'b0};
        fine_w = group_position_w[2:0];
        case (group_w)
            3'd0: begin
                window_w = {area_i[7:0], 32'b0};
                fine_w = group_position_w[2:0];
            end
            3'd1: begin
                window_w = {area_i[15:0], 24'b0};
                fine_w = group_position_w[5:3];
            end
            3'd2: begin
                window_w = {area_i[23:0], 16'b0};
                fine_w = group_position_w[8:6];
            end
            3'd3: begin
                window_w = {area_i[31:0], 8'b0};
                fine_w = group_position_w[11:9];
            end
            3'd4: begin
                window_w = {3'b0, area_i};
                fine_w = group_position_w[14:12];
            end
            default: begin end
        endcase
    end
    reg [39:0] s1_window_r;
    reg [2:0] s1_fine_r;
    reg [5:0] s1_k_r;
    always @(posedge clk_i) begin
        s1_window_r <= window_w;
        s1_fine_r <= fine_w;
        s1_k_r <= {group_w, fine_w};
    end
    wire [39:0] shifted_w;
    assign shifted_w = s1_window_r >> s1_fine_r;
    reg [32:0] s2_guard_r;
    reg [5:0] s2_k_r;
    always @(posedge clk_i) begin
        s2_guard_r <= shifted_w[32:0];
        s2_k_r <= s1_k_r;
    end
    wire [32:0] rounded_w;
    assign rounded_w = {1'b0, s2_guard_r[32:1]} + {32'b0, s2_guard_r[0]};
    reg [31:0] mantissa_r;
    reg [9:0] exponent_r;
    always @(posedge clk_i) begin
        mantissa_r <= rounded_w[32] ? 32'h80000000 : rounded_w[31:0];
        exponent_r <= -10'd31 - {4'b0, s2_k_r} - {9'b0, rounded_w[32]};
    end
    edrv32_gpu2_tile_setup_seed u_seed (
        .index_i(mantissa_r[30:25]),
        .seed_o(write_seed_o)
    );
    reg [2:0] valid_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) valid_r <= 3'b0;
        else valid_r <= {valid_r[1:0], valid_i};
    end
    assign write_valid_o = valid_r[2];
    assign write_mantissa_o = mantissa_r;
    assign write_exponent_o = exponent_r;
    wire unused_w;
    assign unused_w = ^shifted_w[39:33];
endmodule
