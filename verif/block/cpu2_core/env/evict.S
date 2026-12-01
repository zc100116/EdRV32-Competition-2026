// File: evict.S
// Spec: cpu-v2-testplan CV11; cpu-v2-spec 5.5.
// Description: Dirty evictions back to back with loads, stores and device stores. Four
// lines share one D$ set, so almost every access misses and replaces a dirty line. The
// next access often needs the line whose writeback is still on the bus, or sits behind a
// miss in M. Values are checked on every read and again after FENCE.I.
#include "riscv_test.h"
#include "test_macros.h"

RVTEST_RV32U
RVTEST_CODE_BEGIN

    li gp, 2
    la s0, area
    li t0, 16384
    add s1, s0, t0
    add s2, s1, t0
    add s3, s2, t0
    li s4, 0x1000
    li s5, 24
    li s6, 0x40007100
    sw zero, 0(s0)
    sw zero, 0(s1)
    sw zero, 0(s2)
    sw zero, 0(s3)

1:  // Store misses in a row; each victim is dirty.
    addi s4, s4, 16
    addi a0, s4, 1
    addi a1, s4, 2
    addi a2, s4, 3
    addi a3, s4, 4
    sw a0, 0(s0)
    sw a1, 0(s1)
    sw a2, 0(s2)
    sw a3, 0(s3)
    // Read the line just evicted, with hits to other lines of the set behind the miss.
    lw t1, 0(s0)
    lw t2, 0(s3)
    lw t3, 0(s1)
    lw t4, 0(s0)
    bne t1, a0, fail
    bne t2, a3, fail
    bne t3, a1, fail
    bne t4, a0, fail
    // A device store right after a dirty eviction, then the evicted line again.
    sw a1, 4(s2)
    sw a2, 0(s6)
    lw t1, 0(s2)
    lw t2, 0(s3)
    sw a3, 4(s0)
    lw t3, 4(s0)
    lw t4, 4(s2)
    lw t5, 0(s6)
    bne t1, a2, fail
    bne t2, a3, fail
    bne t3, a3, fail
    bne t4, a1, fail
    bne t5, a2, fail
    // Sub-word stores and loads behind misses.
    sb a0, 8(s1)
    sh a1, 10(s1)
    lbu t1, 8(s1)
    lw t2, 0(s0)
    lhu t3, 10(s1)
    lw t4, 0(s3)
    andi t5, a0, 0xff
    bne t1, t5, fail
    bne t2, a0, fail
    bne t3, a1, fail
    bne t4, a3, fail
    addi s5, s5, -1
    bnez s5, 1b

    li gp, 3
    fence.i
    lw t1, 0(s0)
    lw t2, 0(s1)
    lw t3, 0(s2)
    lw t4, 0(s3)
    bne t1, a0, fail
    bne t2, a1, fail
    bne t3, a2, fail
    bne t4, a3, fail

    TEST_PASSFAIL

RVTEST_CODE_END

    // DDR, so that the uncached alias exists and 64 KiB fits.
    .section .text.area, "ax"
    .balign 32
area:
    .fill 16384, 4, 0

    .data
RVTEST_DATA_BEGIN
    .balign 16
RVTEST_DATA_END
