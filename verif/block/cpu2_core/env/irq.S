// File: irq.S
// Spec: cpu-v2-testplan CV10; cpu-v2-spec 6.2.
// Description: One interrupt per pass, arriving at every cycle of a sequence of CSR
// swaps, DIV, MUL, stores, loads, branches, a device store and FENCE.I, then at MRET and
// WFI. All three sources, direct and vectored. Checks cause, entry, mepc range, the
// number of traps, and that no instruction is lost or repeated.
.section .text.init
.globl _start
// s0 delay, s1 source index, s2 vectored, s3 expected mcause, s4 device, s5/s6 mepc range,
// s7 expected entry, s8 entry taken, s9 and s10 handler scratch, s11 trap count.
_start:
    li s4, 0x4000a000
    sw x0, 0(s4)
    li s2, 0
mode_loop:
    li s1, 0
source_loop:
    // Cause code 3, 7 or 11, mie bit equal to the code.
    slli s3, s1, 2
    addi s3, s3, 3
    li t0, 1
    sll t0, t0, s3
    csrw mie, t0
    li s7, 0
    beqz s2, 1f
    mv s7, s3
1:  li t0, 0x80000000
    or s3, s3, t0
    la t0, vectors
    or t0, t0, s2
    csrw mtvec, t0
    li s0, 1
delay_loop:
    // Section 1: the interrupt may arrive anywhere in the sequence.
    la s5, body
    la s6, body_end
    li s11, 0
    li a0, 0x111
    li a1, 0x222
    li a2, 1000
    li a3, 7
    la a6, data
    sw x0, 0(a6)
    csrw mscratch, a1
    csrsi mstatus, 8
    li t0, 1
    sll t0, t0, s1
    slli t1, s0, 8
    or t0, t0, t1
    sw t0, 0(s4)
body:
    csrrw a0, mscratch, a0
    addi a4, a0, 1
    csrrw a0, mscratch, a0
    csrrw a0, mscratch, a0
    add a5, a4, a0
    div t0, a2, a3
    mul t1, a3, a3
    csrrw a0, mscratch, a0
    csrrw a0, mscratch, a0
    sw t1, 0(a6)
    lw t2, 0(a6)
    addi t2, t2, 1
    min t3, t2, a2
    sw t3, 0(a6)
    beq t2, t3, 1f
    j fail
1:  add t0, t0, t2
    sw t0, 0x10(s4)
    csrrs t4, mscratch, x0
    csrrw a0, mscratch, a0
    fence
    lw t3, 0(a6)
    fence.i
    addi t3, t3, 1
    csrrw a0, mscratch, a0
    csrrw a0, mscratch, a0
    cpop a7, t1
    j 2f
    addi t3, t3, 100
2:  add a7, a7, a0
    // Wait for a late interrupt.
3:  beqz s11, 3b
    nop
body_end:
    csrci mstatus, 8
    li t5, 1
    bne s11, t5, fail
    // Eight swaps restore both values; t4 reads mscratch after five of them.
    li t5, 0x111
    bne a0, t5, fail
    bne t4, t5, fail
    csrr t5, mscratch
    li t6, 0x222
    bne t5, t6, fail
    li t5, 0x223 + 0x222
    bne a5, t5, fail
    li t5, 142 + 50
    bne t0, t5, fail
    li t5, 51
    bne t3, t5, fail
    li t5, 0x111 + 3
    bne a7, t5, fail

    // Section 2: with MIE clear, WFI wakes on the pending source and does not trap; MRET
    // then sets MIE and the interrupt must come before the instruction at its target.
    li s11, 0
    li t0, 1
    sll t0, t0, s1
    slli t1, s0, 8
    or t0, t0, t1
    sw t0, 0(s4)
    li a0, 0
    wfi
    addi a0, a0, 1
    bnez s11, fail
    la t0, after
    mv s5, t0
    addi s6, t0, 4
    csrw mepc, t0
    li t1, 0x80
    csrs mstatus, t1
    li a1, 5
    mret
    li a1, 6
    j fail
after:
    addi a1, a1, 1
    li t0, 1
    bne s11, t0, fail
    bne a0, t0, fail
    li t0, 6
    bne a1, t0, fail
    // Section 3: WFI with MIE set resumes after the trap at its next instruction.
    csrci mstatus, 8
    li s11, 0
    la s5, sleep_next
    addi s6, s5, 4
    li t0, 1
    sll t0, t0, s1
    li t1, 400 << 8
    or t0, t0, t1
    sw t0, 0(s4)
    li a0, 0
    csrsi mstatus, 8
    wfi
sleep_next:
    addi a0, a0, 1
    csrci mstatus, 8
    li t0, 1
    bne s11, t0, fail
    bne a0, t0, fail

    addi s0, s0, 1
    li t0, 130
    bne s0, t0, delay_loop
    addi s1, s1, 1
    li t0, 3
    bne s1, t0, source_loop
    addi s2, s2, 1
    li t0, 2
    bne s2, t0, mode_loop
    la t0, tohost
    li t1, 1
    sw t1, 0(t0)
1:  j 1b

handler:
    csrr s9, mcause
    bne s9, s3, fail
    bne s8, s7, fail
    csrr s9, mepc
    bltu s9, s5, fail
    bgeu s9, s6, fail
    csrr s9, mtval
    bnez s9, fail
    sw x0, 0(s4)
    addi s11, s11, 1
    mret
fail:
    la t0, tohost
    li t1, 3
    sw t1, 0(t0)
    j fail
entry0:
    li s8, 0
    j handler
entry3:
    li s8, 3
    j handler
entry7:
    li s8, 7
    j handler
entry11:
    li s8, 11
    j handler

// The base is not aligned to the table size, so the vector adder carries.
.option norelax
.balign 64
    .skip 52
vectors:
    j entry0
    j fail
    j fail
    j entry3
    j fail
    j fail
    j fail
    j entry7
    j fail
    j fail
    j fail
    j entry11
.section .tohost,"aw"
.balign 64
.globl tohost
tohost: .dword 0

.data
.balign 8
data: .word 0, 0
