"""selftest_bin.py — VT03/07/08 independent directed geometry/bin checks.
Expected records and lists use hand coordinates/addresses and spec formulas.
Standard-library functional tests; no clock domain.
Run: python3 -m tools.gpu.model.v2.selftest_bin
"""
import struct
import random
from collections import Counter
from fractions import Fraction
from unittest.mock import patch
from . import geometry as g, fp32 as f, vertex as v
from .binner import Binner
from .ddr import Ddr
from .sfu import sfu

COUNTS = Counter()
ONE = 0x3f800000
HALF = 0x3f000000
COLOR = [0x3e800000, HALF, 0x3f400000, ONE]
BACK = [ONE, 0x3f400000, HALF, 0x3e800000]
TARGET = 0x1000
STATE = 0x1080
PIXEL = 0x2000
VERTEX = 0x10000
CLIP = 0x20000
BIN = 0x30000
INPUT = 0x40000


def equal(category, actual, expected):
    assert actual == expected, (category, actual, expected)
    COUNTS[category] += 1


def packed(values):
    return struct.pack('<' + 'I' * len(values), *values)


def vec(*values):
    return [f.bits(x) for x in values]


class TraceDdr(Ddr):
    def __init__(self):
        super().__init__()
        self.writes = []
        self.reads = []

    def write(self, address, data):
        self.writes.append((address, bytes(data)))
        super().write(address, data)

    def read(self, address, count):
        self.reads.append((address, count))
        return super().read(address, count)


def fixture(positions, flags=0, size=(128, 128), viewport=None, optional=False):
    ddr = TraceDdr()
    target = [0] * 8
    target[5] = size[0] | size[1] << 12
    target[6:8] = [VERTEX, BIN]
    ddr.write(TARGET, packed(target))
    state = [0] * 32
    state[0:2] = [INPUT, 16 | 3 << 8]
    state[4:6] = [INPUT + 0x2000, 3 << 8]
    state[12] = flags
    width, height = viewport or size
    state[14] = width | height << 16
    state[16] = ONE
    ddr.write(STATE, packed(state))
    ddr.write(INPUT, packed([word for p in positions for word in p]))
    ddr.write(INPUT + 0x2000, packed(COLOR))
    program = [v.Instruction('LOAD_ATTR', 'p', key='position'),
               v.Instruction('STORE_VERTEX', args=(v.Source('p'),), key='position'),
               v.Instruction('LOAD_ATTR', 'c', key='color'),
               v.Instruction('STORE_VERTEX', args=(v.Source('c'),), key='color')]
    constants = {'back_color': BACK, 'tex0': vec(2, 3, 9, 4),
                 'tex1': vec(5, 6, 8, 7), 'fog': vec(.25, 0, 0, 0)}
    for key in (('back_color',) if flags & (1 << 10) else ()) + (
            ('tex0', 'tex1', 'fog') if optional else ()):
        program += [v.Instruction('STORE_VERTEX', args=(v.Source(key, constant=True),),
                                  key=key)]
    if flags & (1 << 12):
        program += [v.Instruction('STORE_VERTEX', args=(v.Source('p', 'xxxx'),), key='clip')]
    program.append(v.Instruction('END'))
    frame = g.begin_frame(ddr, TARGET, CLIP)
    g.set_state(frame, STATE, PIXEL)
    ddr.writes.clear()
    ddr.reads.clear()
    return frame, program, constants, state


def update(frame, state, pixel=PIXEL):
    frame.ddr.write(STATE, packed(state))
    g.set_state(frame, STATE, pixel)


def items(frame, index=0):
    return frame.binner.tiles[index].items


def record(sx, sy, z=HALF, reciprocal=ONE, textures=None, color=None, fog=0):
    return struct.pack('<ii14I', sx, sy, z, reciprocal, *(textures or [0] * 6),
                       *(COLOR if color is None else color), fog, 0)


def assembly_tests():
    # One explicit row per count 0..7. Tuples name input positions, not indices.
    tables = [
        ['', '0', '0 1', '0 1 2', '0 1 2 3', '0 1 2 3 4', '0 1 2 3 4 5',
         '0 1 2 3 4 5 6'],
        ['', '', '01', '01', '01 23', '01 23', '01 23 45', '01 23 45'],
        ['', '', '01 10', '01 12 20', '01 12 23 30', '01 12 23 34 40',
         '01 12 23 34 45 50', '01 12 23 34 45 56 60'],
        ['', '', '01', '01 12', '01 12 23', '01 12 23 34', '01 12 23 34 45',
         '01 12 23 34 45 56'],
        ['', '', '', '012', '012', '012', '012 345', '012 345'],
        ['', '', '', '012', '012 213', '012 213 234', '012 213 234 435',
         '012 213 234 435 456'],
        ['', '', '', '012', '012 023', '012 023 034', '012 023 034 045',
         '012 023 034 045 056']]
    for primitive, rows in enumerate(tables):
        for count, row in enumerate(rows):
            expected = [(tuple(map(int, token)), len(token) - 1) for token in row.split()]
            equal('assembly', g.assemble(primitive, count), expected)


def record_tests():
    frame, program, constants, state = fixture([vec(-.5, .5, 0, 1)], optional=True)
    g.draw(frame, 0, [0], program, constants)
    textures = vec(2, 3, 4, 5, 6, 7)
    equal('record', frame.ddr.read(VERTEX, 64), record(512, 512, textures=textures,
                                                    fog=0x3e800000))
    equal('record', frame.ddr.writes, [(VERTEX, record(512, 512, textures=textures,
                                                     fog=0x3e800000))])
    # A following extended draw must skip the 64-byte gap and transfer only 96 B.
    state[12] = 1 << 10
    update(frame, state)
    program = program[:-1] + [v.Instruction('STORE_VERTEX',
                                           args=(v.Source('back_color', constant=True),),
                                           key='back_color'), v.Instruction('END')]
    frame.ddr.write(VERTEX + 224, bytes([0xa5] * 32))
    g.draw(frame, 0, [0], program, constants)
    equal('record', frame.ddr.read(VERTEX + 128, 64), record(512, 512, textures=textures,
                                                          fog=0x3e800000))
    equal('record', frame.ddr.read(VERTEX + 192, 32), packed(BACK + [0] * 4))
    equal('record', frame.ddr.read(VERTEX + 224, 32), bytes([0xa5] * 32))
    equal('record', frame.vertex_address, VERTEX + 256)
    # Outside and W=0 do not receive source records; incomplete tails do not run.
    frame, program, constants, _ = fixture([vec(2, 0, 0, 1), vec(0, 0, 0, 0),
                                           vec(0, 0, 0, 1)])
    g.draw(frame, 0, [0, 1, 2], program, constants)
    equal('record', [a for a, _ in frame.ddr.writes], [VERTEX])
    equal('record', frame.vertex_address, VERTEX + 64)
    frame, program, constants, _ = fixture([vec(0, 0, 0, 1)] * 2)
    g.draw(frame, 4, [0, 1], program, constants)
    equal('record', frame.ddr.writes, [])
    equal('record', list(frame.cache), [])
    # Read only referenced attributes; missing array components get (0,0,0,1).
    frame, program, constants, state = fixture([vec(.5, .5, 0, 1)])
    state[1] = 16 | 1 << 8
    update(frame, state)
    frame.ddr.reads.clear()
    g.draw(frame, 0, [0], program, constants)
    equal('fetch', frame.cache[0].outputs['position'], vec(.5, .5, 0, 1))
    equal('fetch', frame.ddr.reads, [(INPUT, 8), (INPUT + 0x2000, 16), (PIXEL, 4)])
    # Every one of the six attributes is fetched with its own stride/count.
    frame, _, _, state = fixture([vec(0, 0, 0, 1)])
    program = []
    for k, key in enumerate(g.ATTRIBUTES):
        address = INPUT + 0x3000 + k * 64
        count = k % 4 + 1
        state[2 * k:2 * k + 2] = [address, 20 | (count - 1) << 8]
        frame.ddr.write(address + 40, packed(vec(0, 0, 0, 1)[:count]))
        program += [v.Instruction('LOAD_ATTR', key, key=key)]
        if key == 'position':
            program += [v.Instruction('STORE_VERTEX', args=(v.Source(key),), key=key)]
    update(frame, state)
    frame.ddr.reads.clear()
    g.draw(frame, 0, [2], program, {})
    equal('fetch', frame.ddr.reads,
          [(INPUT + 0x3000 + k * 64 + 40, 4 * (k % 4 + 1)) for k in range(6)] + [(PIXEL, 4)])
    # Entry rows count the flat LOOP/body/ENDLOOP instruction sequence.
    frame, program, constants, state = fixture([vec(0, 0, 0, 1)])
    code = [v.Instruction('LOAD_ATTR', 'unused', key='normal'), program[0],
            v.Instruction('LOOP', count=2),
            v.Instruction('ADD', 'p', (v.Source('p'), v.Source('delta', constant=True))),
            v.Instruction('ENDLOOP'), program[1], v.Instruction('END')]
    state[12] = 1
    update(frame, state)
    g.draw(frame, 0, [0], code, {'delta': vec(.25, 0, 0, 0)})
    equal('fetch', frame.cache[0].outputs['position'], vec(.5, 0, 0, 1))


def cache_tests():
    frame, program, constants, _ = fixture([vec(0, 0, 0, 1)] * 66)
    g.draw(frame, 0, [0, 1, 0], program, constants)
    equal('cache', frame.vertex_address, VERTEX + 128)
    equal('cache', [item[0] & 0x7ffffff for item in items(frame, 3) if item[0] >> 27 == 2],
          [VERTEX // 32, (VERTEX + 64) // 32, VERTEX // 32])
    g.draw(frame, 0, [0], program, constants)
    equal('cache', frame.cache[0].address, VERTEX + 128)
    # A hit does not refresh FIFO position: 0 is still evicted by index 64.
    frame, program, constants, _ = fixture([vec(0, 0, 0, 1)] * 66)
    g.draw(frame, 0, list(range(64)) + [0, 64, 0], program, constants)
    equal('cache', frame.vertex_address, VERTEX + 66 * 64)
    equal('cache', frame.cache[0].address, VERTEX + 65 * 64)
    equal('cache', list(frame.cache), list(range(2, 65)) + [0])
    writes = [a for a, _ in frame.ddr.writes if VERTEX <= a < CLIP]
    equal('cache', len(writes), len(set(writes)))
    # LINE_LOOP's closing lookup of 0 happens after FIFO eviction.
    frame, program, constants, _ = fixture([vec(0, 0, 0, 1)] * 65)
    g.draw(frame, 2, list(range(65)), program, constants)
    equal('cache', frame.vertex_address, VERTEX + 66 * 64)
    equal('cache', frame.cache[0].address, VERTEX + 65 * 64)


def point(position, color=COLOR, clip=None):
    outputs = {'position': position, 'color': color[:]}
    if clip is not None:
        outputs['clip'] = [clip, 0, 0, 0]
    return g.Vertex(outputs)


def clipping_tests():
    state = g.State(tuple([0] * 32), PIXEL)
    # Axis planes: (-2,0,0,1)..origin intersects exactly at (-1,0,0,1), etc.
    for plane in range(6):
        axis, sign = plane // 2, -1 if plane % 2 == 0 else 1
        outside = vec(0, 0, 0, 1)
        outside[axis] = f.pack(2 * sign, 0)
        boundary = vec(0, 0, 0, 1)
        boundary[axis] = f.pack(sign, 0)
        a, b = point(outside), point(vec(0, 0, 0, 1))
        equal('clip-plane', [p.outputs['position'] for p in g.clip_line([a, b], state)],
              [boundary, vec(0, 0, 0, 1)])
        equal('clip-plane', [p.outputs['position'] for p in g.clip_line([b, a], state)],
              [vec(0, 0, 0, 1), boundary])
        equal('clip-plane', g.clip_line([a, point(outside)], state), [])
        tangent = (axis + 1) % 3
        third = vec(0, 0, 0, 1)
        third[tangent] = HALF
        first_intersection = boundary[:]
        first_intersection[tangent] = 0x3e800000
        equal('clip-plane', [p.outputs['position'] for p in
                             g.clip_polygon([a, b, point(third)], state)],
              [first_intersection, boundary, vec(0, 0, 0, 1), third])
    # Corner: clipping both x and y gives (-1,-1,0,1)..origin.
    clipped = g.clip_line([point(vec(-2, -2, 0, 1)), point(vec(0, 0, 0, 1))], state)
    equal('clip-corner', [p.outputs['position'] for p in clipped],
          [vec(-1, -1, 0, 1), vec(0, 0, 0, 1)])
    state.packet = tuple([0] * 12 + [1 << 12] + [0] * 19)
    clipped = g.clip_line([point(vec(-.5, 0, 0, 1), clip=f.bits(-1)),
                           point(vec(.5, 0, 0, 1), clip=ONE)], state)
    equal('clip-user', [p.outputs['position'] for p in clipped],
          [vec(0, 0, 0, 1), vec(.5, 0, 0, 1)])
    equal('clip-user', clipped[0].outputs['clip'], [0, 0, 0, 0])
    polygon = g.clip_polygon([point(vec(-.5, 0, 0, 1), clip=f.bits(-1)),
                              point(vec(.5, 0, 0, 1), clip=ONE),
                              point(vec(.5, .5, 0, 1), clip=ONE)], state)
    equal('clip-user', [p.outputs['position'] for p in polygon],
          [vec(0, .25, 0, 1), vec(0, 0, 0, 1), vec(.5, 0, 0, 1), vec(.5, .5, 0, 1)])
    frame, program, constants, _ = fixture([vec(-.5, 0, 0, 1), vec(.5, 0, 0, 1)],
                                          flags=1 << 12)
    g.draw(frame, 0, [0, 1], program, constants)
    equal('clip-user', frame.vertex_address, VERTEX + 64)
    equal('clip-user', frame.cache[0].address, None)
    equal('clip-user', frame.ddr.read(VERTEX, 64), record(1536, 1024))
    # Shared edge, unequal distances and cancellation to zero. Both triangles
    # traverse the edge oppositely; compare every interpolated output bit.
    state.packet = tuple([0] * 32)
    a, b = point(vec(-2, -.5, .25, 1)), point(vec(.5, .75, -.125, 1))
    forward = g.clip_polygon([a, b, point(vec(0, -.5, 0, 1))], state)
    reverse = g.clip_polygon([b, a, point(vec(0, .5, 0, 1))], state)
    equal('clip-shared', forward[1].outputs, reverse[1].outputs)
    a, b = point(vec(-2, 1, 0, 1)), point(vec(0, -1, 0, 1))
    expected = {'position': vec(-1, 0, 0, 1), 'color': COLOR}
    equal('clip-shared', g.intersection(a, b, f.bits(-1), ONE).outputs, expected)
    equal('clip-shared', g.intersection(b, a, ONE, f.bits(-1)).outputs, expected)
    rng = random.Random(20261129)
    for _ in range(256):
        a = point([f.pack(rng.randrange(-65536, 65537), -12) for _ in range(4)])
        b = point([f.pack(rng.randrange(-65536, 65537), -12) for _ in range(4)])
        da = f.pack(-rng.randrange(1, 65537), -12)
        db = f.pack(rng.randrange(1, 65537), -12)
        equal('clip-shared', g.intersection(a, b, da, db).outputs,
              g.intersection(b, a, db, da).outputs)
    with patch.object(g, 'sfu', wraps=sfu) as calls:
        output = g.intersection(a, b, da, db)
    equal('clip-order', calls.call_args_list, [(('RCP', f.add(db, da ^ 0x80000000)),)])
    reciprocal = sfu('RCP', f.add(db, da ^ 0x80000000))
    expected = []
    for x, y in zip(a.outputs['position'], b.outputs['position']):
        word = f.mul(f.add(f.mul(x, db), f.mul(y, da) ^ 0x80000000), reciprocal)
        expected.append(word if word & 0x7fffffff else 0)
    equal('clip-order', output.outputs['position'], expected)
    # One outside corner yields four vertices in Sutherland-Hodgman order.
    frame, program, constants, _ = fixture([vec(-2, 0, 0, 1), vec(0, 0, 0, 1),
                                           vec(0, .5, 0, 1)])
    g.draw(frame, 4, [0, 1, 2], program, constants)
    equal('clip-record', frame.vertex_address, VERTEX + 128)
    equal('clip-record', frame.clip_address, CLIP + 128)
    equal('clip-record', frame.ddr.read(CLIP, 64), record(0, 768))
    equal('clip-record', frame.ddr.read(CLIP + 64, 64), record(0, 1024))
    equal('clip-record', items(frame)[1:],
          [(CLIP // 32 | 2 << 30, (CLIP + 64) // 32, VERTEX // 32),
           (CLIP // 32 | 2 << 30, VERTEX // 32, (VERTEX + 64) // 32)])
    # Identical source indices reuse source records, but each primitive's
    # intersections get fresh clip records in output order.
    frame, program, constants, _ = fixture([vec(-2, 0, 0, 1), vec(0, 0, 0, 1),
                                           vec(0, .5, 0, 1)])
    g.draw(frame, 4, [0, 1, 2, 0, 1, 2], program, constants)
    equal('clip-record', frame.vertex_address, VERTEX + 128)
    equal('clip-record', frame.clip_address, CLIP + 256)
    equal('clip-record', frame.ddr.read(CLIP, 128), frame.ddr.read(CLIP + 128, 128))
    # Distinct original provoking colors copied into every flat clip record.
    frame, program, constants, state = fixture([vec(-2, 0, 0, 1), vec(0, 0, 0, 1),
                                               vec(0, .5, 0, 1)],
                                              flags=(1 << 10) | (1 << 11))
    state[5] = 16 | 3 << 8
    frame.ddr.write(INPUT + 0x2000, packed(vec(1, 0, 0, 1) + vec(0, 1, 0, 1) + COLOR))
    update(frame, state)
    g.draw(frame, 4, [0, 1, 2], program, constants)
    equal('clip-flat', frame.clip_address, CLIP + 512)
    for i, screen in enumerate(((0, 768), (0, 1024), (1024, 1024), (1024, 512))):
        equal('clip-flat', frame.ddr.read(CLIP + 128 * i, 64), record(*screen))
        equal('clip-flat', frame.ddr.read(CLIP + 128 * i + 64, 32), packed(BACK + [0] * 4))
    equal('clip-flat', frame.ddr.read(VERTEX + 32 + 8, 16), packed(vec(0, 1, 0, 1)))
    writes = [a for a, _ in frame.ddr.writes if VERTEX <= a < BIN]
    equal('clip-flat', len(writes), len(set(writes)))
    # Both endpoints clipped, and wholly external points never reach bin.
    frame, program, constants, _ = fixture([vec(-2, -.0078125, 0, 1),
                                           vec(2, -.0078125, 0, 1)])
    g.draw(frame, 1, [0, 1], program, constants)
    equal('clip-line', frame.ddr.read(CLIP, 64), record(0, 1032))
    equal('clip-line', frame.ddr.read(CLIP + 64, 64), record(2048, 1032))
    equal('clip-line', frame.vertex_address, VERTEX)
    equal('clip-line', items(frame, 2), [(PIXEL // 32 | 3 << 27, 0, 0),
                                       (CLIP // 32 | 1 << 27, (CLIP + 64) // 32, 0)])
    # First line creates one 64 B clip record; the extended draw aligns both
    # allocators independently, without writing either padding gap.
    frame, program, constants, state = fixture([vec(-2, 0, 0, 1), vec(0, 0, 0, 1)])
    g.draw(frame, 1, [0, 1], program, constants)
    state[12] = 1 << 10
    update(frame, state)
    program = program[:-1] + [v.Instruction('STORE_VERTEX',
                                           args=(v.Source('back_color', constant=True),),
                                           key='back_color'), v.Instruction('END')]
    frame.ddr.writes.clear()
    g.draw(frame, 1, [0, 1], program, constants)
    equal('clip-record', [a for a, _ in frame.ddr.writes if VERTEX <= a < BIN],
          [VERTEX + 128, VERTEX + 192, CLIP + 128, CLIP + 192])
    frame, program, constants, _ = fixture([vec(2, 0, 0, 1)])
    g.draw(frame, 0, [0], program, constants)
    equal('clip-point', sum(len(t.items) for t in frame.binner.tiles), 0)
    # The six planes admit the homogeneous origin, but W=0 rejects the result.
    for primitive, positions in ((1, [vec(0, 0, 0, 0), vec(0, 0, 0, 1)]),
                                 (4, [vec(0, 0, 0, 0), vec(-.5, 0, 0, 1),
                                      vec(0, .5, 0, 1)])):
        frame, program, constants, _ = fixture(positions)
        g.draw(frame, primitive, list(range(len(positions))), program, constants)
        equal('clip-w', sum(len(t.items) for t in frame.binner.tiles), 0)
        equal('clip-w', frame.clip_address, CLIP)


def projection_tests():
    # Hand RNE table includes both signs and ties with odd/even lower integers.
    for value, expected in ((.5, 0), (1.5, 2), (2.5, 2), (3.5, 4),
                            (-.5, 0), (-1.5, -2), (-2.5, -2), (-3.5, -4)):
        equal('projection-rne', g.q4_integer(f.bits(value)), expected)
    frame, _, _, state = fixture([], size=(1, 1))
    for x, expected in ((-.9375, 0), (-.8125, 2), (-.6875, 2), (-.5625, 4)):
        equal('projection-rne', g.project(point(vec(x, 0, 0, 1)), frame.state)[0], expected)
    state[15:17] = vec(.25, .75)
    update(frame, state)
    equal('projection-depth', g.project(point(vec(0, 0, .5, 1)), frame.state),
          (8, 8, 0x3f200000, ONE))
    state[13] = 0xfffe | 3 << 16
    update(frame, state)
    equal('projection-viewport', g.project(point(vec(0, 0, 0, 1)), frame.state)[:2],
          (-24, 56))
    # Non-unit W validates s/w,t/w,q/w, depth and reciprocal record fields.
    frame, program, constants, _ = fixture([vec(-1, 1, 1, 2)], optional=True)
    g.draw(frame, 0, [0], program, constants)
    equal('projection-record', frame.ddr.read(VERTEX, 64),
          record(512, 512, z=0x3f400000, reciprocal=HALF,
                 textures=vec(1, 1.5, 2, 2.5, 3, 3.5), fog=0x3e800000))
    # Spec operation sequence with non-power-of-two W and irregular viewport,
    # then an independent exact-rational RNE conversion of the FMA bit pattern.
    state = [0] * 32
    state[13:17] = [(-17 & 65535) | 13 << 16, 317 | 113 << 16,
                    0x3e123456, 0x3f654321]
    for position in ((0x3eabcdef, 0xbe123456, 0x3e456789, 0x3f912345),
                     (0xbf123456, 0x3f123456, 0xbe456789, 0x40123456)):
        r = sfu('RCP', position[3])
        xyz = [f.mul(component, r) for component in position[:3]]
        screen = [f.fma(xyz[0], f.pack(2536, 0), f.pack(2264, 0)),
                  f.fma(xyz[1], f.pack(-904, 0), f.pack(1112, 0))]
        expected = []
        for word in screen:
            m, e = f.finite(word)
            expected.append(round(Fraction(m) * Fraction(2) ** e))
        near, far = state[15:17]
        depth = f.fma(xyz[2], f.mul(f.add(far, near ^ 0x80000000), HALF),
                      f.mul(f.add(far, near), HALF))
        equal('projection-sequence', g.project(point(list(position)), g.State(tuple(state), PIXEL)),
              (*expected, depth, r))
    tri = [vec(-.5, -.5, 0, 1), vec(.5, -.5, 0, 1), vec(0, .5, 0, 1)]
    for clockwise in (0, 1):
        for reverse in (0, 1):
            for face in (0, 1, 2, 3):
                flags = clockwise << 16 | (face << 14 | 1 << 13 if face else 0)
                frame, program, constants, _ = fixture(tri, flags=flags)
                g.draw(frame, 4, [0, 2, 1] if reverse else [0, 1, 2], program, constants)
                front = reverse == clockwise
                retained = not (face & (1 if front else 2))
                equal('cull', sum(len(t.items) for t in frame.binner.tiles),
                      8 if retained else 0)
    frame, program, constants, _ = fixture([vec(0, 0, 0, 1)] * 3)
    g.draw(frame, 4, [0, 1, 2], program, constants)
    equal('cull', sum(len(t.items) for t in frame.binner.tiles), 0)


def bin_tests():
    # Expected bbox tile sets independently enumerated around pixel 63/64 and
    # target/scissor boundaries. Coordinates are already projected Q4 values.
    frame, _, _, state = fixture([], size=(128, 128))
    cases = [((0, 0, 63, 63), None, [0]), ((64, 0, 127, 63), None, [1]),
             ((63, 63, 64, 64), None, [0, 1, 2, 3]),
             ((-1, -1, 0, 0), None, [0]), ((127, 127, 128, 128), None, [3]),
             ((128, 0, 129, 1), None, []), ((-2, 0, -1, 1), None, []),
             ((0, 0, 127, 127), (64, 64, 1, 1), [3]),
             ((0, 0, 63, 63), (64, 64, 1, 1), []),
             ((63, 63, 64, 64), (63, 63, 1, 1), [0]),
             ((63, 63, 64, 64), (64, 64, 0, 1), [])]
    for bounds, scissor, expected in cases:
        equal('bin-bounds', list(g.tile_indices(frame, bounds, scissor)), expected)
    # Width-one line bins expand each Q4 axis by 16, including off-center rows.
    for low, high, sy, expected in ((1015, 1033, 8, [0, 1]),
                                   (1017, 1031, 8, [0, 1]), (1016, 1032, 8, [0, 1]),
                                   (1015, 1017, 8, [0, 1]), (1031, 1033, 8, [0, 1]),
                                   (0, 2048, 7, [0, 1]), (0, 2048, 9, [0, 1])):
        frame, _, _, _ = fixture([])
        points = [g.Vertex({}, VERTEX, (low, sy)), g.Vertex({}, VERTEX + 64, (high, sy))]
        g.emit(frame, points, 1)
        equal('bin-bbox', [i for i, tile in enumerate(frame.binner.tiles) if tile.items],
              expected)
    # A point not on a pixel center still reaches its center-containing pixel.
    frame, _, _, state = fixture([])
    state[17] = 64 | 64 << 12 | 1 << 24
    state[18] = 1 | 1 << 12
    update(frame, state)
    for sx, sy, expected in ((1023, 1024, []), (1024, 1024, [3]),
                             (1039, 1039, [3]), (1040, 1039, [])):
        for tile in frame.binner.tiles:
            tile.items.clear()
        g.emit(frame, [g.Vertex({}, VERTEX, (sx, sy))], 0)
        equal('bin-point', [i for i, tile in enumerate(frame.binner.tiles) if tile.items],
              expected)
    # Smooth centers expand before bin/scissor intersection, including both tile axes.
    for sx, sy, expected in ((1024, 1024, [0, 1, 2, 3]), (1023, 8, [0, 1]),
                             (2048, 2048, [3]), (-16, 8, [])):
        frame, _, _, _ = fixture([])
        frame.ddr.write(PIXEL, packed([2]))
        g.emit(frame, [g.Vertex({}, VERTEX, (sx, sy))], 0)
        equal('bin-smooth-point', [i for i, tile in enumerate(frame.binner.tiles) if tile.items],
              expected)
    # State is per tile; CLEAR does not change the latest pixel address.
    frame, program, constants, state = fixture([vec(-.5, .5, 0, 1)])
    for pixel in (PIXEL, PIXEL, PIXEL + 128, PIXEL + 128, PIXEL):
        update(frame, state, pixel)
        g.draw(frame, 0, [0], program, constants)
    record_address = 0x2800
    frame.ddr.write(record_address, packed([0, 0, 1 << 16, 64 | 64 << 12, 1 | 1 << 12,
                                           0, 0, 0]))
    g.clear(frame, record_address)
    equal('bin-clear', items(frame, 3), [(record_address // 32 | 4 << 27, 0, 0)])
    equal('bin-clear', items(frame, 1), [])
    # Empty scissor does not add an entry, even with nonzero clears/masks.
    frame.ddr.write(record_address + 16, packed([0]))
    g.clear(frame, record_address)
    equal('bin-clear', len(items(frame, 3)), 1)
    g.end_frame(frame)
    # Tile 0 has three states and five points: first block five, tail three.
    expected0 = [(PIXEL // 32 | 3 << 27, 0, 0), (VERTEX // 32 | 2 << 27, 0, 0),
                 ((VERTEX + 64) // 32 | 2 << 27, 0, 0),
                 ((PIXEL + 128) // 32 | 3 << 27, 0, 0),
                 ((VERTEX + 128) // 32 | 2 << 27, 0, 0)]
    expected1 = [((VERTEX + 192) // 32 | 2 << 27, 0, 0),
                 (PIXEL // 32 | 3 << 27, 0, 0), ((VERTEX + 256) // 32 | 2 << 27, 0, 0)]
    equal('bin-state', frame.ddr.read(BIN, 64),
          packed([w for item in expected0 for w in item] + [(BIN + 256) // 64 | 5 << 26]))
    equal('bin-state', frame.ddr.read(BIN + 256, 64),
          packed([w for item in expected1 for w in item] + [0] * 6 + [3 << 26]))
    equal('bin-seal', frame.ddr.read(BIN + 64, 128), bytes(128))
    equal('bin-seal', frame.ddr.read(BIN + 192, 64),
          packed([record_address // 32 | 4 << 27] + [0] * 14 + [1 << 26]))
    # Blocks are not written at exactly five; the sixth allocates a successor.
    ddr = TraceDdr()
    binner = Binner(ddr, BIN, 128, 64)
    for i in range(5):
        binner.append(0, (i, i + 1, i + 2))
    equal('bin-block', ddr.writes, [])
    binner.append(1, (100, 101, 102))
    binner.append(0, (5, 6, 7))
    equal('bin-block', ddr.writes,
          [(BIN, packed([w for i in range(5) for w in (i, i + 1, i + 2)] +
                        [(BIN + 128) // 64 | 5 << 26]))])
    for i in range(5):
        binner.append(1, (200 + i, 0, 0))
    equal('bin-block', binner.next_address, BIN + 256)
    binner.seal()
    equal('bin-block', ddr.read(BIN + 128, 64), packed([5, 6, 7] + [0] * 12 + [1 << 26]))
    equal('bin-block', ddr.read(BIN + 192, 64), packed([204, 0, 0] + [0] * 12 + [1 << 26]))
    equal('bin-block', [a for a, _ in ddr.writes], [BIN, BIN + 64, BIN + 128, BIN + 192])
    ddr = TraceDdr()
    binner = Binner(ddr, BIN, 64, 64)
    for _ in range(5):
        binner.append(0, (1, 2, 3))
    binner.seal()
    equal('bin-block', ddr.writes, [(BIN, packed([1, 2, 3] * 5 + [5 << 26]))])
    equal('bin-block', binner.next_address, BIN + 64)
    # Clear without scissor and a fresh frame's empty tiles both seal correctly.
    frame, _, _, _ = fixture([])
    frame.ddr.write(record_address, bytes(32))
    g.clear(frame, record_address)
    equal('bin-clear', [len(t.items) for t in frame.binner.tiles], [1, 1, 1, 1])
    fresh = g.begin_frame(frame.ddr, TARGET, CLIP)
    g.end_frame(fresh)
    equal('bin-seal', frame.ddr.read(BIN, 256), bytes(256))


def main():
    assembly_tests()
    record_tests()
    cache_tests()
    clipping_tests()
    projection_tests()
    bin_tests()
    for category, count in sorted(COUNTS.items()):
        print(category, count, 'PASS')
    print('PASS GPU v2 geometry/bin checks=', sum(COUNTS.values()))


if __name__ == '__main__':
    main()
