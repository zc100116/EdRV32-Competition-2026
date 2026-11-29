/* gpu2_emu.c — gpu-v2-spec v0.33 + G-M07 §§2–6, Python model/v2 arithmetic port.
 * Exact integer FP32, source48 and ordered DDR rendering. No clock domain.
 */
#include "gpu2_emu.h"
#include <inttypes.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef __int128 I;
typedef unsigned __int128 U;
typedef struct { I m; int e; } BF;
typedef struct { int64_t x, y; } XY;
typedef struct { I s, gx, gy; int e; } Plane;
typedef struct {
    uint32_t o[7][4];
    unsigned present;
    uint32_t address;
    int allocated;
    XY screen;
} Vertex;
typedef struct { uint32_t address, state, items[15]; int count, has_state; } Tail;
typedef struct {
    uint32_t target[8], va, ca, next;
    int width, height, columns, count;
    Tail *tails;
} Frame;
struct gpu2_emu {
    uint8_t *ddr;
    size_t bytes;
    uint32_t ctrl, irq_en, irq_stat, err_code, desc_base, desc_count;
    uint32_t done_count, retired_frame, fence_seq, slots[2];
    uint32_t pending[2][2], state[32], pixel_address, target_address, command_index;
    int error, pending_count, slot;
    uint64_t program[1024];
    uint32_t constants[128][4];
    Frame *frames[2];
};

static int imin(int a, int b) { return a < b ? a : b; }
static int imax(int a, int b) { return a > b ? a : b; }
static I magnitude(I v) { return v < 0 ? -v : v; }
static int length64(uint64_t v)
{
    int n = 0;
    if (v >> 32) { v >>= 32; n += 32; }
    if (v >> 16) { v >>= 16; n += 16; }
    if (v >> 8) { v >>= 8; n += 8; }
    if (v >> 4) { v >>= 4; n += 4; }
    if (v >> 2) { v >>= 2; n += 2; }
    if (v >> 1) { v >>= 1; ++n; }
    return n + (v != 0);
}
static int length(U v)
{
    uint64_t hi = (uint64_t)(v >> 64), lo = (uint64_t)v;
    return hi ? 64 + length64(hi) : length64(lo);
}
static I shift(I m, int n)
{
    if (!m) return 0;
    U v = (U)magnitude(m);
    if (n <= 0) v <<= -n;
    else if (n > 128) v = 0;
    else if (n == 128) v = v >> 127;
    else v = (v >> n) + ((v >> (n - 1)) & 1);
    return m < 0 ? -(I)v : (I)v;
}
static I even(I m, int n)
{
    if (n <= 0) return m * ((I)1 << -n);
    if (n > 128) return 0;
    U v = (U)magnitude(m), q = n == 128 ? 0 : v >> n;
    U half = (U)1 << (n - 1), r = v & (half | (half - 1));
    q += r > half || (r == half && (q & 1));
    return m < 0 ? -(I)q : (I)q;
}
static BF finite(uint32_t w)
{
    int e = (w >> 23) & 255;
    I m = (w & 0x7fffff) | (e ? 0x800000 : 0);
    return (BF){w >> 31 ? -m : m, (e ? e : 1) - 150};
}

/* Exact FP32 FMA needs 426 significant positions when exponents differ most.
 * Sixteen limbs also hold exact dyadic PolygonOffset sums before final R.
 */
typedef struct { uint64_t v[16]; int sign; } Big;
static Big big(I m, int n)
{
    Big a = {{0}, m < 0};
    U u = (U)magnitude(m);
    for (int i = 0; i < 128; ++i)
        if ((u >> i) & 1) a.v[(i + n) / 64] |= UINT64_C(1) << ((i + n) % 64);
    return a;
}
static int big_length(Big a)
{
    for (int i = 15; i >= 0; --i)
        if (a.v[i]) return i * 64 + length64(a.v[i]);
    return 0;
}
static int big_compare(Big a, Big b)
{
    for (int i = 15; i >= 0; --i)
        if (a.v[i] != b.v[i]) return a.v[i] > b.v[i] ? 1 : -1;
    return 0;
}
static Big big_add(Big a, Big b)
{
    if (a.sign == b.sign) {
        U carry = 0;
        for (int i = 0; i < 16; ++i) {
            carry += (U)a.v[i] + b.v[i];
            a.v[i] = (uint64_t)carry;
            carry >>= 64;
        }
    } else {
        if (big_compare(a, b) < 0) { Big t = a; a = b; b = t; }
        U borrow = 0;
        for (int i = 0; i < 16; ++i) {
            U sub = (U)b.v[i] + borrow;
            borrow = (U)a.v[i] < sub;
            a.v[i] -= (uint64_t)sub;
        }
    }
    return a;
}
static int big_bit(Big a, int n)
{
    return n >= 0 && n < 1024 ? (int)(a.v[n / 64] >> (n % 64) & 1) : 0;
}
static U big_round(Big a, int n, int rne)
{
    U q = 0;
    for (int i = 0; i < 128; ++i) q |= (U)big_bit(a, n + i) << i;
    if (n > 0 && big_bit(a, n - 1)) {
        int tail = 0;
        for (int i = 0; i < n - 1; ++i) tail |= big_bit(a, i);
        if (!rne || tail || (q & 1)) ++q;
    }
    return q;
}
static uint32_t big_pack(Big a, int exponent, int zero_sign)
{
    int len = big_length(a);
    if (!len) return (uint32_t)zero_sign << 31;
    int top = len - 1 + exponent;
    U m = big_round(a, top < -126 ? -149 - exponent : len - 24, 1);
    if (top < -126) return (uint32_t)a.sign << 31 | (uint32_t)m;
    if (m == (1 << 24)) { m >>= 1; ++top; }
    if (top > 127) return (uint32_t)a.sign << 31 | 0x7f800000;
    return (uint32_t)a.sign << 31 | (uint32_t)(top + 127) << 23 | ((uint32_t)m & 0x7fffff);
}
static uint32_t pack(I m, int e, int zs) { return big_pack(big(m, 0), e, zs); }
static int is_nan(uint32_t w) { return (w & 0x7fffffff) > 0x7f800000; }
static int is_inf(uint32_t w) { return (w & 0x7fffffff) == 0x7f800000; }
static uint32_t fma32(uint32_t a, uint32_t b, uint32_t c)
{
    unsigned ps = (a ^ b) >> 31;
    if (is_nan(a) || is_nan(b) || is_nan(c)) return 0x7fc00000;
    if ((is_inf(a) && !(b & 0x7fffffff)) || (is_inf(b) && !(a & 0x7fffffff)))
        return 0x7fc00000;
    if (is_inf(a) || is_inf(b))
        return is_inf(c) && (c >> 31) != ps ? 0x7fc00000 : ps << 31 | 0x7f800000;
    if (is_inf(c)) return c;
    BF x = finite(a), y = finite(b), z = finite(c);
    int ep = x.e + y.e, e = imin(ep, z.e);
    Big total = big_add(big(x.m * y.m, ep - e), big(z.m, z.e - e));
    return big_pack(total, e, ps == c >> 31 ? (int)ps : 0);
}
static uint32_t mul32(uint32_t a, uint32_t b)
{ return fma32(a, b, (a ^ b) & 0x80000000); }
static uint32_t add32(uint32_t a, uint32_t b) { return fma32(a, 0x3f800000, b); }
static uint32_t scale32(uint32_t w, int p)
{ BF a = finite(w); return pack(a.m, a.e + p, w >> 31); }

#include "tables.inc"

static uint32_t sfu(int op, uint32_t w)
{
    uint32_t m = 0, y;
    int e = 0;
    if (op != 13) {
        if (!(w & 0x7fffffff))
            return op == 10 ? (w & 0x80000000) | 0x7f800000 :
                   op == 11 ? 0x7f800000 : 0xff800000;
        BF a = finite(w & 0x7fffffff);
        int k = length((U)a.m) - 1;
        m = pack(a.m, -k, 0);
        e = a.e + k;
    }
    if (op == 10) {
        y = RCP[(m & 0x7fffff) >> 17];
        for (int i = 0; i < 2; ++i)
            y = fma32(y, fma32(m ^ 0x80000000, y, 0x3f800000), y);
        return scale32(y, -e) | (w & 0x80000000);
    }
    if (op == 11) {
        if (e & 1) { m = scale32(m, 1); --e; }
        BF a = finite(m);
        int index = (int)(((a.m - ((I)1 << -a.e)) * 64) / ((I)3 << -a.e));
        y = RSQ[index];
        for (int i = 0; i < 2; ++i)
            y = mul32(y, fma32(scale32(m, -1) ^ 0x80000000,
                               mul32(y, y), 0x3fc00000));
        return scale32(y, -e / 2);
    }
    if (op == 12) {
        m = scale32(m, -1); ++e;
        if (m < 0x3f400000) { m = scale32(m, 1); --e; }
        BF a = finite(m);
        int i = (int)even(a.m * 64 - ((I)3 << (-a.e + 4)), -a.e);
        uint32_t r = mul32(add32(m, pack(48 + i, -6, 0) ^ 0x80000000), INV[i]);
        uint32_t p = 0x3e4ccccd;
        const uint32_t cs[] = {0xbe800000, 0x3eaaaaab, 0xbf000000, 0x3f800000};
        for (int j = 0; j < 4; ++j) p = fma32(r, p, cs[j]);
        return fma32(mul32(r, p), 0x3fb8aa3b, add32(pack(e, 0, 0), LOG[i]));
    }
    if (w == 0xff800000) return 0;
    /* These are FP32 output rounding limits, before narrowing the exact EXP
     * integer exponent to the host int used by scale32. */
    if (!(w >> 31) && w >= 0x43000000) return 0x7f800000;
    if ((w >> 31) && (w & 0x7fffffff) >= 0x43160000) return 0;
    BF a = finite(w);
    /* EXP residual is dyadic. Negative tiny inputs require a wide exact 1+x. */
    I integral = a.e >= 0 ? shift(a.m, -a.e) :
                 a.e <= -128 ? (a.m < 0 ? -1 : 0) :
                 (a.m >= 0 ? a.m >> -a.e : -(((-a.m - 1) >> -a.e) + 1));
    int re = imin(a.e, -6);
    Big tail = big_add(big(a.m, a.e - re), big(-integral, -re));
    /* floor, rather than RNE, chooses the table interval. */
    int i = 0;
    for (int j = 0; j < 6; ++j) i |= big_bit(tail, -6 - re + j) << j;
    Big residual = big_add(tail, big(-i, -6 - re));
    BF ln = finite(0x3f317218);
    Big product = {{0}, 0};
    for (int j = 0; j < 24; ++j) {
        if (!((ln.m >> j) & 1)) continue;
        Big term = {{0}, residual.sign};
        for (int bit = 0; bit < 1000; ++bit)
            if (big_bit(residual, bit)) term.v[(bit + j) / 64] |=
                UINT64_C(1) << ((bit + j) % 64);
        product = big_add(product, term);
    }
    uint32_t r = big_pack(product, re + ln.e, 0), p = 0x3c088889;
    const uint32_t cs[] = {0x3d2aaaab, 0x3e2aaaab, 0x3f000000, 0x3f800000, 0x3f800000};
    for (int j = 0; j < 5; ++j) p = fma32(r, p, cs[j]);
    return scale32(mul32(EXP[i], p), (int)integral);
}

static uint8_t *memory(struct gpu2_emu *g, uint64_t address, size_t bytes)
{
    if (address > g->bytes || bytes > g->bytes - address) {
        fprintf(stderr, "gpu2 DDR command=%" PRIu32 " address=0x%" PRIx64
                " length=%zu\n", g->command_index, address, bytes);
        abort();
    }
    return g->ddr + address;
}
static uint32_t readn(struct gpu2_emu *g, uint64_t a, int n)
{
    uint8_t *p = memory(g, a, (size_t)n);
    uint32_t v = 0;
    for (int i = 0; i < n; ++i) v |= (uint32_t)p[i] << (8 * i);
    return v;
}
static void writen(struct gpu2_emu *g, uint64_t a, uint32_t v, int n)
{
    uint8_t *p = memory(g, a, (size_t)n);
    for (int i = 0; i < n; ++i) p[i] = (uint8_t)(v >> (8 * i));
}
static void words(struct gpu2_emu *g, uint32_t a, uint32_t *w, int n)
{ for (int i = 0; i < n; ++i) w[i] = readn(g, (uint64_t)a + 4 * i, 4); }
static int nonnegative(uint32_t w) { return !(w >> 31) || !(w & 0x7fffffff); }
static int positive(uint32_t w) { return !(w >> 31) && (w & 0x7fffffff); }
static I edge(XY a, XY b, XY p)
{ return (I)(b.x - a.x) * (p.y - a.y) - (I)(b.y - a.y) * (p.x - a.x); }
static int64_t floor_div(int64_t a, int64_t b)
{ return a >= 0 ? a / b : -((-a + b - 1) / b); }

static Vertex execute(struct gpu2_emu *g, uint32_t index)
{
    Vertex out = {0};
    uint32_t rf[32][4] = {{0}};
    int pc = g->state[12] & 1023, loop_pc = 0, lamp = 0, count = 0;
    for (;;) {
        uint64_t w = g->program[pc++];
        int op = w & 31, dst = w >> 5 & 31, mask = w >> 10 & 15;
        uint32_t args[3][4], value[4] = {0};
        if (!op) break;
        if (op == 16) { loop_pc = pc; count = (w >> 30 & 7) + 1; lamp = 0; continue; }
        if (op == 17) { if (++lamp < count) pc = loop_pc; continue; }
        for (int s = 0; s < 3; ++s) {
            int sh = s == 0 ? 14 : s == 1 ? 30 : 47;
            int sw = s == 0 ? 19 : s == 1 ? 37 : 54;
            int neg = s == 0 ? 27 : s == 1 ? 45 : 62;
            int constant = s == 0 ? 0 : (int)(w >> (s == 1 ? 29 : 46) & 1);
            int reg = w >> sh & (constant ? 127 : 31);
            for (int c = 0; c < 4; ++c) {
                uint32_t v = (constant ? g->constants[reg] : rf[reg])[w >> (sw + 2*c) & 3];
                if (!s && (w >> 28 & 1)) v &= 0x7fffffff;
                if (w >> neg & 1) v ^= 0x80000000;
                args[s][c] = v;
            }
        }
        if (op == 14) {
            int attr = w >> 30 & 7;
            uint32_t layout = g->state[2*attr + 1];
            value[3] = 0x3f800000;
            words(g, g->state[2*attr] + index * (layout & 255), value,
                  (int)(layout >> 8 & 3) + 1);
        } else if (op == 18) {
            memcpy(value, g->constants[(w >> 30 & 127) + lamp * (w >> 47 & 15)], 16);
        } else if (op == 15) {
            if (dst >= 5) mask &= 1;
            out.present |= 1u << dst;
            for (int c = 0; c < 4; ++c) out.o[dst][c] = mask >> c & 1 ? args[1][c] : 0;
            continue;
        } else if (op == 1) memcpy(value, args[1], 16);
        else if (op >= 10 && op <= 13) {
            uint32_t v = sfu(op, args[1][0]);
            for (int c = 0; c < 4; ++c) value[c] = v;
        } else if (op == 8 || op == 9) {
            uint32_t p[4];
            for (int c = 0; c < 4; ++c)
                p[c] = c < (op == 8 ? 3 : 4) ? mul32(args[0][c], args[1][c]) : 0;
            value[0] = add32(add32(p[0], p[1]), add32(p[2], p[3]));
        } else for (int c = 0; c < 4; ++c) {
            uint32_t a = args[0][c], b = args[1][c];
            uint32_t ka = a >> 31 ? ~a : a | 0x80000000;
            uint32_t kb = b >> 31 ? ~b : b | 0x80000000;
            switch (op) {
            case 2: value[c] = add32(a, b); break;
            case 3: value[c] = mul32(a, b); break;
            case 4: value[c] = fma32(a, b, args[2][c]); break;
            case 5: value[c] = ka < kb ? a : b;
                if (is_nan(value[c])) value[c] = 0x7fc00000;
                break;
            case 6: value[c] = ka > kb ? a : b;
                if (is_nan(value[c])) value[c] = 0x7fc00000;
                break;
            case 7: value[c] = a >> 31 ? args[2][c] : b; break;
            default: fprintf(stderr, "gpu2 undefined vertex opcode %d\n", op); abort();
            }
        }
        for (int c = 0; c < 4; ++c) if (mask >> c & 1) rf[dst][c] = value[c];
    }
    return out;
}

static uint32_t distance(Vertex *p, int plane)
{
    if (plane == 6) return p->o[6][0];
    return add32(p->o[0][3], p->o[0][plane / 2] ^ (plane & 1 ? 0x80000000 : 0));
}
static int inside_vertex(struct gpu2_emu *g, Vertex *p)
{
    int planes = g->state[12] & (1 << 12) ? 7 : 6;
    for (int i = 0; i < planes; ++i) if (!nonnegative(distance(p, i))) return 0;
    return 1;
}
static Vertex intersection(Vertex *a, Vertex *b, uint32_t da, uint32_t db)
{
    Vertex out = {0};
    out.present = a->present;
    uint32_t r = sfu(10, add32(db, da ^ 0x80000000));
    for (int k = 0; k < 7; ++k) if (a->present >> k & 1)
        for (int c = 0; c < 4; ++c) {
            uint32_t v = mul32(add32(mul32(a->o[k][c], db),
                                    mul32(b->o[k][c], da) ^ 0x80000000), r);
            out.o[k][c] = v & 0x7fffffff ? v : 0;
        }
    return out;
}
static void write_record(struct gpu2_emu *g, Frame *f, Vertex *p, int clipped)
{
    uint32_t *pos = p->o[0], r = sfu(10, pos[3]), fields[16] = {0};
    uint32_t vp = g->state[13], size = g->state[14];
    int vx = (int16_t)vp, vy = (int16_t)(vp >> 16);
    int width = size & 65535, height = size >> 16;
    uint32_t sx = fma32(mul32(pos[0], r), pack(8 * width, 0, 0),
                        pack(16 * vx + 8 * width, 0, 0));
    uint32_t sy = fma32(mul32(pos[1], r), pack(-8 * height, 0, 0),
                        pack(16 * vy + 8 * height, 0, 0));
    BF x = finite(sx), y = finite(sy);
    p->screen = (XY){(int64_t)even(x.m, -x.e), (int64_t)even(y.m, -y.e)};
    fields[0] = (uint32_t)p->screen.x;
    fields[1] = (uint32_t)p->screen.y;
    uint32_t near = g->state[15], far = g->state[16];
    uint32_t scale = mul32(add32(far, near ^ 0x80000000), 0x3f000000);
    uint32_t offset = mul32(add32(far, near), 0x3f000000);
    fields[2] = fma32(mul32(pos[2], r), scale, offset);
    fields[3] = r;
    for (int unit = 0; unit < 2; ++unit) if (p->present >> (3 + unit) & 1)
        for (int c = 0; c < 3; ++c)
            fields[4 + 3*unit + c] = mul32(p->o[3 + unit][c == 2 ? 3 : c], r);
    if (p->present & 2) memcpy(fields + 10, p->o[1], 16);
    if (p->present & 32) fields[14] = p->o[5][0];
    uint32_t *cursor = clipped ? &f->ca : &f->va;
    int extended = !!(g->state[12] & 1024);
    if (extended) *cursor = (*cursor + 127) / 128 * 128;
    p->address = *cursor;
    p->allocated = 1;
    *cursor += extended ? 128 : 64;
    for (int i = 0; i < 16; ++i) writen(g, p->address + i*4, fields[i], 4);
    if (extended) for (int i = 0; i < 8; ++i)
        writen(g, p->address + 64 + i*4, i < 4 ? p->o[2][i] : 0, 4);
}
static void tail_write(struct gpu2_emu *g, Tail *t, uint32_t next)
{
    for (int i = 0; i < 15; ++i)
        writen(g, t->address + i*4, i < 3*t->count ? t->items[i] : 0, 4);
    writen(g, t->address + 60, next / 64 | (uint32_t)t->count << 26, 4);
}
static void append(struct gpu2_emu *g, Frame *f, int tile, const uint32_t item[3])
{
    Tail *t = &f->tails[tile];
    if (t->count == 5) {
        uint32_t next = f->next;
        f->next += 64;
        tail_write(g, t, next);
        t->address = next;
        t->count = 0;
    }
    memcpy(t->items + 3*t->count++, item, 12);
}
static void bin_bounds(struct gpu2_emu *g, Frame *f, int64_t x0, int64_t y0,
                       int64_t x1, int64_t y1, int scissor, uint32_t a, uint32_t b,
                       const uint32_t item[3], int primitive)
{
    if (x0 < 0) x0 = 0;
    if (y0 < 0) y0 = 0;
    if (x1 >= f->width) x1 = f->width - 1;
    if (y1 >= f->height) y1 = f->height - 1;
    if (scissor) {
        int x = a & 4095, y = a >> 12 & 4095;
        int w = b & 4095, h = b >> 12 & 4095;
        if (x0 < x) x0 = x;
        if (y0 < y) y0 = y;
        if (x1 >= x + w) x1 = x + w - 1;
        if (y1 >= y + h) y1 = y + h - 1;
    }
    if (x0 > x1 || y0 > y1) return;
    for (int ty = (int)y0 / 64; ty <= y1 / 64; ++ty)
        for (int tx = (int)x0 / 64; tx <= x1 / 64; ++tx) {
            int i = ty * f->columns + tx;
            Tail *t = &f->tails[i];
            if (primitive && (!t->has_state || t->state != g->pixel_address)) {
                uint32_t state[3] = {g->pixel_address / 32 | 3u << 27, 0, 0};
                append(g, f, i, state);
                t->state = g->pixel_address;
                t->has_state = 1;
            }
            append(g, f, i, item);
        }
}
static void emit(struct gpu2_emu *g, Frame *f, Vertex *p, int n, int provoking)
{
    if (n == 3) {
        I area = edge(p[0].screen, p[1].screen, p[2].screen);
        if (!area) return;
        uint32_t flags = g->state[12];
        int front = flags & (1 << 16) ? area > 0 : area < 0;
        if ((flags & (1 << 13)) && ((flags >> 14) & (front ? 1 : 2))) return;
    }
    int64_t x0 = p[0].screen.x, x1 = x0, y0 = p[0].screen.y, y1 = y0;
    uint32_t item[3] = {0};
    for (int i = 0; i < n; ++i) {
        if (p[i].screen.x < x0) x0 = p[i].screen.x;
        if (p[i].screen.x > x1) x1 = p[i].screen.x;
        if (p[i].screen.y < y0) y0 = p[i].screen.y;
        if (p[i].screen.y > y1) y1 = p[i].screen.y;
        item[i] = p[i].address / 32;
    }
    int kind = 3 - n;
    item[0] |= (uint32_t)kind << 27 | (uint32_t)(kind ? 0 : provoking) << 30;
    if (n == 1 && !(g->state[12] & (1u << 17))) {  /* spec 2.2 w12[17] */
        x0 = x1 = floor_div(x0, 16);
        y0 = y1 = floor_div(y0, 16);
    } else {
        if (n < 3) { x0 -= 16; y0 -= 16; x1 += 16; y1 += 16; }
        x0 = -floor_div(8 - x0, 16); y0 = -floor_div(8 - y0, 16);
        x1 = floor_div(x1 - 8, 16); y1 = floor_div(y1 - 8, 16);
    }
    bin_bounds(g, f, x0, y0, x1, y1, !!(g->state[17] & (1 << 24)),
               g->state[17], g->state[18], item, 1);
}
static void draw(struct gpu2_emu *g, Frame *f, uint32_t *w)
{
    Vertex cache[64];
    uint32_t keys[64];
    int used = 0, fifo = 0, prim = w[3] & 7;
    int count = (int)w[5];
    if (g->state[12] & 1024) {
        f->va = (f->va + 127) / 128 * 128;
        f->ca = (f->ca + 127) / 128 * 128;
    }
    int primitives = prim == 0 ? count : prim == 1 ? count / 2 :
        prim == 2 ? (count >= 2 ? count : 0) : prim == 3 ? imax(0, count - 1) :
        prim == 4 ? count / 3 : imax(0, count - 2);
    for (int primitive = 0; primitive < primitives; ++primitive) {
        int positions[3] = {0};
        int n = prim == 0 ? 1 : prim <= 3 ? 2 : 3;
        if (prim == 0) positions[0] = primitive;
        else if (prim == 1 || prim == 4)
            for (int i = 0; i < n; ++i) positions[i] = primitive * n + i;
        else if (prim <= 3) {
            positions[0] = primitive; positions[1] = (primitive + 1) % count;
        } else if (prim == 5) {
            positions[0] = primitive + (primitive & 1);
            positions[1] = primitive + 1 - (primitive & 1);
            positions[2] = primitive + 2;
        } else { positions[1] = primitive + 1; positions[2] = primitive + 2; }
        Vertex points[16];
        int all = 1;
        for (int i = 0; i < n; ++i) {
            uint32_t index = (w[0] & 255) == 0x20 ? w[4] + positions[i] :
                             readn(g, (uint64_t)w[2] + 2*positions[i], 2);
            int hit = 0;
            while (hit < used && keys[hit] != index) ++hit;
            if (hit == used) {
                Vertex v = execute(g, index);
                if (inside_vertex(g, &v) && positive(v.o[0][3])) write_record(g, f, &v, 0);
                hit = used < 64 ? used++ : fifo;
                if (used == 64 && hit == fifo) fifo = (fifo + 1) % 64;
                keys[hit] = index; cache[hit] = v;
            }
            points[i] = cache[hit];
            all &= inside_vertex(g, &points[i]) && positive(points[i].o[0][3]);
        }
        if (all) { emit(g, f, points, n, n - 1); continue; }
        if (n == 1) continue;
        Vertex provoking = points[n - 1];
        int out_count = n, planes = g->state[12] & (1 << 12) ? 7 : 6;
        for (int plane = 0; plane < planes && out_count; ++plane) {
            Vertex output[16];
            int next_count = 0;
            if (n == 2) {
                uint32_t da = distance(&points[0], plane), db = distance(&points[1], plane);
                int ia = nonnegative(da), ib = nonnegative(db);
                if (!ia && !ib) { out_count = 0; break; }
                if (ia != ib) points[ia ? 1 : 0] = intersection(&points[0], &points[1], da, db);
            } else {
                Vertex a = points[out_count - 1];
                uint32_t da = distance(&a, plane);
                for (int i = 0; i < out_count; ++i) {
                    Vertex b = points[i];
                    uint32_t db = distance(&b, plane);
                    if (nonnegative(da) != nonnegative(db))
                        output[next_count++] = intersection(&a, &b, da, db);
                    if (nonnegative(db)) output[next_count++] = b;
                    a = b; da = db;
                }
                memcpy(points, output, (size_t)next_count * sizeof(Vertex));
                out_count = next_count;
            }
        }
        int valid = out_count != 0;
        for (int i = 0; i < out_count; ++i) valid &= positive(points[i].o[0][3]);
        if (!valid) continue;
        for (int i = 0; i < out_count; ++i) {
            if (g->state[12] & (1 << 11)) {
                for (int k = 1; k <= 2; ++k) if (provoking.present >> k & 1)
                    memcpy(points[i].o[k], provoking.o[k], 16);
                points[i].address = 0;
                points[i].allocated = 0;
            }
            if (!points[i].allocated) write_record(g, f, &points[i], 1);
        }
        if (n == 2) emit(g, f, points, 2, 1);
        else for (int i = 1; i + 1 < out_count; ++i) {
            Vertex tri[3] = {points[0], points[i], points[i + 1]};
            emit(g, f, tri, 3, 2);
        }
    }
}

static BF normal(I m, int e, int bits)
{
    if (!m) return (BF){0, 0};
    int amount = length((U)magnitude(m)) - bits;
    I v = shift(m, amount);
    if (magnitude(v) >= (I)1 << bits) { ++amount; v = shift(m, amount); }
    return (BF){v, e + amount};
}
static BF plus(BF a, BF b)
{
    if (!a.m) return b;
    if (!b.m) return a;
    int e = imax(a.e, b.e) - 3;
    return normal(shift(a.m, e - a.e) + shift(b.m, e - b.e), e, 47);
}
static BF times(BF a, BF b) { return normal(a.m * b.m, a.e + b.e, 47); }
static BF inverse_area(I area)
{
    int k = length((U)area) - 1;
    I m = shift(area, k - 31);
    if (m == (I)1 << 32) { m >>= 1; ++k; }
    BF seed = finite(RCP[(int)((m - ((I)1 << 31)) >> 25)]);
    I y = shift(seed.m, -31 - seed.e);
    for (int i = 0; i < 2; ++i)
        y = shift(y * (((I)2 << 31) - shift(m * y, 31)), 31);
    return (BF){y, -31 - k};
}
static Plane source_primitive(XY *vertices, BF *v, XY anchor, int n)
{
    if (n == 1) {
        BF a = normal(v[0].m, v[0].e, 47);
        return (Plane){a.m, 0, 0, a.e};
    }
    XY a = vertices[0], b = vertices[1], c = n == 3 ? vertices[2] : (XY){0, 0};
    BF attrs[3] = {v[0], v[1], v[2]};
    if (n == 3 && edge(a, b, c) < 0) {
        XY t = b; b = c; c = t;
        BF t2 = attrs[1]; attrs[1] = attrs[2]; attrs[2] = t2;
    }
    I dx = b.x-a.x, dy = b.y-a.y;
    BF inv = inverse_area(n == 3 ? edge(a, b, c) : dx*dx + dy*dy);
    int e = 0, seen = 0;
    for (int i = 0; i < n; ++i) {
        attrs[i] = normal(attrs[i].m, attrs[i].e, 47);
        if (attrs[i].m && (!seen || attrs[i].e > e)) { e = attrs[i].e; seen = 1; }
    }
    I v0 = shift(attrs[0].m, e - attrs[0].e);
    I d1 = shift(attrs[1].m, e - attrs[1].e) - v0;
    I d2 = shift(attrs[2].m, e - attrs[2].e) - v0;
    I nx = n == 3 ? d1*(c.y-a.y) - d2*dy : d1*dx;
    I ny = n == 3 ? dx*d2 - (c.x-a.x)*d1 : d1*dy;
    BF gx = times(normal(nx, e + 4, 47), inv);
    BF gy = times(normal(ny, e + 4, 47), inv);
    BF px = times(gx, (BF){16*anchor.x + 8 - a.x, -4});
    BF py = times(gy, (BF){16*anchor.y + 8 - a.y, -4});
    BF start = plus((BF){v0, e}, plus(px, py));
    BF fields[3] = {start, gx, gy};
    int common = 47; seen = 0;
    for (int i = 0; i < 3; ++i) if (fields[i].m) {
        int k = fields[i].e + length((U)magnitude(fields[i].m));
        if (!seen || k > common) { common = k; seen = 1; }
    }
    common -= 47;
    I q[3];
    int overflow = 0;
    for (int i = 0; i < 3; ++i) {
        q[i] = shift(fields[i].m, common - fields[i].e);
        overflow |= magnitude(q[i]) >= (I)1 << 47;
    }
    if (overflow) {
        ++common;
        for (int i = 0; i < 3; ++i) q[i] = shift(fields[i].m, common - fields[i].e);
    }
    return (Plane){q[0], q[1], q[2], common};
}
static BF evaluate(Plane p, XY origin, int x, int y)
{ return (BF){p.s + (x-origin.x)*p.gx + (y-origin.y)*p.gy, p.e}; }
static int quantize(BF a, int bits)
{
    I max = ((I)1 << bits) - 1;
    if (a.m <= 0) return 0;
    if (length((U)a.m) + a.e > 1) return (int)max;
    I v = shift(a.m * max, -a.e);
    return v > max ? (int)max : (int)v;
}
static BF pnormal(BF a) { return normal(a.m, a.e, 18); }
static BF pmul(BF a, BF b) { return normal(a.m*b.m, a.e+b.e, 18); }
static BF psub(BF a, BF b)
{
    if (!b.m) return a;
    if (!a.m) return (BF){-b.m, b.e};
    int e = imax(a.e, b.e) - 3;
    return normal(shift(a.m, e-a.e) - shift(b.m, e-b.e), e, 18);
}
static BF pinverse(BF q)
{
    if (!q.m) return (BF){0, 0};
    I m = magnitude(q.m), i = (m - ((I)1 << 17)) >> 7;
    I den = 2048 + 2*i + 1, seed = (((I)1 << 28) + den/2) / den;
    I result = shift(seed * (((I)2 << 17) - shift(m*seed, 17)), 17);
    return normal(q.m < 0 ? -result : result, -34-q.e, 18);
}
static void uv(Plane *p, XY origin, int x, int y, BF out[2])
{
    BF inv = pinverse(pnormal(evaluate(p[2], origin, x, y)));
    for (int c = 0; c < 2; ++c) out[c] = pmul(pnormal(evaluate(p[c], origin, x, y)), inv);
}
static int lod(BF quad[4][2], int width, int height)
{
    const int pairs[4][2] = {{0,1}, {2,3}, {0,2}, {1,3}};
    BF span = {0,0};
    for (int i = 0; i < 4; ++i) for (int c = 0; c < 2; ++c) {
        BF a = quad[pairs[i][0]][c], b = quad[pairs[i][1]][c];
        int k = length((U)(c ? height : width)) - 1;
        a.e += k; b.e += k;
        BF d = psub(b, a);
        BF v = {magnitude(d.m),d.e+16};
        if (v.e < 0) { v.m = shift(v.m,-v.e); v.e = 0; }
        int vl = length((U)v.m), sl = length((U)span.m);
        int top = vl+v.e, previous = sl+span.e;
        if (v.m && (!span.m || top > previous ||
                    (top == previous && (v.m << (18-vl)) > (span.m << (18-sl)))))
            span = v;
    }
    if (!span.m) return 0;
    int len = length((U)span.m), exponent = len-1+span.e;
    int mantissa = (int)(len >= 9 ? span.m >> (len-9) : span.m << (9-len));
    return (exponent-16)*256 + LOG_Q8[mantissa-256];
}

typedef struct { int c[4], d, s; } Pixel;
typedef struct { uint32_t w[8]; int width, height, rgba, packed, bits; } Target;
static void rgba(uint32_t w, int c[4])
{ for (int i = 0; i < 4; ++i) c[i] = w >> (8*i) & 255; }
static int rectangle(uint32_t a, uint32_t b, int x, int y)
{
    int rx = a & 4095, ry = a >> 12 & 4095;
    return x >= rx && y >= ry && x < rx + (int)(b & 4095) && y < ry + (int)(b >> 12 & 4095);
}
static void addresses(Target *t, int x, int y, uint64_t a[3])
{
    a[0] = (uint64_t)t->w[0] + y*(t->w[3] & 65535) + x*(t->rgba ? 4 : 2);
    a[1] = (uint64_t)t->w[1] + y*(t->w[4] & 65535) + x*(t->packed ? 4 : 2);
    a[2] = t->packed ? a[1] + 3 : (uint64_t)t->w[2] + y*(t->w[4] >> 16) + x;
}
static Pixel target_read(struct gpu2_emu *g, Target *t, int x, int y)
{
    uint64_t a[3]; addresses(t, x, y, a);
    Pixel p = {{0}, 0, 0};
    if (t->w[5] & (1 << 26)) {
        uint32_t v = readn(g, a[0], t->rgba ? 4 : 2);
        if (t->rgba) rgba(v, p.c);
        else { p.c[0] = v >> 11; p.c[1] = v >> 5 & 63; p.c[2] = v & 31; }
    }
    if (t->w[5] & (1 << 27)) p.d = (int)readn(g, a[1], t->bits/8);
    if (t->w[5] & (1 << 28)) p.s = (int)readn(g, a[2], 1);
    return p;
}
static void target_write(struct gpu2_emu *g, Target *t, int x, int y, Pixel p)
{
    uint64_t a[3]; addresses(t, x, y, a);
    uint32_t c = t->rgba ? (uint32_t)p.c[0] | (uint32_t)p.c[1] << 8 |
                 (uint32_t)p.c[2] << 16 | (uint32_t)p.c[3] << 24 :
                 (uint32_t)(p.c[0] << 11 | p.c[1] << 5 | p.c[2]);
    if (t->w[5] & (1u << 29)) writen(g, a[0], c, t->rgba ? 4 : 2);
    if (t->w[5] & (1u << 30)) writen(g, a[1], (uint32_t)p.d, t->bits/8);
    if (t->w[5] & (1u << 31)) writen(g, a[2], (uint32_t)p.s, 1);
}
static int rounded(int n, int d)
{
    int v = (2*abs(n) + d) / (2*d);
    return imin(255, imax(0, n < 0 ? -v : v));
}
static int expr(int op, const int a[3], int scale)
{
    int x = a[0], y = a[1], z = a[2], n = 0, d = 1;
    switch (op) {
    case 0: n = x; break;
    case 1: n = x*y; d = 255; break;
    case 2: n = x+y; break;
    case 3: n = 2*(x+y)-255; d = 2; break;
    case 4: n = x*z + y*(255-z); d = 255; break;
    case 5: n = x-y; break;
    default: fprintf(stderr, "gpu2 undefined COMBINE function %d\n", op); abort();
    }
    return rounded(n*scale, d);
}
static void environment(int color[4], const int tex[4], const int primary[4], uint32_t *t)
{
    int k[4], result[4]; rgba(t[2], k);
    int mode = t[0] >> 25 & 7, base = t[0] >> 4 & 7;
    if (mode == 5) {
        const int *sources[4] = {tex, k, primary, color};
        uint32_t w = t[3];
        int args[3][3];
        for (int i = 0; i < 3; ++i) {
            const int *s = sources[w >> (6+2*i) & 3];
            int op = w >> (18+2*i) & 3;
            for (int c = 0; c < 3; ++c) {
                int v = s[op >= 2 ? 3 : c];
                args[i][c] = op & 1 ? 255-v : v;
            }
        }
        int func = w & 7, scale = 1 << (w >> 27 & 3), dot = 0;
        if (func >= 6) {
            for (int c = 0; c < 3; ++c) dot += (2*args[0][c]-255)*(2*args[1][c]-255);
            dot = rounded(dot*scale, 255);
            for (int c = 0; c < 3; ++c) result[c] = dot;
        } else for (int c = 0; c < 3; ++c) {
            int a[3] = {args[0][c], args[1][c], args[2][c]};
            result[c] = expr(func, a, scale);
        }
        if (func == 7) result[3] = dot;
        else {
            int a[3];
            for (int i = 0; i < 3; ++i) {
                int v = sources[w >> (12+2*i) & 3][3];
                a[i] = w >> (24+i) & 1 ? 255-v : v;
            }
            result[3] = expr(w >> 3 & 7, a, 1 << (w >> 29 & 3));
        }
    } else if (mode == 1) {
        if (base != 3 && base != 4) {
            fprintf(stderr, "gpu2 DECAL undefined for base format %d\n", base); abort();
        }
        for (int c = 0; c < 3; ++c)
            result[c] = base == 3 ? tex[c] : rounded(color[c]*(255-tex[3])+tex[c]*tex[3], 255);
        result[3] = color[3];
    } else {
        int rgb = base != 0, alpha = base == 0 || base == 2 || base == 4;
        for (int c = 0; c < 3; ++c) {
            if (!rgb) result[c] = color[c];
            else if (mode == 0) result[c] = rounded(color[c]*tex[c], 255);
            else if (mode == 2) result[c] = rounded(color[c]*(255-tex[c])+k[c]*tex[c], 255);
            else if (mode == 3) result[c] = tex[c];
            else result[c] = imin(255, color[c]+tex[c]);
        }
        result[3] = !alpha ? color[3] : mode == 3 ? tex[3] : rounded(color[3]*tex[3], 255);
    }
    memcpy(color, result, sizeof result);
}
static const int tex_bytes[] = {4, 4, 2, 1, 1, 2, 2, 2};
static void texel(struct gpu2_emu *g, uint32_t *t, int level, int64_t x, int64_t y, int out[4])
{
    int format = t[0] >> 1 & 7, bytes = tex_bytes[format];
    int width = 1 << (t[0] >> 7 & 15), height = 1 << (t[0] >> 11 & 15);
    int bw = bytes == 4 ? 4 : 8, bh = bytes == 1 ? 8 : 4;
    uint64_t base = t[1];
    for (int k = 0; k < level; ++k) {
        int w = imax(1, width >> k), h = imax(1, height >> k);
        base += (uint64_t)((w+bw-1)/bw)*((h+bh-1)/bh)*64;
    }
    width = imax(1, width >> level); height = imax(1, height >> level);
    x = t[0] >> 23 & 1 ? (x < 0 ? 0 : x >= width ? width-1 : x) :
        (x % width + width) % width;
    y = t[0] >> 24 & 1 ? (y < 0 ? 0 : y >= height ? height-1 : y) :
        (y % height + height) % height;
    uint64_t a = base + (uint64_t)((y/bh)*((width+bw-1)/bw)+x/bw)*64 +
                 (uint64_t)((y%bh)*bw + x%bw)*bytes;
    uint32_t v = readn(g, a, bytes);
    switch (format) {
    case 0: rgba(v, out); break;
    case 1: rgba(v, out); out[3] = 255; break;
    case 2: out[0] = out[1] = out[2] = v >> 8; out[3] = v & 255; break;
    case 3: out[0] = out[1] = out[2] = (int)v; out[3] = 255; break;
    case 4: out[0] = out[1] = out[2] = 0; out[3] = (int)v; break;
    case 5: {
        int r = v >> 11, gg = v >> 5 & 63, b = v & 31;
        out[0] = r << 3 | r >> 2; out[1] = gg << 2 | gg >> 4;
        out[2] = b << 3 | b >> 2; out[3] = 255; break;
    }
    case 6: for (int c = 0; c < 4; ++c) out[c] = (v >> (12-4*c) & 15)*17; break;
    default:
        for (int c = 0; c < 3; ++c) {
            int z = v >> (11-5*c) & 31; out[c] = z << 3 | z >> 2;
        }
        out[3] = (v & 1)*255; break;
    }
}
static int64_t texel_coordinate(BF coord, int size, int clamp)
{
    I m = coord.m*size;
    int e = coord.e+8;
    if (e < 0) return (int64_t)shift(m,-e);
    if (!clamp) {
        /* REPEAT only observes Q8 modulo size*256, even for huge general q ratios. */
        int bits = length((U)size)-1+8;
        U mod = (U)size*256, value = e >= bits ? 0 : ((U)magnitude(m) << e) & (mod-1);
        if (m < 0 && value) value = mod-value;
        return (int64_t)value;
    }
    if (length((U)magnitude(m))+e > 32) return m < 0 ? -256 : (int64_t)size*256+256;
    return (int64_t)(m*((I)1 << e));
}
static void filter_level(struct gpu2_emu *g, uint32_t *t, int level, int linear,
                         BF coord[2], int out[4])
{
    int width = imax(1, (1 << (t[0] >> 7 & 15)) >> level);
    int height = imax(1, (1 << (t[0] >> 11 & 15)) >> level);
    int64_t u = texel_coordinate(coord[0],width,t[0] >> 23 & 1);
    int64_t v = texel_coordinate(coord[1],height,t[0] >> 24 & 1);
    if (!linear) { texel(g, t, level, floor_div(u, 256), floor_div(v, 256), out); return; }
    int64_t x = floor_div(u-128, 256), y = floor_div(v-128, 256);
    int fx = (int)(u-128-x*256), fy = (int)(v-128-y*256);
    int colors[4][4], weights[4] = {(256-fx)*(256-fy), fx*(256-fy), (256-fx)*fy, fx*fy};
    for (int i = 0; i < 4; ++i) texel(g, t, level, x+(i&1), y+(i>>1), colors[i]);
    for (int c = 0; c < 4; ++c) {
        int sum = 32768;
        for (int i = 0; i < 4; ++i) sum += colors[i][c]*weights[i];
        out[c] = sum/65536;
    }
}
static void sample(struct gpu2_emu *g, uint32_t *t, BF coord[2], int lambda, int out[4])
{
    int min = t[0] >> 19 & 7, mag = t[0] >> 22 & 1, count = (t[0] >> 15 & 15)+1;
    int c = mag && (min == 2 || min == 4) ? 128 : 0;
    if (lambda <= c) { filter_level(g, t, 0, mag, coord, out); return; }
    int linear = min & 1;
    if (min < 2) { filter_level(g, t, 0, linear, coord, out); return; }
    lambda = imin((count-1)*256, imax(0, lambda));
    if (min < 4) { filter_level(g, t, (lambda+127)/256, linear, coord, out); return; }
    int level = lambda/256, f = lambda%256, a[4], b[4];
    filter_level(g, t, level, linear, coord, a);
    filter_level(g, t, imin(count-1, level+1), linear, coord, b);
    for (int i = 0; i < 4; ++i) out[i] = (a[i]*(256-f)+b[i]*f+128)/256;
}
static int compare(int f, int a, int b)
{
    switch (f) {
    case 0: return 0; case 1: return a < b; case 2: return a == b; case 3: return a <= b;
    case 4: return a > b; case 5: return a != b; case 6: return a >= b; default: return 1;
    }
}
static int stencil(int op, int stored, int ref, int mask)
{
    int values[] = {stored, 0, ref, imin(255, stored+1), imax(0, stored-1), stored^255};
    return (stored & (mask^255)) | (values[op] & mask);
}
static int logic(int op, int s, int d, int bits)
{
    int values[] = {0, s&d, s&~d, s, ~s&d, d, s^d, s|d, ~(s|d), ~(s^d),
                    ~d, s|~d, ~s, ~s|d, ~(s&d), (1<<bits)-1};
    return values[op] & ((1<<bits)-1);
}
static int factor(int op, int c, int *s, int *d)
{
    int v[] = {0, 255, s[c], 255-s[c], d[c], 255-d[c], s[3], 255-s[3],
               d[3], 255-d[3], c == 3 ? 255 : imin(s[3], 255-d[3])};
    return v[op];
}
static Pixel fragment(Pixel old, Target *t, uint32_t *w, int *color, int depth)
{
    uint32_t f = w[0], st = w[6], ops = w[7];
    int ref = st >> 3 & 255, read_mask = st >> 11 & 255, write_mask = st >> 19 & 255;
    if ((f & (1 << 11)) && !compare(f >> 22 & 7, color[3], w[5] & 255)) return old;
    if ((f & (1 << 14)) && !compare(st & 7, ref&read_mask, old.s&read_mask)) {
        old.s = stencil(st >> 27 & 7, old.s, ref, write_mask); return old;
    }
    if ((f & (1 << 12)) && !compare(f >> 25 & 7, depth, old.d)) {
        if (f & (1 << 14)) old.s = stencil(ops & 7, old.s, ref, write_mask);
        return old;
    }
    int dest[4]; memcpy(dest, old.c, sizeof dest);
    if (!t->rgba) {
        dest[0] = dest[0]<<3 | dest[0]>>2; dest[1] = dest[1]<<2 | dest[1]>>4;
        dest[2] = dest[2]<<3 | dest[2]>>2; dest[3] = 255;
    }
    for (int c = 0; c < (t->rgba ? 4 : 3); ++c) {
        int bits = t->rgba ? 8 : c == 1 ? 6 : 5, max = (1<<bits)-1;
        int source = (2*color[c]*max+255)/(2*255), result = source;
        if (f & (1 << 16)) result = logic(f >> 28 & 15, source, old.c[c], bits);
        else if (f & (1 << 15)) {
            int numerator = color[c]*factor(ops >> 6 & 15, c, color, dest) +
                            dest[c]*factor(ops >> 10 & 15, c, color, dest);
            result = imin(max, (2*numerator*max+65025)/(2*65025));
        }
        if (f & (1 << (18+c))) old.c[c] = result;
    }
    if ((f & (1 << 12)) && (f & (1 << 13))) old.d = depth;
    if (f & (1 << 14)) old.s = stencil(ops >> 3 & 7, old.s, ref, write_mask);
    return old;
}
static int offset_depth(BF z, Plane p, uint32_t factor_word, uint32_t units_word, int bits)
{
    BF f = finite(factor_word), u = finite(units_word);
    I slope = magnitude(p.gx) > magnitude(p.gy) ? magnitude(p.gx) : magnitude(p.gy);
    I max = ((I)1 << bits)-1;
    BF terms[3] = {{z.m*max, z.e}, {slope*f.m*max, p.e+f.e}, u};
    int e = imin(terms[0].e, imin(terms[1].e, terms[2].e));
    Big sum = {{0}, 0};
    for (int i = 0; i < 3; ++i) sum = big_add(sum, big(terms[i].m, terms[i].e-e));
    if (sum.sign) return 0;
    if (big_length(sum)+e > bits) return (int)max;
    U result = big_round(sum, -e, 0);
    return result > (U)max ? (int)max : (int)result;
}
static int covered(XY *v, int x, int y)
{
    XY a = v[0], b = v[1], c = v[2], p = {16*x+8, 16*y+8};
    if (edge(a,b,c) < 0) { XY t = b; b = c; c = t; }
    XY points[4] = {a,b,c,a};
    for (int i = 0; i < 3; ++i) {
        XY u = points[i], w = points[i+1];
        I q = edge(u,w,p);
        if (q < 0 || (!q && !(w.y < u.y || (w.y == u.y && w.x > u.x)))) return 0;
    }
    return 1;
}
typedef struct { I n[3], den; } Parameter;
static int parameter_compare(Parameter a, Parameter b)
{
    for (int i = 0; i < 3; ++i) {
        I d = a.n[i]*b.den - b.n[i]*a.den;
        if (d) return d > 0 ? 1 : -1;
    }
    return 0;
}
static int diamond(XY a, XY b, int x, int y)
{
    Parameter lo = {{0,0,0},1}, hi = {{1,0,0},1};
    int end_inside = 1;
    for (int sign = 1; sign >= -1; sign -= 2) {
        I start = a.x+sign*a.y, end = b.x+sign*b.y;
        I center = 16*(I)x+8+sign*(16*(I)y+8), delta = end-start;
        Parameter lower = {{center-8,1,-sign},1}, upper = {{center+8,1,-sign},1};
        Parameter ep = {{end,0,0},1}, ap = {{start,0,0},1};
        end_inside &= parameter_compare(lower,ep) < 0 && parameter_compare(ep,upper) < 0;
        if (!delta) {
            if (parameter_compare(lower,ap) >= 0 || parameter_compare(ap,upper) >= 0)
                return 0;
            continue;
        }
        Parameter p = {{center-8-start,1,-sign},delta};
        Parameter q = {{center+8-start,1,-sign},delta};
        if (delta < 0) {
            Parameter tmp = p; p = q; q = tmp;
            p.den = q.den = -delta;
            for (int i = 0; i < 3; ++i) { p.n[i] = -p.n[i]; q.n[i] = -q.n[i]; }
        }
        if (parameter_compare(p,lo) > 0) lo = p;
        if (parameter_compare(q,hi) < 0) hi = q;
    }
    return !end_inside && parameter_compare(lo,hi) < 0;
}
static int point_line_coverage(XY *v, int n, uint32_t flags, uint32_t reciprocal,
                               int x, int y)
{
    XY a = v[0], p = {16*x+8,16*y+8};
    if (n == 1) {
        if (!(flags & 2)) return x == floor_div(a.x,16) && y == floor_div(a.y,16) ? 255 : 0;
        I dx = p.x-a.x, dy = p.y-a.y, q = dx*dx+dy*dy;
        return q < 256 ? TP[(int)(q >> 2)] : 0;
    }
    XY b = v[1];
    if (!(flags & 4)) return diamond(a,b,x,y) ? 255 : 0;
    I dx = b.x-a.x, dy = b.y-a.y;
    int axis = magnitude(dx) >= magnitude(dy) ? 0 : 1;
    I major = axis ? y : x, da = axis ? dy : dx, db = axis ? dx : dy;
    I am = axis ? a.y : a.x, an = axis ? a.x : a.y;
    I numerator = an*da+(16*major+8-am)*db;
    if (da < 0) { da = -da; numerator = -numerator; }
    I projected = numerator >= 0 ? numerator/da : -((-numerator+da-1)/da);
    int minor = (int)floor_div((int64_t)projected,16);
    int active = 0;
    for (int k = minor-2; k <= minor+2; ++k)
        active |= diamond(a,b,axis ? k : x,axis ? y : k);
    if (!active) return 0;
    uint32_t e = pack(edge(a,b,p),-8,0);
    uint32_t d2 = mul32(mul32(e,e),reciprocal);
    if (d2 >= 0x3f800000) return 0;
    BF d = finite(d2);
    int power = d.e+6;
    int k = power >= 0 ? (int)(d.m << power) :
            power <= -128 ? 0 : (int)(d.m >> -power);
    return TL[k];
}
static void primitive(struct gpu2_emu *g, Target *t, Pixel *buffer, XY origin,
                      uint32_t *item, uint32_t *state, int n)
{
    uint32_t records[3][16], attributes[12][3] = {{0}};
    XY v[3];
    for (int i = 0; i < n; ++i) {
        uint32_t a = (item[i] & 0x7ffffff)*32;
        words(g, a, records[i], 16);
        v[i] = (XY){(int32_t)records[i][0], (int32_t)records[i][1]};
    }
    I area = n == 3 ? edge(v[0],v[1],v[2]) : 1;
    if (!area || (n == 2 && v[0].x == v[1].x && v[0].y == v[1].y)) return;
    uint32_t f = state[0];
    int back = n == 3 && (area > 0) != !!(f & (1 << 9));
    uint32_t colors[3][4];
    for (int i = 0; i < n; ++i) {
        if ((f & (1 << 8)) && back)
            words(g, (item[i] & 0x7ffffff)*32+64, colors[i], 4);
        else memcpy(colors[i], records[i]+10, 16);
    }
    for (int i = 0; i < n; ++i) {
        attributes[0][i] = records[i][2];
        for (int c = 0; c < 4; ++c)
            attributes[1+c][i] = colors[f & 128 ? (n == 3 ? (int)(item[0] >> 30) : n-1) : i][c];
        attributes[5][i] = records[i][14];
        for (int c = 0; c < 6; ++c) attributes[6+c][i] = records[i][4+c];
    }
    XY anchor = v[0];
    for (int i = 1; i < n; ++i) {
        if (v[i].x < anchor.x) anchor.x = v[i].x;
        if (v[i].y < anchor.y) anchor.y = v[i].y;
    }
    anchor.x = floor_div(anchor.x,1024)*64; anchor.y = floor_div(anchor.y,1024)*64;
    Plane planes[12];
    for (int a = 0; a < 12; ++a) {
        BF values[3];
        for (int i = 0; i < 3; ++i) values[i] = finite(attributes[a][i]);
        planes[a] = source_primitive(v,values,anchor,n);
        planes[a].s += (origin.x-anchor.x)*planes[a].gx + (origin.y-anchor.y)*planes[a].gy;
    }
    uint32_t reciprocal = 0;
    if (n == 2 && (f & 4)) {
        I dx = v[1].x-v[0].x, dy = v[1].y-v[0].y;
        reciprocal = sfu(10,pack(dx*dx+dy*dy,-8,0));
    }
    for (int yy = 0; yy < 64; ++yy) for (int xx = 0; xx < 64; ++xx) {
        int x = (int)origin.x+xx, y = (int)origin.y+yy;
        if (x >= t->width || y >= t->height) continue;
        int coverage = n == 3 ? (covered(v,x,y) ? 255 : 0) :
                       point_line_coverage(v,n,f,reciprocal,x,y);
        if (!coverage) continue;
        if ((f & 1) && !rectangle(state[1],state[2],x,y)) continue;
        int primary[4], color[4];
        for (int c = 0; c < 4; ++c) primary[c] = quantize(evaluate(planes[1+c],origin,x,y),8);
        memcpy(color,primary,sizeof color);
        for (int unit = 0; unit < 2; ++unit) {
            uint32_t *tex = state+8+unit*4;
            if (!(tex[0] & 1)) continue;
            BF quad[4][2], coord[2];
            Plane *p = planes+6+unit*3;
            for (int i = 0; i < 4; ++i) uv(p,origin,(x&~1)+(i&1),(y&~1)+(i>>1),quad[i]);
            int lambda = lod(quad,1 << (tex[0] >> 7 & 15),1 << (tex[0] >> 11 & 15));
            uv(p,origin,x,y,coord);
            if (n == 1 && (f & 8) && (f & (1 << (4+unit)))) {
                for (int i = 0; i < 4; ++i) {
                    quad[i][0] = (BF){16*((x&~1)+(i&1))+16-v[0].x,-4};
                    quad[i][1] = (BF){16*((y&~1)+(i>>1))+16-v[0].y,-4};
                }
                coord[0] = (BF){16*x+16-v[0].x,-4};
                coord[1] = (BF){16*y+16-v[0].y,-4};
                lambda = lod(quad,1 << (tex[0] >> 7 & 15),1 << (tex[0] >> 11 & 15));
            }
            int tex_color[4]; sample(g,tex,coord,lambda,tex_color);
            environment(color,tex_color,primary,tex);
        }
        if (f & (1 << 10)) {
            BF fog = evaluate(planes[5],origin,x,y);
            int q = fog.m <= 0 ? 0 : length((U)fog.m)+fog.e > 1 ? 4096 :
                    (int)shift(fog.m,-fog.e-12);
            q = imin(4096,q);
            for (int c = 0; c < 3; ++c)
                color[c] = (q*color[c]+(4096-q)*(int)(state[5] >> (8+8*c) & 255)+2048)/4096;
        }
        color[3] = (color[3]*coverage+127)/255;
        BF z = evaluate(planes[0],origin,x,y);
        int d = n == 3 && (f & 64) ? offset_depth(z,planes[0],state[3],state[4],t->bits) :
                quantize(z,t->bits);
        int i = yy*64+xx;
        buffer[i] = fragment(buffer[i],t,state,color,d);
    }
}
static void render(struct gpu2_emu *g, uint32_t target_address, uint32_t range)
{
    Target t;
    words(g,target_address,t.w,8);
    t.width = t.w[5] & 4095; t.height = t.w[5] >> 12 & 4095;
    t.rgba = !!(t.w[5] & (1 << 24)); t.packed = !!(t.w[5] & (1 << 25));
    t.bits = t.packed ? 24 : 16;
    Pixel buffer[4096];
    uint32_t state[32] = {0};
    for (int ty = range >> 5 & 31; ty <= (int)(range >> 15 & 31); ++ty)
        for (int tx = range & 31; tx <= (int)(range >> 10 & 31); ++tx) {
            XY origin = {tx*64,ty*64};
            int width = imin(64,t.width-tx*64), height = imin(64,t.height-ty*64);
            for (int y = 0; y < height; ++y) for (int x = 0; x < width; ++x)
                buffer[y*64+x] = target_read(g,&t,tx*64+x,ty*64+y);
            uint32_t block = t.w[7]+64*(ty*((t.width+63)/64)+tx);
            while (block) {
                uint32_t w[16]; words(g,block,w,16);
                for (int i = 0; i < (int)(w[15] >> 26 & 7); ++i) {
                    uint32_t *item = w+3*i, a = (item[0] & 0x7ffffff)*32;
                    int kind = item[0] >> 27 & 7;
                    if (kind == 3) words(g,a,state,32);
                    else if (kind <= 2) primitive(g,&t,buffer,origin,item,state,3-kind);
                    else if (kind == 4) {
                        uint32_t clear[8]; words(g,a,clear,8);
                        int color[4]; rgba(clear[0],color);
                        for (int c = 0; c < (t.rgba ? 4 : 3); ++c) {
                            int max = t.rgba ? 255 : c == 1 ? 63 : 31;
                            color[c] = (2*color[c]*max+255)/(2*255);
                        }
                        uint32_t flags = clear[2];
                        int mask = flags >> 8 & 255;
                        for (int y = 0; y < height; ++y) for (int x = 0; x < width; ++x) {
                            if ((flags & (1 << 16)) &&
                                !rectangle(clear[3],clear[4],tx*64+x,ty*64+y)) continue;
                            Pixel *p = &buffer[y*64+x];
                            for (int c = 0; c < (t.rgba ? 4 : 3); ++c)
                                if ((flags & 1) && (flags & (1 << (3+c)))) p->c[c] = color[c];
                            if ((flags & 2) && (flags & 128)) p->d = clear[1] & ((1<<t.bits)-1);
                            if (flags & 4) p->s = (p->s & (mask^255)) | ((clear[1] >> 24) & mask);
                        }
                    }
                }
                block = (w[15] & 0x3ffffff)*64;
            }
            for (int y = 0; y < height; ++y) for (int x = 0; x < width; ++x)
                target_write(g,&t,tx*64+x,ty*64+y,buffer[y*64+x]);
        }
}

static void free_frame(Frame *f) { if (f) { free(f->tails); free(f); } }
struct gpu2_emu *gpu2_emu_create(uint8_t *ddr, size_t bytes)
{
    struct gpu2_emu *g = calloc(1,sizeof *g);
    if (g) { g->ddr = ddr; g->bytes = bytes; }
    return g;
}
void gpu2_emu_destroy(struct gpu2_emu *g)
{
    free_frame(g->frames[0]); free_frame(g->frames[1]); free(g);
}
uint32_t gpu2_emu_read(const struct gpu2_emu *g, uint32_t offset)
{
    switch (offset) {
    case 0: return 0x60200; case 4: return g->ctrl;
    case 8: return (g->pending_count ? 1 : 2) | (g->error ? 4 : 0);
    case 12: return g->irq_en; case 16: return g->irq_stat; case 20: return g->err_code;
    case 32: return g->desc_base; case 36: return g->desc_count; case 44: return g->done_count;
    case 0x100: return g->slots[0] | g->slots[1] << 2;
    case 0x104: return g->retired_frame; case 0x108: return g->fence_seq;
    case 0x10c: return 0x23; case 0x110: return g->pending_count < 2 && !g->error;
    default: return 0;
    }
}
int gpu2_emu_irq(const struct gpu2_emu *g) { return !!(g->irq_stat & g->irq_en); }
void gpu2_emu_write(struct gpu2_emu *g, uint32_t offset, uint32_t v)
{
    switch (offset) {
    case 4:
        if (v & 8) {
            /* Spec 4: SOFT_RST resets registers/control; data RAM keeps contents. */
            for (int i = 0; i < 2; ++i) { free_frame(g->frames[i]); g->frames[i] = NULL; }
            g->ctrl = g->irq_en = g->irq_stat = g->err_code = 0;
            g->desc_base = g->desc_count = g->done_count = 0;
            g->retired_frame = g->fence_seq = g->slots[0] = g->slots[1] = 0;
            g->pixel_address = g->target_address = g->command_index = 0;
            g->error = g->pending_count = g->slot = 0;
            break;
        }
        g->ctrl = v & 1;
        if (v & 4) {
            g->pending_count = 0; g->slots[0] = g->slots[1] = 0; g->error = 0;
            for (int i = 0; i < 2; ++i) { free_frame(g->frames[i]); g->frames[i] = NULL; }
        }
        break;
    case 12: g->irq_en = v; break;
    case 16: g->irq_stat &= ~v; if (v & 2) g->err_code = 0; break;
    case 32: g->desc_base = v; break;
    case 36: g->desc_count = v; break;
    case 40:
        if (g->pending_count < 2 && !g->error) {
            g->pending[g->pending_count][0] = g->desc_base;
            g->pending[g->pending_count++][1] = g->desc_count;
        }
        break;
    default: break;
    }
}
void gpu2_emu_run(struct gpu2_emu *g)
{
    while (g->pending_count && !g->error) {
        for (uint32_t i = 0; i < g->pending[0][1]; ++i) {
            uint32_t w[8];
            g->command_index = i;
            words(g,g->pending[0][0]+32*i,w,8);
            switch (w[0] & 255) {
            case 1: words(g,w[2],g->state,32); g->pixel_address = w[3]; break;
            case 2:
                for (unsigned k = 0; k < (w[3] >> 10 & 2047); ++k) {
                    uint32_t a = w[2]+32*k;
                    g->program[(w[3] & 1023)+k] = readn(g,a,4) | (uint64_t)readn(g,a+4,4)<<32;
                }
                break;
            case 3:
                for (unsigned k = 0; k < (w[3] >> 7 & 255); ++k)
                    words(g,w[2]+16*k,g->constants[(w[3] & 127)+k],4);
                break;
            case 0x10: {
                g->slot = w[0] >> 8 & 1; g->target_address = w[2];
                free_frame(g->frames[g->slot]);
                Frame *f = calloc(1,sizeof *f);
                if (!f) { perror("gpu2 frame allocation"); abort(); }
                words(g,w[2],f->target,8);
                f->width = f->target[5] & 4095; f->height = f->target[5] >> 12 & 4095;
                f->va = f->target[6]; f->ca = w[3]; f->columns = (f->width+63)/64;
                f->count = f->columns*((f->height+63)/64);
                f->tails = calloc((size_t)f->count,sizeof *f->tails);
                if (!f->tails) { perror("gpu2 bin allocation"); abort(); }
                for (int k = 0; k < f->count; ++k) f->tails[k].address = f->target[7]+64*k;
                f->next = f->target[7]+64*f->count;
                g->frames[g->slot] = f; g->slots[g->slot] = 1; break;
            }
            case 0x11: {
                uint32_t c[8]; words(g,w[2],c,8);
                Frame *f = g->frames[g->slot];
                uint32_t item[3] = {w[2]/32 | 4u<<27,0,0};
                bin_bounds(g,f,0,0,f->width-1,f->height-1,!!(c[2] & (1<<16)),c[3],c[4],item,0);
                break;
            }
            case 0x20: case 0x21: draw(g,g->frames[g->slot],w); break;
            case 0x41: {
                Frame *f = g->frames[g->slot];
                for (int k = 0; k < f->count; ++k) tail_write(g,&f->tails[k],0);
                g->slots[g->slot] = 3;
                render(g,g->target_address,w[3]);
                g->retired_frame = w[1]; g->irq_stat |= 4; g->slots[g->slot] = 0; break;
            }
            case 0x42: g->fence_seq = w[1]; break;
            case 0x43: break;
            default: g->error = 1; g->err_code = 1; g->irq_stat |= 2; return;
            }
        }
        --g->pending_count; memcpy(g->pending[0],g->pending[1],sizeof g->pending[0]);
        ++g->done_count; g->irq_stat |= 1;
    }
}
