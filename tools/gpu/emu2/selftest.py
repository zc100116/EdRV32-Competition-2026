#!/usr/bin/env python3
"""selftest.py — gpu-v2 §§2–6 C/Python differential regression.
Replay existing v2 selftests and complete command fixtures; no clock domain.
"""
import ctypes as C
from collections import Counter
from itertools import product
from pathlib import Path
import struct
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from tools.gpu.emu2 import compare, encode
from tools.gpu.model.v2 import fp32, sfu, setup, geometry, tile, env, texture, vertex, persp
from tools.gpu.model.v2 import selftest_gpu as sg, selftest_bin as sb
from tools.gpu.model.v2 import selftest_tile as st, selftest_pixel as sp
from tools.gpu.model.v2 import selftest_geometry as sx

BUILD = compare.BUILD
LIB = C.CDLL(str(BUILD / 'test.so'))
COUNTS = Counter()
SIZE = 8 * 1024 * 1024
U32 = C.c_uint32
I64 = C.c_int64
P32 = C.POINTER(U32)
LIB.gpu2_emu_create.argtypes = [C.c_void_p, C.c_size_t]
LIB.gpu2_emu_create.restype = C.c_void_p
for name in ('destroy', 'run'):
    getattr(LIB, 'gpu2_emu_' + name).argtypes = [C.c_void_p]
LIB.gpu2_emu_write.argtypes = [C.c_void_p, U32, U32]
LIB.gpu2_emu_read.argtypes = [C.c_void_p, U32]
LIB.gpu2_emu_read.restype = U32
LIB.gpu2_emu_irq.argtypes = [C.c_void_p]
LIB.gpu2_test_done.argtypes = [C.c_void_p, U32]
LIB.gpu2_test_fma.argtypes = [U32, U32, U32]
LIB.gpu2_test_fma.restype = U32
LIB.gpu2_test_sfu.argtypes = [C.c_int, U32]
LIB.gpu2_test_sfu.restype = U32
LIB.gpu2_test_source.argtypes = [C.POINTER(I64)] * 3
LIB.gpu2_test_uv.argtypes = [C.POINTER(I64)] * 2
LIB.gpu2_test_lod.argtypes = [C.POINTER(I64), C.c_int, C.c_int]
LIB.gpu2_test_env.argtypes = [C.POINTER(C.c_int)] * 3 + [P32]
LIB.gpu2_test_render.argtypes = [C.c_void_p, U32, U32]
LIB.gpu2_test_geometry.argtypes = [C.c_void_p, P32, P32, C.POINTER(C.c_uint64),
                                  P32, P32, C.c_int, C.c_int, C.POINTER(C.c_uint16)]


def equal(name, actual, expected):
    if actual != expected:
        raise AssertionError((name, actual, expected))
    COUNTS[name] += 1


class Native:
    def __init__(self, ddr):
        self.memory = (C.c_ubyte * SIZE)()
        self.pointer = LIB.gpu2_emu_create(self.memory, SIZE)
        self.copy(ddr)

    def copy(self, ddr):
        for p, data in ddr.pages.items():
            C.memmove(C.addressof(self.memory) + p*4096, bytes(data), 4096)

    def check(self, ddr, end=0x700000):
        # Include unwritten pages: unexpected C writes must also fail.
        actual = C.string_at(self.memory, end)
        expected = bytearray(end)
        for p, data in ddr.pages.items():
            if p*4096 < end:
                expected[p*4096:p*4096+4096] = data
        if actual != expected:
            i = next(i for i, (a, b) in enumerate(zip(actual, expected)) if a != b)
            raise AssertionError(('DDR', hex(i), actual[i:i+32], bytes(expected[i:i+32])))
        COUNTS['DDR bytes'] += end
        COUNTS['DDR snapshots'] += 1

    def close(self):
        LIB.gpu2_emu_destroy(self.pointer)


def install_arithmetic():
    original = fp32.fma

    def fma(a, b, c):
        out = original(a, b, c)
        equal('FP32 FMA', LIB.gpu2_test_fma(a, b, c), out)
        return out
    fp32.fma = fma
    original_sfu = sfu.sfu

    def sf(op, word):
        out = original_sfu(op, word)
        equal('SFU', LIB.gpu2_test_sfu(vertex.OPCODES.index(op), word), out)
        return out
    sfu.sfu = geometry.sfu = vertex.sfu = sf
    original_source = setup.source48

    def source(vertices, values):
        out = original_source(vertices, values)
        xy = (I64 * 6)(*(c for p in vertices for c in p))
        vals = (I64 * 9)(*(c for v in values for c in (v.m & ((1 << 64)-1), v.m >> 64, v.e)))
        result = (I64 * 7)()
        LIB.gpu2_test_source(xy, vals, result)
        actual = tuple((result[2*i] & ((1 << 64)-1)) + (result[2*i+1] << 64)
                       for i in range(3)) + (result[6],)
        equal('source48', actual, out)
        return out
    setup.source48 = source


def install_environment():
    original = env.apply

    def apply(previous, tex, base, mode, constant=(0, 0, 0, 0), primary=None, state=None):
        expected = original(previous, tex, base, mode, constant, primary, state)
        combine = 0
        if state is not None:
            combine = (env.FUNCTIONS.index(state.rgb_func) |
                       env.FUNCTIONS.index(state.alpha_func) << 3)
            for i in range(3):
                combine |= env.SOURCES.index(state.rgb_sources[i]) << (6+2*i)
                combine |= env.SOURCES.index(state.alpha_sources[i]) << (12+2*i)
                combine |= env.OPERANDS.index(state.rgb_operands[i]) << (18+2*i)
                combine |= int(state.alpha_operands[i] == 'ONE_MINUS_SRC_ALPHA') << (24+i)
            combine |= (state.rgb_scale.bit_length()-1) << 27
            combine |= (state.alpha_scale.bit_length()-1) << 29
        t = (U32 * 4)(tile.BASE_FORMATS.index(base) << 4 | tile.ENV_MODES.index(mode) << 25,
                       0, sum(v << (8*i) for i, v in enumerate(constant)), combine)
        out = (C.c_int * 4)(*previous)
        LIB.gpu2_test_env(out, (C.c_int * 4)(*tex), (C.c_int * 4)(*(primary or previous)), t)
        equal('environment RGBA', tuple(out), expected)
        return expected
    env.apply = apply


def install_perspective():
    original_uv, original_lod = persp.coordinates, persp.lod

    def fields(values):
        return (I64 * (len(values)*3))(*(c for v in values for c in
                   (v.m & ((1 << 64)-1), v.m >> 64, v.e)))

    def coords(s, t, q):
        expected = original_uv(s, t, q)
        output = (I64 * 6)()
        LIB.gpu2_test_uv(fields((s, t, q)), output)
        actual = tuple(setup.BF((output[3*i] & ((1 << 64)-1)) + (output[3*i+1] << 64),
                               output[3*i+2]) for i in range(2))
        equal('perspective UV', actual, expected)
        return expected

    def lod(quad, width, height):
        expected = original_lod(quad, width, height)
        equal('helper LOD', LIB.gpu2_test_lod(fields(tuple(v for pair in quad for v in pair)),
                                             width, height), expected)
        return expected
    persp.coordinates, persp.lod = coords, lod


def install_gpu():
    original = sg.Gpu

    class Dual(original):
        def __init__(self, ddr):
            super().__init__(ddr)
            self.native = Native(ddr)

        def check_registers(self):
            for r in compare.REGISTERS:
                equal('APB reads', LIB.gpu2_emu_read(self.native.pointer, r), self.read(r))
            equal('IRQ', LIB.gpu2_emu_irq(self.native.pointer),
                  int(bool(self.irq_stat & self.irq_en)))

        def write(self, offset, value):
            LIB.gpu2_test_done(self.native.pointer, self.done_count)
            super().write(offset, value)
            LIB.gpu2_emu_write(self.native.pointer, offset, value)
            self.check_registers()

        def run(self):
            self.native.copy(self.ddr)
            LIB.gpu2_test_done(self.native.pointer, self.done_count)
            super().run()
            LIB.gpu2_emu_run(self.native.pointer)
            self.native.check(self.ddr)
            self.check_registers()

        def __del__(self):
            self.native.close()
    sg.Gpu = Dual


def tail_data(frame):
    data = []
    for t in frame.binner.tiles:
        values = [v for item in t.items for v in item]
        data += [t.address, t.pixel_address or 0, int(t.pixel_address is not None),
                 len(t.items)] + values + [0] * (15 - len(values))
    return data


def install_geometry():
    original = geometry.draw

    def draw(frame, primitive, indices, program, constants):
        indices = list(indices)
        native = Native(frame.ddr)
        # Recover descriptor address from the frame's immutable target words.
        target = 0x6f0000
        for i, word in enumerate(frame.target):
            struct.pack_into('<I', native.memory, target+4*i, word)
        info = (U32 * 4)(target, frame.vertex_address, frame.clip_address,
                         frame.binner.next_address)
        state = (U32 * 33)(*frame.state.packet, frame.state.pixel_address)
        entry = frame.state.flags & 1023
        active = program[entry:]
        end = next((i+1 for i, ins in enumerate(active) if ins.op == 'END'), len(active))
        active = active[:end]
        bodies, banks = encode.program(active, constants)
        code = (C.c_uint64 * 1024)(*([0]*entry + bodies))
        const = (U32 * 512)(*(v for bank in banks for v in bank))
        before = tail_data(frame)
        tails = (U32 * len(before))(*before)
        ix = (C.c_uint16 * len(indices))(*indices)
        LIB.gpu2_test_geometry(native.pointer, info, state, code, const, tails,
                               primitive, len(indices), ix)
        out = original(frame, primitive, indices, program, constants)
        native.check(frame.ddr, end=target)
        equal('geometry cursors', tuple(info)[1:],
              (frame.vertex_address, frame.clip_address, frame.binner.next_address))
        expected = tail_data(frame)
        # Only valid items are observable; stale cells after a full block are not fields.
        for i in range(len(frame.binner.tiles)):
            n = expected[19*i+3]
            equal('bin tail', tuple(tails[19*i:19*i+4+3*n]), tuple(expected[19*i:19*i+4+3*n]))
        native.close()
        return out
    geometry.draw = draw


def install_tile():
    original = tile.render_frame

    def render(ddr, target_address, tile_range):
        native = Native(ddr)
        # Python must retain its defined exception for G2-09.
        try:
            result = original(ddr, target_address, tile_range)
            span = sum(v << s for v, s in zip(tile_range, (0, 5, 10, 15)))
            LIB.gpu2_test_render(native.pointer, target_address, span)
            native.check(ddr)
        finally:
            native.close()
        COUNTS['tile frames'] += 1
        return result
    tile.render_frame = render


def command_cases(scales=(0.25, 3.0)):
    # Every internal texture format and MIN/MAG pair, both texture units,
    # all COMBINE functions and representative alpha/depth/stencil/blend states.
    total = 0
    for fmt, minimum, maximum, scale in product(range(8), range(6), range(2), scales):
        scene = sg.Scene(textured=True, interpolated=True)
        state = list(struct.unpack('<32I', scene.d.read(scene.pixel, 128)))
        base = (4, 3, 2, 1, 0, 3, 4, 4)[fmt]
        env_mode = 5
        func = fmt  # Includes DOT3_RGB/DOT3_RGBA.
        combine = func | (fmt % 6) << 3 | 3 << 8 | 1 << 10 | 3 << 14 | 1 << 16
        combine |= (fmt % 4) << 18 | ((fmt+1) % 4) << 20 | 2 << 22
        combine |= (fmt & 1) << 24 | ((fmt+1) & 1) << 25 | (fmt % 3) << 27
        tex_flags = (1 | fmt << 1 | base << 4 | 2 << 7 | 2 << 11 | 2 << 15 |
                     minimum << 19 | maximum << 22 | (fmt & 1) << 23 |
                     ((fmt+1) & 1) << 24 | env_mode << 25)
        state[8:12] = [tex_flags, scene.tex, 0x80c04020, combine]
        state[12:16] = [tex_flags ^ (1 << 23), scene.tex+256, 0x4090a030, combine]
        # Vary across MIN/MAG boundaries and mip transitions with a linear texcoord.
        for offset in (0, 256):
            scene.d.write(scene.tex+offset, bytes((i*37+fmt*13) & 255 for i in range(192)))
        for i in range(4):
            p = (scale if i & 1 else 0, scale if i & 2 else 0, 0, 1)
            scene.d.write(scene.input+0x1000+16*i, sg.pack([sg.bits(v) for v in p]))
        geom = list(struct.unpack('<32I', scene.d.read(scene.geom, 128)))
        geom[6:8] = [scene.input+0x1000, 16 | 3 << 8]
        geom[8:10] = geom[6:8]
        scene.d.write(scene.geom, sg.pack(geom))
        bodies = [sg.body(14), sg.body(15), sg.body(14, dst=1, b=2), sg.body(15, dst=1, b=1),
                  sg.body(14, dst=2, b=3), sg.body(15, dst=3, b=2),
                  sg.body(14, dst=3, b=4), sg.body(15, dst=4, b=3), sg.body(0)]
        scene.d.write(scene.program, b''.join(b.to_bytes(8, 'little')+bytes(24) for b in bodies))
        scene.code_count = len(bodies)
        scene.d.write(scene.pixel, sg.pack(state))
        cmds = scene.commands(indexed=bool(fmt & 1))
        scene.d.write(0x6000, b''.join(cmds))
        seq = [(0, 12, 7), (0, 32, 0x6000), (0, 36, len(cmds)), (0, 40, 0),
               (1, 0, 0), (2, scene.target, 0), (3, 0x20000, 0x21000)]
        stem = BUILD / 'case'
        encode.image(stem.with_suffix('.segments'), scene.d, SIZE)
        encode.actions(stem.with_suffix('.actions'), seq)
        COUNTS['CLI compared bytes'] += compare.compare(stem.with_suffix('.segments'),
            stem.with_suffix('.actions'), stem.with_suffix('.result'))
        total += 1
    # Raw register sequencing and an intermediate target snapshot use the same CLI format.
    scene = sg.Scene(interpolated=True)
    cmds = scene.commands(frame_id=30)
    scene.d.write(0x6000, b''.join(cmds))
    cmds2 = scene.commands(frame_id=31, slot=1, load=True, clear=False)
    scene.d.write(0x7000, b''.join(cmds2))
    scene.d.write(0x8000, sg.command(0x42, seq=0x1234))
    scene.d.write(0x8100, sg.command(0xff))
    seq = [(0, 32, 0x6000), (0, 36, len(cmds)), (0, 40, 0), (1, 0, 0),
           (2, scene.target, 0), (0, 32, 0x7000), (0, 36, len(cmds2)), (0, 40, 0),
           (0, 32, 0x8000), (0, 36, 1), (0, 40, 0), (0, 32, 0x8100), (0, 40, 0),
           (1, 0, 0), (2, scene.target+32, 0), (0, 40, 0), (1, 0, 0), (0, 4, 4),
           (0, 16, 7), (0, 32, 0x8000), (0, 40, 0), (1, 0, 0)]
    encode.image(BUILD/'sequence.segments', scene.d, SIZE)
    encode.actions(BUILD/'sequence.actions', seq)
    COUNTS['CLI compared bytes'] += compare.compare(
        BUILD/'sequence.segments', BUILD/'sequence.actions', BUILD/'sequence.result')
    COUNTS['CLI command scenes'] += total+1


def directed_commands():
    def check(scene, name):
        cmds = scene.commands()
        scene.d.write(0x6000, b''.join(cmds))
        seq = [(0, 32, 0x6000), (0, 36, len(cmds)), (0, 40, 0), (1, 0, 0),
               (2, scene.target, 0), (3, 0, 0x41000)]
        encode.image(BUILD/'directed.segments', scene.d, SIZE)
        encode.actions(BUILD/'directed.actions', seq)
        COUNTS['CLI compared bytes'] += compare.compare(
            BUILD/'directed.segments', BUILD/'directed.actions', BUILD/'directed.result')
        COUNTS[name] += 1

    for op in range(1, 19):
        if op in (15, 17, 18):
            continue  # STORE in every program; LOOP covers ENDLOOP and relative constants.
        scene = sg.Scene()
        code = [sg.body(14), sg.body(15), sg.body(14, dst=1, b=2)]
        if op == 16:
            code += [sg.body(16, b=2), sg.body(18, dst=2, b=1, c=1),
                     sg.body(2, dst=1, a=1, b=2), sg.body(17)]
        elif op == 14:
            code += [sg.body(14, dst=1, b=2, mask=7)]
        else:
            code += [sg.body(op, dst=1, a=1, b=3, c=2, cb=True, cc=True)]
        code += [sg.body(15, dst=1, b=1), sg.body(0)]
        scene.d.write(scene.program, b''.join(w.to_bytes(8, 'little')+bytes(24) for w in code))
        scene.code_count = len(code)
        check(scene, 'vertex opcode scenes')
    for negative, clamp in product((False, True), repeat=2):
        scene = sg.Scene(textured=True)
        geom = list(struct.unpack('<32I', scene.d.read(scene.geom, 128)))
        geom[6:8] = [0x2000, 16 | 3 << 8]
        scene.d.write(scene.geom, sg.pack(geom))
        for i in range(4):
            coords = ((-1 if negative else 1)*2.0**120*(i & 1),
                      2.0**120*(i >> 1), 0, 2.0**-120)
            scene.d.write(0x2000+16*i, sg.pack([sg.bits(v) for v in coords]))
        code = [sg.body(14), sg.body(15), sg.body(14, dst=1, b=2),
                sg.body(15, dst=1, b=1), sg.body(14, dst=2, b=3),
                sg.body(15, dst=3, b=2), sg.body(0)]
        scene.d.write(scene.program, b''.join(w.to_bytes(8, 'little')+bytes(24) for w in code))
        scene.code_count = len(code)
        flags = scene.d.read32(scene.pixel+32) | int(clamp) << 23 | int(clamp) << 24
        scene.d.write32(scene.pixel+32, flags)
        check(scene, 'large projective scenes')
    scene = sg.Scene()
    scene.d.write32(scene.target+24, 0)
    scene.d.write(scene.input, sg.pack([sg.bits(x) for p in
                  ((-.5, .5, 0, 1), (2, .5, 0, 1), (-.5, -.5, 0, 1), (2, -.5, 0, 1))
                  for x in p]))
    check(scene, 'zero vertex address')


def expected_failures():
    import subprocess
    for prim in (0, 1):
        scene = sg.Scene()
        scene.d.write(scene.input, sg.pack([sg.bits(v) for p in
                      ((-.5, .5, 0, 1), (.5, -.5, 0, 1)) for v in p]))
        cmds = scene.commands()
        cmds[-3] = sg.command(0x20, p=prim, count=2)
        scene.d.write(0x6000, b''.join(cmds))
        seq = [(0, 32, 0x6000), (0, 36, len(cmds)), (0, 40, 0), (1, 0, 0)]
        encode.image(BUILD/'error.segments', scene.d, SIZE)
        encode.actions(BUILD/'error.actions', seq)
        try:
            compare.oracle(BUILD/'error.segments', BUILD/'error.actions')
        except NotImplementedError as error:
            assert 'G2-09' in str(error)
        else:
            raise AssertionError('Python accepted G2-09 coverage')
        result = subprocess.run([str(BUILD/'gpu2-emu'), str(BUILD/'error.segments'),
                                 str(BUILD/'error.actions'), str(BUILD/'error.result')],
                                stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        assert result.returncode != 0 and b'G2-09' in result.stderr, result
        COUNTS['G2-09 explicit failures'] += 1
    encode.actions(BUILD/'error.actions', [(0, 32, SIZE-16), (0, 36, 1),
                                         (0, 40, 0), (1, 0, 0)])
    result = subprocess.run([str(BUILD/'gpu2-emu'), str(BUILD/'error.segments'),
                             str(BUILD/'error.actions'), str(BUILD/'error.result')],
                            stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    assert result.returncode != 0 and b'command=0' in result.stderr, result
    assert b'address=0x800000 length=4' in result.stderr, result.stderr
    COUNTS['DDR allocation failure'] += 1


def pixel_commands():
    variants = [(kind, function, 0) for kind in ('alpha', 'depth', 'stencil')
                for function in range(8)]
    variants += [(kind, op, 0) for kind in ('sfail', 'zfail', 'zpass') for op in range(6)]
    variants += [('logic', op, 0) for op in range(16)]
    variants += [('blend', a, b) for a, b in product((0, 1, 4, 5, 6, 7, 8, 9, 10),
                                                     (0, 1, 2, 3, 6, 7, 8, 9))]
    variants += [('alpha_zero', 0, 0)]
    for rgba, packed, (kind, a, b) in product((False, True), (False, True), variants):
        scene = sg.Scene()
        depth_bits = 24 if packed else 16
        maximum = (1 << depth_bits)-1
        descriptor = [scene.color, 0x50000, 0x60000, 8*(4 if rgba else 2),
                      8*(4 if packed else 2) | 8 << 16,
                      8 | 8 << 12 | int(rgba) << 24 | int(packed) << 25 | 7 << 29,
                      scene.vertex, scene.bin]
        scene.d.write(scene.target, sg.pack(descriptor))
        scene.d.write(scene.clear_address, sg.pack([0xbfff8040, maximum | 7 << 24,
                         7 | 15 << 3 | 128 | 255 << 8, 0, 0, 0, 0, 0]))
        flags = 15 << 18 | 1 << 11 | 1 << 12 | 1 << 13 | 1 << 14 | 7 << 22 | 7 << 25
        st = 7 | 10 << 3 | 255 << 11 | 0x5a << 19 | 2 << 27
        ops = 5 | 3 << 3
        if kind == 'alpha':
            flags = flags & ~(7 << 22) | a << 22
        elif kind == 'depth':
            flags = flags & ~(7 << 25) | a << 25
        elif kind == 'stencil':
            st = st & ~7 | a
        elif kind == 'sfail':
            st = st & ~(7 | 7 << 27) | a << 27
        elif kind == 'zfail':
            flags &= ~(7 << 25)
            ops = ops & ~7 | a
        elif kind == 'zpass':
            ops = ops & ~(7 << 3) | a << 3
        elif kind == 'logic':
            flags |= 1 << 16 | a << 28 | 1 << 15
        elif kind == 'blend':
            flags |= 1 << 15
            ops |= a << 6 | b << 10
        else:
            scene.d.write(scene.colors, sg.pack([sg.bits(v) for v in (1, .5, .25, 0)]*4))
        state = [0] * 32
        state[0], state[5], state[6], state[7] = flags, 128, st, ops
        scene.d.write(scene.pixel, sg.pack(state))
        commands = scene.commands()
        scene.d.write(0x6000, b''.join(commands))
        seq = [(0, 32, 0x6000), (0, 36, len(commands)), (0, 40, 0),
               (1, 0, 0), (2, scene.target, 0)]
        encode.image(BUILD/'pixel.segments', scene.d, SIZE)
        encode.actions(BUILD/'pixel.actions', seq)
        COUNTS['CLI compared bytes'] += compare.compare(
            BUILD/'pixel.segments', BUILD/'pixel.actions', BUILD/'pixel.result')
        COUNTS['pixel command scenes'] += 1


def sfu_limits():
    for word in (0x42ffffff, 0x43000000, 0x43000001, 0x43800000, 0x4f800000,
                 0x7f7fffff, 0xc315ffff, 0xc3160000, 0xc3160001, 0xc47a0000, 0xff800000):
        equal('SFU EXP output limits', LIB.gpu2_test_sfu(13, word), sfu.sfu('EXP2', word))


def main():
    BUILD.mkdir(parents=True, exist_ok=True)
    install_arithmetic()
    install_environment()
    install_perspective()
    install_gpu()
    # Existing command selftests keep their independent hand-calculated assertions.
    sg.main()
    install_geometry()
    sb.main()
    install_tile()
    st.main()
    sx.main()
    sfu_limits()
    sp.main()
    command_cases()
    directed_commands()
    expected_failures()
    pixel_commands()
    print('PASS C/Python v2', dict(COUNTS), flush=True)


if __name__ == '__main__':
    main()
