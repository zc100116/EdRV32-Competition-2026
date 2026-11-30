#!/usr/bin/env python3
"""VT02/04-08/13/17/18 geometry boundary adapter; Python v2 remains read-only."""
from pathlib import Path
import struct
import subprocess
import sys
from collections import OrderedDict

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
generations = []
lookups = []
areas = []
original_emit = g.emit


class InputCache(OrderedDict):
    def clear(self):
        super().clear()
        self.slots = {}
        self.next_slot = 0

    def __contains__(self, index):
        hit = super().__contains__(index)
        lookups.append((index, int(hit), self.slots[index] if hit else self.next_slot))
        return hit

    def __setitem__(self, index, point):
        self.slots[index] = self.next_slot
        self.next_slot = (self.next_slot + 1) % 64
        super().__setitem__(index, point)

    def popitem(self, last=True):
        # Some Python builds implement popitem via a membership check; it is not a lookup.
        index = next(reversed(self) if last else iter(self))
        point = OrderedDict.__getitem__(self, index)
        OrderedDict.__delitem__(self, index)
        del self.slots[index]
        return index, point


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
    frame.cache = InputCache()
    generations.append(len(ddr.writes))
    return base


def state(points=None, flags=0, viewport=128, scissor=None, pixel=0x1b000, current=False,
          components=(4, 4, 4, 4, 4, 4), origin=(-17, 23)):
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
        next_data += ((max(0x1000, len(points) * 16) + 4095) // 4096) * 4096
    packet[12] = flags
    packet[13:17] = [(origin[0] & 65535) | ((origin[1] & 65535) << 16), viewport | viewport << 16,
                     f.bits(.1), f.bits(.9)]
    if scissor is not None:
        x, y, width, height = scissor
        packet[17:19] = [x | y << 12 | 1 << 24, width | height << 12]
    ddr.write(next_state, struct.pack('<32I', *packet))
    command(1, next_state, pixel)
    frame.state = g.State(tuple(packet), pixel)
    next_state += 128
    return points


def draw(kind, count, indices=None, action=1):
    global next_index
    if indices is None:
        command(0x20, p3=kind, count=count, action=action)
        indices = range(count)
    else:
        ddr.write(next_index, struct.pack('<' + 'H' * len(indices), *indices))
        command(0x21, next_index, kind, count=len(indices), action=action)
        next_index += ((max(0x400, len(indices) * 2) + 1023) // 1024) * 1024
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
lookups.extend((index, 0, index) for index in range(3))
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

# D1 command-path measurement has no input/execute overlap and reuses the existing clip RAM.
subprocess.run([sys.executable, str(ROOT / 'verif/unit/gpu2_geom_vertex/perf.py'), '--emit-only'],
               cwd=ROOT, check=True)
d1_rows = [int(row, 16) for row in (ROOT / 'build/grg/perf/program.hex').read_text().splitlines()]
d1_banks = [int(row, 16) for row in (ROOT / 'build/grg/perf/constants.hex').read_text().splitlines()]
ddr.write(0x180000, b''.join(row.to_bytes(22, 'little') + bytes(10) for row in d1_rows))
ddr.write(0x188000, b''.join(row.to_bytes(16, 'little') for row in d1_banks))
command(2, 0x180000, 1024 << 10)
command(3, 0x188000, 128 << 7)
model_program = [v.decode(row & ((1 << 64) - 1)) for row in d1_rows]
constants = {index: list(struct.unpack('<4I', row.to_bytes(16, 'little')))
             for index, row in enumerate(d1_banks)}
begin(0)
points = [(-.4, -.4, 0, 1), (.4, -.4, 0, 1), (-.4, .4, 0, 1)] * 512
state(points)
draw(4, len(points), action=4)
grid_points = [(-.4 + x * .8 / 32, -.4 + y * .4, 0, 1)
               for y in range(3) for x in range(33)]
indices = []
for y in range(2):
    for x in range(32):
        a, b = y * 33 + x, (y + 1) * 33 + x
        indices += [a, a + 1, b, a + 1, b + 1, b]
state(grid_points)
draw(4, 0, indices, action=5)
end(0)

# A conventional 32x32 vertex grid, separate record generation from the large array draw.
begin(1)
points = [(-.4 + x * .8 / 31, -.4 + y * .8 / 31, 0, 1)
          for y in range(32) for x in range(32)]
indices = []
for y in range(31):
    for x in range(31):
        a, b = y * 32 + x, (y + 1) * 32 + x
        indices += [a, a + 1, b, a + 1, b + 1, b]
state(points)
draw(4, 0, indices, action=6)
end(1)

# Non-16B array strides, missing components, current values and vectors crossing 32B.
begin(0)
points = state([(-.4, -.4, 0, 1), (.4, -.4, 0, 1), (-.4, .4, 0, 1)],
               components=(4, 3, 1, 4, 4, 2))
packet = list(frame.state.packet)
for attr, (stride, offset, components) in enumerate(zip(
        (20, 12, 28, 36, 0, 8), (28, 20, 12, 28, 8, 24), (4, 3, 1, 4, 4, 2))):
    original_base = packet[attr * 2]
    packet[attr * 2] = next_data + offset
    packet[attr * 2 + 1] = stride | (components - 1) << 8
    for index in range(len(points) if stride else 1):
        ddr.write(next_data + offset + index * stride,
                  ddr.read(original_base + index * 16, components * 4))
    next_data += 0x1000
ddr.write(next_state - 128, struct.pack('<32I', *packet))
frame.state = g.State(tuple(packet), frame.state.pixel_address)
draw(4, 3)
next_index += 2
draw(4, 0, [2, 0, 1])
next_index -= 2
end(0)

# Exactly half of 32 independent triangles cross the near clip plane.
command(2, 0x1000, len(bodies) << 10)
model_program = [v.decode(body) for body in bodies]
begin(1)
points = []
for triangle in range(32):
    points += [(-.4, -.4, -1.5 if triangle & 1 else 0, 1),
               (.4, -.4, 0, 1), (-.4, .4, 0, 1)]
state(points)
draw(4, len(points), action=7)
end(1)

# Width-one point/line bounds on both sides of the 64-pixel tile boundary.
# w12[17] is the v0.35 geometry copy of pixel w0[1]. All pixel packets here
# have unique addresses, so later STATE writes cannot alter earlier draws.
begin(0)
boundary = [(.265625 - .00390625, .359375 + .00390625, 0, 1),
            (.265625 + .00390625, .359375 - .00390625, 0, 1)]
for mode, (kind, smooth) in enumerate(((0, False), (0, True), (1, False), (1, True))):
    pixel = 0x1b100 + mode * 128
    ddr.write(pixel, struct.pack('<32I', *((int(smooth) << (1 if kind == 0 else 2),)
                                        + (0,) * 31)))
    state(boundary, flags=(1 << 17) if kind == 0 and smooth else 0, pixel=pixel)
    draw(kind, len(boundary))
state(viewport=16, origin=(-17, -23))
draw(4, 3)
end(0)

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
for number, (start, stop) in enumerate(zip(generations, generations[1:] + [len(ddr.writes)])):
    with (OUT / f'generation{number}.txt').open('w') as stream:
        stream.write(f'{stop - start:x}\n')
        for address, data in ddr.writes[start:stop]:
            stream.write(f'{address:08x} {int.from_bytes(data, "little"):064x}\n')
(OUT / 'lookups.txt').write_text(''.join(f'{index:x} {hit:x} {slot:x}\n'
                                        for index, hit, slot in lookups))
(OUT / 'frames.txt').write_text(''.join(f'{count:x} {slot:x}\n' for count, slot in frames))
(OUT / 'areas.txt').write_text(''.join(f'{area & ((1 << 37) - 1):010x}\n' for area in areas))
(OUT / 'fixture.txt').write_text(f'commands={len(commands)} writes={len(ddr.writes)} frames={len(frames)}\n')
subprocess.run([sys.executable, '-B', 'tools/gpu2/gen_sfu_rom.py'], cwd=ROOT, check=True)
subprocess.run(['verilator', '--binary', '--timing', '--timescale', '1ns/1ps', '-j', '1',
                '--top-module', 'tb', '--Mdir', str(OUT / 'obj'), '-o', 'sim',
                *expand_files(ROOT / 'verif/block/gpu2_geom/files.f')], cwd=ROOT, check=True)
subprocess.run([str(OUT / 'obj/sim'), '+DATA=' + str(OUT)]
               + (['+PROGRESS'] if '--progress' in sys.argv else []), cwd=ROOT, check=True)
