"""Direct scratch-write N48 expectations from the immutable GPU v2 model."""
from pathlib import Path
import random
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from tools.gpu.model.v2 import setup


def generate(path):
    rng = random.Random(0x4804)
    values = [(0, -300), (0, 300), (-(1 << 81), 0)]
    for bit in range(81):
        for delta in (-1, 0, 1):
            values.extend((sign*((1 << bit)+delta), rng.randrange(-300, 301))
                          for sign in (-1, 1))
    for shift in range(1, 35):
        for delta in (-1, 0, 1):
            values.extend((sign*((((1 << 47)-1) << shift) + (1 << (shift-1))+delta),
                           rng.randrange(-300, 301)) for sign in (-1, 1))
    values += [(rng.randrange(-(1 << 81), 1 << 81), rng.randrange(-300, 301))
               for _ in range(4096)]
    values = [(m, e, 0) for m, e in values]
    values += [(m, e, 1) for m in (0, 1, -1, 17, -17, (1 << 47)-1, -((1 << 47)-1))
               for e in (-300, 0, 300)]
    with path.open('w') as output:
        output.write(f'{len(values)}\n')
        for mantissa, exponent, passthrough in values:
            value = ((setup.BF(mantissa, exponent) if mantissa else setup.BF(0, 0))
                     if passthrough else setup.normal(mantissa, exponent))
            expected = ((value.e & 1023) << 48) | (value.m & ((1 << 48)-1))
            key = (value.e + abs(value.m).bit_length()) & 1023 if value.m else 0
            output.write(f'{mantissa & ((1 << 82)-1):x} {exponent & 1023:x} '
                         f'{passthrough:x} {expected:x} {key:x}\n')
