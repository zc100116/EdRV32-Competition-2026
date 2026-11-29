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


if __name__ == '__main__':
    if len(sys.argv) != 3:
        raise SystemExit('usage: compare.py DDR.segments ACTIONS.bin')
    BUILD.mkdir(parents=True, exist_ok=True)
    print('PASS', compare(sys.argv[1], sys.argv[2], BUILD / 'result.bin'), 'bytes')
