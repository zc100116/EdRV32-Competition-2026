"""Q16 fixed Z/RGBA/fog planes (gpu-v2-spec 2.6.11) vs exact quantization: 1-LSB rate.
Run from the repository root: python3 tools/gpu2/fixed_plane_diff.py"""
from pathlib import Path
import random
import struct
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from tools.gpu.model.v2 import pixel, raster, setup  # noqa: E402
def f32(x): return struct.unpack('<I', struct.pack('<f', x))[0]
rng = random.Random(7)
stats = {'c': [0, 0, 0], 'z16': [0, 0, 0], 'z24': [0, 0, 0], 'fog': [0, 0, 0]}
for n in range(400):
    origin = (64 * rng.randrange(0, 20), 64 * rng.randrange(0, 12))
    vs = [(16 * origin[0] + rng.randrange(-400, 1500), 16 * origin[1] + rng.randrange(-400, 1500)) for _ in range(3)]
    if not raster.edge(*vs): continue
    anchor = setup.anchor(vs)
    def plane(vals): return setup.relocate(setup.source48(vs, [setup.from_fp32(f32(v)) for v in vals]), anchor, origin)
    pc = plane([rng.random() for _ in range(3)]); pz = plane([rng.random() for _ in range(3)])
    fc = setup.fixed_plane(pc, 255, 26); f16 = setup.fixed_plane(pz, 65535, 42); f24 = setup.fixed_plane(pz, (1 << 24) - 1, 42)
    ff = setup.fixed_plane(pc, 4096, 31)
    cov = raster.coverage(vs, 0)
    for y in range(origin[1], origin[1] + 64):
        for x in range(origin[0], origin[0] + 64):
            if not cov(x, y): continue
            vc = setup.evaluate(pc, origin, x, y); vz = setup.evaluate(pz, origin, x, y)
            for key, exact, fixed in (('c', setup.quantize(vc, 8), setup.fixed_output(fc, origin, x, y, 255)),
                                      ('z16', pixel.quantize(pixel.exact(vz), 16), setup.fixed_output(f16, origin, x, y, 65535)),
                                      ('z24', pixel.quantize(pixel.exact(vz), 24), setup.fixed_output(f24, origin, x, y, (1 << 24) - 1)),
                                      ('fog', pixel.nearest(min(1, max(0, pixel.exact(vc))) * 4096), setup.fixed_output(ff, origin, x, y, 4096))):
                s = stats[key]; s[0] += 1
                if exact != fixed: s[1] += 1; s[2] = max(s[2], abs(exact - fixed))
for k, (total, diff, mx) in stats.items():
    print(f'{k}: pixels {total} differ {diff} ({100.0 * diff / max(1, total):.4f}%) max |diff| {mx}')
