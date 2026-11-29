"""P18 guarded subtraction, including zero identity and alignment rounding ties."""
from pathlib import Path
import random
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from tools.gpu.model.v2 import persp, setup


def packed(value):
    return ((value.e & 1023) << 19) | ((value.m < 0) << 18) | abs(value.m)


def generate(path):
    rng = random.Random(0x518b)
    boundary = (0, 1, -1, 3, -3, (1 << 17)-1, 1 << 17, (1 << 18)-1,
                (1 << 18)+1, -(1 << 18)-1)
    cases = [(persp.normal(a, e), persp.normal(b, e))
             for a in boundary for b in boundary for e in (-300, -20, 0, 150)]
    for gap in range(801):
        for sign in (-1, 1):
            cases.append((setup.BF(sign*((1 << 18)-1), 400),
                          setup.BF(-sign*((1 << 17)+1), 400-gap)))
            cases.append((setup.BF(sign*(1 << 17), 400-gap), setup.BF(0)))
            cases.append((setup.BF(0), setup.BF(sign*(1 << 17), 400-gap)))
    cases += [tuple(persp.normal(rng.randrange(-(1 << 61), 1 << 61),
                                 rng.randrange(-300, 151)) for _ in range(2))
              for _ in range(4096)]
    with path.open('w') as output:
        output.write(f'{len(cases)}\n')
        for a, b in cases:
            output.write(f'{packed(a):x} {packed(b):x} {packed(persp.subtract(a, b)):x}\n')
