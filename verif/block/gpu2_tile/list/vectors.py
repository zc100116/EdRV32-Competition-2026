"""List frontend fixtures from the immutable v2 DDR and binner models."""
from pathlib import Path
import random
import sys

ROOT = Path(__file__).resolve().parents[4]
sys.path.insert(0, str(ROOT))
from tools.gpu.model.v2.binner import Binner, entry
from tools.gpu.model.v2.ddr import Ddr
from tools.gpu.model.v2.tile import words


def generate(output):
    rng = random.Random(0x7157)
    ddr = Ddr()
    jobs = []
    base = 0x10000
    for width in (1, 63, 64, 65, 127, 128, 129, 2048, 4095):
        binner = Binner(ddr, base, width, 2048)
        columns = binner.columns
        coordinates = [(0, 0), (min(31, columns-1), 31)]
        coordinates += [(rng.randrange(min(32, columns)), rng.randrange(32))
                        for _ in range(18)]
        coordinates = list(dict.fromkeys(coordinates))
        for index, (x, y) in enumerate(coordinates):
            # Cover all counts, crossing entry 2, long chains, state and clear ordering.
            count = (19, 0, 1, 2, 3, 4, 5, 6, 11)[index % 9]
            tile_index = y*columns+x
            for number in range(count):
                kind = number % 5
                addresses = [rng.randrange(1, 1 << 27)*32 for _ in range(3)]
                binner.append(tile_index, entry(kind, addresses, number % 3))
            jobs.append((0, x, y, width, base))
        binner.seal()
        base = (binner.next_address+4095) & -4096
        jobs.append((1, 0, 0, width, base))
    with (output / 'memory.txt').open('w') as file:
        for page, data in sorted(ddr.pages.items()):
            for offset in range(0, 4096, 32):
                file.write(f'{(page*4096+offset)//32:x} '
                           f'{int.from_bytes(data[offset:offset+32], "little"):064x}\n')
    with (output / 'jobs.txt').open('w') as file:
        file.write(f'{len(jobs)}\n')
        for kind, x, y, width, base in jobs:
            expected = []
            if kind:
                expected.append((6, 0, 0, 0, 0))
            else:
                block = base+64*(y*((width+63)//64)+x)
                while block:
                    record = words(ddr, block, 16)
                    for number in range(record[15] >> 26 & 7):
                        a, b, c = record[number*3:number*3+3]
                        expected.append((a >> 27 & 7, a >> 30,
                                         (a & ((1 << 27)-1))*32,
                                         (b & ((1 << 27)-1))*32,
                                         (c & ((1 << 27)-1))*32))
                    block = (record[15] & ((1 << 26)-1))*64
                expected.append((5, 0, 0, 0, 0))
            file.write(f'{kind:x} {x:x} {y:x} {width:x} {base:x} {len(expected):d}\n')
            for row in expected:
                file.write(' '.join(f'{value:x}' for value in row)+'\n')
