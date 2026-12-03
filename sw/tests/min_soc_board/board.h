/* File: board.h; min-soc-spec 7; unified board test interfaces; clock: clk_sys. */
#ifndef MIN_SOC_BOARD_H
#define MIN_SOC_BOARD_H
#include <stdint.h>
#include <stddef.h>
#include "min_soc_map.h"
#define READ_CSR(name) ({ uint32_t v; __asm__ volatile ("csrr %0, " #name : "=r"(v)); v; })
#define WRITE_CSR(name, value) __asm__ volatile ("csrw " #name ", %0" :: "r"(value))

int ee_printf(const char *format, ...);
int coremark_printf(const char *format, ...);
extern unsigned coremark_valid;
extern unsigned coremark_errors;
uint64_t board_cycles(void);
uint64_t board_instret(void);
void start_time(void);
void stop_time(void);
uint64_t get_time(void);
extern uint64_t perf_cycles;
extern uint64_t perf_instret;
void print_perf(const char *name, uint64_t cycles, uint64_t instret);
int compare(const char *name, uint32_t expected, uint32_t actual);
void print_test(unsigned number, const char *name, int pass);
uint32_t board_us(uint64_t cycles);
int check(const char *name, uint32_t expected, uint32_t actual);
void print_rate(const char *label, uint32_t accesses, uint64_t cycles);
void begin_test(unsigned number, const char *name);
int test_int(void);
int test_fp(void);
int test_fp_perf(void);
int coremark_main(void);
void trap_entry(void);
void board_trap(void);
extern volatile uint32_t trap_count;
extern volatile uint32_t trap_cause;
extern volatile uint32_t trap_pc;
extern volatile uint32_t trap_value;
extern volatile uint32_t irq_seen;
uintptr_t probe_illegal(uintptr_t address);
uintptr_t probe_load(uintptr_t address);
uintptr_t probe_store(uintptr_t address);
uintptr_t probe_ecall(uintptr_t address);
uintptr_t probe_ebreak(uintptr_t address);
uintptr_t probe_jalr(uintptr_t address);
uintptr_t probe_readonly(uintptr_t address);
uintptr_t probe_fadd(uintptr_t address);
uintptr_t probe_fmul(uintptr_t address);
uintptr_t probe_flw(uintptr_t address);
uintptr_t probe_dadd(uintptr_t address);
uintptr_t probe_dmul(uintptr_t address);
uintptr_t probe_fld(uintptr_t address);
uintptr_t probe_fsd(uintptr_t address);
#endif
