// File: fetch_collide.S
// Spec: cpu-v2-testplan CV12; cpu-v2-spec 3.10, 5.5.
// Description: I$ lookups on the edge at which a refill writes a tag of the same set. A
// jump waits for a division, so fetch runs on into line C and starts its refill over line
// A in way 1. The division length moves the redirect to line B, valid in way 0, across
// the refill. B must run its own instructions. In the first pass the tags of B and C
// differ only in their lowest bit, in the second pass those of A and B. Every case uses
// its own set and a jump the BTB has not seen.
#include "riscv_test.h"
#include "test_macros.h"

// Run 31 cases. s0 line A, s1 line B, s2 jump, s9 expected sum.
.macro run_cases
    li s4, 1
    li s8, 0
1:
    // Fill way 0 with B and way 1 with A; A becomes the least recently used one.
    jalr ra, 0(s1)
    jalr ra, 0(s0)
    jalr ra, 0(s1)
    li s3, 0
    la ra, 2f
    mv t5, s1
    mv s7, s4
    jr s2
2:
    bne s3, s9, fail
    addi s0, s0, 64
    addi s1, s1, 64
    addi s2, s2, 64
    slli s4, s4, 1
    addi s8, s8, 1
    li t0, 31
    bne s8, t0, 1b
.endm

RVTEST_RV32U
RVTEST_CODE_BEGIN

    li gp, 2
    li s5, 1
    fence.i
    la s0, slot2 + 32
    la s1, slot0 + 32
    la s2, jumps + 16
    li s9, 14
    run_cases
    la s0, slot3 + 32 + 31 * 64
    la s1, slot2 + 32 + 31 * 64
    la s2, jumps + 16 + 31 * 64
    li s9, 21
    run_cases

    TEST_PASSFAIL

RVTEST_CODE_END

    // Way size 16 KiB: the lines at the same offset + 32 in each slot share a set.
.macro add_lines step
    .rept 62
    .fill 8, 4, 0x00000013
    .rept 7
    addi s3, s3, \step
    .endr
    jr ra
    .endr
.endm
    .balign 32768
slot0:
    add_lines 2
    .balign 16384
jumps:
    .rept 62
    .fill 4, 4, 0x00000013
    div t0, s4, s5
    sub t0, t0, s7
    add t0, t0, t5
    jr t0
    // Line C: wrong path only.
    .rept 8
    j fail
    .endr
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
