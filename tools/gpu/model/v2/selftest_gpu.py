"""selftest_gpu.py — GPU v2 §§2.2, 2.4, 4–6 command/register acceptance.
Hand encoding tables and independent Fraction screen/color references.
Standard-library functional tests; no clock domain.
"""
from collections import Counter
from fractions import Fraction as Q
from itertools import product
import struct
from .ddr import Ddr
from .gpu import Gpu
from . import vertex as v

COUNTS = Counter()
ONE = 0x3f800000


def equal(category, actual, expected):
    assert actual == expected, (category, actual, expected)
    COUNTS[category] += 1


def pack(words):
    return struct.pack('<' + 'I' * len(words), *words)


def bits(number):
    return struct.unpack('<I', struct.pack('<f', number))[0]


def body(op, dst=0, mask=15, a=0, b=0, c=0, cb=False, cc=False):
    # Literal §2.4 bit positions; xyzw = binary 11_10_01_00.
    return (op | dst << 5 | mask << 10 | a << 14 | 0xe4 << 19 |
            int(cb) << 29 | b << 30 | 0xe4 << 37 | int(cc) << 46 |
            c << 47 | 0xe4 << 54)


def instruction_tests():
    I, S = v.Instruction, v.Source
    # Independent handwritten opcode/operand table (all opcodes).
    table = ((0, I('END')), (1, I('MOV', 31, (S(30),), 'xz')),
             (2, I('ADD', 31, (S(29), S(30)), 'xz')),
             (3, I('MUL', 31, (S(29), S(30)), 'xz')),
             (4, I('FMA', 31, (S(29), S(30), S(28)), 'xz')),
             (5, I('MIN', 31, (S(29), S(30)), 'xz')),
             (6, I('MAX', 31, (S(29), S(30)), 'xz')),
             (7, I('SELECT', 31, (S(29), S(30), S(28)), 'xz')),
             (8, I('DP3', 31, (S(29), S(30)), 'xz')),
             (9, I('DP4', 31, (S(29), S(30)), 'xz')),
             (10, I('RCP', 31, (S(30),), 'xz')),
             (11, I('RSQ', 31, (S(30),), 'xz')),
             (12, I('LOG2', 31, (S(30),), 'xz')),
             (13, I('EXP2', 31, (S(30),), 'xz')),
             (14, I('LOAD_ATTR', 31, mask='xz', key='position')),
             (15, I('STORE_VERTEX', args=(S(30),), mask='xz', key='position')),
             (16, I('LOOP', count=1)), (17, I('ENDLOOP')),
             (18, I('LOAD_CONST_REL', 31, mask='xz', base=30, stride=12)))
    for op, expected in table:
        word = body(op, dst=0 if op == 15 else 31, mask=5, a=29,
                    b=0 if op in (14, 16) else 30, c=28)
        equal('decode-opcode', v.decode(word), expected)
    # Every 8-bit swizzle (all 4^4 combinations), independently for all sources.
    for swizzle in product('xyzw', repeat=4):
        text = ''.join(swizzle)
        encoded = sum('xyzw'.index(ch) * 4 ** i for i, ch in enumerate(text))
        for source, shift in enumerate((19, 37, 54)):
            word = body(4) & ~(255 << shift) | encoded << shift
            equal('decode-swizzle', v.decode(word).args[source].swizzle, text)
    for mask in range(16):
        equal('decode-mask', v.decode(body(1, mask=mask)).mask,
              ''.join(c for i, c in enumerate('xyzw') if mask & (1 << i)))
    for dst, a in product((0, 31), repeat=2):
        decoded = v.decode(body(2, dst=dst, a=a))
        equal('decode-rf', (decoded.dst, decoded.args[0].reg), (dst, a))
    for neg, absolute in product((False, True), repeat=2):
        decoded = v.decode(body(4) | int(neg) << 27 | int(absolute) << 28)
        equal('decode-modifier', decoded.args[0], S(0, negate=neg, absolute=absolute))
    for shift, type_shift, neg_shift, arg in ((30, 29, 45, 1), (47, 46, 62, 2)):
        for constant in (False, True):
            for index, neg in product((0, 127) if constant else (0, 31), (False, True)):
                word = body(4) | index << shift | int(constant) << type_shift
                word |= int(neg) << neg_shift
                equal('decode-source', v.decode(word).args[arg],
                      S(index, negate=neg, constant=constant))
    for k, key in enumerate(('position', 'normal', 'color', 'tex0', 'tex1', 'point_size')):
        equal('decode-attribute', v.decode(body(14, b=k)).key, key)
    for k, key in enumerate(('position', 'color', 'back_color', 'tex0', 'tex1', 'fog', 'clip')):
        equal('decode-output', v.decode(body(15, dst=k)).key, key)
        equal('decode-output-mask', v.decode(body(15, dst=k)).mask,
              'x' if k in (5, 6) else 'xyzw')
    for count, stride, base in product((1, 8), (2, 8), (0, 127)):
        equal('decode-loop', v.decode(body(16, b=count - 1)).count, count)
        equal('decode-relative', v.decode(body(18, b=base, c=stride)),
              I('LOAD_CONST_REL', 0, base=base, stride=stride))
    # Two distinct constants, all source modifiers, retained masks, MOV/SFU src1.
    constants = {0: [bits(3)] * 4, 127: [bits(5)] * 4}
    code = [body(14), body(4, dst=1, b=0, c=127, cb=True, cc=True),
            body(1, dst=1, mask=2, b=127, cb=True), body(15, b=1), body(0)]
    equal('execute-constant', v.execute(list(map(v.decode, code)),
          {'position': [bits(2)] * 4}, constants),
          {'position': list(map(bits, (11, 5, 11, 11)))})
    code = [body(14), body(4, dst=1, b=0, c=127, cb=True, cc=True) |
            1 << 27 | 1 << 28 | 1 << 45 | 1 << 62,
            body(15, b=1), body(15, dst=5, b=127, cb=True), body(0)]
    equal('execute-constant', v.execute(list(map(v.decode, code)),
          {'position': [bits(-2)] * 4}, constants),
          {'position': [ONE] * 4, 'fog': [bits(5), 0, 0, 0]})
    for count, stride in product((1, 8), (2, 8)):
        code = [body(1, b=0, cb=True), body(16, b=count - 1),
                body(18, dst=1, b=1, c=stride), body(2, b=1), body(17),
                body(15), body(0)]
        constants = {0: [0] * 4}
        constants.update({1 + i * stride: [bits(i + 1)] * 4 for i in range(count)})
        equal('execute-loop', v.execute(list(map(v.decode, code)), {}, constants),
              {'position': [bits(count * (count + 1) // 2)] * 4})
    equal('flatten', list(v.flatten([I('LOOP', count=8), I('ENDLOOP')])),
          [I('LOOP', count=8), I('ENDLOOP')])


def command(op, seq=0, address=0, p=0, first=0, count=0):
    return pack((op, seq, address, p, first, count, 0, 0))


def submit(gpu, address, commands):
    gpu.ddr.write(address, b''.join(commands))
    gpu.write(0x020, address)
    gpu.write(0x024, len(commands))
    gpu.write(0x028, 0)


class ObservedDdr(Ddr):
    def __init__(self):
        super().__init__()
        self.observe = {}
        self.events = []

    def read(self, address, size):
        if (address, size) in self.observe:
            g = self.gpu
            self.events.append((self.observe[address, size], g.read(0x02c),
                                g.read(0x108), g.read(0x100)))
        return super().read(address, size)

    def write(self, address, data):
        if ('write', address, len(data)) in self.observe:
            g = self.gpu
            self.events.append((self.observe['write', address, len(data)], g.read(0x02c),
                                g.read(0x108), g.read(0x100)))
        super().write(address, data)


def register_tests():
    d = ObservedDdr()
    g = d.gpu = Gpu(d)
    reset = {0: 0x60200, 8: 2, 0x10c: 0x23, 0x110: 1}
    for offset in list(range(0, 128, 4)) + list(range(0x100, 0x114, 4)):
        equal('register-reset', g.read(offset), reset.get(offset, 0))
    for offset in (0, 8, 0x14, 0x18, 0x1c, 0x2c, 0x40, 0x100, 0x104, 0x108, 0x10c):
        before = g.read(offset)
        g.write(offset, 0xffffffff)
        equal('register-ro', g.read(offset), before)
    g.write(4, 1)
    g.write(12, 7)
    equal('register-rw', (g.read(4), g.read(12)), (1, 7))
    submit(g, 0x1000, [command(0x42, seq=11)])
    equal('list-submit', (g.read(8), g.read(0x110), g.read(0x28)), (1, 1, 0))
    submit(g, 0x2000, [command(0x42, seq=22)])
    equal('list-submit', (g.read(8), g.read(0x110)), (1, 0))
    submit(g, 0x3000, [command(0x42, seq=33)])  # ignored while full
    d.observe = {(0x1000, 32): 'first', (0x2000, 32): 'second', (0x3000, 32): 'ignored'}
    g.run()
    equal('list-order', d.events, [('first', 0, 0, 0), ('second', 1, 11, 0)])
    equal('list-complete', (g.read(8), g.read(0x110), g.read(0x2c), g.read(0x108),
                           g.read(0x10)), (2, 1, 2, 22, 1))
    g.write(0x10, 4)
    equal('irq-rw1c', g.read(0x10), 1)
    g.write(0x10, 1)
    equal('irq-rw1c', g.read(0x10), 0)
    # Full PROGRAM and CONSTANTS capacity and highest row/index, no reset RAM data.
    raw = b''.join((body(0) if i == 0 else body(1, dst=31, b=127, cb=True)).to_bytes(8,
                    'little') + b'\xa5' * 14 + bytes(10) for i in range(1024))
    d.write(0x10000, raw)
    d.write(0x20000, pack(list(range(512))))
    submit(g, 0x3000, [command(2, address=0x10000, p=1024 << 10),
                       command(3, address=0x20000, p=128 << 7), command(0x43)])
    g.run()
    equal('program-memory', (len(g.program), g.program[0], g.program[1023]),
          (1024, v.Instruction('END'),
           v.Instruction('MOV', 31, (v.Source(127, constant=True),))))
    equal('constant-memory', (g.constants[0], g.constants[127]),
          ([0, 1, 2, 3], [508, 509, 510, 511]))
    d.write(0x21000, bytes(32))
    d.write(0x21020, pack([9, 8, 7, 6]))
    submit(g, 0x3000, [command(2, address=0x21000, p=1023 | 1 << 10),
                       command(3, address=0x21020, p=127 | 1 << 7)])
    g.run()
    equal('memory-last-index', (g.program[1022].op, g.program[1023].op,
                                g.constants[126], g.constants[127]),
          ('MOV', 'END', [504, 505, 506, 507], [9, 8, 7, 6]))
    d.write(0x22000, pack([0x25000, 0, 0, 32, 0, 8 | 8 << 12, 0x24000, 0x23000]))
    for opcode in (0xff, 0x22):
        completed = g.read(0x2c)
        submit(g, 0x4000, [command(0x110, address=0x22000, p=0x26000),
                           command(0x42, seq=44), command(opcode), command(0x42, seq=55)])
        submit(g, 0x5000, [command(0x42, seq=66)])
        g.run()
        equal('opcode-error', (g.read(8), g.read(0x14), g.read(0x10) & 2,
                               g.read(0x108), g.read(0x2c)), (5, 1, 2, 44, completed))
        equal('slot-error-build', g.read(0x100), 4)
        g.write(0x10, 2)
        equal('irq-error-clear', (g.read(0x14), g.read(0x10) & 2, g.read(8)), (0, 0, 5))
        g.write(4, 4)
        g.run()
        equal('abort', (g.read(8), g.read(0x110), g.read(0x100), g.read(0x2c),
                        g.read(0x108)), (2, 1, 0, completed, 44))
    submit(g, 0x6000, [command(0x42, seq=77)])
    g.run()
    equal('abort-recovery', g.read(0x108), 77)
    # One failed list: LIST_READY=0 and DOORBELL ignored until ABORT (spec 5/6).
    submit(g, 0x6000, [command(0xfe)])
    g.run()
    submit(g, 0x6000, [command(0x42, seq=88)])
    equal('error-doorbell', (g.read(8), g.read(0x110), len(g.pending)), (5, 0, 1))
    g.write(4, 4)
    g.write(0x10, 2)
    g.done_count = 0xffffffff
    submit(g, 0x6000, [])
    g.run()
    equal('done-wrap', g.read(0x2c), 0)


class Scene:
    """Real DDR command payloads; no geometry/tile implementation helpers."""
    def __init__(self, width=8, height=8, textured=False, interpolated=False):
        self.width, self.height = width, height
        self.d = ObservedDdr()
        self.g = self.d.gpu = Gpu(self.d)
        self.target, self.color = 0x100, 0x10000
        self.geom, self.pixel = 0x200, 0x300
        self.clear_address, self.const, self.program = 0x400, 0x500, 0x800
        self.input, self.colors, self.index, self.tex = 0x1000, 0x1100, 0x1200, 0x1300
        self.vertex, self.clip, self.bin = 0x20000, 0x30000, 0x40000
        self.d.write(self.target, pack([self.color, 0, 0, width * 4, 0,
                     width | height << 12 | 1 << 24 | 1 << 29,
                     self.vertex, self.bin]))
        state = [0] * 32
        state[:2] = [self.input, 16 | 3 << 8]
        state[4:6] = [self.colors, 16 | 3 << 8]
        state[12:17] = [17, 0, width | height << 16, 0, ONE]
        self.d.write(self.geom, pack(state))
        state = [0] * 32
        state[0] = 15 << 18
        if textured:
            state[8:12] = [1 | 4 << 4 | 1 << 7 | 1 << 11 | 3 << 25,
                          self.tex, 0, 0]  # 2x2 RGBA8, NEAREST, REPLACE
        self.d.write(self.pixel, pack(state))
        self.d.write(self.clear_address, pack([0x80402010, 0, 1 | 15 << 3, 0, 0, 0, 0, 0]))
        positions = ((-1, 1, 0, 1), (1, 1, 0, 1), (-1, -1, 0, 1), (1, -1, 0, 1))
        self.d.write(self.input, pack([bits(x) for p in positions for x in p]))
        self.reference_colors = (((0, 0, 0, 1), (1, 0, 0, 1),
                                  (0, 1, 0, 1), (1, 1, 0, 1)) if interpolated else
                                 ((1, Q(1, 2), Q(1, 4), 1),) * 4)
        self.d.write(self.colors, pack([bits(x) for p in self.reference_colors for x in p]))
        self.d.write(self.index, struct.pack('<4H', 0, 1, 2, 3))
        # Texture coordinates are (.25,.75), giving texel (0,1); 4x4 block layout.
        texels = [0] * 16
        texels[0], texels[1], texels[4], texels[5] = (0xff0000ff, 0xff00ff00,
                                                                  0xfff03080, 0xffffffff)
        self.d.write(self.tex, pack(texels))
        constants = ((1, 0, 0, 0), (1, 1, 1, 1), (0, 0, 0, 0), (Q(1, 4), Q(3, 4), 0, 1))
        self.d.write(self.const, pack([bits(x) for p in constants for x in p]))
        code = [body(14), body(3, b=1, cb=True), body(4, b=1, c=2, cb=True, cc=True),
                body(9, dst=1, mask=1, b=0, cb=True), body(1, mask=1, b=1), body(15),
                body(14, dst=2, b=2), body(15, dst=1, b=2),
                body(15, dst=3, b=3, cb=True), body(0)]
        self.d.write(self.program, b''.join(w.to_bytes(8, 'little') + b'\xa5' * 14 +
                                          bytes(10) for w in code))
        self.code_count = len(code)

    def commands(self, frame_id=10, slot=0, load=False, indexed=False, clear=True, first=0):
        descriptor = self.target + (0x20 if load else 0)
        if load:
            w = list(struct.unpack('<8I', self.d.read(self.target, 32)))
            w[5] |= 1 << 26
            w[6] += 0x1000
            w[7] += 0x1000
            self.d.write(descriptor, pack(w))
        result = [command(0x10 | slot << 8, frame_id, descriptor, self.clip),
                  command(1, address=self.geom, p=self.pixel),
                  command(2, address=self.program, p=17 | self.code_count << 10),
                  command(3, address=self.const, p=4 << 7)]
        if clear:
            result.append(command(0x11, address=self.clear_address))
        result.append(command(0x21 if indexed else 0x20, address=self.index if indexed else 0,
                              p=5, first=first, count=4))
        tile_range = ((self.width - 1) // 64 << 10) | ((self.height - 1) // 64 << 15)
        result += [command(0x41, frame_id, p=tile_range), command(0x42, frame_id)]
        return result

    def compare(self, expected):
        for y, x in product(range(self.height), range(self.width)):
            actual = tuple(self.d.read(self.color + (y * self.width + x) * 4, 4))
            equal('image-pixel', actual, expected(x, y))


def quantize(value):
    value = min(Q(1), max(Q(0), value)) * 255
    return (value + Q(1, 2)).__floor__()


def scene_tests():
    # 1: strip covers a 2-tile rectangle, then a distinct interpolated-color draw.
    for interpolated in (False, True):
        scene = Scene(width=128, height=8, interpolated=interpolated)
        scene.d.write32(scene.geom + 17 * 4, 1 << 24)
        scene.d.write32(scene.geom + 18 * 4, 96 | 8 << 12)
        scene.d.write32(scene.pixel, 15 << 18 | 1)
        scene.d.write32(scene.pixel + 8, 96 | 8 << 12)
        for address in (scene.input, scene.colors):
            scene.d.write(address + 7 * 16, scene.d.read(address, 64))
        commands = scene.commands(first=7)
        scene.d.observe = {(0x6000 + 32, 32): 'build',
                           ('write', scene.color, 4): 'render'}
        submit(scene.g, 0x6000, commands)
        scene.g.run()
        if interpolated:
            # Both strip triangles reproduce the same affine x/y plane exactly.
            reference = lambda x, y: (quantize(Q(2 * x + 1, 256)),
                                       quantize(Q(2 * y + 1, 16)), 0, 255)
        else:
            reference = lambda x, y: (255, 128, 64, 255)
        scene.compare(lambda x, y: reference(x, y) if x < 96 else (16, 32, 64, 128))
        equal('frame-retirement', (scene.g.read(0x104), scene.g.read(0x108),
                                   scene.g.read(0x100), scene.g.read(0x10)), (10, 10, 0, 5))
        equal('slot-build-render', scene.d.events,
              [('build', 0, 0, 1), ('render', 0, 0, 3)])
        scene.g.write(0x10, 1)
        equal('irq-frame-rw1c', scene.g.read(0x10), 4)
        scene.g.write(0x10, 4)
        equal('irq-frame-rw1c', scene.g.read(0x10), 0)
        COUNTS['scene'] += 1
    # 2: uint16 elements, one texture stage, constant coordinate source.
    scene = Scene(textured=True)
    for address in (scene.input, scene.colors):
        scene.d.write(address + 256 * 16, scene.d.read(address, 64))
    scene.d.write(scene.index, struct.pack('<4H', 256, 257, 258, 259))
    submit(scene.g, 0x6000, scene.commands(indexed=True, slot=1, frame_id=21))
    scene.g.run()
    scene.compare(lambda x, y: (128, 48, 240, 255))
    equal('frame-retirement', (scene.g.read(0x104), scene.g.read(0x100)), (21, 0))
    COUNTS['scene'] += 1
    # 3: first segment stores full color, second loads it and draws scissored pixels.
    scene = Scene(interpolated=True)
    submit(scene.g, 0x6000, scene.commands(frame_id=30))
    scene.g.run()
    scene.d.write(scene.colors, pack([bits(x) for x in (1, 0, 0, 1)] * 4))
    # Both bin scissor and pixel scissor use the same small rectangle.
    scene.d.write32(scene.geom + 17 * 4, 2 | 1 << 12 | 1 << 24)
    scene.d.write32(scene.geom + 18 * 4, 3 | 4 << 12)
    scene.d.write32(scene.pixel, 15 << 18 | 1)
    scene.d.write32(scene.pixel + 4, 2 | 1 << 12)
    scene.d.write32(scene.pixel + 8, 3 | 4 << 12)
    submit(scene.g, 0x7000, scene.commands(frame_id=31, slot=1, load=True, clear=False))
    scene.g.run()
    scene.compare(lambda x, y: ((255, 0, 0, 255) if 2 <= x < 5 and 1 <= y < 5 else
                               (quantize(Q(2 * x + 1, 16)),
                                quantize(Q(2 * y + 1, 16)), 0, 255)))
    equal('segment-retirement', (scene.g.read(0x104), scene.g.read(0x2c)), (31, 2))
    COUNTS['scene'] += 1


def main():
    instruction_tests()
    register_tests()
    scene_tests()
    for name, count in sorted(COUNTS.items()):
        print(name, count, 'PASS')
    print('PASS GPU v2 command/register checks=', sum(COUNTS.values()))


if __name__ == '__main__':
    main()
