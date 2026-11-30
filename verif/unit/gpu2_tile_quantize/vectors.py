"""PRIMARY, depth and fog integer codes from immutable v2 exact arithmetic."""
from pathlib import Path
import random
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from tools.gpu.model.v2 import setup, pixel
from verif.unit.gpu2_tile_relocate.vectors import large_viewport


def generate(path):
    rng = random.Random(0x8241216)
    exponents = (-512, -100, -85, -84, -64, -32, -24, -16, -13, -12,
                 -9, -8, -1, 0, 1, 511)
    mantissas = (0, 1, -1, 3, 5, 127, 128, 129, 255, 256, 257,
                 (1 << 61)-1, -(1 << 61))
    values = [(m, e, kind) for kind in range(4) for e in exponents for m in mantissas]
    values += [(rng.randrange(-(1 << 61), 1 << 61), rng.randrange(-512, 512),
                rng.randrange(4)) for _ in range(16384)]
    values += [(setup.evaluate(c['plane'], c['origin'], x, y).m, c['source'][3], kind)
               for c in large_viewport() for x, y in c['quad'] for kind in range(4)]
    values += [((1 << (-e))+delta, e, kind)
               for e in range(-1, -61, -1) for delta in range(-2, 3) for kind in range(4)]
    with path.open('w') as output:
        output.write(f'{len(values)}\n')
        for m, e, kind in values:
            value = setup.BF(m, e)
            if kind == 3:
                expected = pixel.nearest(min(1, max(0, pixel.exact(value))) * 4096)
            else:
                expected = setup.quantize(value, (8, 16, 24)[kind])
            output.write(f'{m & ((1 << 62)-1):x} {e & 1023:x} {kind:x} {expected:x}\n')
