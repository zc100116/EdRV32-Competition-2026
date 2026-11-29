// File: edrv32_gpu2_tile_inverse18.v
// Spec: gpu-v2-spec 2.6.9 and inherited P18 midpoint/one-Newton arithmetic.
// Description: Full 1024-entry seed, two rounded products, then exact N18.
//              Fourteen edges, II1, two existing native APM wrappers and one seed ROM.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_inverse18 (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Canonical P18: exponent[28:19], sign[18], magnitude[17:0].
    input wire valid_i,
    input wire [28:0] normal_i,

    // Canonical P18 reciprocal; inverse(0) is zero as defined by the model.
    output wire valid_o,
    output wire [28:0] inverse_o
);
    reg [13:0] valid_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) valid_r <= 14'b0;
        else valid_r <= {valid_r[12:0], valid_i};
    end
    wire [17:0] seed_w;
    edrv32_rom_gpu_recip_p18 u_seed (
        .clk_i(clk_i),
        .en_i(1'b1),
        .addr_i(normal_i[16:7]),
        .rd_data_o(seed_w)
    );
    reg [17:0] s1_mantissa_r;
    // Sign, zero, and exponent cross exactly the eleven edges preceding N18.
    reg [11:0] metadata_r [0:10];
    reg [17:0] seed_delay_r [0:3];
    integer stage;
    always @(posedge clk_i) begin
        s1_mantissa_r <= normal_i[17:0];
        metadata_r[0] <= {normal_i[17:0] == 18'b0, normal_i[18], normal_i[28:19]};
        for (stage = 1; stage < 11; stage = stage+1)
            metadata_r[stage] <= metadata_r[stage-1];
        seed_delay_r[0] <= seed_w;
        for (stage = 1; stage < 4; stage = stage+1)
            seed_delay_r[stage] <= seed_delay_r[stage-1];
    end
    wire [35:0] first_product_w;
    edrv32_gpu2_tile_product18 u_first (
        .clk_i(clk_i),
        .a_i(s1_mantissa_r),
        .b_i(seed_w),
        .product_o(first_product_w)
    );
    wire [19:0] first_rounded_w;
    wire [19:0] term_w;
    assign first_rounded_w = {1'b0, first_product_w[35:17]} +
        {19'b0, first_product_w[16]};
    assign term_w = 20'd262144 - first_rounded_w;
    reg [17:0] s6_seed_r;
    reg [17:0] s6_term_r;
    always @(posedge clk_i) begin
        s6_seed_r <= seed_delay_r[3];
        s6_term_r <= term_w[17:0];
    end
    wire [35:0] second_product_w;
    edrv32_gpu2_tile_product18 u_second (
        .clk_i(clk_i),
        .a_i(s6_seed_r),
        .b_i(s6_term_r),
        .product_o(second_product_w)
    );
    reg [19:0] s11_result_r;
    always @(posedge clk_i) begin
        s11_result_r <= {1'b0, second_product_w[35:17]} +
            {19'b0, second_product_w[16]};
    end
    wire [11:0] metadata_w;
    wire [9:0] inverse_exponent_w;
    assign metadata_w = metadata_r[10];
    assign inverse_exponent_w = -10'd34 - metadata_w[9:0];
    edrv32_gpu_perspective_normal #(
        .WIDTH(20)
    ) u_normal (
        .clk_i(clk_i),
        .en_i(1'b1),
        .magnitude_i(metadata_w[11] ? 20'b0 : s11_result_r),
        .sign_i(metadata_w[10]),
        .exponent_i(inverse_exponent_w),
        .normal_o(inverse_o)
    );
    assign valid_o = valid_r[13];
    wire unused_w;
    assign unused_w = ^{term_w[19:18], first_product_w[15:0], second_product_w[15:0]};
endmodule
