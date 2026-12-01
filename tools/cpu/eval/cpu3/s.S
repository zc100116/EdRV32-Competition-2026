.section .text.init
.globl _start
_start: li sp,0x80800000
 call main
 li a0,1
 la t0,tohost
 sw a0,0(t0)
1: j 1b
.section .tohost,"aw"
.balign 64
.globl tohost
tohost: .dword 0
.globl fromhost
fromhost: .dword 0
