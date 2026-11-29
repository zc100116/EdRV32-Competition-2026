"""Target load/store byte expectations from the read-only Python v2 Target and Ddr."""
import random
import struct
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / 'tools/gpu/model'))
from v2.ddr import Ddr
from v2.tile import Target
from v2.pixel import Pixel


def vectors(path, color_bits, depth_bits):
    rng = random.Random(0x475250 + color_bits * 100 + depth_bits)
    ddr = Ddr()
    bases = (0xfc0, 0x100fc0, 0x200fc0)
    cases = 0
    with path.open('w') as f:
        def case(rgba, packed, load, store, width, height, tx, ty):
            nonlocal cases
            cb, db = (4 if rgba else 2), (4 if packed else 2)
            cp, dp, sp = ((width * b + 31) // 32 * 32 for b in (cb, db, 1))
            flags = (width | height << 12 | rgba << 24 | packed << 25 |
                     load << 26 | store << 29)
            descriptor = (*bases, cp, dp | sp << 16, flags, 0, 64)
            ddr.write(0, struct.pack('<8I', *descriptor))
            target = Target(ddr, 0)
            f.write(f'H {rgba} {packed} {load} {store} {width} {height} {tx} {ty} {cp} {dp} {sp}\n')
            ranges = [(bases[0], cp * height), (bases[1], dp * height)]
            if not packed:
                ranges.append((bases[2], sp * height))
            for base, size in ranges:
                data = bytes(rng.randrange(256) for _ in range(size))
                ddr.write(base, data)
                for off in range(0, size, 32):
                    f.write(f'M {base + off:x} {int.from_bytes(data[off:off+32], "little"):064x}\n')
            f.write('B\n')
            for y in range(ty*64, min(ty*64+64, height)):
                for x in range(tx*64, min(tx*64+64, width), 2):
                    cs = ds = ss = mask = 0
                    for lane in range(2):
                        if x + lane >= width:
                            continue
                        old = target.read(ddr, x + lane, y)
                        c = (int.from_bytes(bytes(old.color), 'little') if rgba else
                             old.color[0] << 11 | old.color[1] << 5 | old.color[2])
                        cs |= c << (color_bits * lane)
                        ds |= old.depth << (depth_bits * lane)
                        ss |= old.stencil << (8 * lane)
                        mask |= 1 << lane
                    pair = (y % 64)*32 + x % 64//2
                    f.write(f'L {pair:x} {cs:x} {ds:x} {ss:x} {mask:x}\n')
            # Replace the tile contents using arbitrary native values; Target.write owns masks.
            for y in range(ty*64, min(ty*64+64, height)):
                for x in range(tx*64, min(tx*64+64, width), 2):
                    cs = ds = ss = 0
                    for lane in range(2):
                        c = rng.randrange(1 << (32 if rgba else 16))
                        d, s = rng.randrange(1 << (24 if packed else 16)), rng.randrange(256)
                        cs |= c << (color_bits*lane)
                        ds |= d << (depth_bits*lane)
                        ss |= s << (8*lane)
                        if x + lane < width:
                            color = tuple(c.to_bytes(4, 'little')) if rgba else (c >> 11, c >> 5 & 63, c & 31)
                            target.write(ddr, x + lane, y, Pixel(color, d, s))
                    pair = (y % 64)*32 + x % 64//2
                    f.write(f'T {pair:x} {cs:x} {ds:x} {ss:x}\n')
            f.write('W\n')
            for base, size in ranges:
                for off in range(0, size, 32):
                    expected = int.from_bytes(ddr.read(base+off, 32), 'little')
                    f.write(f'E {base+off:x} {expected:064x}\n')
            cases += 1
        for rgba in range(1 + (color_bits == 32)):
            for packed in range(1 + (depth_bits == 24)):
                for load in range(8):
                    for store in range(8):
                        case(rgba, packed, load, store, 17, 5, 0, 0)
                for tx, ty in ((0, 0), (1, 0), (0, 1), (1, 1)):
                    case(rgba, packed, 7, 7, 67, 67, tx, ty)
        # Last legal descriptor remains held across these stop/drain exercises.
        f.write('A 0\nA 1\nA 2\n')
        f.write('Q\n')
    return cases
