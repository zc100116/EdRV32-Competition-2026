/* File: cancel_id.S; Spec: R1 7.3 registered cancellation; Clock: clk_sys.
 * External IRQ is asserted by the TB while cancel_id_target is issuing into an empty CQ.
 */
.section .text.init
.globl _start
.globl cancel_id_target
_start:
    la t0, handler
    csrw mtvec, t0
    li a0, 0x12345678
    la a1, scratch
    li a2, 0x20001000
    lw a3, 0(a2)
    csrw mscratch, zero
    li t0, 0x800
    csrw mie, t0
    li t0, 8
    csrs mstatus, t0
    fence
cancel_id_target:
#if CASE == 0
    sw a0, 0(a1)
#elif CASE == 1
    sw a0, 0(a2)
#else
    csrw mscratch, a0
#endif
    j fail
handler:
    csrr t0, mcause
    li t1, 0x8000000b
    bne t0, t1, fail
    csrr t0, mepc
    la t1, cancel_id_target
    bne t0, t1, fail
    lw t0, 0(a1)
    bnez t0, fail
    lw t0, 0(a2)
    bne t0, a3, fail
    csrr t0, mscratch
    bnez t0, fail
    la t0, tohost
    li t1, 1
    sw t1, 0(t0)
1:  j 1b
fail:
    la t0, tohost
    li t1, 3
    sw t1, 0(t0)
2:  j 2b
.section .tohost,"aw",@progbits
.balign 64
.globl tohost
tohost: .word 0
.section .data
.balign 4
scratch: .word 0
