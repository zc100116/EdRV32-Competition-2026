"""Exact P18 S/Q,T/Q with independent nonunit and negative Q."""
from pathlib import Path
import random
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from tools.gpu.model.v2 import persp, setup


def packed(value):
    return ((value.e & 1023) << 19) | ((value.m < 0) << 18) | abs(value.m)


def generate(path):
    rng = random.Random(0x5291)
    boundary = (0, 1, -1, 3, -3, (1 << 17)-1, 1 << 17, (1 << 18)-1,
                (1 << 18)+1, -(1 << 18)-1)
    cases = [(persp.normal(a), persp.normal(b), persp.normal(q))
             for a in boundary for b in boundary for q in boundary]
    cases += [tuple(persp.normal(rng.randrange(-(1 << 61), 1 << 61),
                                 rng.randrange(-250, 151)) for _ in range(3))
              for _ in range(4096)]
    with path.open('w') as output:
        output.write(f'{len(cases)}\n')
        for s, t, q in cases:
            inverse = persp.inverse(q)
            expected = [persp.multiply(value, inverse) for value in (s, t)]
            values = [s, t, inverse, *expected]
            output.write(' '.join(f'{packed(value):x}' for value in values)+'\n')
