"""One textured triangle: same initial DDR for the full RTL and read-only Gpu model."""
import struct
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / 'tools/gpu/model'))
from v2.ddr import Ddr
from v2.gpu import Gpu
from v2 import fp32


def vectors(path):
    memory = Ddr()
    gpu = Gpu(memory)
    width = height = 32
    color, depth, stencil = 0x10000, 0x14000, 0x18000
    target, geom, pixel, clear = 0x100, 0x200, 0x300, 0x400
    constants, microcode, positions, colors, coords, texture = (
        0x500, 0x800, 0x1000, 0x1100, 0x1200, 0x1300)
    vertices, clips, bins, commands = 0x20000, 0x30000, 0x40000, 0x6000
    frame, fence = 0x91, 0xa5
    pack = lambda words: struct.pack('<' + 'I' * len(words), *words)
    memory.write(target, pack([color, depth, stencil, 64, 64 | 32 << 16,
                              width | height << 12 | 7 << 29, vertices, bins]))
    state = [0] * 32
    state[:2] = [positions, 16 | 3 << 8]
    state[4:6] = [colors, 16 | 3 << 8]
    state[6:8] = [coords, 16 | 3 << 8]
    state[14:17] = [width | height << 16, 0, fp32.bits(1)]
    memory.write(geom, pack(state))
    state = [0] * 32
    state[0] = 15 << 18 | 1 << 12 | 1 << 13 | 1 << 14 | 1 << 25
    state[6] = 7 | 255 << 11 | 255 << 19  # ALWAYS, full stencil masks
    state[7] = 3 << 3  # zpass INCR, sfail/zfail KEEP
    state[8:12] = [1 | 4 << 4 | 1 << 7 | 1 << 11 | 3 << 25,
                   texture, 0, 0]  # RGBA8 2x2, NEAREST/REPEAT, env REPLACE
    memory.write(pixel, pack(state))
    memory.write(clear, pack([0x80402010, 0x3500ffff, 7 | 15 << 3 | 1 << 7 | 255 << 8,
                              0, width | height << 12, 0, 0, 0]))
    points = ((-.5, .5, 0, 1), (.5, .5, 0, 1), (-.5, -.5, 0, 1))
    memory.write(positions, pack([fp32.bits(c) for p in points for c in p]))
    memory.write(colors, pack([fp32.bits(c) for _ in points for c in (1, .5, .25, 1)]))
    uv = ((0, 0, 0, 1), (1, 0, 0, 1), (0, 1, 0, 1))
    memory.write(coords, pack([fp32.bits(c) for p in uv for c in p]))
    texels = [0xff112233] * 16
    texels[0], texels[1], texels[4], texels[5] = 0xff0000ff, 0xff00ff00, 0xfff03080, 0xffffffff
    memory.write(texture, pack(texels))
    # Literal ISA bit positions from spec 2.4; the model decodes the same bytes.
    def body(op, dst=0, a=0, b=0, constant=False):
        return (op | dst << 5 | 15 << 10 | a << 14 | 0xe4 << 19 |
                int(constant) << 29 | b << 30 | 0xe4 << 37)
    bodies = [body(14), body(3, constant=True), body(14, dst=1, b=2),
              body(14, dst=2, b=3), body(15), body(15, dst=1, b=1),
              body(15, dst=3, b=2), 0]
    # Driver scheduling contract: avoid MUL-tail/short-LOAD RF writeback overlap.
    # G's validated 14-context schedule waits 12 clocks at row 2, context 0.
    memory.write(microcode, b''.join(value.to_bytes(8, 'little') +
                                   bytes([12 if row == 2 else 0]) + bytes(23)
                                   for row, value in enumerate(bodies)))
    memory.write(constants, pack([fp32.bits(1)] * 4))
    for base, pitch in ((color, 64), (depth, 64), (stencil, 32)):
        memory.write(base, bytes([0xa7]) * (pitch * height))
    command = lambda op, seq=0, address=0, arg=0, count=0: pack(
        [op, seq, address, arg, 0, count, 0, 0])
    packets = [command(2, address=microcode, arg=len(bodies) << 10),
               command(3, address=constants, arg=1 << 7),
               command(0x10, frame, target, clips), command(1, address=geom, arg=pixel),
               command(0x11, address=clear), command(0x20, arg=4, count=3),
               command(0x41, frame), command(0x42, fence)]
    memory.write(commands, b''.join(packets))
    offsets = (0, 4, 8, 12, 16, 20, 24, 28, 32, 36, 40, 44,
               0x30, 0x34, 0x38, 0x3c, 0x100, 0x104, 0x108, 0x10c, 0x110, 0x114)
    with path.open('w') as output:
        def snapshot():
            for off in offsets:
                # The functional model advertises all target formats. The default
                # compiled 16/16 RTL advertises 256 textures and its native formats.
                value = 0x20 if off == 0x10c else gpu.read(off)
                output.write(f'RD {off:x} {value:x}\n')
            output.write(f'IRQ {int(bool(gpu.irq_en & gpu.irq_stat)):x}\nSTATS\n')
        def write(off, value):
            gpu.write(off, value); output.write(f'WR {off:x} {value:x}\n')
        for page, block in sorted(memory.pages.items()):
            for off in range(0, 4096, 32):
                output.write(f'M {page*4096+off:x} {int.from_bytes(block[off:off+32], "little"):064x}\n')
        snapshot(); write(4, 1); write(12, 7)
        write(0x20, commands); write(0x24, len(packets)); write(0x28, 1)
        gpu.run()
        assert not gpu.error and gpu.done_count == 1
        covered = sum(value == 0x36 for value in memory.read(stencil, 32*height))
        assert 0 < covered < width*height
        visible_colors = {memory.read(color+y*64+x*2, 2) for y in range(height)
                          for x in range(width) if memory.read(stencil+y*32+x, 1) == b'\x36'}
        assert len(visible_colors) > 1
        output.write('DONE\n')
        # Geometry/bin comparisons precede target comparisons, helping route failures.
        for base, length in ((vertices, 3*64), (bins, 64),
                             (color, 64*height), (depth, 64*height), (stencil, 32*height)):
            for off in range(0, length, 32):
                output.write(f'E {base+off:x} {int.from_bytes(memory.read(base+off,32), "little"):064x}\n')
        snapshot(); write(0x10, 4); snapshot(); write(0x10, 1); snapshot()
        output.write(f'COVER {covered:x}\nQ\n')
    return dict(width=width, height=height, triangles=1, texture='RGBA8 2x2 NEAREST REPLACE',
                covered_pixels=covered, visible_colors=len(visible_colors), target_bytes=5120, commands=len(packets))
