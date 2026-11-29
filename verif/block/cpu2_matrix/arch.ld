/* File: arch.ld; cpu-v2-testplan CV01/CV13; clock: host.
 * Upstream FP datasets/signatures exceed SRAM; retain tohost in SRAM, data in DDR.
 */
OUTPUT_ARCH(riscv)
ENTRY(rvtest_entry_point)
MEMORY
{
    ROM (rx) : ORIGIN = 0, LENGTH = 16K
    SRAM (rwx) : ORIGIN = 0x10000000, LENGTH = 64K
    DDR (rwx) : ORIGIN = 0x80000000, LENGTH = 0x40000000
}
PHDRS
{
    boot PT_LOAD FLAGS(5);
    host PT_LOAD FLAGS(6);
    text PT_LOAD FLAGS(5);
    data PT_LOAD FLAGS(6);
}
SECTIONS
{
    .boot : { *(.boot) } > ROM :boot
    .tohost : ALIGN(64) { *(.tohost) } > SRAM :host
    .text : { *(.text.init) *(.text .text.*) } > DDR :text
    .data : ALIGN(32) { *(.data .data.*) *(.rodata .rodata.*) } > DDR :data
    .bss : ALIGN(16) { *(.bss .bss.*) *(COMMON) } > DDR :data
    _end = .;
}
