"""Unbounded Q8 rounding, negative repeat, and per-tap clamp from immutable model."""
from pathlib import Path
import random
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from tools.gpu.model.v2 import setup, persp, texture


def generate(path):
    rng = random.Random(0x8a715)
    exponents = (-512, -35, -34, -32, -31, -26, -25, -24, -23, -22, -21,
                 -18, -17, -16, -15, -14, -13, -12, -11, -10, -9, -8, -7, -1, 0, 511)
    values = [(setup.BF(sign*m, e), log, clamp, linear)
              for e in exponents for m in (131072, 131073, 196607, 262143)
              for sign in (-1, 1) for log in (0, 1, 2, 3, 6, 8, 15)
              for clamp in (0, 1) for linear in (0, 1)]
    values += [(setup.BF(0), log, clamp, linear) for log in range(16)
               for clamp in (0, 1) for linear in (0, 1)]
    values += [(setup.BF(rng.choice((-1, 1))*rng.randrange(1 << 17, 1 << 18),
                         rng.randrange(-512, 512)), rng.randrange(16),
                rng.randrange(2), rng.randrange(2)) for _ in range(4096)]
    with path.open('w') as output:
        output.write(f'{len(values)}\n')
        for value, log, clamp, linear in values:
            size = 1 << log
            q8, _ = persp.texel_q8((value, value), size, size)
            if linear:
                integer, fraction = divmod(q8-128, 256)
                second = integer+1
            else:
                integer, fraction = q8 // 256, 0
                second = integer
            wrap = 'CLAMP_TO_EDGE' if clamp else 'REPEAT'
            a = texture.address(integer, size, wrap)
            b = texture.address(second, size, wrap)
            expected = (fraction << 32) | (b << 16) | a
            packed = ((value.e & 1023) << 19) | ((value.m < 0) << 18) | abs(value.m)
            output.write(f'{packed:x} {log:x} {clamp:x} {linear:x} {expected:x}\n')
