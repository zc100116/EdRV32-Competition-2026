"""N18 plane normalization expectations from the GPU v2 model."""
from pathlib import Path
import random
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from tools.gpu.model.v2 import persp, setup
from verif.unit.gpu2_tile_relocate.vectors import large_viewport


def generate(path):
    rng = random.Random(0x1860)
    values = [(0, -300), (0, 300), (-(1 << 61), 0)]
    for bit in range(61):
        for delta in (-1, 0, 1):
            value = (1 << bit) + delta
            values.extend((sign*value, rng.randrange(-300, 301)) for sign in (-1, 1))
    for amount in range(1, 44):
        for low in (-1, 0, 1):
            value = (131073 << amount) + (1 << (amount-1)) + low
            values.extend((sign*value, rng.randrange(-300, 301)) for sign in (-1, 1))
    values += [(rng.randrange(-(1 << 61), 1 << 61), rng.randrange(-300, 301))
               for _ in range(4096)]
    values += [(setup.evaluate(c['plane'], c['origin'], x, y).m, c['source'][3])
               for c in large_viewport() for x, y in c['quad']]
    with path.open('w') as output:
        output.write(f'{len(values)}\n')
        for m, e in values:
            value = persp.normal(m, e)
            packed = ((value.e & 1023) << 19) | ((value.m < 0) << 18) | abs(value.m)
            output.write(f'{m & ((1 << 62)-1):x} {e & 1023:x} {packed:x}\n')


if __name__ == '__main__':
    generate(Path(sys.argv[1]))
