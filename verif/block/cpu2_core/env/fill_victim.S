// File: fill_victim.S
// Spec: cpu-v2-testplan CV01; cpu-v2-spec 5.5.
// Description: A wrong-path I$ refill replaces a line that the redirect then fetches. The
// old line must miss or return its own instructions, never the new line under the old tag.
// A jump waits for a division, so fetch runs on into line C and starts its refill over line
// A, the least recently used way of the set. The division length moves the redirect to A
// across the refill. Every case uses its own set and a jump the BTB has not seen.
#include "riscv_test.h"
#include "test_macros.h"

RVTEST_RV32U
RVTEST_CODE_BEGIN

    li gp, 2
    li s3, 0
    li s5, 1
    li s8, 0
    la s0, lines_a + 32
    la s1, lines_b + 32
    la s2, jumps + 16
    li s4, 1
1:
    // Fill both ways of the set; A becomes the least recently used one.
    jalr ra, 0(s0)
    jalr ra, 0(s1)
    li s3, 0
    la ra, 2f
    mv t5, s0
    mv s7, s4
    jr s2
2:
    li t0, 7
    bne s3, t0, fail
    addi s0, s0, 64
    addi s1, s1, 64
    addi s2, s2, 64
    slli s4, s4, 1
    addi s8, s8, 1
    li t0, 31
    bne s8, t0, 1b

    TEST_PASSFAIL

RVTEST_CODE_END

    // Way size 16 KiB: lines_a + 32, lines_b + 32 and jumps + 32 share a set.
    .balign 16384
lines_a:
    .rept 31
    .fill 8, 4, 0x00000013
    .rept 7
    addi s3, s3, 1
    .endr
    jr ra
    .endr
    .balign 16384
lines_b:
    .rept 31
    .fill 8, 4, 0x00000013
    .rept 7
    addi s3, s3, 1
    .endr
    jr ra
    .endr
    .balign 16384
jumps:
    .rept 31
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

    .data
RVTEST_DATA_BEGIN
    .balign 4
    .word 0
RVTEST_DATA_END
