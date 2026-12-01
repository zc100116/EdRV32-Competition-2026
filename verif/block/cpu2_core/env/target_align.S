// File: target_align.S
// Spec: cpu-v2-testplan CV10; cpu-v2-spec 2.3, 6.1.
// Description: Misaligned branch, JAL and JALR targets trap with cause 0 after the older
// instruction retires. An older faulting load traps first, an untaken branch does not
// trap, and the younger instruction never runs. Both slot alignments, several passes.
.macro expect_trap cause, tval
    li s0, \cause
    la s1, 1f
    mv s3, s1
    addi s3, s3, \tval
.endm
.section .text.init
.globl _start
_start:
    la t0, handler
    csrw mtvec, t0
    li s2, 0
    li s4, 0
    li s5, 0
    li s6, 0x5a5
    li s10, 4
again:
.irp pad, 0, 1
    .balign 8
    .if \pad
    nop
    .endif
    // BEQ x0, x0, +6 behind an ALU word.
    expect_trap 0, 6
    addi s4, s4, 1
1:  .word 0x00000363
    addi s5, s5, 1
    // JAL x5, +6 behind an ALU word; x5 must not change.
    expect_trap 0, 6
    mv x5, s6
    addi s4, s4, 1
1:  .word 0x006002ef
    addi s5, s5, 1
    bne x5, s6, fail
    // BNE x0, x0, +6 is not taken.
    addi s4, s4, 1
    .word 0x00001363
    addi s5, s5, 1
    // JALR x5, 2(t6) with a younger ALU word.
    expect_trap 0, 0
    la t6, again
    addi s3, t6, 2
    mv x5, s6
    addi s4, s4, 1
1:  .insn i 0x67, 0, x5, t6, 2
    addi s5, s5, 1
    bne x5, s6, fail
    // A misaligned load, then a branch with a misaligned target: the load traps first,
    // and the handler resumes at the branch.
    li s0, 4
    la s1, 1f
    la s3, data
    addi s3, s3, 1
    la s7, 2f
    addi s8, s7, 6
    addi s4, s4, 1
1:  lw t2, 0(s3)
2:  .word 0x00000363
    addi s5, s5, 1
.endr
    addi s10, s10, -1
    bnez s10, again
    // Five traps per copy, two copies, four passes.
    li t0, 40
    bne s2, t0, fail
    li t0, 40
    bne s4, t0, fail
    bne s5, t0, fail
    la t0, tohost
    li t1, 1
    sw t1, 0(t0)
1:  j 1b

.balign 4
handler:
    csrr t1, mcause
    bne t1, s0, fail
    csrr t1, mtval
    bne t1, s3, fail
    csrr t3, mepc
    bne t3, s1, fail
    addi s2, s2, 1
    addi t3, t3, 4
    csrw mepc, t3
    // After the load fault, expect the branch fault.
    li t4, 4
    bne s0, t4, 1f
    li s0, 0
    mv s1, s7
    mv s3, s8
1:  mret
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
.balign 4
data: .word 0, 0
