// File: edrv32_gpu2_tile_vram.v
// Spec: gpu-v2-spec 2.3 (64 B main vertex record, 32 B extension at +64), unit interfaces 4.5.
// Description: Vertex records of up to four primitives in flight: three vertex positions,
//              each eight 32-bit word lanes (16x32 LUTRAM), row {slot, beat} with beats 0-1
//              the main record and beat 2 the extension. One 256-bit beat write per clock;
//              one read per clock returning all lanes of all three positions.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_vram (
    // Clock.
    input wire clk_i,

    // Beat write: vertex position, slot, beat.
    input wire wr_en_i,
    input wire [1:0] wr_pos_i,
    input wire [1:0] wr_slot_i,
    input wire [1:0] wr_beat_i,
    input wire [255:0] wr_data_i,

    // Read of row {slot, beat}; data one edge later, lanes of position p at [p*256 +: 256].
    input wire rd_en_i,
    input wire [1:0] rd_slot_i,
    input wire [1:0] rd_beat_i,
    output wire [767:0] rd_data_o
);
    // Brick i is lane i%8 of position i/8.
    genvar i;
    generate
        for (i = 0; i < 24; i = i + 1) begin : g_lane
            edrv32_ram_gpu2_tile_16x32 u_lane (
                .clk_i(clk_i),
                .wr_en_i(wr_en_i && {30'b0, wr_pos_i} == i / 8),
                .wr_addr_i({wr_slot_i, wr_beat_i}),
                .wr_data_i(wr_data_i[(i%8)*32 +: 32]),
                .rd_en_i(rd_en_i),
                .rd_addr_i({rd_slot_i, rd_beat_i}),
                .rd_data_o(rd_data_o[i*32 +: 32])
            );
        end
    endgenerate
endmodule
