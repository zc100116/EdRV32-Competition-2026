// File: csr_illegal.S
// Spec: cpu-v2-testplan CV10; cpu-v2-spec 4.1.
// Description: Illegal CSR accesses raise cause 2 with the instruction in mtval and leave
// rd unchanged; the older instruction retires and the younger one runs once. Reading a
// read-only CSR and an illegal access on a wrong path must not trap.
.section .text.init
.globl _start
_start:
    la t0, handler
    csrw mtvec, t0
    li s2, 0
    li s3, 1
    li s4, 0
    li s5, 0
    li s6, 0x5a5

    // Missing CSR 0x7c0, read only.
    la s1, 1f
    mv t2, s6
    addi s4, s4, 1
1:  .insn i 0x73, 2, t2, x0, 0x7c0
    addi s5, s5, 1
    bne t2, s6, fail

    // CSRRW to the read-only cycle CSR.
    la s1, 1f
    addi s4, s4, 1
1:  .insn i 0x73, 1, t2, s3, -1024
    addi s5, s5, 1
    bne t2, s6, fail

    // CSRRS with a nonzero source register to the read-only cycle CSR.
    la s1, 1f
    addi s4, s4, 1
1:  .insn i 0x73, 2, t2, s3, -1024
    addi s5, s5, 1
    bne t2, s6, fail

    // CSRRSI with a nonzero immediate to the read-only mvendorid.
    la s1, 1f
    addi s4, s4, 1
1:  .insn i 0x73, 6, t2, x1, -239
    addi s5, s5, 1
    bne t2, s6, fail

    // Legal: CSRRS with x0 and CSRRSI with zero read cycle without writing it.
    la s1, fail
    .insn i 0x73, 2, t4, x0, -1024
    .insn i 0x73, 6, t4, x0, -1024

    // An illegal access behind a taken branch is on the wrong path.
    beq x0, x0, 2f
    .insn i 0x73, 2, t2, x0, 0x7c0
2:
    li t0, 4
    bne s2, t0, fail
    bne s4, t0, fail
    bne s5, t0, fail
    la t0, tohost
    li t1, 1
    sw t1, 0(t0)
1:  j 1b

.balign 4
handler:
    csrr t0, mcause
    li t1, 2
    bne t0, t1, fail
    csrr t0, mepc
    bne t0, s1, fail
    lw t1, 0(t0)
    csrr t3, mtval
    bne t1, t3, fail
    addi s2, s2, 1
    addi t0, t0, 4
    csrw mepc, t0
    mret
fail:
    la t0, tohost
    li t1, 3
    sw t1, 0(t0)
    j fail
.section .tohost,"aw"
.balign 64
.globl tohost
tohost: .dword 0
