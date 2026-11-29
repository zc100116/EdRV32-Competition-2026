"""Helper-inclusive 2x2 LOD from the immutable normalized projective model."""
from pathlib import Path
import random
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from tools.gpu.model.v2 import persp, setup
from verif.unit.gpu2_tile_relocate.vectors import large_viewport


def packed(value):
    return ((value.e & 1023) << 19) | ((value.m < 0) << 18) | abs(value.m)


def generate(path):
    rng = random.Random(0x24d)
    zero = setup.BF(0)
    cases = [(0, 0, [(zero, zero)]*4)]
    for value in large_viewport():
        quad = [(persp.normal(setup.evaluate(value['plane'], value['origin'], x, y).m,
                              value['source'][3]), zero) for x, y in value['quad']]
        cases.append((0, 0, quad))
    for _ in range(4096):
        quad = []
        for sample in range(4):
            values = [persp.normal(rng.randrange(-(1 << 61), 1 << 61),
                                    rng.randrange(-220, 101)) for _ in range(3)]
            if sample == 0 and len(cases) % 17 == 0:
                values[2] = zero
            quad.append(persp.coordinates(*values))
        cases.append((rng.randrange(12), rng.randrange(12), quad))
    with path.open('w') as output:
        output.write(f'{len(cases)}\n')
        for w, h, quad in cases:
            expected = persp.lod(quad, 1 << w, 1 << h)
            output.write(f'{w:x} {h:x} {expected & ((1 << 20)-1):x} ')
            output.write(' '.join(f'{packed(value):x}' for uv in quad for value in uv)+'\n')
