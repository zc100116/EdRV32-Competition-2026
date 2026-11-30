// File: edrv32_cpu2_div.v
// Spec: cpu-v2-spec 5.4; design 2026-11-30-cpu2-rewrite-microarch.
// Description: Radix-4 early-terminating integer divider. One operation at a time; the
// result waits in a local register until the backend grants the shared RF write port.
// Clock domain: clk_sys.
module edrv32_cpu2_div (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Operands are captured every cycle the DIV waits in E (the divider is idle then);
    // start on the E->M edge; kill before the instruction retires.
    input wire capture_i,
    input wire start_i,
    input wire [2:0] funct3_i,
    input wire [31:0] src1_i,
    input wire [31:0] src2_i,
    input wire [4:0] rd_i,
    input wire kill_i,

    // Result waiting for the RF write port.
    output wire busy_o,
    output wire done_o,
    output wire [4:0] rd_o,
    output wire [31:0] data_o,
    input wire write_i
);
    localparam S_IDLE = 3'd0;
    localparam S_PREPARE = 3'd1;
    localparam S_ALIGN = 3'd2;
    localparam S_ITERATE = 3'd3;
    localparam S_CORRECT = 3'd4;
    localparam S_DONE = 3'd5;
    reg [2:0] state_r;
    reg [4:0] rd_r;
    reg [31:0] src1_r;
    reg [31:0] src2_r;
    reg signed_r;
    reg remainder_select_r;
    reg quotient_negative_r;
    reg remainder_negative_r;
    reg special_r;
    reg [31:0] special_data_r;
    reg [31:0] magnitude_a_r;
    reg [31:0] magnitude_b_r;
    reg [5:0] rounds_r;
    reg [4:0] alignment_r;
    reg [4:1] difference_r;
    reg zero_work_r;
    reg [34:0] triple_b_r;
    reg [31:0] remainder_r;
    reg [31:0] quotient_r;
    reg [34:0] divisor_r;
    reg [34:0] divisor_three_r;
    reg [31:0] result_r;
    wire special_w;
    wire [4:0] top_a_w;
    wire [4:0] top_b_w;
    wire [4:0] difference_w;
    wire zero_work_w;
    wire [34:0] subtract_one_w;
    wire [34:0] subtract_two_w;
    wire [34:0] subtract_three_w;
    reg [31:0] next_remainder_w;
    reg [1:0] digit_w;
    wire [31:0] corrected_quotient_w;
    wire [31:0] corrected_remainder_w;

    assign busy_o = state_r != S_IDLE;
    assign done_o = state_r == S_DONE;
    assign rd_o = rd_r;
    assign data_o = result_r;

    // spec 5.4: division by zero and signed overflow are classified in E1, delivered in E2.
    assign special_w = src2_r == 32'b0 ||
        (signed_r && src1_r == 32'h80000000 && src2_r == 32'hffffffff);

    function [2:0] position8;
        input [7:0] value_i;
        begin
            casez (value_i)
                8'b1???????: position8 = 3'd7;
                8'b01??????: position8 = 3'd6;
                8'b001?????: position8 = 3'd5;
                8'b0001????: position8 = 3'd4;
                8'b00001???: position8 = 3'd3;
                8'b000001??: position8 = 3'd2;
                8'b0000001?: position8 = 3'd1;
                default: position8 = 3'd0;
            endcase
        end
    endfunction

    function [4:0] position32;
        input [31:0] value_i;
        reg [3:0] high_w;
        reg [3:0] low_w;
        begin
            high_w = |value_i[31:24] ? {1'b1, position8(value_i[31:24])} :
                {1'b0, position8(value_i[23:16])};
            low_w = |value_i[15:8] ? {1'b1, position8(value_i[15:8])} :
                {1'b0, position8(value_i[7:0])};
            position32 = |value_i[31:16] ? {1'b1, high_w} : {1'b0, low_w};
        end
    endfunction

    assign top_a_w = position32(magnitude_a_r);
    assign top_b_w = position32(magnitude_b_r);
    assign difference_w = top_a_w - top_b_w;
    assign zero_work_w = magnitude_a_r == 32'b0 || top_a_w < top_b_w;

    // Three parallel subtractions choose one radix-4 digit per cycle.
    assign subtract_one_w = {3'b0, remainder_r} - divisor_r;
    assign subtract_two_w = {3'b0, remainder_r} - (divisor_r << 1);
    assign subtract_three_w = {3'b0, remainder_r} - divisor_three_r;
    always @(*) begin
        next_remainder_w = remainder_r;
        digit_w = 2'd0;
        if (!subtract_three_w[34]) begin
            next_remainder_w = subtract_three_w[31:0];
            digit_w = 2'd3;
        end else if (!subtract_two_w[34]) begin
            next_remainder_w = subtract_two_w[31:0];
            digit_w = 2'd2;
        end else if (!subtract_one_w[34]) begin
            next_remainder_w = subtract_one_w[31:0];
            digit_w = 2'd1;
        end
    end
    assign corrected_quotient_w = quotient_negative_r ? -quotient_r : quotient_r;
    assign corrected_remainder_w = remainder_negative_r ? -remainder_r : remainder_r;

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            state_r <= S_IDLE;
        end else if (kill_i) begin
            state_r <= S_IDLE;
        end else begin
            case (state_r)
                S_IDLE: if (start_i) state_r <= S_PREPARE;
                S_PREPARE: state_r <= S_ALIGN;
                S_ALIGN: state_r <= special_r ? S_DONE :
                    (zero_work_r ? S_CORRECT : S_ITERATE);
                S_ITERATE: if (rounds_r == 6'd1) state_r <= S_CORRECT;
                S_CORRECT: state_r <= S_DONE;
                S_DONE: if (write_i) state_r <= S_IDLE;
                default: state_r <= S_IDLE;
            endcase
        end
    end

    always @(posedge clk_i) begin
        if (capture_i && state_r == S_IDLE) begin
            rd_r <= rd_i;
            src1_r <= src1_i;
            src2_r <= src2_i;
            signed_r <= !funct3_i[0];
            remainder_select_r <= funct3_i[1];
            magnitude_a_r <= !funct3_i[0] && src1_i[31] ? -src1_i : src1_i;
            magnitude_b_r <= !funct3_i[0] && src2_i[31] ? -src2_i : src2_i;
        end
        if (state_r == S_PREPARE) begin
            quotient_negative_r <= signed_r && (src1_r[31] ^ src2_r[31]);
            remainder_negative_r <= signed_r && src1_r[31];
            difference_r <= difference_w[4:1];
            zero_work_r <= zero_work_w;
            alignment_r <= {difference_w[4:1], 1'b0};
            triple_b_r <= {3'b0, magnitude_b_r} + {2'b0, magnitude_b_r, 1'b0};
            special_r <= special_w;
            special_data_r <= remainder_select_r ?
                (src2_r == 32'b0 ? src1_r : 32'b0) :
                (src2_r == 32'b0 ? 32'hffffffff : 32'h80000000);
        end
        if (state_r == S_ALIGN) begin
            remainder_r <= magnitude_a_r;
            quotient_r <= 32'b0;
            divisor_r <= {3'b0, magnitude_b_r} << alignment_r;
            divisor_three_r <= triple_b_r << alignment_r;
            rounds_r <= {2'b0, difference_r[4:1]} + 6'd1;
            if (special_r)
                result_r <= special_data_r;
        end
        if (state_r == S_ITERATE) begin
            rounds_r <= rounds_r - 6'd1;
            remainder_r <= next_remainder_w;
            quotient_r <= {quotient_r[29:0], digit_w};
            divisor_r <= divisor_r >> 2;
            divisor_three_r <= divisor_three_r >> 2;
        end
        if (state_r == S_CORRECT)
            result_r <= remainder_select_r ? corrected_remainder_w : corrected_quotient_w;
    end

    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_w = ^{funct3_i[2], difference_w[0], subtract_one_w[33:32],
        subtract_two_w[33:32], subtract_three_w[33:32]};
    /* verilator lint_on UNUSEDSIGNAL */
endmodule
