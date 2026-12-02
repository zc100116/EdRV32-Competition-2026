// File: edrv32_cpu3_csr.v
// Spec: cpu-v3-spec 4.1, 5.3.6, 5.4.6, 5.6; cpu-v2-spec 4.1, 6.
// Description: Machine CSRs, interrupts and every redirect that is not a mispredict.
// Instructions that must run alone wait in rename slot A for an empty ROB; this block
// then traps, returns, sleeps, fences or lets rename take them. After a ROB walk it
// reports the fault, refetches an illegal instruction alone, or goes to a JAL target.
// Clock domain: clk_sys.
module edrv32_cpu3_csr (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Rename slot A (align outputs). ser_valid_i: it waits alone and the ROB is empty.
    // ser_illegal_i is its decode, one cycle later.
    input wire ser_valid_i,
    input wire ser_illegal_i,
    input wire [31:0] a_instr_i,
    input wire [31:1] a_pc_i,
    input wire a_long_i,
    input wire [4:0] a_ftq_i,
    input wire [1:0] a_pos_i,
    input wire a_err_i,
    input wire a_err_hi_i,
    input wire a_take_i,
    output wire ser_go_o,
    output wire ser_drop_o,
    output wire solo_set_o,
    output wire hold_o,

    // End of a ROB walk (edrv32_cpu3_rob) and the PC of its instruction.
    input wire rec_valid_i,
    input wire [1:0] rec_kind_i,
    input wire [3:0] rec_cause_i,
    input wire [31:0] rec_tval_i,
    input wire [4:0] rec_ftq_i,
    input wire [1:0] rec_pos_i,
    input wire rec_call_i,
    input wire [31:1] rec_pc_i,

    // Memory ordering: no store waits to be written; the D$ clean and I$ invalidate of
    // FENCE.I.
    input wire sq_empty_i,
    output wire dc_clean_req_o,
    input wire dc_clean_done_i,
    output wire ic_inv_req_o,
    input wire ic_inv_done_i,

    // CSR instruction in EX of ALU1; it writes at this edge.
    input wire csr_valid_i,
    input wire [31:0] csr_instr_i,
    input wire [31:0] csr_src_i,
    output reg [31:0] csr_rdata_o,

    // Instructions retired through the ROB.
    input wire [1:0] retire_count_i,

    // Interrupts and time.
    input wire irq_meip_i,
    input wire irq_msip_i,
    input wire irq_mtip_i,
    input wire [63:0] mtime_i,

    // Redirect of fetch, registered. ftq/pos: the instruction that caused it; the flags
    // follow edrv32_cpu3_fetch. wake_o ends the sleep of WFI.
    output reg redir_valid_o,
    output reg [31:1] redir_pc_o,
    output reg redir_sleep_o,
    output reg [4:0] redir_ftq_o,
    output reg [1:0] redir_pos_o,
    output reg redir_taken_o,
    output reg redir_call_o,
    output wire wake_o
);
    localparam K_FAULT = 2'd0;
    localparam K_ALONE = 2'd1;
    localparam [31:0] MISA = 32'h40001104;
    localparam [31:0] INHIBIT_MASK = 32'h5;
    localparam S_IDLE = 3'd0;
    localparam S_LOOK = 3'd1;
    localparam S_GO = 3'd2;
    localparam S_FENCE = 3'd3;
    localparam S_CLEAN = 3'd4;
    localparam S_INV = 3'd5;
    localparam S_TRAP = 3'd6;

    reg mie_enable_r;
    reg mpie_r;
    reg [31:0] mie_r;
    reg [31:0] mtvec_r;
    reg [31:0] mscratch_r;
    reg [31:0] mepc_r;
    reg [31:0] mcause_r;
    reg [31:0] mtval_r;
    reg [31:0] inhibit_r;
    reg [63:0] cycle_r;
    reg [63:0] instret_r;
    reg [2:0] state_r;

    // ------------------------------------------------------------------
    // Interrupts: MEIP > MSIP > MTIP.
    // ------------------------------------------------------------------
    wire [31:0] mip_w;
    wire irq_pending_w;
    wire [3:0] irq_code_w;
    assign mip_w = {20'b0, irq_meip_i, 3'b0, irq_mtip_i, 3'b0, irq_msip_i, 3'b0};
    assign wake_o = |(mie_r & mip_w);
    assign irq_pending_w = mie_enable_r && wake_o;
    assign irq_code_w = mie_r[11] && irq_meip_i ? 4'd11 : mie_r[3] && irq_msip_i ? 4'd3 :
        4'd7;
    // S_TRAP keeps slot A even if the interrupt went away after S_LOOK.
    assign hold_o = irq_pending_w || state_r == S_TRAP;

    // ------------------------------------------------------------------
    // Slot A decisions, from the registered instruction one cycle after it arrived.
    // ------------------------------------------------------------------
    wire [11:0] a_addr_w;
    wire a_write_w;
    reg a_exists_w;
    wire a_csr_w;
    wire a_csr_bad_w;
    wire a_illegal_w;
    reg a_ecall_r;
    reg a_ebreak_r;
    reg a_mret_r;
    reg a_wfi_r;
    reg a_fence_r;
    reg a_fencei_r;
    wire [31:1] a_next_w;
    assign a_addr_w = a_instr_i[31:20];
    // CSRRW/CSRRWI always write; set/clear only with a nonzero rs1/uimm field.
    assign a_write_w = a_instr_i[13:12] == 2'b01 || a_instr_i[19:15] != 5'b0;
    always @(*) begin
        case (a_addr_w)
            12'h300, 12'h301, 12'h304, 12'h305, 12'h320, 12'h340, 12'h341, 12'h342, 12'h343,
            12'h344, 12'hb00, 12'hc00, 12'hb80, 12'hc80, 12'hb02, 12'hc02, 12'hb82, 12'hc82,
            12'hc01, 12'hc81, 12'hf11, 12'hf12, 12'hf13, 12'hf14: a_exists_w = 1'b1;
            // mhpmevent3-31, mhpmcounter3-31 and their high halves and aliases.
            default: a_exists_w = a_addr_w[4:0] >= 5'd3 && (a_addr_w[11:5] == 7'b0011001 ||
                a_addr_w[11:5] == 7'b1011000 || a_addr_w[11:5] == 7'b1100000 ||
                a_addr_w[11:5] == 7'b1011100 || a_addr_w[11:5] == 7'b1100100);
        endcase
    end
    assign a_csr_w = a_long_i && a_instr_i[6:0] == 7'b1110011 && a_instr_i[13:12] != 2'b00;
    assign a_csr_bad_w = !a_exists_w ||
        (a_write_w && (a_addr_w[11:10] == 2'b11 || a_addr_w == 12'h344));
    // Like ser_illegal_i, the CSR check is registered: slot A waits alone a cycle in S_IDLE.
    reg a_csr_bad_r;
    always @(posedge clk_i) begin
        a_csr_bad_r <= a_csr_w && a_csr_bad_w;
    end
    assign a_illegal_w = ser_illegal_i || a_csr_bad_r;
    // The serial decode is registered too; slot A holds the same instruction from S_IDLE.
    always @(posedge clk_i) begin
        a_ecall_r <= a_long_i && a_instr_i == 32'h00000073;
        a_ebreak_r <= a_long_i ? a_instr_i == 32'h00100073 : a_instr_i[15:0] == 16'h9002;
        a_mret_r <= a_long_i && a_instr_i == 32'h30200073;
        a_wfi_r <= a_long_i && a_instr_i == 32'h10500073;
        a_fence_r <= a_long_i && a_instr_i[6:0] == 7'b0001111 && a_instr_i[14:12] == 3'd0;
        a_fencei_r <= a_long_i && a_instr_i[6:0] == 7'b0001111 && a_instr_i[14:12] == 3'd1;
    end
    // WFI and FENCE.I are 32-bit instructions.
    assign a_next_w = a_pc_i + 31'd2;

    // ------------------------------------------------------------------
    // Serial state machine and traps.
    // ------------------------------------------------------------------
    wire look_w;
    wire a_trap_w;
    wire a_plain_w;
    reg [4:0] a_cause_r;
    wire [31:0] a_tval_w;
    wire rec_trap_w;
    wire trap_w;
    wire [31:0] trap_cause_w;
    wire [31:1] trap_pc_w;
    wire [31:0] trap_target_w;
    wire mret_w;
    wire wfi_w;
    wire retire_w;
    assign look_w = state_r == S_LOOK && ser_valid_i;
    assign a_trap_w = irq_pending_w || a_err_i || a_illegal_w || a_ecall_r || a_ebreak_r;
    // MRET and WFI are never illegal, ECALL or EBREAK.
    assign a_plain_w = look_w && !irq_pending_w && !a_err_i;
    // spec 5.2.8, 5.6.2: interrupt, fetch error, illegal, ECALL, EBREAK. The cause is
    // registered in S_LOOK and the trap taken in S_TRAP, while slot A still holds the
    // instruction.
    always @(posedge clk_i) begin
        a_cause_r <= irq_pending_w ? {1'b1, irq_code_w} : a_err_i ? 5'd1 :
            a_illegal_w ? 5'd2 : a_ecall_r ? 5'd11 : 5'd3;
    end
    assign a_tval_w = a_cause_r[4] || a_cause_r[3] ? 32'b0 :
        a_cause_r[1:0] == 2'd1 ? {a_pc_i + {29'b0, a_err_hi_i}, 1'b0} :
        a_cause_r[1:0] == 2'd2 ? (a_long_i ? a_instr_i : {16'b0, a_instr_i[15:0]}) :
        {a_pc_i, 1'b0};
    assign rec_trap_w = rec_valid_i && rec_kind_i == K_FAULT;
    assign trap_w = state_r == S_TRAP || rec_trap_w;
    assign trap_cause_w = rec_trap_w ? {28'b0, rec_cause_i} :
        {a_cause_r[4], 27'b0, a_cause_r[3:0]};
    assign trap_pc_w = rec_trap_w ? rec_pc_i : a_pc_i;
    // Only interrupts are vectored.
    assign trap_target_w = {mtvec_r[31:2], 2'b0} + {26'b0,
        trap_cause_w[3:0] & {4{trap_cause_w[31] && mtvec_r[0]}}, 2'b0};
    assign mret_w = a_plain_w && a_mret_r;
    assign wfi_w = a_plain_w && a_wfi_r;
    assign ser_go_o = state_r == S_GO;
    // FENCE.I leaves S_FENCE for the D$ clean and is dropped when the I$ is invalid.
    assign ser_drop_o = mret_w || wfi_w ||
        (state_r == S_FENCE && sq_empty_i && !a_fencei_r) || (state_r == S_INV && ic_inv_done_i);
    assign solo_set_o = rec_valid_i && rec_kind_i == K_ALONE;
    assign dc_clean_req_o = state_r == S_CLEAN;
    assign ic_inv_req_o = state_r == S_INV;
    assign retire_w = ser_drop_o;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            state_r <= S_IDLE;
        end else begin
            case (state_r)
                S_IDLE: if (ser_valid_i) state_r <= S_LOOK;
                S_LOOK: begin
                    if (!ser_valid_i || a_mret_r || a_wfi_r)
                        state_r <= S_IDLE;
                    else if (a_trap_w)
                        state_r <= S_TRAP;
                    else if (a_fence_r)
                        state_r <= S_FENCE;
                    else if (a_fencei_r)
                        state_r <= sq_empty_i ? S_CLEAN : S_FENCE;
                    else
                        state_r <= S_GO;
                end
                S_TRAP: state_r <= S_IDLE;
                S_GO: if (a_take_i) state_r <= S_IDLE;
                // FENCE.I waits here for the stores too, then cleans the D$.
                S_FENCE: if (sq_empty_i) state_r <= a_fencei_r ? S_CLEAN : S_IDLE;
                S_CLEAN: if (dc_clean_done_i) state_r <= S_INV;
                S_INV: if (ic_inv_done_i) state_r <= S_IDLE;
                default: state_r <= S_IDLE;
            endcase
        end
    end
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            redir_valid_o <= 1'b0;
        end else begin
            redir_valid_o <= trap_w || mret_w || wfi_w ||
                (state_r == S_INV && ic_inv_done_i) || (rec_valid_i && !rec_trap_w);
        end
    end
    always @(posedge clk_i) begin
        redir_pc_o <= trap_w ? trap_target_w[31:1] : mret_w ? mepc_r[31:1] :
            rec_valid_i ? (rec_kind_i == K_ALONE ? rec_pc_i : rec_tval_i[31:1]) : a_next_w;
        redir_sleep_o <= wfi_w;
        redir_ftq_o <= rec_valid_i ? rec_ftq_i : a_ftq_i;
        redir_pos_o <= rec_valid_i ? rec_pos_i : a_pos_i;
        redir_taken_o <= rec_valid_i && !rec_trap_w && rec_kind_i != K_ALONE;
        redir_call_o <= rec_valid_i && !rec_trap_w && rec_kind_i != K_ALONE && rec_call_i;
    end

    // ------------------------------------------------------------------
    // CSR read and write (cpu-v2-spec 4.1 with the differences of cpu-v3-spec 4.1).
    // ------------------------------------------------------------------
    wire [31:0] mstatus_w;
    wire [11:0] addr_w;
    wire [1:0] op_w;
    wire [31:0] operand_w;
    wire write_w;
    assign mstatus_w = {19'b0, 2'b11, 3'b0, mpie_r, 3'b0, mie_enable_r, 3'b0};
    assign addr_w = csr_instr_i[31:20];
    assign op_w = csr_instr_i[13:12];
    assign operand_w = csr_instr_i[14] ? {27'b0, csr_instr_i[19:15]} : csr_src_i;
    assign write_w = csr_valid_i &&
        (csr_instr_i[13:12] == 2'b01 || csr_instr_i[19:15] != 5'b0);
    always @(*) begin
        case (addr_w)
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
            default: csr_rdata_o = 32'b0;
        endcase
    end

    // Each register applies CSRRS/CSRRC to its own value.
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
    assign mstatus_next_w = next_value(mstatus_w, op_w, operand_w);
    assign mtvec_next_w = next_value(mtvec_r, op_w, operand_w);
    assign mepc_next_w = next_value(mepc_r, op_w, operand_w);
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
                    12'h304: mie_r <= next_value(mie_r, op_w, operand_w) & 32'h888;
                    12'h305: mtvec_r <= {mtvec_next_w[31:2], 1'b0, mtvec_next_w[1:0] == 2'b01};
                    12'h320: inhibit_r <= next_value(inhibit_r, op_w, operand_w) &
                        INHIBIT_MASK;
                    12'h340: mscratch_r <= next_value(mscratch_r, op_w, operand_w);
                    12'h341: mepc_r <= {mepc_next_w[31:1], 1'b0};
                    12'h342: mcause_r <= next_value(mcause_r, op_w, operand_w);
                    12'h343: mtval_r <= next_value(mtval_r, op_w, operand_w);
                    default: begin end
                endcase
            end
            if (trap_w) begin
                mepc_r <= {trap_pc_w, 1'b0};
                mcause_r <= trap_cause_w;
                mtval_r <= rec_trap_w ? rec_tval_i : a_tval_w;
                mpie_r <= mie_enable_r;
                mie_enable_r <= 1'b0;
            end else if (mret_w) begin
                mie_enable_r <= mpie_r;
                mpie_r <= 1'b1;
            end
        end
    end

    // Counters: a software write has priority over the automatic increment.
    // The retire count is added a cycle later (serial CSR reads come later still); a
    // write drops the count of its own cycle, as before.
    wire [1:0] retired_w;
    reg [1:0] retired_r;
    assign retired_w = retire_count_i | {1'b0, retire_w};
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            retired_r <= 2'd0;
        else
            retired_r <= write_w && (addr_w == 12'hb02 || addr_w == 12'hb82) ? 2'd0 :
                retired_w;
    end
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            cycle_r <= 64'b0;
        else if (write_w && addr_w == 12'hb00)
            cycle_r <= {cycle_r[63:32], next_value(cycle_r[31:0], op_w, operand_w)};
        else if (write_w && addr_w == 12'hb80)
            cycle_r <= {next_value(cycle_r[63:32], op_w, operand_w), cycle_r[31:0]};
        else if (!inhibit_r[0])
            cycle_r <= cycle_r + 64'd1;
    end
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            instret_r <= 64'b0;
        else if (write_w && addr_w == 12'hb02)
            instret_r <= {instret_r[63:32], next_value(instret_r[31:0], op_w, operand_w)};
        else if (write_w && addr_w == 12'hb82)
            instret_r <= {next_value(instret_r[63:32], op_w, operand_w), instret_r[31:0]};
        else if (!inhibit_r[2])
            instret_r <= instret_r + {62'b0, retired_r};
    end

    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_w = ^{csr_instr_i[11:0], mstatus_next_w[31:8], mstatus_next_w[6:4],
        mstatus_next_w[2:0], mepc_next_w[0], trap_target_w[0], a_instr_i[31:16]};
    /* verilator lint_on UNUSEDSIGNAL */
endmodule
