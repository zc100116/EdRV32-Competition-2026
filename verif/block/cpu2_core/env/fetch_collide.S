// File: fetch_collide.S
// Spec: cpu-v2-testplan CV12; cpu-v2-spec 3.10, 5.5.
// Description: I$ lookups on the edge at which a refill writes a tag of the same set. The
// data read on that edge is undefined, so line B must still run its own instructions. A
// jump to line B that the BTB has not seen lets fetch run on into line C, whose refill
// replaces line A in way 1. Line B, valid in way 0, loops, so fetch keeps reading its set
// while the refill invalidates the old tag and writes the new one. Zero to three groups
// between the jump and line C move the refill against the redirect. In the first pass the
// tags of B and C differ only in their lowest bit, in the second pass those of A and B.
// Every case uses its own set. The testbench counts the lookups on those edges.
#include "riscv_test.h"
#include "test_macros.h"

// Run 31 cases. s0 line A, s1 line B, s2 group 0 of the jump line, s9 expected sum.
.macro run_cases
    li s8, 0
1:
    // Fill way 0 with B and way 1 with A; A becomes the least recently used one.
    jalr ra, 0(s1)
    jalr ra, 0(s0)
    jalr ra, 0(s1)
    li s3, 0
    la ra, 2f
    mv t5, s1
    andi t4, s8, 3
    slli t4, t4, 3
    sub t4, s2, t4
    addi t4, t4, 24
    jr t4
2:
    bne s3, s9, fail
    addi s0, s0, 64
    addi s1, s1, 64
    addi s2, s2, 64
    addi s8, s8, 1
    li t0, 31
    bne s8, t0, 1b
.endm

RVTEST_RV32U
RVTEST_CODE_BEGIN

    li gp, 2
    fence.i
    la s0, slot2 + 2048 + 32
    la s1, slot0 + 2048 + 32
    la s2, jumps + 2048
    li s9, 16 * 2
    run_cases
    la s0, slot3 + 2048 + 32 + 31 * 64
    la s1, slot2 + 2048 + 32 + 31 * 64
    la s2, jumps + 2048 + 31 * 64
    li s9, 16 * 3
    run_cases

    TEST_PASSFAIL

RVTEST_CODE_END

    // Way size 16 KiB: the lines at the same offset + 32 in each slot share a set. The
    // first 2 KiB of each slot keep these sets apart from the code above.
.macro add_lines step
    .fill 512, 4, 0x00000013
    .rept 62
    .fill 8, 4, 0x00000013
    li t1, 16
    nop
8:  addi s3, s3, \step
    addi t1, t1, -1
    bnez t1, 8b
    jr ra
    nop
    nop
    .endr
.endm
    .balign 32768
slot0:
    add_lines 2
    .balign 16384
jumps:
    .fill 512, 4, 0x00000013
    // The case number modulo 4 is the number of groups between the jump and line C.
    .set index, 0
    .rept 62
    .set gap, (index % 31) % 4
    .fill 2 * (3 - gap), 4, 0x00000013
    nop
    jr t5
    .fill 2 * gap, 4, 0x00000013
    // Line C: wrong path only.
    .rept 8
    j fail
    .endr
    .set index, index + 1
    .endr
    .balign 16384
slot2:
    add_lines 3
    .balign 16384
slot3:
    add_lines 4

    .data
RVTEST_DATA_BEGIN
RVTEST_DATA_END
