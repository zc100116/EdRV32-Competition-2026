/* File: main.c; min-soc-spec 7.1-7.3; unified SRAM board tests and LED result.
 * MIN_SIM only changes the four workload scales in min-soc-testplan section 2.
 * Clock domain: clk_sys.
 */
#include "board.h"
#include "ops.h"
#include "expected.h"
#include "cache.h"
#include "uart.h"
#include "gpio.h"
#include "clint.h"
#include "plic.h"
#include "sysctrl.h"

#ifdef MIN_SIM
#define DDR_BYTES (64u * 1024u)
#define STREAM_BYTES (64u * 1024u)
#else
#define DDR_BYTES (16u * 1024u * 1024u)
#define STREAM_BYTES (256u * 1024u)
#endif

volatile uint32_t trap_count;
volatile uint32_t trap_cause;
volatile uint32_t trap_pc;
volatile uint32_t trap_value;
volatile uint32_t irq_seen;
static unsigned passed;
static unsigned failed;
static uint16_t leds;
static uint32_t int_actual[INT_COUNT];
#if MIN_FMT != 0
static struct fp_result fp_actual[FP_COUNT];
#endif
static uint32_t dynamic_code[8] __attribute__((aligned(32)));
static uint64_t fp_memory[8] __attribute__((aligned(32)));
extern uint32_t __bss_end[];
extern uint32_t __stack_bottom[];
extern uint32_t __stack_top[];

void board_trap(void)
{
    uint32_t cause = READ_CSR(mcause);
    if (cause >> 31) {
        unsigned number = cause & 31u;
        irq_seen |= 1u << number;
        if (number == 3) clint_set_software_irq(0);
        if (number == 7) clint_set_compare(UINT64_MAX);
        if (number == 11) {
            unsigned source = plic_claim();
            irq_seen |= source << 16;
            if (source == EDRV32_PLIC_SOURCE_UART0) {
                (void)uart_getc();
                mmio_write32(EDRV32_UART0_BASE + UART_IRQ_STAT, UART_IRQ_RX_THRESH);
            }
            plic_complete(source);
        }
    } else {
        ++trap_count;
        trap_cause = cause;
        trap_pc = READ_CSR(mepc);
        trap_value = READ_CSR(mtval);
        WRITE_CSR(mepc, trap_pc + 4u);
    }
}

static void complete(unsigned number, const char *name, int result)
{
    print_test(number, name, result);
    if (result) ++passed;
    else ++failed;
    leds ^= 1u << 4;
    gpio_write(leds);
}

static int mem_sram(void)
{
    uint32_t words = (uint32_t)(__stack_bottom - __bss_end);
    ee_printf("  range 0x%08x-0x%08x words=%u\n", (uint32_t)(uintptr_t)__bss_end,
              (uint32_t)(uintptr_t)__stack_bottom, words);
    for (unsigned invert = 0; invert < 2; ++invert) {
        uint64_t begin = board_cycles();
        for (volatile uint32_t *p = __bss_end; p < __stack_bottom; ++p) {
            *p = (uint32_t)(uintptr_t)p ^ (invert ? UINT32_MAX : 0);
        }
        for (volatile uint32_t *p = __bss_end; p < __stack_bottom; ++p) {
            uint32_t expected = (uint32_t)(uintptr_t)p ^ (invert ? UINT32_MAX : 0);
            if (!compare("SRAM", expected, *p)) return 0;
        }
        print_rate(invert ? "inverted address pass" : "address pass", words * 2u,
                   board_cycles() - begin);
    }
    return 1;
}

/* March C-: w0; up(r0,w1); up(r1,w0); down(r0,w1); down(r1,w0); r0. */
static int march(const char *label, volatile uint32_t *memory, unsigned words)
{
    ee_printf("  %s: base=0x%08x words=%u\n", label, (uint32_t)(uintptr_t)memory, words);
    uint64_t begin = board_cycles();
    for (unsigned i = 0; i < words; ++i) memory[i] = 0;
    ee_printf("  %s: element 0 (w0) done\n", label);
    for (unsigned phase = 0; phase < 4; ++phase) {
        uint32_t expected = (phase & 1u) ? UINT32_MAX : 0;
        for (unsigned i = 0; i < words; ++i) {
            unsigned index = phase < 2 ? i : words - 1u - i;
            if (!compare("March C-", expected, memory[index])) return 0;
            memory[index] = ~expected;
        }
        ee_printf("  %s: element %u done\n", label, phase + 1u);
    }
    for (unsigned i = 0; i < words; ++i) {
        if (!compare("March C- final", 0, memory[i])) return 0;
    }
    print_rate(label, words * 10u, board_cycles() - begin);
    return 1;
}

static int mem_ddr(void)
{
    cache_clean_invalidate(EDRV32_DDR_BASE, DDR_BYTES);
    if (!march("uncached March C-", (volatile uint32_t *)EDRV32_DDR_UNCACHED_BASE,
               DDR_BYTES / 4)) return 0;
    if (!march("cached March C-", (volatile uint32_t *)EDRV32_DDR_BASE, DDR_BYTES / 4)) {
        return 0;
    }
    uint64_t begin = board_cycles();
    cache_clean(EDRV32_DDR_BASE, DDR_BYTES);
    ee_printf("  range clean %u bytes: time_us=%u\n", DDR_BYTES, board_us(board_cycles() - begin));
    volatile uint32_t *uncached = (volatile uint32_t *)EDRV32_DDR_UNCACHED_BASE;
    begin = board_cycles();
    for (unsigned i = 0; i < DDR_BYTES / 4; ++i) {
        if (!compare("DDR clean", 0, uncached[i])) return 0;
    }
    print_rate("uncached verify", DDR_BYTES / 4, board_cycles() - begin);
    return 1;
}

static const char *const int_names[] = {
#define OP(name, instruction) #name,
#include "int_ops.def"
#undef OP
};

int test_int(void)
{
    collect_int(int_actual);
    unsigned mismatches = 0;
    for (unsigned i = 0; i < INT_COUNT; ++i) {
        if (!compare("int_ops vector", expected_int[i], int_actual[i])) {
            ee_printf("  MISMATCH %s input%u: expected=0x%08x actual=0x%08x\n",
                      int_names[i / 6u], i % 6u, expected_int[i], int_actual[i]);
            ++mismatches;
        }
    }
    ee_printf("  ops=%u vectors=%u mismatches=%u\n", INT_COUNT / 6u, INT_COUNT, mismatches);
    return mismatches == 0;
}

static int check_probe(const char *name, uintptr_t (*execute)(uintptr_t), uintptr_t address,
                       uint32_t cause, unsigned value_kind)
{
    ee_printf("  probe %s: run\n", name);
    trap_count = 0;
    uintptr_t pc = execute(address);
    uint32_t expected = value_kind == 1 ? *(const uint32_t *)pc :
        value_kind == 2 ? (uint32_t)pc : value_kind == 3 ? (uint32_t)address :
        value_kind == 4 ? (uint32_t)pc + 2u : 0;
    int pass = compare("trap count", 1, trap_count);
    pass &= compare("mcause", cause, trap_cause);
    pass &= compare("mepc", (uint32_t)pc, trap_pc);
    pass &= compare("mtval", expected, trap_value);
    ee_printf("  probe %s: traps=%u mcause=%u mepc=0x%08x mtval=0x%08x %s\n", name,
              trap_count, trap_cause, trap_pc, trap_value, pass ? "OK" : "FAIL");
    return pass;
}

static int csr_counters(void)
{
    uint64_t cycles = board_cycles();
    uint64_t instret = board_instret();
    __asm__ volatile (".rept 32\naddi t0, t0, 1\n.endr" ::: "t0");
    uint64_t cycles_after = board_cycles();
    uint64_t instret_after = board_instret();
    ee_printf("  32 addi: mcycle +%u minstret +%u\n", (uint32_t)(cycles_after - cycles),
              (uint32_t)(instret_after - instret));
    int pass = check("mcycle increases", 1, cycles_after > cycles);
    pass &= check("minstret increases", 1, instret_after > instret);
    static const unsigned events[] = {4, 9, 11, 12, 13, 14, 16};
    for (unsigned e = 0; e < sizeof(events) / sizeof(events[0]); ++e) {
        ee_printf("  HPM event %u: run\n", events[e]);
        WRITE_CSR(mcountinhibit, 0x78u);
        WRITE_CSR(mhpmevent3, events[e]);
        WRITE_CSR(mhpmevent4, events[e]);
        WRITE_CSR(mhpmevent5, events[e]);
        WRITE_CSR(mhpmevent6, events[e]);
        WRITE_CSR(mhpmcounter3, 0);
        WRITE_CSR(mhpmcounter4, 0);
        WRITE_CSR(mhpmcounter5, 0);
        WRITE_CSR(mhpmcounter6, 0);
        cache_clean_invalidate(EDRV32_DDR_BASE, 64);
        WRITE_CSR(mcountinhibit, 0);
        /* Cold I/D misses, a load-use dependency, control changes and device wait.
         * The JALR target alternates every iteration, so the BTB's last target is
         * always wrong and event 16 counts even after the loop exit is learned. */
        __asm__ volatile ("fence.i\nli t0, 17\nla t3, 2f\nla t4, 3f\n1:\n"
                          "lw t1, 0(%0)\nadd t1, t1, t1\n"
                          "lw t2, 0(%1)\njalr zero, 0(t3)\n"
                          "2:\nmv t5, t3\nmv t3, t4\nmv t4, t5\nj 4f\n"
                          "3:\nmv t5, t3\nmv t3, t4\nmv t4, t5\n"
                          "4:\naddi t0, t0, -1\nbnez t0, 1b"
                          :: "r"(EDRV32_DDR_BASE), "r"(EDRV32_SYSCTRL_BASE + SYSCTRL_ID)
                          : "t0", "t1", "t2", "t3", "t4", "t5", "memory");
        WRITE_CSR(mcountinhibit, 0x78u);
        uint32_t values[] = {READ_CSR(mhpmcounter3), READ_CSR(mhpmcounter4),
                             READ_CSR(mhpmcounter5), READ_CSR(mhpmcounter6)};
        ee_printf("  HPM event %u: hpm3=%u hpm4=%u hpm5=%u hpm6=%u\n", events[e], values[0],
                  values[1], values[2], values[3]);
        for (unsigned counter = 0; counter < 4; ++counter) {
            if (!compare("HPM event increments", 1, values[counter] != 0)) {
                pass = 0;
            }
        }
    }
    WRITE_CSR(mcountinhibit, 0);
    pass &= check_probe("readonly", probe_readonly, 0, 2, 1);
    return pass;
}

static int exceptions(void)
{
    int pass = check_probe("illegal", probe_illegal, 0, 2, 1);
    pass &= check_probe("load", probe_load, EDRV32_SRAM_BASE + 1, 4, 3);
    pass &= check_probe("store", probe_store, EDRV32_SRAM_BASE + 2, 6, 3);
    pass &= check_probe("ecall", probe_ecall, 0, 11, 0);
    pass &= check_probe("ebreak", probe_ebreak, 0, 3, 2);
    pass &= check_probe("jalr", probe_jalr, 0, 0, 4);
    return pass;
}

static int irq_timer(void)
{
    clint_set_compare(UINT64_MAX);
    irq_seen = 0;
    WRITE_CSR(mie, (1u << 7) | (1u << 3));
    __asm__ volatile ("csrc mstatus, %0" :: "r"(8));
    clint_set_software_irq(1);
    ee_printf("  msip=1, mstatus.MIE=0: wfi\n");
    __asm__ volatile ("wfi");
    int pass = check("MIE masks trap", 0, irq_seen);
    pass &= check("MSIP pending", 1, (READ_CSR(mip) & (1u << 3)) != 0);
    ee_printf("  mstatus.MIE=1: wait for software IRQ\n");
    __asm__ volatile ("csrs mstatus, %0" :: "r"(8));
    while (!(irq_seen & (1u << 3))) {}
    pass &= check("software IRQ", 1u << 3, irq_seen);
    irq_seen = 0;
    ee_printf("  mtimecmp=mtime+4096: wfi\n");
    uint64_t begin = board_cycles();
    clint_set_compare(clint_time() + 4096u);
    __asm__ volatile ("wfi");
    uint64_t woke = board_cycles() - begin;
    pass &= check("timer WFI IRQ", 1u << 7, irq_seen);
    ee_printf("  timer wake after %u cycles\n", (uint32_t)woke);
    __asm__ volatile ("csrc mstatus, %0" :: "r"(8));
    WRITE_CSR(mie, 0);
    return pass;
}

static int irq_plic(void)
{
    irq_seen = 0;
    plic_set_priority(EDRV32_PLIC_SOURCE_UART0, 1);
    plic_set_threshold(0);
    plic_set_enable(1u << EDRV32_PLIC_SOURCE_UART0);
    mmio_write32(EDRV32_UART0_BASE + UART_RX_THRESH, 1);
    mmio_write32(EDRV32_UART0_BASE + UART_IRQ_EN, UART_IRQ_RX_THRESH);
    WRITE_CSR(mie, 1u << 11);
    ee_printf("INPUT irq_plic: send one character within 5 s\n");
    uint64_t until = clint_time() + (uint64_t)sysctrl_read(SYSCTRL_CLK_SYS_HZ) * 5u;
    __asm__ volatile ("csrs mstatus, %0" :: "r"(8));
    while (!irq_seen && clint_time() < until) {}
    __asm__ volatile ("csrc mstatus, %0" :: "r"(8));
    WRITE_CSR(mie, 0);
    mmio_write32(EDRV32_UART0_BASE + UART_IRQ_EN, 0);
    plic_set_enable(0);
    if (!irq_seen) return -1;
    return check("PLIC UART claim", (1u << 11) | (EDRV32_PLIC_SOURCE_UART0 << 16),
                   irq_seen);
}

static uint32_t stream_value(unsigned index)
{
    return 0xa55a1234u ^ (index * 0x10201u);
}

static int cache_stream(void)
{
    volatile uint32_t *cached = (volatile uint32_t *)EDRV32_DDR_BASE;
    volatile uint32_t *uncached = (volatile uint32_t *)EDRV32_DDR_UNCACHED_BASE;
    unsigned words = STREAM_BYTES / 4;
    uint64_t begin = board_cycles();
    for (unsigned i = 0; i < words; ++i) cached[i] = stream_value(i);
    print_rate("sequential write", words, board_cycles() - begin);
    begin = board_cycles();
    for (unsigned i = 7; i + 1 < words; i += 8) {
        if (!compare("cross-line low", stream_value(i), cached[i])) return 0;
        if (!compare("cross-line high", stream_value(i + 1), cached[i + 1])) return 0;
    }
    print_rate("cross-line read", words / 4u, board_cycles() - begin);
    begin = board_cycles();
    for (unsigned i = words; i-- > 0;) {
        if (!compare("reverse", stream_value(i), cached[i])) return 0;
    }
    print_rate("reverse read", words, board_cycles() - begin);
    begin = board_cycles();
    for (unsigned line = 0; line < 4096; line += 8) {
        for (unsigned i = line; i < words; i += 4096) {
            if (!compare("16 KiB conflict", stream_value(i), cached[i])) return 0;
        }
    }
    print_rate("16 KiB stride conflict read", words / 8u, board_cycles() - begin);
    begin = board_cycles();
    cache_clean(EDRV32_DDR_BASE, STREAM_BYTES);
    ee_printf("  range clean %u bytes: time_us=%u\n", STREAM_BYTES,
              board_us(board_cycles() - begin));
    begin = board_cycles();
    for (unsigned i = 0; i < words; ++i) {
        if (!compare("stream uncached", stream_value(i), uncached[i])) return 0;
    }
    print_rate("uncached verify", words, board_cycles() - begin);
    return 1;
}

static int cache_maint(void)
{
    volatile uint32_t *cached = (volatile uint32_t *)EDRV32_DDR_BASE;
    volatile uint32_t *uncached = (volatile uint32_t *)EDRV32_DDR_UNCACHED_BASE;
    cache_clean_invalidate(EDRV32_DDR_BASE, 32);
    uncached[0] = 0x11111111u;
    cached[0] = 0x22222222u;
    cache_clean(EDRV32_DDR_BASE, 32);
    int pass = check("range clean", 0x22222222u, uncached[0]);
    cached[0] = 0x33333333u;
    cache_invalidate(EDRV32_DDR_BASE, 32);
    pass &= check("invalidate drops dirty", 0x22222222u, uncached[0]);
    pass &= check("invalidate refills", 0x22222222u, cached[0]);
    cached[0] = 0x44444444u;
    cache_clean_invalidate(EDRV32_DDR_BASE, 32);
    pass &= check("range clean invalidate", 0x44444444u, uncached[0]);
    uncached[0] = 0x55555555u;
    pass &= check("clean invalidate refills", 0x55555555u, cached[0]);
    cached[0] = 0x66666666u;
    cache_clean_all();
    pass &= check("all clean", 0x66666666u, uncached[0]);
    return pass;
}

static int fence_i(void)
{
    volatile uint32_t *code = dynamic_code;
    code[0] = 0x00100513u;
    code[1] = 0x00008067u;
    __asm__ volatile ("fence.i" ::: "memory");
    int (*execute)(void) = (int (*)(void))(uintptr_t)dynamic_code;
    int pass = check("old code", 1, (uint32_t)execute());
    code[0] = 0x00200513u;
    __asm__ volatile ("fence.i" ::: "memory");
    pass &= check("FENCE.I new code", 2, (uint32_t)execute());
    return pass;
}

static int fp_none(void)
{
    uintptr_t address = (uintptr_t)fp_memory;
    int pass = check_probe("fadd", probe_fadd, 0, 2, 1);
    pass &= check_probe("fmul", probe_fmul, 0, 2, 1);
    pass &= check_probe("flw", probe_flw, address, 2, 1);
    pass &= check_probe("dadd", probe_dadd, 0, 2, 1);
    pass &= check_probe("dmul", probe_dmul, 0, 2, 1);
    pass &= check_probe("fld", probe_fld, address, 2, 1);
    return pass;
}

int test_fp(void)
{
    int pass = 1;
#if MIN_FMT != 0
    collect_fp(fp_actual);
    unsigned mismatches = 0;
    for (unsigned i = 0; i < FP_COUNT; ++i) {
        int match = compare("fp low", expected_fp[i].low, fp_actual[i].low);
        match &= compare("fp high", expected_fp[i].high, fp_actual[i].high);
        match &= compare("fflags", expected_fp[i].flags, fp_actual[i].flags);
        if (!match) {
            ee_printf("  MISMATCH fp[%u]: expected=0x%08x_%08x/%x actual=0x%08x_%08x/%x\n", i,
                      expected_fp[i].high, expected_fp[i].low, expected_fp[i].flags,
                      fp_actual[i].high, fp_actual[i].low, fp_actual[i].flags);
            ++mismatches;
            pass = 0;
        }
    }
    ee_printf("  vectors=%u mismatches=%u (order: fp_s.def then fp_d.def)\n", FP_COUNT,
              mismatches);
#if MIN_FMT == 1
    pass &= check_probe("dadd", probe_dadd, 0, 2, 1);
    pass &= check_probe("dmul", probe_dmul, 0, 2, 1);
    pass &= check_probe("fld", probe_fld, (uintptr_t)fp_memory, 2, 1);
#else
    /* Both 32-bit beats at offsets 0/8/16/24, and 4B-but-not-8B alignment traps. */
    for (unsigned i = 0; i < 4; ++i) {
        uint64_t expected = 0x3ff123456789abcdull + i;
        fp_memory[i] = expected;
        volatile uint64_t *destination = &fp_memory[i + 4];
        __asm__ volatile ("fld ft0, 0(%1)\nfsd ft0, 0(%0)"
                          :: "r"(destination), "r"(&fp_memory[i]) : "ft0", "memory");
        uint64_t actual = *destination;
        pass &= check("FLD/FSD low", (uint32_t)expected, (uint32_t)actual);
        pass &= check("FLD/FSD high", (uint32_t)(expected >> 32),
                        (uint32_t)(actual >> 32));
    }
    pass &= check_probe("fld", probe_fld, (uintptr_t)fp_memory + 4, 4, 3);
    pass &= check_probe("fsd", probe_fsd, (uintptr_t)fp_memory + 4, 6, 3);
#endif
    WRITE_CSR(fcsr, 0);
#endif
    return pass;
}

/* Stack high-water mark for the 4 KiB stack reserve (min-soc-spec 7.1). */
static void paint_stack(void)
{
    uintptr_t sp;
    __asm__ volatile ("mv %0, sp" : "=r"(sp));
    for (volatile uint32_t *p = __stack_bottom; (uintptr_t)p < sp - 256u; ++p) *p = 0x5a5aa5a5u;
}

static uint32_t stack_used(void)
{
    volatile uint32_t *p = __stack_bottom;
    while (p < __stack_top && *p == 0x5a5aa5a5u) ++p;
    return (uint32_t)((uintptr_t)__stack_top - (uintptr_t)p);
}

int main(void)
{
    paint_stack();
    WRITE_CSR(mie, 0);
    __asm__ volatile ("csrc mstatus, %0" :: "r"(8));
    WRITE_CSR(mtvec, (uintptr_t)trap_entry);
    uart_init();
    uint32_t hz = sysctrl_read(SYSCTRL_CLK_SYS_HZ);
    uart_set_baud(hz, 115200);
    gpio_set_output_enable((1u << 4) | (1u << 5) | (1u << 6));
    gpio_write(0);
    const char *format = MIN_FMT == 0 ? "NONE" : MIN_FMT == 1 ? "F" : "FD";
    ee_printf("MIN-SOC CPU2 W%u %s CLK_SYS_HZ=%u CHIP_ID=0x%08x\n",
              MIN_WIDTH, format, hz, sysctrl_read(SYSCTRL_CHIP_ID));
    uint32_t expected_misa = MIN_FMT == 0 ? 0 : MIN_FMT == 1 ? 0x20u : 0x28u;
    uint32_t actual_misa = READ_CSR(misa) & 0x28u;
    if (expected_misa != actual_misa) {
        compare("misa F/D", expected_misa, actual_misa);
        complete(0, "config", 0);
    }
#if MIN_FMT != 0
    __asm__ volatile ("csrs mstatus, %0" :: "r"(0x2000));
    WRITE_CSR(fcsr, 0);
#endif
    begin_test(1, "mem_sram");
    complete(1, "mem_sram", mem_sram());
    begin_test(2, "mem_ddr");
    complete(2, "mem_ddr", mem_ddr());
    begin_test(3, "int_ops");
    complete(3, "int_ops", test_int());
    begin_test(4, "csr_counters");
    complete(4, "csr_counters", csr_counters());
    begin_test(5, "exceptions");
    complete(5, "exceptions", exceptions());
    begin_test(6, "irq_timer");
    complete(6, "irq_timer", irq_timer());
    begin_test(7, "irq_plic");
    int plic = irq_plic();
    if (plic < 0) {
        ee_printf("TEST 7 irq_plic SKIP no input\n");
        leds ^= 1u << 4;
        gpio_write(leds);
    } else complete(7, "irq_plic", plic);
    begin_test(8, "cache_stream");
    complete(8, "cache_stream", cache_stream());
    begin_test(9, "cache_maint");
    complete(9, "cache_maint", cache_maint());
    begin_test(10, "fence_i");
    complete(10, "fence_i", fence_i());
    if (MIN_FMT == 0) {
        begin_test(11, "fp_none");
        complete(11, "fp_none", fp_none());
    } else {
        begin_test(12, "fp_ops");
        complete(12, "fp_ops", test_fp());
    }
    begin_test(13, "coremark");
    ee_printf("  official CoreMark output follows after about %u s without output\n",
              MIN_WIDTH == 1 ? 17u : 11u);
    (void)coremark_main();
    print_perf("coremark", perf_cycles, perf_instret);
    {
        /* The official Iterations/Sec divides by whole seconds; this is the exact score. */
        uint64_t hz = sysctrl_read(SYSCTRL_CLK_SYS_HZ);
        uint64_t score = (uint64_t)COREMARK_ITERATIONS * hz * 1000u / perf_cycles;
        uint64_t per_mhz = (uint64_t)COREMARK_ITERATIONS * 1000000000u / perf_cycles;
        ee_printf("SCORE coremark iterations_per_s=%u.%03u coremark_per_mhz=%u.%03u "
                  "clk_mhz=%u\n", (unsigned)(score / 1000u), (unsigned)(score % 1000u),
                  (unsigned)(per_mhz / 1000u), (unsigned)(per_mhz % 1000u),
                  (unsigned)(hz / 1000000u));
    }
    int coremark = check("CoreMark validated", 1, coremark_valid);
    coremark &= check("CoreMark errors", 0, coremark_errors);
    complete(13, "coremark", coremark);
    if (MIN_FMT != 0) {
        begin_test(14, "fp_perf");
        complete(14, "fp_perf", test_fp_perf());
    }
    ee_printf("  stack_used=%u of %u bytes\n", stack_used(),
              (uint32_t)((uintptr_t)__stack_top - (uintptr_t)__stack_bottom));
    ee_printf("SUMMARY pass=%u fail=%u\n", passed, failed);
    leds |= failed ? 1u << 6 : 1u << 5;
    gpio_write(leds);
    return failed ? 1 : 0;
}
