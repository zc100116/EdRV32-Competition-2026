// File: fp_perf.S
// Spec: fpu-testplan FV17.
// Description: Start code for the FP workloads. It clears bss; testbench memory does not
// start at zero. After main it waits for every FP write,
// prints a checksum of the data and bss sections, and stores 1 to tohost.
.section .text.start,"ax",@progbits
.globl _start
_start:
.option push
.option norelax
    la gp, __global_pointer$
.option pop
    la sp, __stack_top
    li t0, 0x2000
    csrs mstatus, t0
#ifdef __riscv_flen
    csrw fcsr, x0
#endif
    la t0, __bss_start
    la t1, __bss_end
0:  bgeu t0, t1, 1f
    sw x0, 0(t0)
    addi t0, t0, 4
    j 0b
1:  call main
#ifdef __riscv_flen
    frcsr t0
#endif
    la t0, __data_start
    la t1, __bss_end
    li a0, 0
1:  bgeu t0, t1, 2f
    lw t2, 0(t0)
    rori a0, a0, 27
    xor a0, a0, t2
    addi t0, t0, 4
    j 1b
2:  li t3, 0x40007000
    li t4, 8
3:  srli t2, a0, 28
    li t5, 10
    blt t2, t5, 4f
    addi t2, t2, 39
4:  addi t2, t2, 48
    sb t2, 0(t3)
    slli a0, a0, 4
    addi t4, t4, -1
    bnez t4, 3b
    li t2, 10
    sb t2, 0(t3)
    la t0, tohost
    li t1, 1
    sw t1, 0(t0)
5:  j 5b
.section .text,"ax",@progbits
.globl start_time
start_time:
    ret
.globl stop_time
stop_time:
    ret
.section .tohost,"aw",@progbits
.balign 64
.globl tohost
tohost: .dword 0
