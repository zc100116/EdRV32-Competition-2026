// File: fd_irq.S
// Spec: fpu-testplan FV11/FV13-FV15; fpu-spec 4.2, 5.5, 6.3; cpu-v2-spec 6.2.
// Description: One interrupt per pass, arriving at every cycle of a sequence that mixes D
// and S operations, DIV, branches, and cached and device FLD/FSD with a younger word in
// the same group. The handler uses fcsr, its own FP register, FLD and FSD. Checks results,
// flags, the younger words and the number of traps.
.macro expect_fd reg, high
    fsd \reg, 40(a6)
    lw t5, 40(a6)
    bnez t5, fail
    lw t5, 44(a6)
    li t6, \high
    bne t5, t6, fail
.endm
.section .text.init
.globl _start
// s0 delay, s4 interrupt device, s5 device data, s11 trap count, s10 handler fcsr.
_start:
    li s4, 0x4000a000
    li s5, 0x40007100
    sw x0, 0(s4)
    la t0, handler
    csrw mtvec, t0
    li t0, 8
    csrw mie, t0
    li t0, 0x2000
    csrs mstatus, t0
    la a6, data
    fld f0, 0(a6)
    fld f1, 8(a6)
    fld f2, 16(a6)
    fld f9, 56(a6)
    fld f30, 32(a6)
    fcvt.d.w f31, x0
    li a2, 1000
    li a3, 7
    li s0, 1
delay_loop:
    li s11, 0
    li a0, 0
    li a1, 0
    fsflags x0
    csrsi mstatus, 8
    slli t0, s0, 8
    ori t0, t0, 1
    sw t0, 0(s4)
    fmul.d f3, f0, f1
    fadd.d f4, f3, f2
    fmadd.d f5, f3, f1, f4
    fdiv.d f6, f5, f2
    fsd f5, 24(a6)
    addi a0, a0, 1
    fld f7, 24(a6)
    addi a0, a0, 2
    fsd f5, 0(s5)
    addi a0, a0, 4
    fld f17, 0(s5)
    addi a0, a0, 8
    fcvt.w.d t0, f6
    div t2, a2, a3
    fsqrt.d f8, f9
    fsgnjn.d f10, f7, f7
    fle.d t1, f10, f8
    fcvt.d.w f11, t0
    beqz t1, fail
    fsub.d f12, f11, f6
    fmul.d f13, f11, f1
    fcvt.s.d f14, f0
    fadd.s f14, f14, f14
    fcvt.d.s f15, f14
    fmin.d f16, f15, f0
    fcvt.w.d t3, f4, rtz
    addi t3, t3, 1
    fsd f13, 64(a6)
    beq t3, t3, 1f
    fdiv.d f3, f0, f12
    fsd f0, 24(a6)
1:  fld f19, 64(a6)
    beq a0, x0, fail
    addi a1, a1, 1
    fnmsub.d f18, f0, f1, f13
    frflags t4
    // Wait for a late interrupt.
2:  beqz s11, 2b
    csrci mstatus, 8
    li t5, 1
    bne s11, t5, fail
    bne a1, t5, fail
    bne t4, t5, fail
    li t5, 15
    bne a0, t5, fail
    li t5, 37
    bne t0, t5, fail
    li t5, 142
    bne t2, t5, fail
    li t5, 7
    bne t3, t5, fail
    // The handler sees either no flag yet or NX.
    andi t5, s10, -2
    bnez t5, fail
    expect_fd f3, 0x40180000
    expect_fd f4, 0x401a0000
    expect_fd f5, 0x40328000
    expect_fd f6, 0x40428000
    expect_fd f7, 0x40328000
    expect_fd f8, 0x40180000
    expect_fd f10, 0xc0328000
    expect_fd f12, 0
    expect_fd f13, 0x40528000
    expect_fd f15, 0x40180000
    expect_fd f16, 0x40080000
    expect_fd f17, 0x40328000
    expect_fd f18, 0x40510000
    expect_fd f19, 0x40528000
    fmv.x.w t5, f14
    li t6, 0x40c00000
    bne t5, t6, fail
    fld f20, 24(a6)
    expect_fd f20, 0x40328000
    addi s0, s0, 1
    li t0, 400
    bne s0, t0, delay_loop
    // One addition of 1.0 for each interrupt.
    fcvt.w.d t0, f31
    li t1, 399
    bne t0, t1, fail
    la t0, tohost
    li t1, 1
    sw t1, 0(t0)
1:  j 1b

.balign 4
handler:
    fadd.d f31, f31, f30
    fsd f31, 48(a6)
    fld f31, 48(a6)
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
.balign 32
data:
    .double 3.0, 2.0, 0.5, 0.0, 1.0, 0.0, 0.0, 36.0, 0.0
