// File: fetch_err.S
// Spec: cpu-v2-testplan CV12; cpu-v2-spec 6.1, 6.4.
// Description: I$ refills that end with a bus error. Entering the line at any word, or
// running into it, traps at that instruction, and older instructions retire. The line
// must not become valid: it traps again while the error is selected (the test memory
// returns the right data with the error) and runs when it is not. The replaced line must
// still return its own instructions. A failed refill on the wrong path must not trap.
#define ERRSEL 0x40009004
// Select the line whose refill fails; all ones for none.
.macro select line
    sw \line, 0(s0)
    fence
.endm
// Jump to the failing line: one trap, then the handler returns to the next instruction.
.macro expect_fault target
    mv s5, \target
    la s6, 9f
    li s11, 0
    jr \target
9:  li t0, 1
    bne s11, t0, fail
.endm
.macro run_line target, sum
    li s3, 0
    jalr ra, 0(\target)
    li t0, \sum
    bne s3, t0, fail
.endm

.section .text.init
.globl _start
// s0 error select, s1 way_c, s2 jump, s3 sum, s4 older instructions, s5 expected mepc and
// mtval, s6 return address, s7 dividend, s8 case count, s9 handler scratch, s11 traps,
// a2 way_a, a3 way_b, a4 no error, a5 divisor.
_start:
    la t0, handler
    csrw mtvec, t0
    li s0, ERRSEL
    li a4, -1
    li a5, 1
    la a2, way_a
    la a3, way_b
    la s1, way_c

    // Enter the failing line at each word. Lines A and B fill its set first, so the
    // refill replaces one of them. The error is selected before FENCE.I, so no earlier
    // speculative refill of line C can be valid.
    .irp n, 0, 1, 2, 3, 4, 5, 6, 7
    select s1
    fence.i
    run_line a2, 7
    run_line a3, 14
    addi t3, s1, 4 * \n
    expect_fault t3
    expect_fault t3
    run_line a2, 7
    run_line a3, 14
    select a4
    addi t3, s1, 4 * \n
    run_line t3, "(28 - 4 * \n)"
    .endr

    // Run from each word of the line before into the failing line.
    la t3, line_e
    select t3
    .irp n, 0, 1, 2, 3, 4, 5, 6, 7
    fence.i
    li s3, 0
    li s4, 0
    la s5, line_e
    la s6, 9f
    li s11, 0
    la t4, line_p + 4 * \n
    jr t4
9:  li t0, 1
    bne s11, t0, fail
    li t0, 8 - \n
    bne s4, t0, fail
    bnez s3, fail
    .endr
    select a4

    // Wrong path: the jump waits for a division while fetch runs on into the failing
    // line. The division length moves the redirect across the refill.
    la s2, jumps + 16
    li s7, 1
    li s8, 0
1:  addi t3, s2, 16
    select t3
    fence.i
    li s11, 0
    li s3, 0
    la t5, 2f
    jr s2
2:  bnez s11, fail
    bnez s3, fail
    addi t3, s2, 16
    expect_fault t3
    select a4
    addi t3, s2, 16
    run_line t3, 7
    addi s2, s2, 64
    slli s7, s7, 1
    addi s8, s8, 1
    li t0, 31
    bne s8, t0, 1b

    la t0, tohost
    li t1, 1
    sw t1, 0(t0)
1:  j 1b

.balign 4
handler:
    csrr s9, mcause
    addi s9, s9, -1
    bnez s9, fail
    csrr s9, mepc
    bne s9, s5, fail
    csrr s9, mtval
    bne s9, s5, fail
    addi s11, s11, 1
    csrw mepc, s6
    mret
fail:
    la t0, tohost
    li t1, 3
    sw t1, 0(t0)
    j fail

// Way size 16 KiB: the three lines share a set.
.macro add_line step
    .rept 7
    addi s3, s3, \step
    .endr
    jr ra
.endm
.text
    .balign 16384
way_a:
    add_line 1
    // Line P runs into line E.
    .balign 64
line_p:
    .rept 8
    addi s4, s4, 1
    .endr
line_e:
    add_line 1
    .balign 16384
way_b:
    add_line 2
    .balign 16384
way_c:
    add_line 4
    .balign 64
jumps:
    .rept 31
    .fill 4, 4, 0x00000013
    div t0, s7, a5
    sub t0, t0, s7
    add t0, t0, t5
    jr t0
    // The failing line.
    add_line 1
    .endr

.section .tohost,"aw"
.balign 64
.globl tohost
tohost: .dword 0
