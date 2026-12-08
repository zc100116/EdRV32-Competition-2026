// File: edrv32_gpu2_geom_emit.v
// Spec: gpu-v2-spec 2.5 (area cull, pixel-centre bbox with target/scissor, bin items in
//       primitive order); design 2026-12-08-gpu2-geom-rewrite section 4.
// Description: One primitive at a time: triangles through the exact area and cull test,
//              then the bbox, then one bin append per covered tile (row-major), each waiting
//              for the bin's completion. Item word 0 = address/32 | kind << 27 | provoking
//              << 30 (triangles: provoking 2, others 0).
// Clock domain: clk_gpu.
module edrv32_gpu2_geom_emit (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Primitive: 1-3 vertices, Q4 screen coordinates and record addresses / 32.
    input wire req_valid_i,
    output wire req_ready_o,
    input wire [1:0] req_size_i,
    input wire [95:0] req_x_i,
    input wire [95:0] req_y_i,
    input wire [80:0] req_addr_i,

    // Draw and frame state.
    input wire cull_enable_i,
    input wire [1:0] cull_face_i,
    input wire front_cw_i,
    input wire point_smooth_i,
    input wire [11:0] width_i,
    input wire [11:0] height_i,
    input wire [4:0] columns_i,
    input wire scissor_enable_i,
    input wire [11:0] scissor_x_i,
    input wire [11:0] scissor_y_i,
    input wire [11:0] scissor_width_i,
    input wire [11:0] scissor_height_i,
    input wire [31:0] pixel_i,

    // Bin appends.
    output wire bin_valid_o,
    input wire bin_ready_i,
    output wire [7:0] bin_tile_o,
    output wire [95:0] bin_item_o,
    output wire [31:0] bin_pixel_o,
    input wire bin_done_i,

    // Event: triangle with nonzero area; no primitive in progress.
    output wire tri_event_o,
    output wire idle_o
);
    localparam [2:0] E_IDLE = 3'd0;
    localparam [2:0] E_AREA = 3'd1;
    localparam [2:0] E_AREA_WAIT = 3'd2;
    localparam [2:0] E_BBOX = 3'd3;
    localparam [2:0] E_BBOX_WAIT = 3'd4;
    localparam [2:0] E_APPEND = 3'd5;
    localparam [2:0] E_APPEND_WAIT = 3'd6;
    reg [2:0] state_r;
    reg [1:0] size_r;
    reg [95:0] x_r;
    reg [95:0] y_r;
    reg [95:0] item_r;
    reg [4:0] x0_r;
    reg [4:0] x1_r;
    reg [4:0] y1_r;
    reg [4:0] tx_r;
    reg [4:0] ty_r;
    reg [7:0] row_r;

    wire area_ready_w;
    wire area_valid_w;
    wire area_discard_w;
    wire [36:0] area_value_w;
    wire bbox_ready_w;
    wire bbox_valid_w;
    wire bbox_empty_w;
    wire [4:0] bbox_x0_w;
    wire [4:0] bbox_y0_w;
    wire [4:0] bbox_x1_w;
    wire [4:0] bbox_y1_w;
    assign tri_event_o = (state_r == E_AREA_WAIT) && area_valid_w && (area_value_w != 37'd0);

    edrv32_gpu2_geom_area u_area (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .req_valid_i(state_r == E_AREA),
        .req_ready_o(area_ready_w),
        .req_x0_i(x_r[31:0]),
        .req_y0_i(y_r[31:0]),
        .req_x1_i(x_r[63:32]),
        .req_y1_i(y_r[63:32]),
        .req_x2_i(x_r[95:64]),
        .req_y2_i(y_r[95:64]),
        .req_cull_enable_i(cull_enable_i),
        .req_cull_face_i(cull_face_i),
        .req_front_cw_i(front_cw_i),
        .resp_valid_o(area_valid_w),
        .resp_ready_i(state_r == E_AREA_WAIT),
        .resp_area_o(area_value_w),
        .resp_discard_o(area_discard_w)
    );
    edrv32_gpu2_geom_bbox u_bbox (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .req_valid_i(state_r == E_BBOX),
        .req_ready_o(bbox_ready_w),
        .req_size_i(size_r),
        .req_point_smooth_i(point_smooth_i),
        .req_x0_i(x_r[31:0]),
        .req_y0_i(y_r[31:0]),
        .req_x1_i(x_r[63:32]),
        .req_y1_i(y_r[63:32]),
        .req_x2_i(x_r[95:64]),
        .req_y2_i(y_r[95:64]),
        .target_width_i(width_i),
        .target_height_i(height_i),
        .scissor_enable_i(scissor_enable_i),
        .scissor_x_i(scissor_x_i),
        .scissor_y_i(scissor_y_i),
        .scissor_width_i(scissor_width_i),
        .scissor_height_i(scissor_height_i),
        .resp_valid_o(bbox_valid_w),
        .resp_ready_i(state_r == E_BBOX_WAIT),
        .resp_empty_o(bbox_empty_w),
        .resp_x0_o(bbox_x0_w),
        .resp_y0_o(bbox_y0_w),
        .resp_x1_o(bbox_x1_w),
        .resp_y1_o(bbox_y1_w)
    );

    assign req_ready_o = state_r == E_IDLE;
    assign idle_o = state_r == E_IDLE;
    assign bin_valid_o = state_r == E_APPEND;
    assign bin_tile_o = row_r + {3'd0, tx_r};
    assign bin_item_o = item_r;
    assign bin_pixel_o = pixel_i;
    wire last_x_w = tx_r == x1_r;
    wire last_y_w = ty_r == y1_r;

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            state_r <= E_IDLE;
        end else begin
            case (state_r)
                E_IDLE: if (req_valid_i) state_r <= (req_size_i == 2'd3) ? E_AREA : E_BBOX;
                E_AREA: if (area_ready_w) state_r <= E_AREA_WAIT;
                E_AREA_WAIT: if (area_valid_w) state_r <= area_discard_w ? E_IDLE : E_BBOX;
                E_BBOX: if (bbox_ready_w) state_r <= E_BBOX_WAIT;
                E_BBOX_WAIT: if (bbox_valid_w) state_r <= bbox_empty_w ? E_IDLE : E_APPEND;
                E_APPEND: if (bin_ready_i) state_r <= E_APPEND_WAIT;
                default: begin
                    if (bin_done_i) state_r <= (last_x_w && last_y_w) ? E_IDLE : E_APPEND;
                end
            endcase
        end
    end
    always @(posedge clk_i) begin
        if (req_valid_i && req_ready_o) begin
            size_r <= req_size_i;
            x_r <= req_x_i;
            y_r <= req_y_i;
            // Kind: 3 vertices 0, 2 vertices 1, 1 vertex 2 (binner.entry).
            item_r <= {5'd0, req_addr_i[80:54], 5'd0, req_addr_i[53:27],
                (req_size_i == 2'd3) ? 2'd2 : 2'd0, 3'd3 - {1'b0, req_size_i},
                req_addr_i[26:0]};
        end
        if (state_r == E_BBOX_WAIT) begin
            x0_r <= bbox_x0_w;
            x1_r <= bbox_x1_w;
            y1_r <= bbox_y1_w;
            tx_r <= bbox_x0_w;
            ty_r <= bbox_y0_w;
            row_r <= bbox_y0_w * columns_i;
        end else if ((state_r == E_APPEND_WAIT) && bin_done_i) begin
            if (last_x_w) begin
                tx_r <= x0_r;
                ty_r <= ty_r + 5'd1;
                row_r <= row_r + {3'd0, columns_i};
            end else begin
                tx_r <= tx_r + 5'd1;
            end
        end
    end
endmodule
