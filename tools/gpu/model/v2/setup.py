"""setup.py — GPU v2 §2.6.1–8,10 source48 geometry arithmetic.
Full integer products, half-away rounding, exact tile/pixel relocation.
Values are BF(m,e) memory objects; no byte format or clock domain.
"""
from dataclasses import dataclass
from . import fp32
from .raster import edge
from .sfu import RCP


@dataclass(frozen=True)
class BF:
    m: int
    e: int = 0


def shift(m, amount):
    if amount <= 0:
        return m << -amount
    q = (abs(m) + (1 << (amount - 1))) >> amount
    return -q if m < 0 else q


def normal(m, e=0):
    if m == 0:
        return BF(0, 0)
    amount = abs(m).bit_length() - 47
    value = shift(m, amount)
    if abs(value) >= 1 << 47:
        amount += 1
        value = shift(m, amount)
    return BF(value, e + amount)


def from_fp32(word):
    m, e = fp32.finite(word)
    return normal(m, e)


def plus(a, b):
    if a.m == 0:
        return b
    if b.m == 0:
        return a
    e = max(a.e, b.e) - 3
    return normal(shift(a.m, e - a.e) + shift(b.m, e - b.e), e)


def times(a, b):
    return normal(a.m * b.m, a.e + b.e)


def inverse_area(area):
    k = area.bit_length() - 1
    m = shift(area, k - 31)
    if m == 1 << 32:
        m >>= 1
        k += 1
    seed, exponent = fp32.finite(RCP[(m - (1 << 31)) >> 25])
    y = shift(seed, -31 - exponent)
    for _ in range(2):
        y = shift(y * ((2 << 31) - shift(m * y, 31)), 31)
    return BF(y, -31 - k)


def anchor(vertices):
    return tuple(min(p[k] for p in vertices) // 1024 * 64 for k in (0, 1))


def source48(vertices, values):
    """One to three vertices and their BF attributes -> (S,gx,gy,e)."""
    if len(vertices) == 1:
        v = normal(values[0].m, values[0].e)
        return v.m, 0, 0, v.e
    a, b = vertices[:2]
    c = vertices[2] if len(vertices) == 3 else None
    if c is not None and edge(a, b, c) < 0:
        b, c = c, b
        values = (values[0], values[2], values[1])
    inv = inverse_area(edge(a, b, c) if c is not None else
                       (b[0] - a[0]) ** 2 + (b[1] - a[1]) ** 2)
    attrs = [normal(v.m, v.e) for v in values]
    e = max((v.e for v in attrs if v.m), default=0)
    aligned = [shift(v.m, e - v.e) for v in attrs]
    v0, v1 = aligned[:2]
    v2 = aligned[2] if c is not None else 0
    d1, d2 = v1 - v0, v2 - v0
    dx1, dy1 = b[0] - a[0], b[1] - a[1]
    if c is None:
        nx, ny = d1 * dx1, d1 * dy1
    else:
        dx2, dy2 = c[0] - a[0], c[1] - a[1]
        nx, ny = d1 * dy2 - d2 * dy1, dx1 * d2 - dx2 * d1
    gx = times(normal(nx, e + 4), inv)
    gy = times(normal(ny, e + 4), inv)
    ax, ay = anchor(vertices)
    px = times(gx, BF(16 * ax + 8 - a[0], -4))
    py = times(gy, BF(16 * ay + 8 - a[1], -4))
    start = plus(BF(v0, e), plus(px, py))
    common = max((v.e + abs(v.m).bit_length()
                  for v in (start, gx, gy) if v.m), default=47) - 47
    fields = tuple(shift(v.m, common - v.e) for v in (start, gx, gy))
    if max(map(abs, fields)) >= 1 << 47:
        common += 1
        fields = tuple(shift(v.m, common - v.e) for v in (start, gx, gy))
    return (*fields, common)


def relocate(record, source_anchor, tile):
    s, gx, gy, e = record
    return (s + (tile[0] - source_anchor[0]) * gx
            + (tile[1] - source_anchor[1]) * gy, gx, gy, e)


def evaluate(record, origin, x, y):
    s, gx, gy, e = record
    return BF(s + (x - origin[0]) * gx + (y - origin[1]) * gy, e)


FIXED_BITS = 16


def fixed_plane(record, scale, width, offset=0):
    """§2.6.11: tile-origin Z/RGBA/fog plane times its output scale, R to Q16, kept
    modulo 2^width; offset is an already rounded Q16 addend of the start value."""
    s, gx, gy, e = record
    mask = (1 << width) - 1

    def convert(v):
        return shift(v * scale, -(e + FIXED_BITS))
    return ((convert(s) + offset) & mask, convert(gx) & mask, convert(gy) & mask, width)


def fixed_output(record, origin, x, y, maximum):
    """§2.6.11: Q16 pixel value as signed width-bit, R to an integer, clamped."""
    s, gx, gy, width = record
    t = (s + (x - origin[0]) * gx + (y - origin[1]) * gy) & ((1 << width) - 1)
    if t >> (width - 1):
        t -= 1 << width
    return min(maximum, max(0, (t + (1 << (FIXED_BITS - 1))) >> FIXED_BITS))


def quantize(value, bits):
    """§2.6.10 normalized BF depth (16/24) or color (8) at output."""
    maximum = (1 << bits) - 1
    return min(maximum, max(0, shift(value.m * maximum, -value.e)))
