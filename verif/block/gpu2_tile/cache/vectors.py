"""Immutable sparse DDR model supplies both refill beats and expected byte-selected words."""
from pathlib import Path
import random
import sys
ROOT = Path(__file__).resolve().parents[4]
sys.path.insert(0, str(ROOT))
from tools.gpu.model.v2.ddr import Ddr


def generate(output, kib):
    rng = random.Random(0xca4e)
    ddr = Ddr()
    commands = []
    lines = set()

    def request(addresses, mask=255, layout=0):
        for address in addresses:
            line = address & -64
            if line not in lines:
                lines.add(line)
                ddr.write(line, bytes(rng.randrange(256) for _ in range(64)))
        words = [(ddr.read32(address & -4) >> ((address & 3)*8)) for address in addresses]
        commands.append((0, mask, layout,
                         sum(a << (i*32) for i, a in enumerate(addresses)),
                         sum(a << (i*32) for i, a in enumerate(words))))

    def drain():
        commands.append((1, 0, 0, 0, 0))

    commands.append((3, 0, 0, 0, 0))  # stop during the initial tag sweep
    base = 0x120000
    for i in range(48):
        request([base + (tap%4)*4 + (i%4) for tap in range(8)], layout=1-i%2)
    drain()
    # Dense pair: each lane visits all four banks in the one-byte layout.
    commands.append((5, 1, 0, 0, 0))
    for i in range(512):
        request([base + (tap%4)*4 for tap in range(8)], layout=1)
    drain()
    commands.append((5, 0, 0, 0, 0))
    stride = kib*1024//4
    for i in range(80):
        request([base + (i%9)*stride + (tap%4)*4 for tap in range(8)], layout=i%2)
    drain()
    # Arbitrary line boundaries, masks, alignment, layouts and same-line miss merging.
    trace = []
    for i in range(128):
        addresses = [base + (rng.randrange(20)*64) + rng.randrange(64) for _ in range(8)]
        if i%3 == 0:
            addresses[1:4] = addresses[:1]*3
        mask, layout = rng.randrange(1, 256), i%2
        trace.append((addresses, mask, layout))
        request(addresses, mask, layout)
    drain()
    commands.append((2, 0, 0, 0, 0))
    for args in trace:
        request(*args)
    drain()
    # Prove FIFO rather than LRU: touching A does not change the victim after A/B/C/D.
    commands.append((2, 0, 0, 0, 0))
    commands.append((7, 0, 0, 0, 0))
    for line, expected_refills in ((0, 1), (1, 1), (2, 1), (3, 1), (0, 0),
                                   (4, 1), (1, 0), (0, 1), (1, 1)):
        address = base + (200+line)*stride
        request([address]*8, 1, 0)
        drain()
        commands.append((6, expected_refills, 0, 0, 0))
    # Stop while AR is held, after the first accepted refill beat, and on held output.
    for phase in (1, 2, 3):
        commands.append((4, phase, 0, 0, 0))
        cold = base + (100+phase)*stride
        for i in range(8):
            request([cold + (tap%4)*4 for tap in range(8)], layout=phase%2)
        commands.append((3, phase, 0, 0, 0))
        request([base + 32 + (tap%4)*4 for tap in range(8)], layout=phase%2)
        drain()
    with (output / f'commands{kib}.txt').open('w') as file:
        file.write(f'{len(commands)}\n')
        for kind, mask, layout, addresses, words in commands:
            file.write(f'{kind:x} {mask:x} {layout:x} {addresses:064x} {words:064x}\n')
    with (output / f'memory{kib}.txt').open('w') as file:
        for line in sorted(lines):
            for offset in (0, 32):
                address = line+offset
                data = int.from_bytes(ddr.read(address, 32), 'little')
                file.write(f'{address//32:x} {data:064x}\n')
