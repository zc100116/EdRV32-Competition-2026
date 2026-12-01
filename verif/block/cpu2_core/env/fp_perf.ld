/* File: fp_perf.ld; fpu-testplan FV17; code and data in DDR; clock: host. */
OUTPUT_ARCH(riscv)
ENTRY(_start)
SECTIONS
{
    . = 0x80000000;
    .text : { KEEP(*(.text.start)) *(.text .text.*) }
    .rodata : { *(.rodata .rodata.* .srodata .srodata.*) }
    .tohost : ALIGN(64) { *(.tohost) }
    .data : ALIGN(64) { __data_start = .; __global_pointer$ = . + 0x800;
        *(.data .data.* .sdata .sdata.*) . = ALIGN(4); }
    .bss : ALIGN(4) { __bss_start = .;
        *(.bss .bss.* .sbss .sbss.* COMMON) . = ALIGN(4); __bss_end = .; }
    __stack_top = 0x82000000;
}
