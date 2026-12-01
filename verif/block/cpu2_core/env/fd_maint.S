// File: fd_maint.S
// Spec: fpu-testplan FV14; fpu-spec 5.5; cpu-v2-spec 5.5, 5.6.
// Description: Clean and invalidate of eight lines started over APB while FSD and FLD use
// some of them, sweeping the distance. Every double must be whole in memory afterwards.
// The testbench checks that no request is accepted between the two words.
#define LINES 8
.macro command operation
    sw s0, 0x20(s1)
    li t2, LINES * 32
    sw t2, 0x24(s1)
    li t2, \operation
    sw t2, 0x28(s1)
.endm
.macro wait_done
9:  lw t0, 8(s1)
    bnez t0, 9b
.endm
.macro check_lines first, words
    li t1, \words
    addi t0, s3, \first
8:  lw t2, 0(t0)
    bne t2, a2, fail
    lw t2, 4(t0)
    bne t2, a3, fail
    addi t0, t0, 8
    addi t1, t1, -2
    bnez t1, 8b
.endm
.macro maint_case pad
    addi s4, s4, 3
    fcvt.d.w f1, s4
    fdiv.d f1, f1, f9
    fadd.d f2, f1, f9
    .irp line, 0, 1, 2, 3, 4, 5, 6, 7
    fsd f1, 32 * \line(s0)
    fsd f1, 32 * \line + 8(s0)
    fsd f1, 32 * \line + 16(s0)
    fsd f1, 32 * \line + 24(s0)
    .endr
    command 3
    .rept \pad
    addi s5, s5, 1
    .endr
    .irp line, 0, 1, 2, 3
    fsd f2, 32 * \line(s0)
    fsd f2, 32 * \line + 8(s0)
    fld f3, 32 * \line + 8(s0)
    fsd f2, 32 * \line + 16(s0)
    fsd f2, 32 * \line + 24(s0)
    feq.d t0, f3, f2
    beqz t0, fail
    .endr
    wait_done
    command 1
    wait_done
    fsd f2, 0(s2)
    lw a2, 0(s2)
    lw a3, 4(s2)
    check_lines 0, 32
    fsd f1, 0(s2)
    lw a2, 0(s2)
    lw a3, 4(s2)
    check_lines 128, 32
.endm
.section .text.init
.globl _start
_start:
    la t0, fail
    csrw mtvec, t0
    li t0, 0x2000
    csrs mstatus, t0
    li s1, 0x40008000
    la s0, lines
    la s2, scratch
    li t0, 0x40000000
    add s3, s0, t0
    li s4, 0x100
    li t0, 7
    fcvt.d.w f9, t0
    .irp pad, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15
    maint_case \pad
    .endr
    frcsr t0
    la t0, tohost
    li t1, 1
    sw t1, 0(t0)
1:  j 1b
.balign 4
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
scratch: .dword 0

// DDR, so that the uncached alias exists.
.section .text.area,"ax"
.balign 32
lines:
    .fill LINES * 8, 4, 0
