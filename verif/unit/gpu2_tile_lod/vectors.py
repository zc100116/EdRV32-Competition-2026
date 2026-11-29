"""Q16 rounding before log; spans from immutable quad derivative arithmetic."""
from pathlib import Path
import random
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from tools.gpu.model.v2 import persp, setup, pixel


def logarithm(span):
    if not span:
        return 0
    exponent = span.bit_length()-1
    mantissa = span >> (exponent-8) if exponent >= 8 else span << (8-exponent)
    return (exponent-16)*256+persp.log_entry(mantissa-256)


def generate(path):
    rng = random.Random(0x10d)
    cases = [(0, 0, 0)]
    mantissas = sorted({max(1 << 17, min((1 << 18)-1, (1 << 17)+512*i+offset))
                        for i in range(256) for offset in (-1, 0, 1, 255, 256, 511)})
    for e in (-512, *range(-36, -15), -1, 0, 511):
        for m in mantissas:
            cases.append((m, e, logarithm(setup.shift(m, -e-16))))
    for _ in range(4096):
        width, height = 1 << rng.randrange(12), 1 << rng.randrange(12)
        quad = [tuple(persp.normal(rng.randrange(-(1 << 61), 1 << 61),
                                   rng.randrange(-300, 151)) for _ in range(2))
                for _ in range(4)]
        scaled = [tuple(setup.BF(value.m, value.e+size.bit_length()-1)
                        for value, size in zip(uv, (width, height))) for uv in quad]
        deltas = [persp.subtract(scaled[b][axis], scaled[a][axis])
                  for a, b in ((0, 1), (2, 3), (0, 2), (1, 3)) for axis in (0, 1)]
        maximum = max(deltas, key=lambda value: abs(pixel.exact(value)))
        cases.append((abs(maximum.m), maximum.e, persp.lod(quad, width, height)))
    with path.open('w') as output:
        output.write(f'{len(cases)}\n')
        for m, e, expected in cases:
            output.write(f'{m:x} {e & 1023:x} {expected & ((1 << 20)-1):x}\n')
