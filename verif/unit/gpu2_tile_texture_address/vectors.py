"""Per-cycle changing levels/formats and unbounded P18 coordinates."""
from pathlib import Path
import random
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from tools.gpu.model.v2 import setup, persp, texture


def packed(value):
    return ((value.e & 1023) << 19) | ((value.m < 0) << 18) | abs(value.m)


def generate(path):
    rng = random.Random(0x4add6)
    cases = []
    directed = [(setup.BF(sign*m, e), setup.BF(-sign*m, e+1))
                for e in (-512, -40, -26, -25, -24, -23, -18, -17, -16, -8, 0, 510)
                for sign in (-1, 1) for m in (131072, 131073, 262143)]
    directed += [(setup.BF(0), setup.BF(0))]
    for fmt in range(8):
        for u, v in directed:
            cases.append((fmt, u, v))
    for _ in range(8192):
        uv = [setup.BF(rng.choice((-1, 1))*rng.randrange(1 << 17, 1 << 18),
                       rng.randrange(-512, 512)) for _ in range(2)]
        cases.append((rng.randrange(8), *uv))
    with path.open('w') as output:
        output.write(f'{len(cases)}\n')
        for fmt, u, v in cases:
            lw, lh = rng.randrange(9), rng.randrange(9)
            level = rng.randrange(max(lw, lh)+1)
            base = rng.randrange(1, 1 << 18)*64
            width, height = 1 << max(0, lw-level), 1 << max(0, lh-level)
            clamp_s, clamp_t, linear = (rng.randrange(2) for _ in range(3))
            uv8 = persp.texel_q8((u, v), width, height)
            axes = []
            fractions = []
            for coordinate, size, clamp in zip(uv8, (width, height), (clamp_s, clamp_t)):
                index, fraction = divmod(coordinate-128, 256) if linear else (coordinate//256, 0)
                indices = (index, index+1) if linear else (index, index)
                axes.append(tuple(texture.address(value, size,
                                                  'CLAMP_TO_EDGE' if clamp else 'REPEAT')
                                  for value in indices))
                fractions.append(fraction)
            addresses = [texture.texel_address(base, 1 << lw, 1 << lh, texture.FORMATS[fmt],
                                               level, x, y)
                         for x, y in ((axes[0][0], axes[1][0]), (axes[0][1], axes[1][0]),
                                      (axes[0][0], axes[1][1]), (axes[0][1], axes[1][1]))]
            level_base = texture.texel_address(base, 1 << lw, 1 << lh,
                                               texture.FORMATS[fmt], level, 0, 0)
            expected = sum(address << (32*i) for i, address in enumerate(addresses))
            expected |= fractions[0] << 128 | fractions[1] << 136 | fmt << 144 | linear << 147
            output.write(f'{packed(u):x} {packed(v):x} {level_base:x} '
                         f'{max(0, lw-level):x} {max(0, lh-level):x} {fmt:x} '
                         f'{clamp_s:x} {clamp_t:x} {linear:x} {expected:x}\n')
