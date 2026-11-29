"""Contiguous level bases and four texel byte addresses from the immutable v2 model."""
from pathlib import Path
import random
import sys

ROOT = Path(__file__).resolve().parents[4]
sys.path.insert(0, str(ROOT))
from tools.gpu.model.v2 import texture


def generate(path):
    rng = random.Random(0x64ba5e)
    configs = []
    for fmt in range(8):
        for lw in (0, 1, 2, 3, 4, 6, 8):
            for lh in (0, 1, 2, 3, 4, 6, 8):
                base = rng.randrange(1, 1 << 18)*64
                queries = []
                for level, (width, height) in enumerate(texture.mip_dimensions(1 << lw, 1 << lh)):
                    points = [(x % width, y % height) for x, y in
                              ((0, 0), (3, 3), (7, 7), (15, 15), (width-1, height-1))]
                    points += [(rng.randrange(width), rng.randrange(height)) for _ in range(5)]
                    for x, y in points:
                        xx = texture.address(x+1, width, rng.choice(('REPEAT', 'CLAMP_TO_EDGE')))
                        yy = texture.address(y+1, height, rng.choice(('REPEAT', 'CLAMP_TO_EDGE')))
                        if rng.randrange(5) == 0:
                            xx, yy = x, y
                        addresses = [texture.texel_address(base, 1 << lw, 1 << lh,
                                                          texture.FORMATS[fmt], level, a, b)
                                     for a, b in ((x, y), (xx, y), (x, yy), (xx, yy))]
                        level_base = texture.texel_address(base, 1 << lw, 1 << lh,
                                                          texture.FORMATS[fmt], level, 0, 0)
                        queries.append((level, x, xx, y, yy, level_base,
                                        max(0, lw-level), max(0, lh-level),
                                        sum(address << (32*i) for i, address in enumerate(addresses))))
                rng.shuffle(queries)
                configs.append((base, lw, lh, fmt, max(lw, lh), queries))
    with path.open('w') as output:
        output.write(f'{len(configs)}\n')
        for base, lw, lh, fmt, last, queries in configs:
            output.write(f'{base:x} {lw:x} {lh:x} {fmt:x} {last:x} {len(queries):d}\n')
            for row in queries:
                output.write(' '.join(f'{value:x}' for value in row)+'\n')
