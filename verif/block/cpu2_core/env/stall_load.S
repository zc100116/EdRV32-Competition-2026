// File: stall_load.S
// Spec: cpu-v2-testplan CV01; cpu-v2-spec 5.2.
// Description: A load issued from D while a device store waits in W. The indirect jump
// behind the store changes its target every pass, so it always mispredicts; the redirect
// empties E and the target load issues early during the D$ hold. The load must not take
// the result of the previous lookup. Later passes run with warm I$ and D$ lines.
#include "riscv_test.h"
#include "test_macros.h"

RVTEST_RV32U
RVTEST_CODE_BEGIN

    li gp, 2
    la s0, table
    li s1, 0x40007000
    li s2, 8
    li s3, 0x22222222
    li s4, 0x55555555
    lw t0, 0(s0)
    lw t0, 32(s0)

#define STALL_LOAD(pad) \
    la t3, 2f; \
    la t4, 3f; \
    andi t5, s2, 1; \
    beqz t5, 1f; \
    mv t3, t4; \
1:  fence; \
    sw zero, 0(s1); \
    .rept pad; nop; .endr; \
    jr t3; \
    .balign 8; \
2:  lw t0, 4(s0); \
    bne t0, s3, fail; \
    j 4f; \
    .balign 8; \
3:  lw t0, 36(s0); \
    bne t0, s4, fail; \
4:

repeat_pass:
    STALL_LOAD(0)
    STALL_LOAD(1)
    STALL_LOAD(2)
    addi s2, s2, -1
    bnez s2, repeat_pass

    TEST_PASSFAIL

RVTEST_CODE_END

    .data
RVTEST_DATA_BEGIN
    .balign 32
table:
    .word 0x11111111, 0x22222222, 0x33333333, 0, 0, 0, 0, 0
    .word 0x44444444, 0x55555555, 0x66666666, 0, 0, 0, 0, 0
RVTEST_DATA_END
