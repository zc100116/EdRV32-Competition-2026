ENTRY(_start)
SECTIONS { . = 0x80000000; .text : { *(.text.init) *(.text*) *(.rodata*) *(.srodata*) } . = ALIGN(64); .tohost : { *(.tohost) } .data : { *(.data*) *(.sdata*) *(.sbss*) *(.bss*) *(COMMON) } }
