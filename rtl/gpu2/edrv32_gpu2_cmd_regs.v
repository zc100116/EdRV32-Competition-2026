// File: edrv32_gpu2_cmd_regs.v
// Spec: gpu-v2-spec 3-4; edrv32-soc-spec 7.1.
// Description: APB register file, sticky IRQs and one-cycle-delayed PERF counters.
//              Completion events win over simultaneous software IRQ clearing.
// Clock domain: clk_gpu.
module edrv32_gpu2_cmd_regs (
    // Clock and regional reset.
    input wire clk_i,
    input wire rst_n_i,

    // APB local engine register window.
    input wire [31:0] s_apb_paddr_i,
    input wire [31:0] s_apb_pwdata_i,
    input wire s_apb_psel_i,
    input wire s_apb_penable_i,
    input wire s_apb_pwrite_i,
    output reg [31:0] s_apb_prdata_o,
    output wire s_apb_pready_o,
    output wire s_apb_pslverr_o,

    // Command controller state and precise completion events.
    input wire busy_i,
    input wire idle_i,
    input wire list_ready_i,
    input wire [3:0] slot_status_i,
    input wire done_i,
    input wire frame_i,
    input wire [31:0] frame_id_i,
    input wire fence_i,
    input wire [31:0] fence_sequence_i,
    input wire fault_i,
    input wire [1:0] fault_code_i,
    input wire aborted_i,
    input wire [31:0] caps_i,

    // Per-counter event counts, each nibble belongs to one PERF counter.
    input wire [59:0] perf_events_i,

    // Software control pulses and current descriptor shadow values.
    output wire enable_o,
    output wire abort_o,
    output wire soft_reset_o,
    output wire doorbell_o,
    output wire [31:0] desc_base_o,
    output wire [31:0] desc_count_o,
    output wire irq_o
);
    reg [11:0] apb_address_r;
    reg [31:0] apb_data_r;
    reg apb_write_r;
    reg apb_abort_r;
    reg apb_soft_reset_r;
    reg enable_r;
    reg error_r;
    reg [31:0] irq_enable_r;
    reg [2:0] irq_status_r;
    reg [1:0] error_code_r;
    reg [31:0] desc_base_r;
    reg [31:0] desc_count_r;
    reg [31:0] done_count_r;
    reg [31:0] retired_frame_r;
    reg [31:0] fence_sequence_r;
    wire write_w;
    wire [2:0] irq_clear_w;
    wire [2:0] irq_set_w;
    wire [31:0] perf_w [0:15];
    genvar p;

    assign write_w = s_apb_psel_i && s_apb_penable_i && apb_write_r;
    assign s_apb_pready_o = 1'b1;
    assign s_apb_pslverr_o = 1'b0;
    assign enable_o = enable_r;
    assign abort_o = write_w && apb_abort_r;
    assign soft_reset_o = write_w && apb_soft_reset_r;
    assign doorbell_o = write_w && apb_address_r == 12'h028 && list_ready_i;
    assign desc_base_o = desc_base_r;
    assign desc_count_o = desc_count_r;
    assign irq_o = |(irq_status_r & irq_enable_r[2:0]);
    assign irq_clear_w = write_w && apb_address_r == 12'h010 ?
                            apb_data_r[2:0] : 3'b0;
    assign irq_set_w = {frame_i, fault_i, done_i};

    // The shared APB address/data bus drives only the setup-stage capture bank.
    always @(posedge clk_i) begin
        if (s_apb_psel_i && !s_apb_penable_i) begin
            apb_address_r <= s_apb_paddr_i[11:0];
            apb_data_r <= s_apb_pwdata_i;
            apb_write_r <= s_apb_pwrite_i;
            // Decode control strobes at the existing setup capture boundary.
            // SOFT_RST still acts on the same access edge, with no address cone
            // from apb_address_r through downstream fragment capture enables.
            apb_abort_r <= s_apb_paddr_i[11:0] == 12'h004 && s_apb_pwdata_i[2];
            apb_soft_reset_r <= s_apb_paddr_i[11:0] == 12'h004 && s_apb_pwdata_i[3];
        end
    end

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            enable_r <= 1'b0;
            error_r <= 1'b0;
            irq_enable_r <= 32'b0;
            irq_status_r <= 3'b0;
            error_code_r <= 2'b0;
            desc_base_r <= 32'b0;
            desc_count_r <= 32'b0;
            done_count_r <= 32'b0;
            retired_frame_r <= 32'b0;
            fence_sequence_r <= 32'b0;
        end else if (soft_reset_o) begin
            enable_r <= 1'b0;
            error_r <= 1'b0;
            irq_enable_r <= 32'b0;
            irq_status_r <= 3'b0;
            error_code_r <= 2'b0;
            desc_base_r <= 32'b0;
            desc_count_r <= 32'b0;
            done_count_r <= 32'b0;
            retired_frame_r <= 32'b0;
            fence_sequence_r <= 32'b0;
        end else begin
            irq_status_r <= (irq_status_r & ~irq_clear_w) | irq_set_w;
            if (aborted_i) error_r <= 1'b0;
            if (irq_clear_w[1]) error_code_r <= 2'b0;
            if (fault_i) begin
                error_r <= 1'b1;
                error_code_r <= fault_code_i;
            end
            if (done_i) done_count_r <= done_count_r + 32'd1;
            if (frame_i) retired_frame_r <= frame_id_i;
            if (fence_i) fence_sequence_r <= fence_sequence_i;
            if (write_w) begin
                case (apb_address_r)
                    12'h004: enable_r <= apb_data_r[0];
                    12'h00c: irq_enable_r <= apb_data_r;
                    12'h020: desc_base_r <= apb_data_r;
                    12'h024: desc_count_r <= apb_data_r;
                    default: begin end
                endcase
            end
        end
    end

    generate
        for (p = 0; p < 15; p = p + 1) begin : g_perf
            reg [3:0] event_r;
            reg [31:0] count_r;
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) begin
                    event_r <= 4'b0;
                    count_r <= 32'b0;
                end else if (soft_reset_o) begin
                    event_r <= 4'b0;
                    count_r <= 32'b0;
                end else begin
                    event_r <= perf_events_i[p*4 +: 4];
                    count_r <= count_r + {28'b0, event_r};
                end
            end
            assign perf_w[p] = count_r;
        end
    endgenerate

    assign perf_w[15] = 32'b0;
    always @(*) begin
        s_apb_prdata_o = 32'b0;
        case (apb_address_r)
            12'h000: s_apb_prdata_o = 32'h00060200;
            12'h004: s_apb_prdata_o = {31'b0, enable_r};
            12'h008: s_apb_prdata_o = {29'b0, error_r, idle_i, busy_i};
            12'h00c: s_apb_prdata_o = irq_enable_r;
            12'h010: s_apb_prdata_o = {29'b0, irq_status_r};
            12'h014: s_apb_prdata_o = {30'b0, error_code_r};
            12'h020: s_apb_prdata_o = desc_base_r;
            12'h024: s_apb_prdata_o = desc_count_r;
            12'h02c: s_apb_prdata_o = done_count_r;
            12'h040: s_apb_prdata_o = perf_w[0];
            12'h044: s_apb_prdata_o = perf_w[1];
            12'h048: s_apb_prdata_o = perf_w[2];
            12'h04c: s_apb_prdata_o = perf_w[3];
            12'h050: s_apb_prdata_o = perf_w[4];
            12'h054: s_apb_prdata_o = perf_w[5];
            12'h058: s_apb_prdata_o = perf_w[6];
            12'h05c: s_apb_prdata_o = perf_w[7];
            12'h060: s_apb_prdata_o = perf_w[8];
            12'h064: s_apb_prdata_o = perf_w[9];
            12'h068: s_apb_prdata_o = perf_w[10];
            12'h06c: s_apb_prdata_o = perf_w[11];
            12'h070: s_apb_prdata_o = perf_w[12];
            12'h074: s_apb_prdata_o = perf_w[13];
            12'h078: s_apb_prdata_o = perf_w[14];
            12'h07c: s_apb_prdata_o = perf_w[15];
            12'h100: s_apb_prdata_o = {28'b0, slot_status_i};
            12'h104: s_apb_prdata_o = retired_frame_r;
            12'h108: s_apb_prdata_o = fence_sequence_r;
            12'h10c: s_apb_prdata_o = caps_i;
            12'h110: s_apb_prdata_o = {31'b0, list_ready_i};
            default: s_apb_prdata_o = 32'b0;
        endcase
    end
    // Upper address bits belong to the APB crossbar; this slave uses its 4 KiB window.
    wire [19:0] unused_address_w;
    assign unused_address_w = s_apb_paddr_i[31:12];
endmodule
