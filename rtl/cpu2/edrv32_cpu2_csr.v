// File: edrv32_cpu2_csr.v
// Spec: cpu-v2-spec 4.1, 4.2, 5.6, 6; fpu-spec 4; design 2026-11-30-cpu2-rewrite-microarch.
// Description: Machine CSRs, counters and HPM. CSR instructions read and write at the
// W commit point; traps, MRET and interrupt selection use the same registered state.
// Clock domain: clk_sys.
module edrv32_cpu2_csr #(
    parameter [31:0] FPU_FORMAT = "NONE"
) (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // W-stage CSR instruction; csr_commit_i writes when no trap is taken.
    input wire [31:0] csr_instr_i,
    input wire [31:0] csr_src_i,
    input wire csr_commit_i,
    output reg [31:0] csr_rdata_o,

    // Trap entry and return.
    input wire trap_valid_i,
    input wire [31:0] trap_cause_i,
    input wire [31:0] trap_pc_i,
    input wire [31:0] trap_tval_i,
    input wire [3:0] irq_code_i,
    output wire [31:0] trap_target_o,
    input wire mret_i,
    output wire [31:0] mepc_o,

    // Interrupt inputs and selection.
    input wire irq_meip_i,
    input wire irq_msip_i,
    input wire irq_mtip_i,
    input wire [63:0] mtime_i,
    output wire irq_pending_o,
    output wire [31:0] irq_cause_o,
    output wire irq_wake_o,

    // FP state: flags_i accumulates and dirty_i marks FS. The pipeline never lets a CSR
    // write to this state overlap them.
    input wire [4:0] fp_flags_i,
    input wire fp_dirty_i,
    output wire [2:0] frm_o,
    output wire fs_off_o,

    // Counter events: retired count and HPM events 1..16 (bit n-1 is event n).
    input wire [1:0] retire_count_i,
    input wire [1:0] branch_count_i,
    input wire [15:0] hpm_event_i,

    // Retirement trace of the CSR write performed at this edge.
    output wire trace_csr_valid_o,
    output wire [11:0] trace_csr_addr_o,
    output wire [31:0] trace_csr_data_o
);
    // spec 4.1: four selectable HPM counters (mhpmcounter3-6).
    localparam H = 4;
    localparam HAS_FPU = FPU_FORMAT != "NONE";
    localparam [31:0] MISA = 32'h40001100 |
        (FPU_FORMAT == "NONE" ? 32'b0 : 32'h20) |
        (FPU_FORMAT == "FD" ? 32'h8 : 32'b0);
    localparam [31:0] INHIBIT_MASK = 32'h7d;
    reg mie_enable_r;
    reg mpie_r;
    reg [1:0] fs_r;
    reg [4:0] fflags_r;
    reg [2:0] frm_r;
    reg [31:0] mie_r;
    reg [31:0] mtvec_r;
    reg [31:0] mscratch_r;
    reg [31:0] mepc_r;
    reg [31:0] mcause_r;
    reg [31:0] mtval_r;
    reg [31:0] inhibit_r;
    reg [63:0] cycle_r;
    reg [63:0] instret_r;
    reg [4:0] event_select_r [0:H-1];
    reg [63:0] hpm_count_r [0:H-1];
    reg [15:0] event_r;
    reg [1:0] branch_count_r;
    reg [31:0] write_data_w;
    reg [31:0] trace_value_w;
    wire [31:0] mip_w;
    wire [31:0] mstatus_w;
    wire [31:0] irq_target_w;
    wire [11:0] addr_w;
    wire write_intent_w;
    wire write_w;
    wire [31:0] operand_w;
    wire [1:0] csr_op_w;
    wire hpm_addr_w;
    wire [1:0] hpm_idx_w;
    integer i;

    assign mip_w = {20'b0, irq_meip_i, 3'b0, irq_mtip_i, 3'b0, irq_msip_i, 3'b0};
    assign mstatus_w = {&fs_r, 16'b0, fs_r, 2'b11, 3'b0, mpie_r, 3'b0, mie_enable_r, 3'b0};
    assign frm_o = frm_r;
    assign fs_off_o = fs_r == 2'd0;
    assign mepc_o = mepc_r;
    assign irq_wake_o = |(mie_r & mip_w);
    assign irq_pending_o = mie_enable_r && irq_wake_o;
    // spec 6.2: MEIP > MSIP > MTIP.
    assign irq_cause_o = mie_r[11] && irq_meip_i ? 32'h8000000b :
        mie_r[3] && irq_msip_i ? 32'h80000003 : 32'h80000007;
    // Only interrupts are vectored. irq_code_i is registered, so the adder does not wait
    // for the trap decision (PDS card 129).
    assign irq_target_w = {mtvec_r[31:2], 2'b0} +
        {26'b0, irq_code_i & {4{mtvec_r[0]}}, 2'b0};
    assign trap_target_o = trap_cause_i[31] ? irq_target_w : {mtvec_r[31:2], 2'b0};

    assign addr_w = csr_instr_i[31:20];
    // CSRRW/CSRRWI always write; set/clear write only with a nonzero rs1/uimm field.
    assign write_intent_w = csr_instr_i[13:12] == 2'b01 || csr_instr_i[19:15] != 5'b0;
    assign hpm_addr_w = addr_w[4:0] >= 5'd3 && addr_w[4:0] <= 5'd6;
    assign hpm_idx_w = addr_w[1:0] - 2'd3;
    always @(*) begin
        csr_rdata_o = 32'b0;
        case (addr_w)
            12'h001: csr_rdata_o = {27'b0, fflags_r};
            12'h002: csr_rdata_o = {29'b0, frm_r};
            12'h003: csr_rdata_o = {24'b0, frm_r, fflags_r};
            12'h300: csr_rdata_o = mstatus_w;
            12'h301: csr_rdata_o = MISA;
            12'h304: csr_rdata_o = mie_r;
            12'h305: csr_rdata_o = mtvec_r;
            12'h320: csr_rdata_o = inhibit_r;
            12'h340: csr_rdata_o = mscratch_r;
            12'h341: csr_rdata_o = mepc_r;
            12'h342: csr_rdata_o = mcause_r;
            12'h343: csr_rdata_o = mtval_r;
            12'h344: csr_rdata_o = mip_w;
            12'hb00, 12'hc00: csr_rdata_o = cycle_r[31:0];
            12'hb80, 12'hc80: csr_rdata_o = cycle_r[63:32];
            12'hb02, 12'hc02: csr_rdata_o = instret_r[31:0];
            12'hb82, 12'hc82: csr_rdata_o = instret_r[63:32];
            12'hc01: csr_rdata_o = mtime_i[31:0];
            12'hc81: csr_rdata_o = mtime_i[63:32];
            12'hf11, 12'hf12, 12'hf13, 12'hf14: csr_rdata_o = 32'b0;
            default: begin
                if (hpm_addr_w && addr_w[11:5] == 7'b0011001)
                    csr_rdata_o = {27'b0, event_select_r[hpm_idx_w]};
                if (hpm_addr_w && (addr_w[11:5] == 7'b1011000 || addr_w[11:5] == 7'b1100000))
                    csr_rdata_o = hpm_count_r[hpm_idx_w][31:0];
                if (hpm_addr_w && (addr_w[11:5] == 7'b1011100 || addr_w[11:5] == 7'b1100100))
                    csr_rdata_o = hpm_count_r[hpm_idx_w][63:32];
            end
        endcase
    end

    assign csr_op_w = csr_instr_i[13:12];
    assign operand_w = csr_instr_i[14] ? {27'b0, csr_instr_i[19:15]} : csr_src_i;
    always @(*) begin
        case (csr_instr_i[13:12])
            2'b10: write_data_w = csr_rdata_o | operand_w;
            2'b11: write_data_w = csr_rdata_o & ~operand_w;
            default: write_data_w = operand_w;
        endcase
    end
    assign write_w = csr_commit_i && write_intent_w;

    // Each register applies CSRRS/CSRRC to its own value, so the read multiplexer is not
    // on the write path (PDS card 123 round 2 critical path).
    function [31:0] next_value;
        input [31:0] old_i;
        input [1:0] op_i;
        input [31:0] operand_i;
        begin
            case (op_i)
                2'b10: next_value = old_i | operand_i;
                2'b11: next_value = old_i & ~operand_i;
                default: next_value = operand_i;
            endcase
        end
    endfunction
    wire [31:0] mstatus_next_w;
    wire [31:0] mtvec_next_w;
    wire [31:0] mepc_next_w;
    assign mstatus_next_w = next_value(mstatus_w, csr_op_w, operand_w);
    assign mtvec_next_w = next_value(mtvec_r, csr_op_w, operand_w);
    assign mepc_next_w = next_value(mepc_r, csr_op_w, operand_w);

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            mie_enable_r <= 1'b0;
            mpie_r <= 1'b0;
            mie_r <= 32'b0;
            mtvec_r <= 32'b0;
            mscratch_r <= 32'b0;
            mepc_r <= 32'b0;
            mcause_r <= 32'b0;
            mtval_r <= 32'b0;
            inhibit_r <= 32'b0;
        end else begin
            if (write_w) begin
                case (addr_w)
                    12'h300: begin
                        mie_enable_r <= mstatus_next_w[3];
                        mpie_r <= mstatus_next_w[7];
                    end
                    12'h304: mie_r <= next_value(mie_r, csr_op_w, operand_w) & 32'h888;
                    12'h305: mtvec_r <= {mtvec_next_w[31:2], 1'b0, mtvec_next_w[1:0] == 2'b01};
                    12'h320: inhibit_r <= next_value(inhibit_r, csr_op_w, operand_w) &
                        INHIBIT_MASK;
                    12'h340: mscratch_r <= next_value(mscratch_r, csr_op_w, operand_w);
                    12'h341: mepc_r <= {mepc_next_w[31:2], 2'b0};
                    12'h342: mcause_r <= next_value(mcause_r, csr_op_w, operand_w);
                    12'h343: mtval_r <= next_value(mtval_r, csr_op_w, operand_w);
                    default: begin end
                endcase
            end
            if (trap_valid_i) begin
                mepc_r <= {trap_pc_i[31:2], 2'b0};
                mcause_r <= trap_cause_i;
                mtval_r <= trap_tval_i;
                mpie_r <= mie_enable_r;
                mie_enable_r <= 1'b0;
            end else if (mret_i) begin
                mie_enable_r <= mpie_r;
                mpie_r <= 1'b1;
            end
        end
    end

    // FP state (fpu-spec 4). It stays at reset without an FPU.
    wire [31:0] fflags_next_w;
    wire [31:0] frm_next_w;
    assign fflags_next_w = next_value({27'b0, fflags_r}, csr_op_w, operand_w);
    assign frm_next_w = next_value({29'b0, frm_r}, csr_op_w,
        {29'b0, addr_w[0] ? operand_w[7:5] : operand_w[2:0]});
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            fs_r <= 2'd0;
            fflags_r <= 5'd0;
            frm_r <= 3'd0;
        end else if (HAS_FPU) begin
            if (write_w && addr_w == 12'h300)
                fs_r <= mstatus_next_w[14:13];
            else if (fp_dirty_i || (write_w && addr_w[11:2] == 10'd0))
                fs_r <= 2'd3;
            if (write_w && (addr_w == 12'h001 || addr_w == 12'h003))
                fflags_r <= fflags_next_w[4:0];
            else
                fflags_r <= fflags_r | fp_flags_i;
            if (write_w && (addr_w == 12'h002 || addr_w == 12'h003))
                frm_r <= frm_next_w[2:0];
        end
    end

    // Counters: a software write has priority over the automatic increment (spec 4.1).
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            cycle_r <= 64'b0;
        else if (write_w && addr_w == 12'hb00)
            cycle_r <= {cycle_r[63:32], next_value(cycle_r[31:0], csr_op_w, operand_w)};
        else if (write_w && addr_w == 12'hb80)
            cycle_r <= {next_value(cycle_r[63:32], csr_op_w, operand_w), cycle_r[31:0]};
        else if (!inhibit_r[0])
            cycle_r <= cycle_r + 64'd1;
    end
    // The retire count only enables the upper 63 bits; their increment never waits for
    // the commit decision (PDS card 130).
    wire instret_carry_w;
    wire [62:0] instret_next_w;
    assign instret_carry_w = retire_count_i[1] || (retire_count_i[0] && instret_r[0]);
    assign instret_next_w = instret_r[63:1] + 63'd1;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            instret_r <= 64'b0;
        else if (write_w && addr_w == 12'hb02)
            instret_r <= {instret_r[63:32], next_value(instret_r[31:0], csr_op_w, operand_w)};
        else if (write_w && addr_w == 12'hb82)
            instret_r <= {next_value(instret_r[63:32], csr_op_w, operand_w), instret_r[31:0]};
        else if (!inhibit_r[2]) begin
            instret_r[0] <= instret_r[0] ^ retire_count_i[0];
            if (instret_carry_w)
                instret_r[63:1] <= instret_next_w;
        end
    end

    // spec 4.1: HPM events are registered one cycle before counting.
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            event_r <= 16'b0;
            branch_count_r <= 2'b0;
        end else begin
            event_r <= hpm_event_i;
            branch_count_r <= branch_count_i;
        end
    end
    genvar h;
    generate
        for (h = 0; h < H; h = h + 1) begin : g_hpm
            reg [1:0] increment_w;
            wire [31:0] sel_next_w;
            wire [31:0] lo_next_w;
            wire [31:0] hi_next_w;
            assign sel_next_w = next_value({27'b0, event_select_r[h]}, csr_op_w, operand_w);
            assign lo_next_w = next_value(hpm_count_r[h][31:0], csr_op_w, operand_w);
            assign hi_next_w = next_value(hpm_count_r[h][63:32], csr_op_w, operand_w);
            /* verilator lint_off UNUSEDSIGNAL */
            wire unused_w = ^sel_next_w[31:5];
            /* verilator lint_on UNUSEDSIGNAL */
            always @(*) begin
                increment_w = 2'b0;
                if (event_select_r[h] == 5'd4)
                    increment_w = branch_count_r;
                else if (event_select_r[h] >= 5'd1 && event_select_r[h] <= 5'd16)
                    increment_w = {1'b0, event_r[event_select_r[h][3:0] - 4'd1]};
            end
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) begin
                    event_select_r[h] <= 5'b0;
                    hpm_count_r[h] <= 64'b0;
                end else begin
                    if (write_w && addr_w == 12'h323 + h)
                        event_select_r[h] <= sel_next_w[4:0];
                    if (write_w && addr_w == 12'hb03 + h)
                        hpm_count_r[h] <= {hpm_count_r[h][63:32], lo_next_w};
                    else if (write_w && addr_w == 12'hb83 + h)
                        hpm_count_r[h] <= {hi_next_w, hpm_count_r[h][31:0]};
                    else if (!inhibit_r[h+3])
                        hpm_count_r[h] <= hpm_count_r[h] + {62'b0, increment_w};
                end
            end
        end
    endgenerate

    // Trace: the WARL value actually stored by this write.
    always @(*) begin
        trace_value_w = write_data_w;
        case (addr_w)
            12'h001: trace_value_w = {27'b0, write_data_w[4:0]};
            12'h002: trace_value_w = {29'b0, write_data_w[2:0]};
            12'h003: trace_value_w = {24'b0, write_data_w[7:0]};
            12'h300: trace_value_w = 32'h1800 | (write_data_w & 32'h88) |
                (HAS_FPU ? {&write_data_w[14:13], 16'b0, write_data_w[14:13], 13'b0} : 32'b0);
            12'h301: trace_value_w = MISA;
            12'h304: trace_value_w = write_data_w & 32'h888;
            12'h305: trace_value_w = {write_data_w[31:2], 1'b0, write_data_w[1:0] == 2'b01};
            12'h320: trace_value_w = write_data_w & INHIBIT_MASK;
            12'h341: trace_value_w = {write_data_w[31:2], 2'b0};
            default: begin
                for (i = 0; i < H; i = i + 1)
                    if (addr_w == 12'h323 + i[11:0])
                        trace_value_w = {27'b0, write_data_w[4:0]};
            end
        endcase
    end
    assign trace_csr_valid_o = write_w && addr_w != 12'h301;
    assign trace_csr_addr_o = addr_w;
    assign trace_csr_data_o = trace_value_w;

    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_w = ^{csr_instr_i[11:0], trap_pc_i[1:0], event_r[3], mstatus_next_w[31:15],
        mstatus_next_w[14:8], fflags_next_w[31:5], frm_next_w[31:3], mstatus_next_w[6:4],
        mstatus_next_w[2:0], mepc_next_w[1:0]};
    /* verilator lint_on UNUSEDSIGNAL */
endmodule
