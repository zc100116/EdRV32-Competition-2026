"""Every normalized P18 mantissa/sign plus full unsigned-product boundaries."""
from pathlib import Path
import random
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from tools.gpu.model.v2 import persp, setup


def packed(value):
    return ((value.e & 1023) << 19) | ((value.m < 0) << 18) | abs(value.m)


def generate(path):
    rng = random.Random(0x18c0)
    values = [setup.BF(0)]
    values += [setup.BF(sign*m, rng.randrange(-400, 401))
               for sign in (-1, 1) for m in range(1 << 17, 1 << 18)]
    boundary = (0, 1, (1 << 17)-1, 1 << 17, (1 << 18)-1)
    with path.open('w') as output:
        output.write(f'{len(values)}\n')
        for index, q in enumerate(values):
            if index < len(boundary)**2:
                a, b = boundary[index // len(boundary)], boundary[index % len(boundary)]
            else:
                a, b = rng.randrange(1 << 18), rng.randrange(1 << 18)
            q1 = setup.BF(-(1 if q.m > 0 else -1)*((3 << 17)-1-abs(q.m)), -q.e) if q.m else q
            output.write(f'{packed(q):x} {packed(persp.inverse(q)):x} {a:x} {b:x} {a*b:x} '
                         f'{packed(q1):x} {packed(persp.inverse(q1)):x}\n')
