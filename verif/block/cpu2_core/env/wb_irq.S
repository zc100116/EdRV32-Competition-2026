// File: wb_irq.S
// Spec: cpu-v2-testplan CV12; cpu-v2-spec 5.5, 6.2.
// Description: One interrupt per pass, arriving at every cycle of a sequence of misses
// that replace dirty lines of one D$ set. The handler writes a device register, which
// shares the AXI write channel with the background writeback, and updates a fifth line of
// the same set, in either order. Every value is checked on reading and, at the end, in
// memory through the uncached alias. The testbench counts the interrupts that are
// pending or taken while a writeback is on the bus.
#define DELAYS 400

.section .text.init
.globl _start
// s0-s3 lines, s4 device, s5/s6 mepc range, s7 handler line, s8 expected mcause,
// s9 handler scratch, s10 delay, s11 trap count, a0-a3 values, a4 count, a6 base value,
// a7 passes over the handlers.
_start:
    li s4, 0x4000a000
    sw x0, 0(s4)
    la s0, area
    li t0, 16384
    add s1, s0, t0
    add s2, s1, t0
    add s3, s2, t0
    add s7, s3, t0
    sw x0, 0(s7)
    li t0, 8
    csrw mie, t0
    li s8, 0x80000003
    li a6, 0x1000
    li a7, 0
    la t0, device_first
    csrw mtvec, t0
mode_loop:
    li s10, 1
delay_loop:
    addi a6, a6, 16
    addi a0, a6, 1
    addi a1, a6, 2
    addi a2, a6, 3
    addi a3, a6, 4
    li a4, 0
    li s11, 0
    la s5, body
    la s6, body_end
    csrsi mstatus, 8
    slli t0, s10, 8
    ori t0, t0, 1
    sw t0, 0(s4)
body:
    // Store misses; the ALU instructions can take the interrupt after each one.
    sw a0, 0(s0)
    addi a4, a4, 1
    addi a4, a4, 1
    sw a1, 0(s1)
    addi a4, a4, 1
    addi a4, a4, 1
    sw a2, 0(s2)
    addi a4, a4, 1
    addi a4, a4, 1
    sw a3, 0(s3)
    addi a4, a4, 1
    addi a4, a4, 1
    // Load misses; some need the line whose writeback may still be on the bus.
    lw t1, 0(s0)
    addi a4, a4, 1
    lw t2, 0(s3)
    addi a4, a4, 1
    lw t3, 0(s1)
    addi a4, a4, 1
    lw t4, 0(s2)
    addi a4, a4, 1
    sw t1, 8(s3)
    lw t6, 8(s3)
    // Wait for a late interrupt.
1:  beqz s11, 1b
    nop
body_end:
    csrci mstatus, 8
    li t0, 1
    bne s11, t0, fail
    bne t1, a0, fail
    bne t2, a3, fail
    bne t3, a1, fail
    bne t4, a2, fail
    bne t6, a0, fail
    li t0, 12
    bne a4, t0, fail
    addi s10, s10, 1
    li t0, DELAYS + 1
    bne s10, t0, delay_loop
    la t0, memory_first
    csrw mtvec, t0
    addi a7, a7, 1
    li t0, 2
    bne a7, t0, mode_loop

    // The handler line counts every interrupt. FENCE.I writes all dirty lines back.
    lw t1, 0(s7)
    li t0, 2 * DELAYS
    bne t1, t0, fail
    fence.i
    li t2, 0x40000000
    add t3, s7, t2
    lw t1, 0(t3)
    bne t1, t0, fail
    add t3, s0, t2
    lw t1, 0(t3)
    bne t1, a0, fail
    add t3, s1, t2
    lw t1, 0(t3)
    bne t1, a1, fail
    add t3, s2, t2
    lw t1, 0(t3)
    bne t1, a2, fail
    add t3, s3, t2
    lw t1, 0(t3)
    bne t1, a3, fail
    lw t1, 8(t3)
    bne t1, a0, fail

    la t0, tohost
    li t1, 1
    sw t1, 0(t0)
1:  j 1b

.macro check_trap
    csrr s9, mcause
    bne s9, s8, fail
    csrr s9, mepc
    bltu s9, s5, fail
    bgeu s9, s6, fail
.endm
.macro count_trap
    lw s9, 0(s7)
    addi s9, s9, 1
    sw s9, 0(s7)
.endm
.balign 4
device_first:
    check_trap
    sw x0, 0(s4)
    count_trap
    addi s11, s11, 1
    mret
.balign 4
memory_first:
    check_trap
    count_trap
    sw x0, 0(s4)
    addi s11, s11, 1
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

// DDR, so that the uncached alias exists. The five lines share one set.
.section .text.area, "ax"
.balign 32
area:
    .fill 16384 + 8, 4, 0
