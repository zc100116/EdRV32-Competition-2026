#!/usr/bin/env python3
"""VT02/04-08/13/17/18 geometry boundary adapter; Python v2 remains read-only."""
from pathlib import Path
import struct
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from tools.gpu.model.v2 import fp32 as f, geometry as g, vertex as v
from tools.gpu.model.v2.ddr import Ddr
from tools.gpu.emu2.encode import program as encode
from tools.regress import expand_files

OUT = ROOT / 'build/grg/block'
OUT.mkdir(parents=True, exist_ok=True)


class Memory(Ddr):
    def __init__(self):
        super().__init__()
        self.record = False
        self.writes = []

    def write(self, address, data):
        super().write(address, data)
        if self.record:
            assert len(data) % 32 == 0 and address % 32 == 0
            for offset in range(0, len(data), 32):
                self.writes.append((address + offset, bytes(data[offset:offset + 32])))


ddr = Memory()
commands, frames = [], []
areas = []
original_emit = g.emit


def capture_area(frame, points, provoking):
    if len(points) == 3:
        a, b, c = [point.screen for point in points]
        areas.append((b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0]))
    original_emit(frame, points, provoking)


g.emit = capture_area
program = [v.Instruction('LOAD_ATTR', i, key=key) for i, key in enumerate(v.ATTRIBUTES)]
program += [v.Instruction('STORE_VERTEX', args=(v.Source(i),), key=key)
            for i, key in ((0, 'position'), (2, 'color'), (1, 'back_color'),
                           (3, 'tex0'), (4, 'tex1'), (5, 'clip'))]
program += [v.Instruction('STORE_VERTEX', args=(v.Source(0, constant=True),), key='fog'),
            v.Instruction('END')]
constants = {0: [f.bits(.75)] * 4}
bodies, banks = encode(program, constants)
ddr.write(0x1000, b''.join(body.to_bytes(8, 'little') + bytes(24) for body in bodies))
ddr.write(0x1800, struct.pack('<4I', *banks[0]))
model_program = [v.decode(word) for word in bodies]


def command(op, address=0, p3=0, first=0, count=0, slot=0, action=1):
    words = (op | slot << 8, 0, address, p3, first, count, 0, 0)
    commands.append((action, struct.pack('<8I', *words)))


command(2, 0x1000, len(bodies) << 10)
command(3, 0x1800, 1 << 7)
next_state, next_data, next_clear, next_index = 0x2000, 0x200000, 0x8000, 0xc000
next_target = 0x1c00
frame = None


def begin(slot, width=128, height=128):
    global frame, next_target
    target = next_target
    next_target += 32
    base = 0x40000 + slot * 0x80000
    words = [0] * 8
    words[5:8] = [width | height << 12, base, base + 0x40000]
    ddr.write(target, struct.pack('<8I', *words))
    command(0x10, target, base + 0x20000, slot=slot)
    frame = g.begin_frame(ddr, target, base + 0x20000)
    return base


def state(points=None, flags=0, viewport=128, scissor=None, pixel=0x1b000, current=False,
          components=(4, 4, 4, 4, 4, 4)):
    global next_state, next_data
    packet = [0] * 32
    if points is None:
        points = [(-.8, -.7, 0, 1), (.7, -.6, 0, 1), (.1, .8, 0, 1)]
    for attr in range(6):
        packet[2 * attr] = next_data
        packet[2 * attr + 1] = ((0 if current and attr == 2 else 16)
                                | ((components[attr] - 1) << 8))
        for index, point in enumerate(points):
            value = (list(point) if attr == 0 else
                     [.1 + index / 400, .2, .3, .8] if attr in (1, 2) else
                     [index / 8, .3, 0, 1.25] if attr in (3, 4) else
                     [-.7 if index == 0 else .8, 0, 0, 1])
            ddr.write(next_data + index * 16, struct.pack('<4I', *(f.bits(x) for x in value)))
        next_data += 0x1000
    packet[12] = flags
    packet[13:17] = [(-17 & 65535) | (23 << 16), viewport | viewport << 16,
                     f.bits(.1), f.bits(.9)]
    if scissor is not None:
        x, y, width, height = scissor
        packet[17:19] = [x | y << 12 | 1 << 24, width | height << 12]
    ddr.write(next_state, struct.pack('<32I', *packet))
    command(1, next_state, pixel)
    frame.state = g.State(tuple(packet), pixel)
    next_state += 128
    return points


def draw(kind, count, indices=None):
    global next_index
    if indices is None:
        command(0x20, p3=kind, count=count)
        indices = range(count)
    else:
        ddr.write(next_index, struct.pack('<' + 'H' * len(indices), *indices))
        command(0x21, next_index, kind, count=len(indices))
        next_index += 0x400
    ddr.record = True
    g.draw(frame, kind, indices, model_program, constants)
    ddr.record = False


def clear(scissor=None):
    global next_clear
    words = [0x80604020, 0x55001234, 7, 0, 0, 0, 0, 0]
    if scissor:
        x, y, width, height = scissor
        words[2] |= 1 << 16
        words[3:5] = [x | y << 12, width | height << 12]
    ddr.write(next_clear, struct.pack('<8I', *words))
    command(0x11, next_clear)
    ddr.record = True
    g.clear(frame, next_clear)
    ddr.record = False
    next_clear += 32


def end(slot):
    command(0x41)
    ddr.record = True
    g.end_frame(frame)
    ddr.record = False
    frames.append((len(ddr.writes), slot))


begin(0)
clear()
for kind in range(7):
    points = [(-.8 + (i % 3) * .7, -.7 + (i // 3) * .7, 0, 1) for i in range(8)]
    state(points, current=kind == 0, pixel=0x1b000 if kind < 4 else 0x1b080)
    draw(kind, 8, [0, 1, 2, 3, 4, 5, 6, 0] if kind & 1 else None)
    clear((63, 63, 2, 2))
    if kind == 2:
        constants[0] = [f.bits(.5)] * 4
        ddr.write(0x1820, struct.pack('<4I', *constants[0]))
        command(3, 0x1820, 1 << 7)
state(current=True, components=(2, 3, 1, 2, 4, 1))
draw(4, 3)
for axis in range(3):
    for sign in (-1, 1):
        points = [[-.8, -.7, 0, 1], [.7, -.6, 0, 1], [.1, .8, 0, 1]]
        points[0][axis] = sign * 1.5
        state(points, flags=(1 << 10) | (1 << 11))
        draw(4, 3)
state(flags=(1 << 10) | (1 << 11) | (1 << 12))
draw(4, 3)
state([(-2, 0, 0, 1), (.5, .5, 0, 1)], flags=(1 << 11) | (1 << 12))
draw(1, 2)
for face in range(4):
    for cw in range(2):
        state(flags=(1 << 13) | face << 14 | cw << 16, scissor=(63, 63, 65, 65))
        draw(4, 3)
points = [(-.9 + (i % 10) * .18, -.9 + (i // 10) * .18, 0, 1) for i in range(70)]
state(points)
draw(0, 0, list(range(70)) + [0, 69, 1, 68])
draw(4, 0, list(range(63)) + [0, 63, 64, 1, 65, 66])
clear((64, 0, 64, 128))
end(0)
begin(1, 1280, 720)
end(1)
begin(0)
state([(-1, -1, 0, 1), (1, -1, 0, 1), (-1, 1, 0, 1)], viewport=4096)
draw(4, 3)
end(0)

# Abort after DRAW's first accepted input read, before any record has been produced.
begin(1)
command(0x20, p3=4, count=3, action=2)
begin(1)
state([(.1, .2, 0, 1)])
draw(0, 1)
end(1)

# A phase-zero static schedule with DP3 -> RSQ -> vector MUL exercises the draw integration.
begin(0)
normal_program = [v.Instruction('LOAD_ATTR', i, key=key) for i, key in enumerate(v.ATTRIBUTES)]
normal_program += [v.Instruction('DP3', 6, (v.Source(1), v.Source(1)), mask='x'),
                   v.Instruction('RSQ', 7, (v.Source(6, 'xxxx'),), mask='x'),
                   v.Instruction('MUL', 8, (v.Source(1), v.Source(7, 'xxxx')))]
normal_program += [v.Instruction('STORE_VERTEX', args=(v.Source(i),), key=key)
                   for i, key in ((0, 'position'), (2, 'color'), (8, 'back_color'),
                                  (3, 'tex0'), (4, 'tex1'), (5, 'clip'))]
normal_program += [v.Instruction('STORE_VERTEX', args=(v.Source(0, constant=True),), key='fog'),
                   v.Instruction('END')]
normal_bodies, _ = encode(normal_program, constants)
normal_rows = []
for index, body in enumerate(normal_bodies):
    waits = ([12] + [3] * 13 if index == 7 else [29] + [3] * 13 if index == 8 else [0] * 14)
    controls = sum(wait << (8 * context) for context, wait in enumerate(waits))
    normal_rows.append((body | controls << 64).to_bytes(22, 'little') + bytes(10))
ddr.write(0x5000, b''.join(normal_rows))
command(2, 0x5000, len(normal_rows) << 10)
model_program = [v.decode(body) for body in normal_bodies]
state(flags=1 << 10)
draw(4, 3)
draw(4, 0, [0, 1, 2, 0, 1, 2])
end(0)

# Abort after an accepted record AW: all three buffered extension beats and B must drain.
begin(1)
state([(.2, .3, 0, 1)], flags=1 << 10)
command(0x20, p3=0, count=1, action=3)
ddr.record = True
g.draw(frame, 0, [0], model_program, constants)
ddr.record = False
begin(1)
state([(.3, .4, 0, 1)], flags=1 << 10)
draw(0, 1)
end(1)

# Input pages include only command payloads; model writes are overwritten by the scoreboard.
with (OUT / 'input.hex').open('w') as stream:
    for page, data in sorted(ddr.pages.items()):
        stream.write(f'@{page * 4096:08x}\n')
        stream.write('\n'.join(f'{byte:02x}' for byte in data) + '\n')
with (OUT / 'commands.txt').open('w') as stream:
    for action, data in commands:
        stream.write(f'{action:x} {int.from_bytes(data, "little"):064x}\n')
with (OUT / 'writes.txt').open('w') as stream:
    for address, data in ddr.writes:
        stream.write(f'{address:08x} {int.from_bytes(data, "little"):064x}\n')
(OUT / 'frames.txt').write_text(''.join(f'{count:x} {slot:x}\n' for count, slot in frames))
(OUT / 'areas.txt').write_text(''.join(f'{area & ((1 << 37) - 1):010x}\n' for area in areas))
(OUT / 'fixture.txt').write_text(f'commands={len(commands)} writes={len(ddr.writes)} frames={len(frames)}\n')
subprocess.run([sys.executable, '-B', 'tools/gpu2/gen_sfu_rom.py'], cwd=ROOT, check=True)
subprocess.run(['verilator', '--binary', '--timing', '--timescale', '1ns/1ps', '-j', '1',
                '--top-module', 'tb', '--Mdir', str(OUT / 'obj'), '-o', 'sim',
                *expand_files(ROOT / 'verif/block/gpu2_geom/files.f')], cwd=ROOT, check=True)
subprocess.run([str(OUT / 'obj/sim'), '+DATA=' + str(OUT)], cwd=ROOT, check=True)
