// File: edrv32_gpu2_geom_references.v
// Spec: gpu-v2-spec 2.5; approved A three-batch FIFO-reference lifetimes.
// Description: One bit per cache slot per batch, cleared only at batch retirement.
// Clock domain: clk_gpu. Eight regional copies bound key/enable/select fanout.
module edrv32_gpu2_geom_references (
    input wire clk_i,
    input wire rst_n_i,
    input wire clear_i,
    input wire [2:0] release_i,
    input wire write_i,
    input wire [1:0] write_batch_i,
    input wire [5:0] slot0_i,
    input wire [5:0] slot1_i,
    input wire [5:0] slot2_i,
    input wire [1:0] size_i,
    input wire [2:0] saved_i,
    input wire [5:0] victim_i,
    output wire [2:0] victim_batches_o
);
    wire [23:0] group_matches_w;
    wire [2:0] clear_batches_w;
    wire [2:0] write_batches_w;
    assign clear_batches_w = {3{clear_i}} | release_i;
    assign write_batches_w = {write_i && write_batch_i == 2'd2,
        write_i && write_batch_i == 2'd1, write_i && write_batch_i == 2'd0};
    assign victim_batches_o = {
        |group_matches_w[23:16], |group_matches_w[15:8], |group_matches_w[7:0]};
    genvar group;
    genvar entry;
    genvar batch;
    generate
        for (group = 0; group < 8; group = group + 1) begin : g_group
            (* keep = "true", syn_preserve = 1 *) reg [5:0] slot0_r;
            (* keep = "true", syn_preserve = 1 *) reg [5:0] slot1_r;
            (* keep = "true", syn_preserve = 1 *) reg [5:0] slot2_r;
            (* keep = "true", syn_preserve = 1 *) reg [1:0] size_r;
            (* keep = "true", syn_preserve = 1 *) reg [2:0] saved_r;
            (* keep = "true", syn_preserve = 1 *) reg [5:0] victim_r;
            (* keep = "true", syn_preserve = 1 *) reg [2:0] write_batch_r;
            (* keep = "true", syn_preserve = 1 *) reg [2:0] clear_r;
            wire [23:0] references_w;
            localparam [2:0] GROUP = group;
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) begin
                    write_batch_r <= 3'b0;
                    clear_r <= 3'b111;
                end else begin
                    write_batch_r <= write_batches_w;
                    clear_r <= clear_batches_w;
                end
            end
            always @(posedge clk_i) begin
                slot0_r <= slot0_i;
                slot1_r <= slot1_i;
                slot2_r <= slot2_i;
                size_r <= size_i;
                saved_r <= saved_i;
                victim_r <= victim_i;
            end
            for (entry = 0; entry < 8; entry = entry + 1) begin : g_entry
                localparam [5:0] SLOT = group*8 + entry;
                wire set_w;
                assign set_w = (!saved_r[0] && slot0_r == SLOT)
                    || (!saved_r[1] && size_r >= 2'd2 && slot1_r == SLOT)
                    || (!saved_r[2] && size_r == 2'd3 && slot2_r == SLOT);
                for (batch = 0; batch < 3; batch = batch + 1) begin : g_batch
                    reg live_r;
                    always @(posedge clk_i or negedge rst_n_i) begin
                        if (!rst_n_i) live_r <= 1'b0;
                        else if (clear_r[batch]) live_r <= 1'b0;
                        else if (write_batch_r[batch] && set_w) live_r <= 1'b1;
                    end
                    assign references_w[batch*8+entry] = live_r;
                end
            end
            for (batch = 0; batch < 3; batch = batch + 1) begin : g_query
                wire [7:0] local_w;
                assign local_w = references_w[batch*8 +: 8];
                assign group_matches_w[batch*8+group] = victim_r[5:3] == GROUP
                    && local_w[victim_r[2:0]];
            end
        end
    endgenerate
endmodule
