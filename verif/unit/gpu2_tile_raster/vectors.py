"""Generate exact triangle coverage from the read-only GPU v2 Python model."""
from pathlib import Path
import random
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from tools.gpu.model.v2 import raster


def generate(path):
    rng = random.Random(0x27548)
    cases = [
        (((0, 0), (1024, 0), (1024, 1024)), (0, 0), (64, 64), None),
        (((0, 0), (1024, 1024), (0, 1024)), (0, 0), (64, 64), None),
        (((7, 7), (8, 7), (7, 8)), (0, 0), (64, 64), None),
        (((0, 0), (1023, 1022), (1024, 1023)), (0, 0), (64, 64), None),
        (((-1024, -1024), (2048, -1024), (-1024, 2048)),
         (0, 0), (63, 47), (7, 5, 25, 17)),
        (((-(1 << 31), -(1 << 31)), ((1 << 31)-1, -(1 << 31)),
          (0, (1 << 31)-1)), (19, 11), (1280, 720), None),
    ]
    # Shared edges through pixel centers, translated across a tile boundary.
    for delta in (-1, 0, 1):
        a, b, c, d = (8, 8), (2056+delta, 8), (2056+delta, 2056), (8, 2056)
        for tx in (0, 1):
            cases.extend(((v, (tx, 0), (1280, 720), None)
                          for v in ((a, b, c), (a, c, d))))
    for _ in range(24):
        tile = rng.randrange(20), rng.randrange(12)
        ox, oy = (k * 1024 for k in tile)
        vertices = tuple((ox + rng.randrange(-1024, 2048),
                          oy + rng.randrange(-1024, 2048)) for _ in range(3))
        if raster.edge(*vertices) == 0:
            raise ValueError('random triangle is degenerate')
        scissor = (rng.randrange(1280), rng.randrange(720),
                   rng.randrange(1280), rng.randrange(720))
        cases.append((vertices, tile, (1280, 720), scissor))
    with path.open('w') as output:
        output.write(f'{len(cases)}\n')
        for vertices, tile, target, scissor in cases:
            vertices = raster.positive(vertices)
            center = tile[0] * 1024 + 8, tile[1] * 1024 + 8
            edges = tuple(zip(vertices, vertices[1:] + vertices[:1]))
            fields = [raster.edge(a, b, center) & ((1 << 67)-1) for a, b in edges]
            fields += [(-(b[1]-a[1]) * 16) & ((1 << 37)-1) for a, b in edges]
            fields += [((b[0]-a[0]) * 16) & ((1 << 37)-1) for a, b in edges]
            fields += [sum(int(raster.top_left(a, b)) << k
                           for k, (a, b) in enumerate(edges))]
            fields += [*tile, *target, int(scissor is not None),
                       *(scissor if scissor is not None else (0, 0, 0, 0))]
            output.write(' '.join(f'{v:x}' for v in fields) + '\n')
            for quad_y in range(0, 64, 2):
                for quad_x in range(0, 64, 2):
                    for y, x in ((quad_y, quad_x), (quad_y+1, quad_x)):
                        mask = 0
                        for lane in range(2):
                            gx, gy = tile[0]*64 + x + lane, tile[1]*64 + y
                            visible = gx < target[0] and gy < target[1]
                            if scissor is not None:
                                sx, sy, sw, sh = scissor
                                visible &= sx <= gx < sx+sw and sy <= gy < sy+sh
                            mask |= int(visible and raster.covered(vertices, gx, gy)) << lane
                        output.write(f'{mask:x}\n')


if __name__ == '__main__':
    generate(Path(sys.argv[1]))
