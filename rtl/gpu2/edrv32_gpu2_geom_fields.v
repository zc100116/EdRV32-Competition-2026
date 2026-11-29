// File: edrv32_gpu2_geom_fields.v
// Spec: gpu-v2-spec 2.3/2.4/2.5; G2-05 field-addressed vertex storage.
// Description: Eight fields by 64 vertices; per-column roots and 64 independent read leaves.
// Clock domain: clk_gpu. Two address distribution edges, then one read-data capture edge.
module edrv32_gpu2_geom_fields (
    input wire clk_i,
    input wire rst_n_i,
    input wire wr_en_i,
    input wire [8:0] wr_addr_i,
    input wire [127:0] wr_data_i,
    input wire [8:0] rd_addr_i,
    input wire rd_enable_i,
    output reg [127:0] rd_data_o
);
    (* keep = "true", syn_preserve = 1 *) reg [47:0] read_root_slot_r;
    (* keep = "true", syn_preserve = 1 *) reg [23:0] read_root_field_r;
    (* keep = "true", syn_preserve = 1 *) reg [383:0] read_leaf_slot_r;
    (* keep = "true", syn_preserve = 1 *) reg [47:0] read_leaf_field_r;
    wire [127:0] read_data_w;
    (* keep = "true", syn_preserve = 1 *) reg [7:0] read_enable_root_r;
    (* keep = "true", syn_preserve = 1 *) reg [7:0] read_enable_leaf_r;
    integer region;
    integer field;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            read_enable_root_r <= 8'b0;
            read_enable_leaf_r <= 8'b0;
        end else begin
            read_enable_root_r <= {8{rd_enable_i}};
            read_enable_leaf_r <= read_enable_root_r;
        end
    end
    // Each root drives eight leaf FF; each slot leaf drives sixteen native
    // 64x1 LUTRAM address pins. Field selection is copied per output byte.
    always @(posedge clk_i) begin
        for (region = 0; region < 8; region = region+1) begin
            read_root_slot_r[region*6 +: 6] <= rd_addr_i[8:3];
            read_root_field_r[region*3 +: 3] <= rd_addr_i[2:0];
            for (field = 0; field < 8; field = field+1)
                read_leaf_slot_r[(region*8+field)*6 +: 6] <= read_root_slot_r[region*6 +: 6];
            read_leaf_field_r[region*6 +: 6] <= {2{read_root_field_r[region*3 +: 3]}};
            if (read_enable_leaf_r[region])
                rd_data_o[region*16 +: 16] <= read_data_w[region*16 +: 16];
        end
    end
    genvar slice;
    genvar bank;
    generate
        for (slice = 0; slice < 8; slice = slice + 1) begin : g_slice
            wire [127:0] bank_data_w;
            reg [7:0] read_low_w;
            reg [7:0] read_high_w;
            for (bank = 0; bank < 8; bank = bank+1) begin : g_field
                localparam [2:0] FIELD = bank;
                edrv32_ram_gpu2_geom_word16_64 u_word (
                    .clk_i(clk_i),
                    .wr_en_i(wr_en_i && wr_addr_i[2:0] == FIELD),
                    .wr_addr_i(wr_addr_i[8:3]),
                    .wr_data_i(wr_data_i[slice*16 +: 16]),
                    .rd_addr_i(read_leaf_slot_r[(slice*8+bank)*6 +: 6]),
                    .rd_data_o(bank_data_w[bank*16 +: 16])
                );
            end
            always @(*) begin
                read_low_w = bank_data_w[7:0];
                case (read_leaf_field_r[slice*6 +: 3])
                    3'd0: read_low_w = bank_data_w[7:0];
                    3'd1: read_low_w = bank_data_w[23:16];
                    3'd2: read_low_w = bank_data_w[39:32];
                    3'd3: read_low_w = bank_data_w[55:48];
                    3'd4: read_low_w = bank_data_w[71:64];
                    3'd5: read_low_w = bank_data_w[87:80];
                    3'd6: read_low_w = bank_data_w[103:96];
                    3'd7: read_low_w = bank_data_w[119:112];
                    default: read_low_w = bank_data_w[7:0];
                endcase
            end
            always @(*) begin
                read_high_w = bank_data_w[15:8];
                case (read_leaf_field_r[slice*6+3 +: 3])
                    3'd0: read_high_w = bank_data_w[15:8];
                    3'd1: read_high_w = bank_data_w[31:24];
                    3'd2: read_high_w = bank_data_w[47:40];
                    3'd3: read_high_w = bank_data_w[63:56];
                    3'd4: read_high_w = bank_data_w[79:72];
                    3'd5: read_high_w = bank_data_w[95:88];
                    3'd6: read_high_w = bank_data_w[111:104];
                    3'd7: read_high_w = bank_data_w[127:120];
                    default: read_high_w = bank_data_w[15:8];
                endcase
            end
            assign read_data_w[slice*16 +: 16] = {read_high_w, read_low_w};
        end
    endgenerate
endmodule
