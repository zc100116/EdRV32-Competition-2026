// File: ram_collide.S
// Spec: cpu-v2-testplan CV12; cpu-v2-spec 3.10, 5.2, 5.5.
// Description: D$ lookups on the edge at which an older store writes the arrays. The data
// read from a RAM address that is written on the same edge is undefined, so it must not
// reach a result. A load reads the other word of the doubleword being written, and a load
// or store looks up the other line of the set. The padding moves the store against the
// later access; each padding instruction depends on the previous one. Every access runs
// with its base ready (early load) and with its base computed just before it.
#include "riscv_test.h"
#include "test_macros.h"

.macro start_store value, offset, base, pad
    fence
    addi s3, s3, 1
    li t3, 0
    .balign 8
    sw \value, \offset(\base)
    .rept \pad
    addi t3, t3, 1
    .endr
.endm
// Store, then load a word that never changes.
.macro store_load pad, sbase, soffset, lbase, loffset, expected
    start_store s3, \soffset, \sbase, \pad
    lw t0, \loffset(\lbase)
    bne t0, \expected, fail
    start_store s3, \soffset, \sbase, \pad
    mv t4, \lbase
    lw t0, \loffset(t4)
    bne t0, \expected, fail
.endm
// Store, then store to the other line; the same word of the first line must not change.
.macro store_store pad, first, second, offset, expected
    start_store s3, 0, \first, \pad
    sw s3, \offset(\second)
    fence
    lw t0, \offset(\second)
    bne t0, s3, fail
    lw t0, \offset(\first)
    bne t0, \expected, fail
    start_store s3, 0, \first, \pad
    mv t4, \second
    sw s3, \offset(t4)
    fence
    lw t0, \offset(\second)
    bne t0, s3, fail
    lw t0, \offset(\first)
    bne t0, \expected, fail
.endm

RVTEST_RV32U
RVTEST_CODE_BEGIN

    li gp, 2
    la s0, line_a
    la s1, line_b
    li s2, 4
    li s3, 0x1000
    li s4, 0xa1
    li s5, 0xa2
    li s6, 0xb2
    li s7, 0xa6
    li s8, 0xb5
    // Line A takes way 0 and line B way 1.
    fence
    lw t0, 0(s0)
    lw t1, 0(s1)

repeat_pass:
    .irp pad, 0, 1, 2, 3, 4, 5, 6, 7
    // The other word of the doubleword: high, then low.
    store_load \pad, s0, 0, s0, 4, s4
    store_load \pad, s0, 12, s0, 8, s5
    // The other line of the set, in both way orders.
    store_load \pad, s1, 0, s0, 8, s5
    store_load \pad, s0, 0, s1, 8, s6
    store_store \pad, s1, s0, 20, s8
    store_store \pad, s0, s1, 24, s7
    .endr
    addi s2, s2, -1
    beqz s2, 1f
    j repeat_pass
1:
    TEST_PASSFAIL

RVTEST_CODE_END

    .data
RVTEST_DATA_BEGIN
    // Way size 16 KiB. The tags of the two lines differ only in their lowest bit.
    .balign 32768
line_a:
    .word 0xa0, 0xa1, 0xa2, 0xa3, 0xa4, 0xa5, 0xa6, 0xa7
    .balign 16384
line_b:
    .word 0xb0, 0xb1, 0xb2, 0xb3, 0xb4, 0xb5, 0xb6, 0xb7
RVTEST_DATA_END
