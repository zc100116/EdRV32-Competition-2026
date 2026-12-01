// File: fp_irq.S
// Spec: fpu-testplan FV11/FV13/FV15; fpu-spec 4.2, 6.3; cpu-v2-spec 6.2.
// Description: One interrupt per pass, arriving at every cycle of a sequence that mixes
// every FP latency with DIV, loads, stores and branches. The handler reads fcsr and adds
// to its own FP register. Checks results, flags and the number of traps.
.macro expect_fp reg, value
    fmv.x.w t5, \reg
    li t6, \value
    bne t5, t6, fail
.endm
.section .text.init
.globl _start
// s0 delay, s4 device, s11 trap count, s10 handler fcsr, s9 handler scratch.
_start:
    li s4, 0x4000a000
    sw x0, 0(s4)
    la t0, handler
    csrw mtvec, t0
    li t0, 8
    csrw mie, t0
    li t0, 0x2000
    csrs mstatus, t0
    la a6, data
    flw f0, 0(a6)
    flw f1, 4(a6)
    flw f2, 8(a6)
    flw f9, 12(a6)
    flw f30, 16(a6)
    fmv.w.x f31, x0
    li a2, 1000
    li a3, 7
    li s0, 1
delay_loop:
    li s11, 0
    fsflags x0
    csrsi mstatus, 8
    slli t0, s0, 8
    ori t0, t0, 1
    sw t0, 0(s4)
    fmul.s f3, f0, f1
    fadd.s f4, f3, f2
    fmadd.s f5, f3, f1, f4
    fdiv.s f6, f5, f2
    fsw f5, 24(a6)
    flw f7, 24(a6)
    fcvt.w.s t0, f6
    div t2, a2, a3
    fsqrt.s f8, f9
    fsgnjn.s f10, f7, f7
    fle.s t1, f10, f8
    fcvt.s.w f11, t0
    beqz t1, fail
    fsub.s f12, f11, f6
    fmul.s f13, f11, f1
    fadd.s f14, f0, f1
    fmin.s f15, f14, f0
    fcvt.w.s t3, f4, rtz
    addi t3, t3, 1
    beq t3, t3, 1f
    fdiv.s f3, f0, f12
    fsw f0, 24(a6)
1:  fnmsub.s f16, f0, f1, f13
    frflags t4
    // Wait for a late interrupt.
2:  beqz s11, 2b
    csrci mstatus, 8
    li t5, 1
    bne s11, t5, fail
    bne t4, t5, fail
    li t5, 37
    bne t0, t5, fail
    li t5, 142
    bne t2, t5, fail
    li t5, 7
    bne t3, t5, fail
    // The handler sees either no flag yet or NX.
    andi t5, s10, -2
    bnez t5, fail
    expect_fp f3, 0x40c00000
    expect_fp f4, 0x40d00000
    expect_fp f5, 0x41940000
    expect_fp f6, 0x42140000
    expect_fp f7, 0x41940000
    expect_fp f8, 0x40c00000
    expect_fp f10, 0xc1940000
    expect_fp f12, 0
    expect_fp f13, 0x42940000
    expect_fp f14, 0x40a00000
    expect_fp f15, 0x40400000
    expect_fp f16, 0x42880000
    lw t5, 24(a6)
    li t6, 0x41940000
    bne t5, t6, fail
    addi s0, s0, 1
    li t0, 200
    bne s0, t0, delay_loop
    // One addition of 1.0 for each interrupt.
    fcvt.w.s t0, f31
    li t1, 199
    bne t0, t1, fail
    la t0, tohost
    li t1, 1
    sw t1, 0(t0)
1:  j 1b

.balign 4
handler:
    fadd.s f31, f31, f30
    csrr s10, fcsr
    csrr s9, mcause
    addi s9, s9, -3
    slli s9, s9, 1
    bnez s9, fail
    csrr s9, mstatus
    bgez s9, fail
    sw x0, 0(s4)
    addi s11, s11, 1
    mret
fail:
    la t0, tohost
    li t1, 3
    sw t1, 0(t0)
    j fail
.section .tohost,"aw"
.balign 64
.globl tohost
tohost: .dword 0

.data
.balign 8
data:
    .float 3.0, 2.0, 0.5, 36.0, 1.0, 0.0, 0.0, 0.0
