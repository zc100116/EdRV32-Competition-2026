"""persp.py — GPU v2 §2.6.9–10; v0.6 §2.13.8–14.
Integer 18-bit normalization, projective coordinates and quad LOD.
Inputs are source48 BF values, never host floats; no clock domain.
"""
from functools import lru_cache

from .setup import BF, shift


def normal(m, e=0):
    if not m:
        return BF(0)
    amount = abs(m).bit_length() - 18
    value = shift(m, amount)
    if abs(value) == 1 << 18:
        value = shift(value, 1)
        amount += 1
    return BF(value, e + amount)


def multiply(a, b):
    return normal(a.m * b.m, a.e + b.e)


def subtract(a, b):
    if not b.m:
        return a
    if not a.m:
        return BF(-b.m, b.e)
    e = max(a.e, b.e) - 3
    return normal(shift(a.m, e - a.e) - shift(b.m, e - b.e), e)


def inverse(q):
    if not q.m:
        return BF(0)
    m = abs(q.m)
    index = (m - (1 << 17)) >> 7
    denominator = 2048 + 2 * index + 1
    seed = ((1 << 28) + denominator // 2) // denominator
    product = shift(m * seed, 17)
    result = shift(seed * ((2 << 17) - product), 17)
    return normal(-result if q.m < 0 else result, -34 - q.e)


def coordinates(s, t, q):
    """Return normalized U,V (before size scaling or Q8 rounding)."""
    w = inverse(normal(q.m, q.e))
    return tuple(multiply(normal(a.m, a.e), w) for a in (s, t))


def texel_q8(uv, width, height):
    return tuple(shift(a.m * size, -a.e - 8)
                 for a, size in zip(uv, (width, height)))


@lru_cache(maxsize=None)
def log_entry(index):
    # Integer repeated squaring constructs R(256*log2(1+i/256)).
    value = (1 << 64) + (index << 56)
    fraction = 0
    for _ in range(24):
        value = value * value >> 64
        bit = value >= 2 << 64
        if bit:
            value >>= 1
        fraction = (fraction << 1) | bit
    return shift(fraction, 16)


def lod(quad, width, height):
    """Four normalized U,V helper pairs in row order -> signed Q8 lambda.

    Differences use base-level texel units; POT scaling changes only exponent.
    A zero span has lambda zero, as specified by v0.6 §2.6.
    """
    scaled = [tuple(BF(a.m, a.e + size.bit_length() - 1)
                    for a, size in zip(uv, (width, height))) for uv in quad]
    span = 0
    for a, b in ((0, 1), (2, 3), (0, 2), (1, 3)):
        for c in (0, 1):
            delta = subtract(scaled[b][c], scaled[a][c])
            span = max(span, shift(abs(delta.m), -delta.e - 16))
    return lod_span(span)


def lod_span(span):
    """Q16 texel span -> signed Q8 lambda (Q8 log2 table); a zero span gives zero."""
    if not span:
        return 0
    exponent = span.bit_length() - 1
    mantissa = span >> (exponent - 8) if exponent >= 8 else span << (8 - exponent)
    return (exponent - 16) * 256 + log_entry(mantissa - 256)
