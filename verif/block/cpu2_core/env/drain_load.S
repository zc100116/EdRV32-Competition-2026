// File: drain_load.S
// Spec: cpu-v2-testplan CV01; cpu-v2-spec 5.2.
// Description: An early load reads the arrays on the edge at which an older store to the
// same word leaves the store queue, then waits in E while a device store holds W. It must
// return the stored value. The padding sweep moves the store, the device store and the
// load against each other; each padding instruction depends on the previous one.
#include "riscv_test.h"
#include "test_macros.h"

RVTEST_RV32U
RVTEST_CODE_BEGIN

    li gp, 2
    la s0, word
    li s1, 0x40007000
    li s2, 4
    li s3, 0x1000
    lw t0, 0(s0)

#define DRAIN_LOAD(pad1, pad2) \
    fence; \
    addi s3, s3, 1; \
    li t3, 0; \
    .balign 8; \
    sw s3, 0(s0); \
    .rept pad1; addi t3, t3, 1; .endr; \
    sw zero, 0(s1); \
    .rept pad2; addi t3, t3, 1; .endr; \
    lw t0, 0(s0); \
    bne t0, s3, fail;

repeat_pass:
    .irp pad1, 0, 1, 2, 3, 4
    .irp pad2, 0, 1, 2, 3, 4
    DRAIN_LOAD(\pad1, \pad2)
    .endr
    .endr
    addi s2, s2, -1
    beqz s2, 1f
    j repeat_pass
1:
    TEST_PASSFAIL

RVTEST_CODE_END

    .data
RVTEST_DATA_BEGIN
    .balign 32
word:
    .word 0, 0, 0, 0, 0, 0, 0, 0
RVTEST_DATA_END
