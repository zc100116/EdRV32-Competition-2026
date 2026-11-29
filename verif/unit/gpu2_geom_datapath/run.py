#!/usr/bin/env python3
"""VT04/07: expected words come only from the read-only Python v2 model."""
from pathlib import Path
import random
import struct
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from tools.gpu.model.v2 import fp32 as f, geometry as g, vertex as v
from tools.gpu.model.v2.sfu import sfu
from tools.regress import expand_files

OUT = ROOT / 'build/grg/unit'
OUT.mkdir(parents=True, exist_ok=True)
rng = random.Random(20261129)


def vector(words):
    return ''.join(f'{word & 0xffffffff:08x}' for word in reversed(words))


def line(stream, values):
    stream.write(' '.join(f'{x:x}' if isinstance(x, int) else x for x in values) + '\n')


with (OUT / 'math.txt').open('w') as stream:
    for op in range(1, 14):
        for index in range(32):
            args = [[rng.getrandbits(32) for _ in range(4)] for _ in range(3)]
            if index < 8:
                special = (0, 0x80000000, 1, 0x80000001, 0x7f800000,
                           0xff800000, 0x7fc00001, 0xffc00001)
                args[0][0] = special[index]
                args[1][0] = special[7 - index]
            if op >= 10:
                args[1][0] = f.bits(rng.uniform(-12, 12) if op == 13
                                     else 2 ** rng.uniform(-40, 40))
            if op in (5, 6) and index < 2:
                args[0][0] = 0xffc12345 if index == 0 else 0x7fc12345
                args[1][0] = 0x3f800000
            if op == 1 and index == 0:
                args[1][0] = 0xffc12345
            if op == 7 and index < 2:
                args[0][0] = 0x80000000 if index == 0 else 0x7fc01234
                args[1][0], args[2][0] = 0x7fc12345, 0xffc12345
            registers = {i: args[i] for i in range(3)}
            sources = (v.Source(0), v.Source(1), v.Source(2))
            operands = ((sources[1],) if op in (1, 10, 11, 12, 13) else
                        sources if op in (4, 7) else sources[:2])
            program = [v.Instruction('LOAD_ATTR', i, key=str(i)) for i in range(3)]
            program += [v.Instruction(v.OPCODES[op], 3, operands),
                        v.Instruction('STORE_VERTEX', args=(v.Source(3),), key='out')]
            expected = v.execute(program, {str(i): registers[i] for i in range(3)}, {})['out']
            line(stream, [op, *(vector(a) for a in args), vector(expected)])

with (OUT / 'intersect.txt').open('w') as stream:
    for index in range(64):
        a = [f.bits(rng.uniform(-4, 4)) for _ in range(4)]
        b = [f.bits(rng.uniform(-4, 4)) for _ in range(4)]
        if index < 8:
            a[index % 4] = 0x80000000
            b[index % 4] = 0
        da, db = f.bits(rng.uniform(.01, 4)), f.bits(rng.uniform(-4, -.01))
        expected = g.intersection(g.Vertex({'position': a}), g.Vertex({'position': b}),
                                  da, db).outputs['position']
        for aa, bb, dda, ddb in ((a, b, da, db), (b, a, db, da)):
            line(stream, [dda, ddb, vector(aa), vector(bb), vector(expected)])

with (OUT / 'project.txt').open('w') as stream:
    for index in range(48):
        w = rng.uniform(.25, 4)
        position = [f.bits(rng.uniform(-1, 1) * w) for _ in range(3)] + [f.bits(w)]
        outputs = dict(position=position, color=[f.bits(rng.random()) for _ in range(4)],
                       back_color=[f.bits(rng.random()) for _ in range(4)],
                       fog=[f.bits(rng.random())])
        tex_enable = index % 4
        for unit in range(2):
            if tex_enable & 1 << unit:
                outputs[f'tex{unit}'] = [f.bits(rng.uniform(-3, 3)) for _ in range(4)]
        packet = [0] * 32
        vx, vy, width, height = rng.randrange(-30, 30), rng.randrange(-30, 30), 640, 360
        packet[13] = (vx & 65535) | (vy & 65535) << 16
        packet[14] = width | height << 16
        near, far = f.bits(rng.random()), f.bits(rng.random())
        packet[15:17] = [near, far]
        scale = [f.pack(8 * width, 0), f.pack(-8 * height, 0),
                 f.mul(f.add(far, near ^ 0x80000000), g.HALF)]
        offset = [f.pack(16 * vx + 8 * width, 0), f.pack(16 * vy + 8 * height, 0),
                  f.mul(f.add(far, near), g.HALF)]
        from tools.gpu.model.v2.ddr import Ddr
        ddr = Ddr()
        extended = index % 2
        packet[12] = extended << 10
        class Frame:
            pass
        frame = Frame()
        frame.ddr, frame.state = ddr, g.State(tuple(packet), 0)
        frame.vertex_address = 0x10000
        g.write_record(frame, g.Vertex(outputs))
        record = struct.unpack('<24I', ddr.read(0x10000, 96))
        line(stream, [vector(position), vector(outputs['color']),
                      vector(outputs['back_color']), vector(outputs.get('tex0', [0] * 4)),
                      vector(outputs.get('tex1', [0] * 4)), outputs['fog'][0], extended,
                      tex_enable, vector(scale), vector(offset),
                      *(vector(record[i:i + 8]) for i in (0, 8, 16))])

with (OUT / 'bbox.txt').open('w') as stream:
    for index in range(512):
        size = index % 3 + 1
        point_smooth = (index // 3) & 1
        xy = [(rng.randrange(-2048, 24000), rng.randrange(-2048, 16000)) for _ in range(3)]
        if index < 32:
            xy = [(index * 16 - 9, index * 16 + 7)] * 3
        elif index < 64:
            xy = [(64 * 16 + (index % 3 - 1) * 4, 64 * 16 - 4)] * 3
        width, height = 1280, 720
        sx, sy, sw, sh = rng.randrange(1280), rng.randrange(720), rng.randrange(1281), 360
        enabled = index & 1
        xs, ys = zip(*xy[:size])
        if size == 1 and not point_smooth:
            bounds = (xs[0] // 16, ys[0] // 16, xs[0] // 16, ys[0] // 16)
        else:
            expand = 16 if size < 3 else 0
            bounds = (-((8 - min(xs) + expand) // 16), -((8 - min(ys) + expand) // 16),
                      (max(xs) + expand - 8) // 16, (max(ys) + expand - 8) // 16)
        class Binner:
            columns = 20
        class Frame:
            binner = Binner()
        frame = Frame()
        frame.width, frame.height = width, height
        tiles = list(g.tile_indices(frame, bounds, (sx, sy, sw, sh) if enabled else None))
        result = ((min(t % 20 for t in tiles), min(t // 20 for t in tiles),
                   max(t % 20 for t in tiles), max(t // 20 for t in tiles))
                  if tiles else (0, 0, 0, 0))
        line(stream, [size, point_smooth, *(c & 0xffffffff for pair in xy for c in pair),
                      width, height, enabled, sx, sy, sw, sh, int(not tiles), *result])

files = expand_files(ROOT / 'verif/unit/gpu2_geom_datapath/files.f')
subprocess.run([sys.executable, '-B', 'tools/gpu2/gen_sfu_rom.py'], cwd=ROOT, check=True)
subprocess.run(['verilator', '--binary', '--timing', '--timescale', '1ns/1ps', '-j', '1',
                '--top-module', 'tb', '--Mdir', str(OUT / 'obj'), '-o', 'sim', *files],
               cwd=ROOT, check=True)
subprocess.run([str(OUT / 'obj/sim'), '+DATA=' + str(OUT)], cwd=ROOT, check=True)
