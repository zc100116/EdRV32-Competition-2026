/* File: console.c; min-soc-spec 7.1, 7.4; UART output and CoreMark timing.
 * Official CoreMark output is retained and its validation status is observed.
 * Clock domain: clk_sys.
 */
#include <stdarg.h>
#include "board.h"
#include "uart.h"
#include "sysctrl.h"
#include "edrv32.h"

unsigned coremark_valid;
unsigned coremark_errors;
uint64_t perf_cycles;
uint64_t perf_instret;
static uint64_t begin_cycles;
static uint64_t begin_instret;
static const char *failure_check;
static uint32_t failure_expected;
static uint32_t failure_actual;

uint64_t board_cycles(void)
{
    uint32_t high;
    uint32_t low;
    uint32_t again;
    do {
        high = READ_CSR(mcycleh);
        low = READ_CSR(mcycle);
        again = READ_CSR(mcycleh);
    } while (high != again);
    return ((uint64_t)high << 32) | low;
}

uint64_t board_instret(void)
{
    uint32_t high;
    uint32_t low;
    uint32_t again;
    do {
        high = READ_CSR(minstreth);
        low = READ_CSR(minstret);
        again = READ_CSR(minstreth);
    } while (high != again);
    return ((uint64_t)high << 32) | low;
}

void start_time(void)
{
    begin_instret = board_instret();
    begin_cycles = board_cycles();
}

void stop_time(void)
{
    perf_cycles = board_cycles() - begin_cycles;
    perf_instret = board_instret() - begin_instret;
}

uint64_t get_time(void)
{
    return perf_cycles;
}

uint32_t time_in_secs(uint64_t ticks)
{
    return (uint32_t)(ticks / sysctrl_read(SYSCTRL_CLK_SYS_HZ));
}

static void putchar_uart(char value)
{
    if (value == '\n') uart_putc('\r');
    uart_putc((uint8_t)value);
}

static int number(uint64_t value, unsigned base, unsigned width, char pad)
{
    const char digits[] = "0123456789abcdef";
    char buffer[64];
    unsigned length = 0;
    int count = 0;
    do {
        buffer[length++] = digits[value % base];
        value /= base;
    } while (value != 0);
    while (width > length) {
        putchar_uart(pad);
        --width;
        ++count;
    }
    while (length != 0) {
        putchar_uart(buffer[--length]);
        ++count;
    }
    return count;
}

static int format_uart(const char *format, va_list args)
{
    int count = 0;
    while (*format != '\0') {
        if (*format != '%') {
            putchar_uart(*format++);
            ++count;
            continue;
        }
        ++format;
        char pad = ' ';
        unsigned width = 0;
        if (*format == '0') {
            pad = '0';
            ++format;
        }
        while (*format >= '0' && *format <= '9') width = width * 10u + (*format++ - '0');
        unsigned longs = 0;
        while (*format == 'l') {
            ++longs;
            ++format;
        }
        switch (*format++) {
        case 's': {
            const char *value = va_arg(args, const char *);
            while (*value != '\0') {
                putchar_uart(*value++);
                ++count;
            }
            break;
        }
        case 'd': {
            int32_t value = longs ? va_arg(args, long) : va_arg(args, int);
            uint32_t magnitude = (uint32_t)value;
            if (value < 0) {
                putchar_uart('-');
                ++count;
                magnitude = 0u - magnitude;
                if (width) --width;
            }
            count += number(magnitude, 10, width, pad);
            break;
        }
        case 'u':
        case 'x': {
            unsigned base = format[-1] == 'u' ? 10u : 16u;
            uint64_t value = longs == 2 ? va_arg(args, unsigned long long) :
                longs ? va_arg(args, unsigned long) : va_arg(args, unsigned int);
            count += number(value, base, width, pad);
            break;
        }
        case '%': putchar_uart('%'); ++count; break;
        }
    }
    return count;
}

int ee_printf(const char *format, ...)
{
    va_list args;
    va_start(args, format);
    int count = format_uart(format, args);
    va_end(args);
    return count;
}

static int begins(const char *text, const char *prefix)
{
    while (*prefix && *text == *prefix) {
        ++text;
        ++prefix;
    }
    return *prefix == '\0';
}

int coremark_printf(const char *format, ...)
{
    if (begins(format, "Correct operation validated.")) coremark_valid = 1;
    if (begins(format, "ERROR!") || begins(format, "[%u]ERROR!") ||
        begins(format, "Errors detected") || begins(format, "Cannot validate")) {
        ++coremark_errors;
    }
    va_list args;
    va_start(args, format);
    int count = format_uart(format, args);
    va_end(args);
    return count;
}

void print_perf(const char *name, uint64_t cycles, uint64_t instret)
{
    ee_printf("PERF %s cycles=%llu instret=%llu\n", name,
              (unsigned long long)cycles, (unsigned long long)instret);
}

int compare(const char *name, uint32_t expected, uint32_t actual)
{
    if (expected == actual) return 1;
    if (!failure_check) {
        failure_check = name;
        failure_expected = expected;
        failure_actual = actual;
    }
    return 0;
}

void print_test(unsigned number, const char *name, int pass)
{
    if (pass) ee_printf("TEST %u %s PASS\n", number, name);
    else ee_printf("TEST %u %s FAIL expected=0x%08x actual=0x%08x check=%s\n",
                   number, name, failure_expected, failure_actual, failure_check);
    failure_check = NULL;
}

_Noreturn void edrv32_exit(int status)
{
    uart_drain();
    sysctrl_write(SYSCTRL_SIM_EXIT, (uint32_t)status);
    for (;;) __asm__ volatile ("wfi");
}
