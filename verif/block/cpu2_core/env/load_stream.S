/* File: load_stream.S; Spec: cpu-v2-spec 5.1; Clock: clk_sys.
 * Warm the same straight-line instructions before observing single-LSU admission throughput.
 */
.section .text.init
.globl _start
_start:
    la s0, scratch
    lw t0, 0(s0)
.rept 8
    nop
.endr
    la ra, warm_done
    la t0, start_time+4
    jr t0
warm_done:
    la ra, done
    j start_time
.balign 32
.globl start_time
start_time:
.rept 8
.irp r,a0,a1,a2,a3,a4,a5,a6,a7
    lw \r, 0(s0)
.endr
.endr
.globl stop_time
stop_time:
    ret
done:
    li t1, 42
.irp r,a0,a1,a2,a3,a4,a5,a6,a7
    bne \r, t1, fail
.endr
    li s4, 2
.balign 32
early_cases_begin:
    # TC1: qualified RF address, pending integer producer, then RF address again.
.globl early_mix_early, early_mix_regular
early_mix_early:
    lw a0, 0(s0)
    addi t4, s0, 16
early_mix_regular:
    lw a1, 0(t4)
    lw a2, 0(s0)
    li t1, 42
    bne a0, t1, fail
    bne a2, t1, fail
    li t1, 77
    bne a1, t1, fail
    # The older divider delays commit while the warmed same-word store is pending.
    li a3, 0x7fffffff
    li a4, 3
    li a6, 91
    li s2, 0
    div a5, a3, a4
    sw a6, 8(s0)
.rept 8
    addi s2, s2, 1
.endr
.globl early_pending_store
early_pending_store:
    lw a7, 8(s0)
    bne a7, a6, fail
    # A taken first-use branch flushes its immediately following early load.
    lw a2, 0(s0)
    beq zero, zero, early_flush_done
.globl early_flush_load
early_flush_load:
    lw a3, 16(s0)
    j fail
early_flush_done:
    lw a3, 0(s0)
    li t1, 42
    bne a3, t1, fail
    addi s4, s4, -1
    bnez s4, early_cases_begin
    la t0, tohost
    li t1, 1
    sw t1, 0(t0)
1:  j 1b
.section .tohost,"aw"
.balign 64
.globl tohost
tohost: .dword 0

.section .text
fail:
    la t0, tohost
    li t1, 3
    sw t1, 0(t0)
    j fail

.data
.balign 32
scratch: .word 42
    .word 0, 0, 0
    .word 77
