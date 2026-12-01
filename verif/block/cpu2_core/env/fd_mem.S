// File: fd_mem.S
// Spec: fpu-testplan FV09/FV14; fpu-spec 2.3, 5.5; cpu-v2-spec 2.3, 5.6.
// Description: FLD and FSD as two word accesses: line ends, a full store queue, base
// registers from every forwarding source, younger words of the same group that change the
// base or branch either way, narrow stores into a double, and the precise traps.
.macro expect reg, value
    li t6, \value
    bne \reg, t6, fail
.endm
.section .text.init
.globl _start
_start:
    la t0, handler
    csrw mtvec, t0
    li t0, 0x2000
    csrs mstatus, t0
    la s0, source
    la s1, target
    li s10, 4

repeat:
    // Every double of a line; the last one uses bytes 24 to 31.
    .irp off, 0, 8, 16, 24, 32, 56
    fld f1, \off(s0)
    fsd f1, \off(s1)
    lw t0, \off(s1)
    lw t1, \off(s0)
    bne t0, t1, fail
    lw t0, \off + 4(s1)
    lw t1, \off + 4(s0)
    bne t0, t1, fail
    .endr

    // The store queue fills behind a miss in other lines.
    fld f2, 8(s0)
    fld f3, 16(s0)
    .irp off, 0, 8, 16, 24, 32, 40, 48, 56
    fsd f2, 128 + \off(s1)
    fsd f3, 512 + \off(s1)
    .endr
    .irp off, 0, 8, 16, 24, 32, 40, 48, 56
    fld f4, 128 + \off(s1)
    fld f5, 512 + \off(s1)
    feq.d t0, f4, f2
    feq.d t1, f5, f3
    and t0, t0, t1
    beqz t0, fail
    .endr

    // Load to the same address at once; the two words conflict separately.
    fsd f2, 0(s1)
    fld f4, 0(s1)
    feq.d t0, f4, f2
    beqz t0, fail
    fsd f3, 0(s1)
    lw t0, 4(s1)
    lw t1, 20(s0)
    bne t0, t1, fail
    li t0, 0x12345678
    sw t0, 4(s1)
    fld f4, 0(s1)
    fsd f4, 8(s1)
    lw t1, 12(s1)
    bne t0, t1, fail
    li t0, 0x5a
    sb t0, 1(s1)
    fld f4, 0(s1)
    fsd f4, 16(s1)
    lbu t1, 17(s1)
    bne t0, t1, fail
    flw f4, 8(s0)
    fsd f4, 24(s1)
    lw t1, 28(s1)
    expect t1, -1

    // Base register from a load, an ALU word, a multiply and a division.
    la t0, pointer
    lw a0, 0(t0)
    fld f6, 0(a0)
    addi a0, a0, 8
    fld f7, 0(a0)
    li a1, 2
    li a2, 8
    mul a3, a1, a2
    add a0, s0, a3
    fld f8, 0(a0)
    div a3, a2, a1
    add a0, a3, s0
    fld f9, 20(a0)
    addi a1, s1, 4
    fsd f9, 28(a1)
    fld f10, 24(s0)
    feq.d t0, f9, f10
    beqz t0, fail
    feq.d t0, f7, f2
    feq.d t1, f8, f3
    and t0, t0, t1
    beqz t0, fail

    // The younger word of the group writes the base.
    mv a0, s0
    addi a1, s1, 256
    addi a2, s0, 64
1:  fld f1, 0(a0)
    addi a0, a0, 8
    fsd f1, 0(a1)
    addi a1, a1, 8
    fld f1, -8(a1)
    bne a0, a2, 1b
    mv a0, s0
    addi a1, s1, 256
    li a3, 16
2:  lw t0, 0(a0)
    lw t1, 0(a1)
    bne t0, t1, fail
    addi a0, a0, 4
    addi a1, a1, 4
    addi a3, a3, -1
    bnez a3, 2b

    // An unpredictable branch behind FSD or FLD; each path has its own FSD.
    li a4, 0xace1
    li a5, 64
3:  andi t1, a4, 1
    srli a4, a4, 1
    beqz t1, 4f
    li t0, 0xb400
    xor a4, a4, t0
4:  andi t1, a4, 4
    fsd f2, 32(s1)
    beqz t1, 5f
    fsd f3, 40(s1)
    j 6f
5:  fsd f2, 40(s1)
6:  fld f4, 40(s1)
    beqz t1, 7f
    feq.d t0, f4, f3
    bnez t0, 8f
    j fail
7:  fld f5, 32(s1)
    feq.d t0, f4, f5
    beqz t0, fail
8:  addi a5, a5, -1
    bnez a5, 3b

    // A DIV result returns while a pair is in E, M or W.
    li a1, 1000
    li a2, 7
    div a3, a1, a2
    fld f1, 8(s0)
    fsd f1, 48(s1)
    remu a6, a1, a2
    fld f1, 16(s0)
    fsd f1, 48(s1)
    expect a3, 142
    expect a6, 6

    addi s10, s10, -1
    bnez s10, repeat

    // Misaligned accesses change nothing; the trap reports the original address. s5 counts
    // the younger words.
    .macro misaligned op, reg, cause, off
    li s2, \cause
    addi s3, s1, \off
    li s4, 0
    la s6, 1f
    li s5, 0
    .balign 8
1:  \op \reg, \off(s1)
    addi s5, s5, 1
    expect s4, 1
    expect s5, 1
    .endm
    fsd f2, 64(s1)
    fsd f2, 72(s1)
    fmv.d f20, f3
    .irp off, 65, 66, 68, 71
    misaligned fld, f20, 4, \off
    misaligned fsd, f3, 6, \off
    .endr
    feq.d t0, f20, f3
    beqz t0, fail
    fld f4, 64(s1)
    fld f5, 72(s1)
    feq.d t0, f4, f2
    feq.d t1, f5, f2
    and t0, t0, t1
    beqz t0, fail

    // A misaligned address outside every region still reports the alignment.
    li s2, 4
    li s3, 0x50000004
    li s4, 0
    la s6, 2f
    li s5, 0
2:  fld f20, 0(s3)
    addi s5, s5, 1
    expect s4, 1
    // An aligned one is an access fault.
    li s2, 5
    li s3, 0x50000008
    li s4, 0
    la s6, 3f
    li s5, 0
3:  fld f20, 0(s3)
    addi s5, s5, 1
    expect s4, 1
    li s2, 7
    li s4, 0
    la s6, 4f
    li s5, 0
4:  fsd f20, 0(s3)
    addi s5, s5, 1
    expect s4, 1

    // FS Off: both words are illegal and do nothing.
    li t0, 0x6000
    csrc mstatus, t0
    li s2, 2
    li s4, 0
    li s5, 0
    la s6, 5f
    lw s3, 0(s6)
5:  fld f20, 0(s0)
    expect s4, 1
    li s4, 0
    la s6, 6f
    lw s3, 0(s6)
6:  fsd f2, 80(s1)
    expect s4, 1
    li t0, 0x2000
    csrs mstatus, t0
    feq.d t0, f20, f3
    beqz t0, fail
    frcsr t0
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
    bne t0, s3, fail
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
.balign 32
source:
    .double 1.5, -2.25, 1024.0, 3.0e-200, -7.0e100, 0.1, 12345.678, -0.5
pointer:
    .word source
.balign 32
target:
    .fill 256, 4, 0x3ff00000
