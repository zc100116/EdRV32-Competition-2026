/* File: ops.c; min-soc-spec 7.2 items 3/12; execute identical Spike/DUT inputs.
 * Expected values are never computed here; gen_expected.py runs this on Spike.
 * Clock domain: clk_sys.
 */
#include "ops.h"

void collect_int(uint32_t *results)
{
    static const uint32_t inputs[6][2] = {
        {0, 0}, {0xffffffffu, 0}, {0x80000000u, 0xffffffffu},
        {0xffffffffu, 0xffffffffu}, {0x80000001u, 31}, {0x12340080u, 0x89abcdefu}
    };
    unsigned position = 0;
#define OP(name, instruction) \
    for (unsigned index = 0; index < 6; ++index) { \
        uint32_t value; \
        __asm__ volatile (instruction : "=r"(value) \
                          : "r"(inputs[index][0]), "r"(inputs[index][1])); \
        results[position++] = value; \
    }
#include "int_ops.def"
#undef OP
}

#if MIN_FMT != 0
#if MIN_FMT == 2
#define LOAD_INPUT "fld ft0, 0(%[ap])\nfld ft1, 0(%[bp])\nfld ft2, 0(%[cp])\n"
#define SAVE_RESULT "fsd ft3, 0(%[out])\n"
#else
#define LOAD_INPUT "flw ft0, 0(%[ap])\nflw ft1, 0(%[bp])\nflw ft2, 0(%[cp])\n"
#define SAVE_RESULT "fsw ft3, 0(%[out])\n"
#endif
#define RESULT_F value
#define RESULT_I ((uint64_t)integer_result)
void collect_fp(struct fp_result *results)
{
    unsigned position = 0;
#define FP(name, instruction, av, bv, cv, rm, kind) { \
        const uint64_t a = (av); \
        const uint64_t b = (bv); \
        const uint64_t c = (cv); \
        uint64_t value = 0; \
        uint32_t integer_result; \
        uint32_t flags; \
        __asm__ volatile ("csrw fcsr, %[round]\n" LOAD_INPUT instruction "\n" \
                          SAVE_RESULT "csrr %[flags], fflags" \
                          : [ir] "=&r"(integer_result), [flags] "=r"(flags) \
                          : [ap] "r"(&a), [bp] "r"(&b), [cp] "r"(&c), \
                            [out] "r"(&value), [iv] "r"((uint32_t)a), \
                            [round] "r"((rm) << 5) \
                          : "ft0", "ft1", "ft2", "ft3", "memory"); \
        uint64_t result = RESULT_##kind; \
        results[position].low = (uint32_t)result; \
        results[position].high = (uint32_t)(result >> 32); \
        results[position++].flags = flags; \
    }
#include "fp_s.def"
#if MIN_FMT == 2
#include "fp_d.def"
#endif
#undef FP
}
#else
void collect_fp(struct fp_result *results)
{
    (void)results;
}
#endif
