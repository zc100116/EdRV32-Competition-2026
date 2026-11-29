"""Area mantissa, physical inverse exponent, and shared-SFU RCP64 constants."""
from pathlib import Path
import random
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from tools.gpu.model.v2 import fp32, setup, raster
from tools.gpu.model.v2.sfu import RCP


def generate(path):
    rng = random.Random(0xa4ea64)
    areas = {1, 2, 3, (1 << 32)-1, 1 << 32, (1 << 36)-1}
    for bit in range(36):
        areas.update(max(1, (1 << bit)+offset) for offset in (-1, 0, 1))
    for index in range(64):
        for offset in (-1, 0, 1):
            value = (1 << 31)+(index << 25)+offset
            areas.add(value)
            areas.add(value << 4)
    values = sorted(areas)
    values += [rng.randrange(1, 1 << 36) for _ in range(4096)]
    for _ in range(2048):
        vertices = [(rng.randrange(65537), rng.randrange(65537)) for _ in range(3)]
        area = abs(raster.edge(*vertices))
        if area:
            values.append(area)
    with path.open('w') as output:
        output.write(f'{len(values)}\n')
        for area in values:
            k = area.bit_length()-1
            m = setup.shift(area, k-31)
            if m == 1 << 32:
                m >>= 1
                k += 1
            seed_m, seed_e = fp32.finite(RCP[(m-(1 << 31)) >> 25])
            seed = setup.shift(seed_m, -31-seed_e)
            expected = (((-31-k) & 1023) << 64) | (seed << 32) | m
            output.write(f'{area:x} {expected:x}\n')
