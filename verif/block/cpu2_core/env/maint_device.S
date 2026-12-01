// File: maint_device.S
// Spec: cpu-v2-testplan CV11/CV12; cpu-v2-spec 5.5, 6.4; cache-spec 4, 5.4.
// Description: Cache maintenance started over APB overlaps device stores from the core,
// sweeping the distance between them. Every line must reach memory (read through the
// uncached alias) and every device store must arrive. A failed victim writeback and a
// failed clean set the error status and the line address.
#include "riscv_test.h"
#include "test_macros.h"

#define CTRL 0x40008000
#define ERRSEL 0x40009000
#define SCRATCH 0x40007100
#define LINES 8

RVTEST_RV32U
RVTEST_CODE_BEGIN

    li gp, 2
    li s1, CTRL
    li s2, SCRATCH
    la s0, lines
    li t0, 0x40000000
    add s3, s0, t0
    li s4, 0x100
    li s5, 0

    // \pad dependent instructions between the command and the device stores.
    .macro maint_case pad
    addi s4, s4, 0x100
    mv t0, s0
    li t1, LINES
1:  sw s4, 0(t0)
    sw s4, 28(t0)
    addi t0, t0, 32
    addi t1, t1, -1
    bnez t1, 1b
    sw s0, 0x20(s1)
    li t2, LINES * 32
    sw t2, 0x24(s1)
    li t2, 1
    sw t2, 0x28(s1)
    .rept \pad
    addi s5, s5, 1
    .endr
    .irp n, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15
    addi t3, s4, \n
    sw t3, 4 * \n(s2)
    .endr
2:  lw t0, 8(s1)
    bnez t0, 2b
    mv t0, s3
    li t1, LINES
3:  lw t2, 0(t0)
    bne t2, s4, fail
    lw t2, 28(t0)
    bne t2, s4, fail
    addi t0, t0, 32
    addi t1, t1, -1
    bnez t1, 3b
    .irp n, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15
    addi t3, s4, \n
    lw t2, 4 * \n(s2)
    bne t2, t3, fail
    .endr
    .endm

    .irp pad, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15
    maint_case \pad
    .endr

    // The clean of one line fails: error status and address, then clear it.
    li gp, 3
    li s6, ERRSEL
    sw s0, 0(s6)
    li t2, 0x77
    sw t2, 4(s0)
    sw s0, 0x20(s1)
    li t2, 32
    sw t2, 0x24(s1)
    li t2, 1
    sw t2, 0x28(s1)
1:  lw t0, 8(s1)
    bnez t0, 1b
    lw t0, 0x10(s1)
    li t1, 2
    bne t0, t1, fail
    lw t0, 0x14(s1)
    bne t0, s0, fail
    sw t1, 0x10(s1)
    lw t0, 0(s2)
    lw t0, 0x10(s1)
    bnez t0, fail

    // A victim writeback fails: two loads to the same set evict the dirty line.
    li gp, 4
    la s7, victim
    sw s7, 0(s6)
    li t2, 0x55
    sw t2, 8(s7)
    fence
    li t0, 16384
    add t1, s7, t0
    add t2, t1, t0
    lw t3, 0(t1)
    lw t4, 0(t2)
    lw t3, 0(t1)
    li t5, 1000
1:  lw t0, 0x10(s1)
    addi t5, t5, -1
    beqz t5, fail
    beqz t0, 1b
    lw t0, 0x14(s1)
    bne t0, s7, fail
    li t1, 2
    sw t1, 0x10(s1)

    // The failed write left memory unchanged; a later writeback of the line works.
    li gp, 5
    li t0, -1
    sw t0, 0(s6)
    li t2, 0x66
    sw t2, 8(s7)
    sw s7, 0x20(s1)
    li t2, 32
    sw t2, 0x24(s1)
    li t2, 3
    sw t2, 0x28(s1)
1:  lw t0, 8(s1)
    bnez t0, 1b
    li t0, 0x40000000
    add t0, t0, s7
    lw t1, 8(t0)
    li t2, 0x66
    bne t1, t2, fail
    lw t1, 0x10(s1)
    bnez t1, fail

    TEST_PASSFAIL

RVTEST_CODE_END

    // DDR, so that the uncached alias exists and 64 KiB fits.
    .section .text.area, "ax"
    .balign 32
lines:
    .fill 64, 4, 0
victim:
    .fill 8, 4, 0
    // The same set in the next two ways' worth of address space stays mapped.
    .fill 12288, 4, 0

    .data
RVTEST_DATA_BEGIN
    .balign 16
RVTEST_DATA_END
