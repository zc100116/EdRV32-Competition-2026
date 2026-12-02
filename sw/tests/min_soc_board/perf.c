/* File: perf.c; min-soc-spec 7.2(14); unchanged FV17 workloads and result check.
 * Their private writable sections define the same reference/DUT result ordering.
 * Clock domain: clk_sys.
 */
#include "board.h"
#include "ops.h"
#ifndef SPIKE_REFERENCE
#include "expected.h"
#endif

void fp_begin(void)
{
#ifndef SPIKE_REFERENCE
    start_time();
#endif
}

void fp_end(void)
{
#ifndef SPIKE_REFERENCE
    stop_time();
#endif
}

struct workload {
    const char *name;
    int (*execute)(void);
    uint32_t *begin;
    uint32_t *end;
};
#define DECLARE(name) \
    extern int fp_##name##_main(void); \
    extern uint32_t __fp_##name##_start[]; \
    extern uint32_t __fp_##name##_end[];
#define ENTRY(name) {#name, fp_##name##_main, __fp_##name##_start, __fp_##name##_end}
#if MIN_FMT != 0
DECLARE(matrix_s)
DECLARE(vertex_s)
DECLARE(physics_s)
DECLARE(whetstone_s)
#if MIN_FMT == 2
DECLARE(matrix_d)
DECLARE(vertex_d)
DECLARE(physics_d)
DECLARE(whetstone_d)
#endif
static const struct workload workloads[] = {
    ENTRY(matrix_s), ENTRY(vertex_s), ENTRY(physics_s), ENTRY(whetstone_s),
#if MIN_FMT == 2
    ENTRY(matrix_d), ENTRY(vertex_d), ENTRY(physics_d), ENTRY(whetstone_d),
#endif
};

uint32_t execute_workload(unsigned index)
{
    const struct workload *work = &workloads[index];
    for (uint32_t *p = work->begin; p < work->end; ++p) *p = 0;
    work->execute();
    /* FV17's specified rotate/XOR result, not an image integrity check. */
    uint32_t result = 0;
    for (const uint32_t *p = work->begin; p < work->end; ++p) {
        result = ((result << 5) | (result >> 27)) ^ *p;
    }
    return result;
}
#endif

#ifndef SPIKE_REFERENCE
int test_fp_perf(void)
{
    int pass = 1;
#if MIN_FMT != 0
    for (unsigned index = 0; index < sizeof(workloads) / sizeof(workloads[0]); ++index) {
        uint32_t actual = execute_workload(index);
        pass &= compare(workloads[index].name, expected_perf[index], actual);
        print_perf(workloads[index].name, perf_cycles, perf_instret);
    }
#endif
    return pass;
}
#endif
