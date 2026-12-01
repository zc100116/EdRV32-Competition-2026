// File: zbb.S
// Spec: cpu-v2-testplan CV01; cpu-v2-spec 5.2.
// Description: Zbb results consumed at every distance by ALU, branch, store, load address
// and MUL; a Zbb word next to DIV; and words close to Zbb encodings that are illegal.
.macro expect reg, value
    li t0, \value
    addi s11, s11, 1
    bne \reg, t0, fail
.endm
.section .text.init
.globl _start
_start:
    la t0, handler
    csrw mtvec, t0
    li s2, 0
    li s11, 0
    li s10, 3
// Three passes: cold, then with warm caches and predictors.
again:
    // Word that finishes in M, followed at once by each kind of user.
    li a0, 0x00f00000
    li a1, -5
    la a2, data
    clz a3, a0
    add a4, a3, a3
    expect a4, 16
    ctz a3, a0
    nop
    add a4, a3, a3
    expect a4, 40
    cpop a3, a0
    nop
    nop
    add a4, a3, a3
    expect a4, 8
    cpop a3, a0
    nop
    nop
    nop
    add a4, a3, a3
    expect a4, 8
    min a3, a0, a1
    beq a3, a1, 1f
    j fail
1:  maxu a3, a0, a1
    sw a3, 0(a2)
    lw a4, 0(a2)
    expect a4, -5
    // Load address from MAX, then MIN from a load.
    addi a5, a2, 4
    li a6, 0x7ff
    sw a6, 4(a2)
    maxu a3, a5, a2
    lw a4, 0(a3)
    min a3, a4, a0
    expect a3, 0x7ff
    lw a4, 0(a2)
    max a3, a4, a6
    minu a4, a3, a0
    rev8 a5, a4
    orc.b a6, a5
    clz a7, a6
    expect a4, 0x7ff
    expect a5, 0xff070000
    expect a6, 0xffff0000
    expect a7, 0
    // MUL and Zbb feed each other.
    li a3, 3
    mul a4, a3, a3
    min a5, a4, a0
    mul a6, a5, a5
    cpop a7, a6
    expect a7, 3
    // Single-cycle words: same-group and next-cycle users.
    li a0, 0x1234f0a5
    li a1, 8
    rol a3, a0, a1
    ror a4, a3, a1
    sext.b a5, a4
    zext.h a6, a5
    sext.h a7, a6
    rori t3, a7, 4
    andn t4, a0, t3
    orn t5, t4, a1
    xnor t6, t5, t4
    expect a3, 0x34f0a512
    expect a4, 0x1234f0a5
    expect a5, 0xffffffa5
    expect a6, 0x0000ffa5
    expect a7, 0xffffffa5
    expect t3, 0x5ffffffa
    expect t4, 0x00000005
    expect t5, 0xfffffff7
    expect t6, 0x0000000d
    // DIV owns its rd until it writes; MIN is not a DIV and waits for nothing else.
    li a0, 1000
    li a1, 7
    div a3, a0, a1
    min a4, a0, a1
    max a5, a0, a1
    expect a4, 7
    expect a5, 1000
    min a6, a3, a0
    expect a6, 142
    div a3, a0, a1
    max a3, a0, a1
    expect a3, 1000
    // Write of rd = x0.
    min x0, a0, a1
    cpop x0, a0
    mv a3, x0
    expect a3, 0
    addi s10, s10, -1
    bnez s10, again

    // Illegal neighbours: CLMUL (Zbc), PACK with rs2 (Zbkb), OP-IMM funct7 0x30 with rs2
    // 3, 6 and 24, RORI with shamt bit 5, ORC.B and REV8 neighbours, MIN/MAX funct7
    // neighbours, and ANDN-like funct7 0x20 with funct3 1 and 2.
.irp word, 0x0a529333, 0x0852c333, 0x60329313, 0x60629313, 0x61829313, 0x6212d313, 0x2862d313, 0x6992d313, 0x0e52c333, 0x40529333, 0x4052a333, 0x60528333, 0x6052a333, 0x28529313, 0x0852d333
    li t1, 0x5a5
    la s1, 1f
    addi s3, s3, 1
1:  .word \word
    addi s11, s11, 1
    li t0, 0x5a5
    bne t1, t0, fail
.endr
    li t0, 15
    bne s2, t0, fail
    la t0, tohost
    li t1, 1
    sw t1, 0(t0)
1:  j 1b

.balign 4
handler:
    csrr t0, mcause
    li t2, 2
    bne t0, t2, fail
    csrr t0, mepc
    bne t0, s1, fail
    lw t2, 0(t0)
    csrr t3, mtval
    bne t2, t3, fail
    addi s2, s2, 1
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
data: .word 0, 0, 0, 0
