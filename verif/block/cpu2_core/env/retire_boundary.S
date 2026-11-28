/* File: retire_boundary.S; Spec: R1 6.5 CSR retirement projection; Clock: clk_sys.
 * Both minstret reads enclose exactly the first read and the JAL retirement.
 */
.section .text.init
.globl _start
_start:
    csrw minstret, zero
    csrr s0, minstret
    jal ra, target
target:
    csrr s1, minstret
    bnez s0, fail
    sub t0, s1, s0
    li t1, 2
    bne t0, t1, fail
    li t1, 1
    j done
fail:
    li t1, 3
done:
    la t0, tohost
    sw t1, 0(t0)
1:  j 1b
.section .tohost,"aw",@progbits
.balign 64
.globl tohost, fromhost
tohost: .dword 0
fromhost: .dword 0
