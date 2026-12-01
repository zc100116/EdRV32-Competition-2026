// File: fd_device.S
// Spec: fpu-testplan FV14; fpu-spec 5.5, 6.2.
// Description: FLD and FSD on a device, on the uncached DDR alias and behind a refill.
// The testbench fails the low or the high word. The trap must report that word, FLD must
// keep its register, FSD may only have written the low word, and the younger word of the
// group must not retire.
.macro expect reg, value
    li t6, \value
    bne \reg, t6, fail
.endm
// s1 access base, s7 error select (0 write, 4 read). The handler checks cause s2, mepc
// s6 and mtval s8, counts in s4 and needs s5 (the younger word) to be zero.
.macro faulting op, reg, cause, select, word
    addi s8, s1, \word
    ori t0, s8, 1
    sw t0, \select(s7)
    li s2, \cause
    li s4, 0
    li s5, 0
    la s6, 1f
    .balign 8
1:  \op \reg, 0(s1)
    addi s5, s5, 1
    li t0, -1
    sw t0, \select(s7)
    expect s4, 1
    expect s5, 1
.endm
.macro expect_words low, high
    lw t0, 0(s1)
    expect t0, \low
    lw t0, 4(s1)
    expect t0, \high
.endm
.section .text.init
.globl _start
_start:
    la t0, handler
    csrw mtvec, t0
    li t0, 0x2000
    csrs mstatus, t0
    li s7, 0x40009000
    la s0, values
    fld f1, 0(s0)
    fld f2, 8(s0)
    li s1, 0x40007100
    li s9, 3
next_region:
    // No error: whole doubles, in both orders and back to back.
    fsd f1, 0(s1)
    fsd f2, 8(s1)
    fsd f1, 24(s1)
    expect_words 0x11223344, 0x40123456
    fld f3, 0(s1)
    fld f4, 8(s1)
    fld f5, 24(s1)
    feq.d t0, f3, f1
    feq.d t1, f4, f2
    and t0, t0, t1
    feq.d t1, f5, f1
    and t0, t0, t1
    beqz t0, fail

    fmv.d f20, f2
    faulting fld, f20, 5, 4, 0
    faulting fld, f20, 5, 4, 4
    feq.d t0, f20, f2
    beqz t0, fail
    // A failed word is not written.
    faulting fsd, f2, 7, 0, 0
    expect_words 0x11223344, 0x40123456
    faulting fsd, f2, 7, 0, 4
    expect_words 0x55667788, 0x40123456
    fsd f2, 0(s1)
    expect_words 0x55667788, 0xc0abcdef
    // The second pass uses the uncached alias, the third one a device line end.
    la s1, area
    li t0, 0x40000000
    add s1, s1, t0
    addi s9, s9, -1
    li t0, 2
    beq s9, t0, next_region
    li s1, 0x40007118
    bnez s9, next_region

    // A failed refill stops the low word; the line is then still usable.
    la s1, area + 32 + 24
    la t1, area + 32
    sw t1, 4(s7)
    fmv.d f20, f2
    li s2, 5
    mv s8, s1
    li s4, 0
    li s5, 0
    la s6, 1f
1:  fld f20, 0(s1)
    addi s5, s5, 1
    expect s4, 1
    li s2, 7
    li s4, 0
    li s5, 0
    la s6, 2f
2:  fsd f1, 0(s1)
    addi s5, s5, 1
    expect s4, 1
    li t0, -1
    sw t0, 4(s7)
    feq.d t0, f20, f2
    beqz t0, fail
    expect_words 0x3ff00000, 0x3ff00000
    fsd f1, 0(s1)
    expect_words 0x11223344, 0x40123456
    fld f3, 0(s1)
    feq.d t0, f3, f1
    beqz t0, fail
    frcsr t0
    bnez t0, fail
    la t0, tohost
    li t1, 1
    sw t1, 0(t0)
1:  j 1b

.balign 4
handler:
    bnez s5, fail
    csrr t0, mcause
    bne t0, s2, fail
    csrr t0, mtval
    bne t0, s8, fail
    csrr t0, mepc
    bne t0, s6, fail
    addi s4, s4, 1
    addi t0, t0, 4
    csrw mepc, t0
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
values:
    .word 0x11223344, 0x40123456, 0x55667788, 0xc0abcdef

// DDR, so that the uncached alias exists.
.section .text.area,"ax"
.balign 32
area:
    .fill 24, 4, 0x3ff00000
