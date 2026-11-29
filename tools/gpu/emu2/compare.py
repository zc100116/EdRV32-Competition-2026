#!/usr/bin/env python3
"""compare.py — gpu-v2 §§2–6: replay identical sparse DDR/APB inputs in Python/C.
Compare every exported byte and every APB read/IRQ snapshot; no clock domain.
"""
import struct
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from tools.gpu.model.v2.ddr import Ddr
from tools.gpu.model.v2.gpu import Gpu

BUILD = ROOT / 'build/gpu-emu2'
REGISTERS = tuple(range(0, 0x114, 4))


def oracle(image_path, actions_path):
    data = memoryview(Path(image_path).read_bytes())
    _, count = struct.unpack_from('<II', data)
    ddr, cursor = Ddr(), 8
    for _ in range(count):
        address, length = struct.unpack_from('<II', data, cursor)
        cursor += 8
        ddr.write(address, data[cursor:cursor + length])
        cursor += length
    g = Gpu(ddr)
    data = Path(actions_path).read_bytes()
    count, = struct.unpack_from('<I', data)
    out = bytearray(struct.pack('<I', count))

    def word(n):
        out.extend(struct.pack('<I', n))

    def region(address, length, content=None):
        out.extend(struct.pack('<II', address, length))
        out.extend(ddr.read(address, length) if content is None else content)

    for i in range(count):
        op, a, v = struct.unpack_from('<III', data, 4 + 12 * i)
        word(op)
        if op == 0:
            g.write(a, v)
        elif op == 1:
            g.run()
        elif op == 2:
            w = struct.unpack('<8I', ddr.read(a, 32))
            width, height = w[5] & 4095, w[5] >> 12 & 4095
            rgba, packed = bool(w[5] & (1 << 24)), bool(w[5] & (1 << 25))
            word(height * 3)
            for y in range(height):
                region(w[0] + y * (w[3] & 65535), width * (4 if rgba else 2))
                depth_address = w[1] + y * (w[4] & 65535)
                region(depth_address, width * (4 if packed else 2))
                if packed:
                    region(depth_address + 3, width,
                           bytes(ddr.read(depth_address + 4*x + 3, 1)[0] for x in range(width)))
                else:
                    region(w[2] + y * (w[4] >> 16), width)
        elif op == 3:
            region(a, v)
        else:
            raise ValueError(('unknown replay action', op))
        out.extend(struct.pack('<' + 'I' * (len(REGISTERS) + 1),
                               *(g.read(r) for r in REGISTERS), int(bool(g.irq_stat & g.irq_en))))
    return bytes(out)


def compare(image_path, actions_path, result_path):
    expected = oracle(image_path, actions_path)
    subprocess.run([str(BUILD / 'gpu2-emu'), str(image_path), str(actions_path),
                    str(result_path)], check=True)
    actual = Path(result_path).read_bytes()
    if actual != expected:
        offset = next((i for i, (a, b) in enumerate(zip(actual, expected)) if a != b),
                      min(len(actual), len(expected)))
        raise AssertionError(('CLI byte mismatch', offset, actual[offset:offset+16],
                              expected[offset:offset+16], len(actual), len(expected)))
    return len(actual)


def point_line_scenes():
    """Full command replay: clipping, expanded bins, strips/loops and pixel state."""
    from tools.gpu.emu2 import encode
    from tools.gpu.model.v2 import selftest_gpu as sg
    from tools.gpu.model.v2.selftest_points_lines import LINE_CASES
    total = byte_count = 0
    fixtures = [(name, 1, (a, b)) for name, a, b in LINE_CASES]
    fixtures += [('point', 0, (p,)) for p in ((8, 8), (16, 16), (0, 0), (128, 128))]
    fixtures += [('strip', 3, ((8, 8), (56, 8), (56, 56), (8, 56))),
                 ('loop', 2, ((8, 8), (56, 8), (56, 56), (8, 56))),
                 ('tile_line', 1, ((1000, 1000), (1064, 1048))),
                 ('tile_point', 0, ((1024, 1024),))]
    for name, primitive, positions in fixtures:
        for mode in range(4):
            size = 66 if name.startswith('tile') else 8
            scene = sg.Scene(size, size, textured=True, interpolated=True)
            ordered = tuple(reversed(positions)) if mode & 2 else positions
            coords = [(x/(8*size)-1, 1-y/(8*size), 0, 1) for x, y in ordered]
            scene.d.write(scene.input, sg.pack([sg.bits(v) for p in coords for v in p]))
            state = list(struct.unpack('<32I', scene.d.read(scene.pixel, 128)))
            state[0] |= (mode & 1) << (1 if primitive == 0 else 2)
            state[0] |= 1 << 14 | 1 << 15 | 8 | (mode & 3) << 4
            state[6] = 7 | 255 << 11 | 255 << 19
            state[7] = 3 << 3 | 6 << 6 | 7 << 10
            if mode & 2:
                state[0] |= 1
                state[1], state[2] = 1 | 1 << 12, (size-2) | (size-2) << 12
            scene.d.write(scene.pixel, sg.pack(state))
            if primitive == 0 and mode & 1:
                # Spec 2.2 w12[17]: geometry copy of POINT_SMOOTH for the bin bbox.
                geometry = list(struct.unpack('<32I', scene.d.read(scene.geom, 128)))
                geometry[12] |= 1 << 17
                scene.d.write(scene.geom, sg.pack(geometry))
            cmds = scene.commands()
            cmds[-3] = sg.command(0x20, p=primitive, count=len(positions))
            scene.d.write(0x6000, b''.join(cmds))
            seq = [(0, 32, 0x6000), (0, 36, len(cmds)), (0, 40, 0), (1, 0, 0),
                   (2, scene.target, 0), (3, scene.vertex, 0x22000)]
            encode.image(BUILD/'points-lines.segments', scene.d, 8*1024*1024)
            encode.actions(BUILD/'points-lines.actions', seq)
            byte_count += compare(BUILD/'points-lines.segments', BUILD/'points-lines.actions',
                                  BUILD/'points-lines.result')
            total += 1
    return total, byte_count


if __name__ == '__main__':
    if len(sys.argv) != 3:
        raise SystemExit('usage: compare.py DDR.segments ACTIONS.bin')
    BUILD.mkdir(parents=True, exist_ok=True)
    print('PASS', compare(sys.argv[1], sys.argv[2], BUILD / 'result.bin'), 'bytes')
