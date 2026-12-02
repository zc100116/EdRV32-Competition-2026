/* File: reference.c; min-soc-testplan 4; Spike-only result collection; clk_sys. */
#include "ops.h"
#if MIN_FMT != 0
uint32_t execute_workload(unsigned index);
#endif
#define PERF_COUNT (MIN_FMT == 2 ? 8 : MIN_FMT == 1 ? 4 : 0)
uint32_t signature[INT_COUNT + FP_COUNT * 3 + PERF_COUNT]
    __attribute__((section(".signature")));
volatile uint64_t tohost __attribute__((section(".tohost"), aligned(64)));
volatile uint64_t fromhost __attribute__((section(".tohost")));

int main(void)
{
#if MIN_FMT != 0
    uint32_t fs = 0x2000;
    __asm__ volatile ("csrs mstatus, %0" :: "r"(fs));
#endif
    collect_int(signature);
    collect_fp((struct fp_result *)(signature + INT_COUNT));
#if MIN_FMT != 0
    for (unsigned i = 0; i < PERF_COUNT; ++i) {
        signature[INT_COUNT + FP_COUNT * 3 + i] = execute_workload(i);
    }
#endif
    return 0;
}

_Noreturn void edrv32_exit(int status)
{
    (void)status;
    tohost = 1;
    for (;;) __asm__ volatile ("wfi");
}
