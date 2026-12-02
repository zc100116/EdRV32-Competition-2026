/* File: ops.h; min-soc-spec 7.2 items 3/12; shared Spike/DUT vectors; clk_sys. */
#ifndef MIN_SOC_OPS_H
#define MIN_SOC_OPS_H
#include <stdint.h>
enum {
    INT_COUNT = 0
#define OP(name, instruction) + 6
#include "int_ops.def"
#undef OP
};
enum {
    FP_COUNT = 0
#if MIN_FMT != 0
#define FP(name, instruction, a, b, c, rm, kind) + 1
#include "fp_s.def"
#if MIN_FMT == 2
#include "fp_d.def"
#endif
#undef FP
#endif
};
struct fp_result {
    uint32_t low;
    uint32_t high;
    uint32_t flags;
};
void collect_int(uint32_t *results);
void collect_fp(struct fp_result *results);
#endif
