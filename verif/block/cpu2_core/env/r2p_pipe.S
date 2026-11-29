.option norvc
.section .text.init
.globl _start
_start:
    la t0, handler
    csrw mtvec, t0
    li a0, 0x80020000
    li a1, 1
    li a2, 6
    li a3, 77
    li s0, 0
    # CV07: same destination, younger completes first; retirement preserves WAW.
    .balign 16
    nop
    lw t0, 0(a0)
.globl old0, young0
old0: sll t1, t0, a1
young0: addi t1, zero, 19
    bne t1, a2, 1f
    j fail
1:  li t2, 19
    bne t1, t2, fail
    # CV11/12: younger mispredicted branch redirects while older shift waits.
    .balign 16
    nop
    lw t0, 64(a0)
.globl old1, young1
old1: sll t1, t0, a1
young1: bne a1, zero, target
    addi s0, s0, 100
    addi s0, s0, 100
target:
    bne t1, a2, fail
    # CV10/14: younger illegal instruction completes before older shift.
    .balign 16
    nop
    lw t0, 128(a0)
.globl old2, young2
old2: sll t1, t0, a1
young2: .word 0xffffffff
    addi s0, s0, 100
after_trap:
    bne t1, a2, fail
    li t2, 1
    bne s0, t2, fail
    # CV09: slot0 shift maps to pipe1; younger store maps to pipe0.
    fence
    .balign 16
    nop
    lw t0, 192(a0)
.globl old3, young3
old3: sll t1, t0, a1
young3: sw a3, 256(a0)
    bne t1, a2, fail
    lw t2, 256(a0)
    bne t2, a3, fail
    la t0, tohost
    li t1, 1
    sw t1, 0(t0)
2:  j 2b
handler:
    csrr t0, mcause
    li t2, 2
    bne t0, t2, fail
    csrr t0, mepc
    la t2, young2
    bne t0, t2, fail
    addi s0, s0, 1
    la t0, after_trap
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
.section .data
.balign 4
scratch: .word 0
