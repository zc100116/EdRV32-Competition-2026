"""Legal T-boundary packets and target-byte expectations from the read-only v2 model."""
import itertools
import random
import struct
import sys
from fractions import Fraction
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / 'tools/gpu/model'))
from v2 import env, pixel, tile
from v2.ddr import Ddr


def vectors(path):
    rng = random.Random(2026112904)
    ddr = Ddr()
    bases = (0xfc0, 0x100fc0, 0x200fc0)
    next_record = 0x400000
    frame_number = 0
    packets = 0
    states = 0
    clears = 0
    coverage = dict(rgb=set(), alpha=set(), source=set(), operand=set(), blend=set(), logic=set(),
                    compare=set(), stencil_path=set())
    srcs = (0, 1, 4, 5, 6, 7, 8, 9, 10)
    dsts = (0, 1, 2, 3, 6, 7, 8, 9)
    blends = tuple(itertools.product(srcs, dsts))
    with path.open('w') as f:
        def write_record(words, align):
            nonlocal next_record
            address = (next_record + align - 1) // align * align
            next_record = address + len(words) * 4
            data = struct.pack('<' + 'I' * len(words), *words)
            ddr.write(address, data)
            for off in range(0, len(data), 32):
                f.write(f'M {address+off:x} {int.from_bytes(data[off:off+32], "little"):064x}\n')
            return address

        def emit(kind, address=0, **kw):
            nonlocal packets
            values = [kind, kw.get('lanes', 0), kw.get('x', 0), kw.get('y', 0),
                      kw.get('depth', 0), kw.get('primary', address), kw.get('tex0', 0),
                      kw.get('tex1', 0), kw.get('fog', 0), kw.get('coverage', 0)]
            f.write('F ' + ' '.join(f'{v:x}' for v in values) + '\n')
            packets += 1

        def rgba_word(c):
            return sum(v << (8*k) for k, v in enumerate(c))

        def state_record(target, scenario, plain=False):
            nonlocal states
            src, dst = blends[scenario % 72]
            flags = (1 << 17 | 15 << 18 | 7 << 25)
            stencil = 7 | 0x71 << 3 | 255 << 11 | 255 << 19
            ops = 2 << 3 | src << 6 | dst << 10
            if not plain:
                flags |= 1 << 15 | 1 << 12 | 1 << 13
                if 72 <= scenario < 88:
                    flags |= 1 << 16 | (scenario - 72) << 28
                elif 88 <= scenario < 120:
                    flags |= (1 << 11 | 1 << 14 | ((scenario % 8) << 22))
                    flags = (flags & ~(7 << 25)) | ((scenario * 3 % 8) << 25)
                    stencil = ((scenario * 5 % 8) | (scenario % 256) << 3 |
                               (0x55 if scenario % 2 else 255) << 11 | 0xaa << 19 |
                               (scenario % 6) << 27)
                    ops = ((scenario+1) % 6 | ((scenario+2) % 6) << 3 | src << 6 | dst << 10)
                flags |= (scenario % 3 != 0) << 10
            words = [flags, 0, 0, 0, 0, 127 | 0x376fc3 << 8, stencil, ops]
            for unit in range(2):
                enable = not plain and bool((scenario % 4) & (1 << unit))
                base = (scenario + unit) % 5
                mode = (scenario // 4 % 6) if scenario >= 120 else 5
                if mode == 1 and base not in (3, 4):
                    base = 4
                control = (scenario//4+unit) % 8 | ((scenario//4+unit) % 6) << 3
                for arg in range(3):
                    control |= ((scenario//4+arg+unit) % 4) << (6+arg*2)
                    control |= ((scenario//4+arg*3) % 4) << (12+arg*2)
                    control |= ((scenario//4+arg) % 4) << (18+arg*2)
                    control |= ((scenario//4+arg) % 2) << (24+arg)
                control |= (scenario % 3) << 27 | ((scenario+unit) % 3) << 29
                texture = int(enable) | base << 4 | mode << 25 | 3 << 15
                words.extend((texture, 0x900000+unit*0x10000, rng.getrandbits(32), control))
            address = write_record(words + [0]*16, 128)
            states += 1
            emit(1, address)
            state = tile.read_state(ddr, address, target.color_format)
            for texture in state.textures:
                if texture.enabled and texture.mode == 'COMBINE':
                    coverage['rgb'].add(texture.combine.rgb_func)
                    coverage['alpha'].add(texture.combine.alpha_func)
                    coverage['source'].update(texture.combine.rgb_sources + texture.combine.alpha_sources)
                    coverage['operand'].update(texture.combine.rgb_operands)
            if state.flags & (1 << 15) and not state.pixel.logic_enabled:
                coverage['blend'].add((state.source_factor, state.destination_factor))
            if state.pixel.logic_enabled:
                coverage['logic'].add(state.pixel.logic_op)
            coverage['compare'].update((state.pixel.alpha_func, state.pixel.depth_func, state.pixel.stencil_func))
            return state, address

        def fragment(target, buffer, state, tx, ty, pair, number=0, lanes=3):
            x0, y = tx*64 + (pair % 32)*2, ty*64 + pair//32
            primary = [tuple(rng.randrange(256) for _ in range(4)) for _ in range(2)]
            if number % 11 == 0:
                primary[0] = (*primary[0][:3], 0)
            depth = [rng.randrange(1 << target.depth_bits) for _ in range(2)]
            fogs = [rng.choice((0, 4096, rng.randrange(4097))) for _ in range(2)]
            smooth = [rng.choice((1, 63, 127, 128, 255)) for _ in range(2)]
            samples = [[], []]
            for unit, texture in enumerate(state.textures):
                for lane in range(2):
                    r, g, b, a = (rng.randrange(256) for _ in range(4))
                    value = ((0, 0, 0, a), (r, r, r, 255), (r, r, r, a),
                             (r, g, b, 255), (r, g, b, a))[tile.BASE_FORMATS.index(texture.base_format)]
                    samples[unit].append(value if texture.enabled else (0, 0, 0, 0))
            valid = 0
            for lane in range(2):
                key = (x0+lane, y)
                if key not in buffer or not lanes & (1 << lane):
                    continue
                valid |= 1 << lane
                color = primary[lane]
                for unit, texture in enumerate(state.textures):
                    if texture.enabled:
                        color = env.apply(color, samples[unit][lane], texture.base_format,
                                          texture.mode, texture.constant, primary[lane], texture.combine)
                if state.flags & (1 << 10):
                    color = pixel.fog(color, Fraction(fogs[lane], 4096), state.fog_rgb)
                color = (*color[:3], pixel.coverage_alpha(color[3], Fraction(smooth[lane], 255)))
                source = pixel.output(color, target.color_format)
                old = buffer[key]
                blended = (pixel.blend(color, pixel.destination_rgba8(old.color, target.color_format),
                                       state.source_factor, state.destination_factor, target.color_format)
                           if state.flags & (1 << 15) and not state.pixel.logic_enabled else source)
                p = state.pixel
                if (not p.alpha_enabled or pixel.compare(p.alpha_func, color[3], p.alpha_ref)):
                    if p.stencil_enabled and not pixel.compare(p.stencil_func,
                            p.stencil_ref & p.stencil_read_mask, old.stencil & p.stencil_read_mask):
                        coverage['stencil_path'].add('sfail')
                    elif p.depth_enabled and not pixel.compare(p.depth_func, depth[lane], old.depth):
                        coverage['stencil_path'].add('zfail')
                    else:
                        coverage['stencil_path'].add('zpass')
                buffer[key] = pixel.fragment(old, p, color[3], depth[lane], source, blended)
            if valid:
                emit(0, lanes=valid, x=(x0 % 64) | ((x0 % 64 + 1) << 6),
                     y=(y % 64) | ((y % 64) << 6), depth=depth[0] | depth[1] << 24,
                     primary=rgba_word(primary[0]) | rgba_word(primary[1]) << 32,
                     tex0=rgba_word(samples[0][0]) | rgba_word(samples[0][1]) << 32,
                     tex1=rgba_word(samples[1][0]) | rgba_word(samples[1][1]) << 32,
                     fog=fogs[0] | fogs[1] << 13, coverage=smooth[0] | smooth[1] << 8)

        def clear_record(target, buffer, mask, load, tx, ty, variant=0):
            nonlocal clears
            cmask = mask & 15
            smask = (0, 255, 0x55, 0xaa)[(mask//4+variant) % 4]
            flags = (7 | cmask << 3 | (load % 2) << 7 | smask << 8 | 1 << 16 | 1 << 17)
            x = tx*64 + (mask % 4)
            y = ty*64 + load % 3
            width, height = (8 if tx == 0 else 1), 3
            words = [rng.getrandbits(32), rng.randrange(1 << target.depth_bits) | rng.randrange(256) << 24,
                     flags, x | y << 12, width | height << 12, 0, 0, 0]
            address = write_record(words, 32)
            emit(2, address)
            tile.clear(ddr, address, target, buffer)
            clears += 1

        def frame(rgba, packed, load, store, rich=False, mask=15, variant=0):
            nonlocal frame_number
            width, height = (67, 67) if rich else (17, 5)
            bpp = (4 if rgba else 2, 4 if packed else 2, 1)
            pitches = tuple((width*b+31)//32*32 for b in bpp)
            descriptor = 0x380000 + frame_number*32
            flags = width | height << 12 | rgba << 24 | packed << 25 | load << 26 | store << 29
            words = (*bases, pitches[0], pitches[1] | pitches[2] << 16, flags, 0x600000, 0x300000)
            data = struct.pack('<8I', *words)
            ddr.write(descriptor, data)
            f.write(f'M {descriptor:x} {int.from_bytes(data, "little"):064x}\n')
            target = tile.Target(ddr, descriptor)
            ranges = [(bases[0], pitches[0]*height), (bases[1], pitches[1]*height)]
            if not packed:
                ranges.append((bases[2], pitches[2]*height))
            # First segment initializes each surface; the following segment reloads the writes.
            if variant == 0:
                for base, size in ranges:
                    data = bytes(rng.randrange(256) for _ in range(size))
                    ddr.write(base, data)
                    for off in range(0, size, 32):
                        f.write(f'M {base+off:x} {int.from_bytes(data[off:off+32], "little"):064x}\n')
            end = 1 if rich else 0
            rectangle = end << 10 | end << 15
            f.write(f'W 0 {descriptor:x} {rectangle:x}\n')
            last_state = 0
            for ty in range(end+1):
                for tx in range(end+1):
                    f.write(f'J {tx:x} {ty:x}\n')
                    buffer = {(x, y): target.read(ddr, x, y)
                              for y in range(ty*64, min(ty*64+64, height))
                              for x in range(tx*64, min(tx*64+64, width))}
                    if rich and tx == 0 and ty == 0:
                        for scenario in range(144):
                            state, last_state = state_record(target, scenario)
                            for k in range(2):
                                fragment(target, buffer, state, tx, ty, (scenario % 16) + (scenario//16)*32,
                                         scenario+k, (1, 2, 3, 3)[(scenario+k) % 4])
                        state, last_state = state_record(target, 0, True)
                        f.write(f'P {last_state:x}\n')
                        for pair in range(512):
                            fragment(target, buffer, state, tx, ty, 1024+pair, pair)
                        f.write('R\n')
                    else:
                        state, last_state = state_record(target, mask + variant*16, True)
                        clear_record(target, buffer, (13 if rich else mask) if variant == 0 else mask ^ 15,
                                     load, tx, ty, variant)
                        fragment(target, buffer, state, tx, ty, 0, mask)
                        fragment(target, buffer, state, tx, ty, 0, mask+1)
                    emit(3)
                    for key, value in buffer.items():
                        target.write(ddr, *key, value)
            f.write('D\n')
            for base, size in ranges:
                for off in range(0, size, 32):
                    f.write(f'E {base+off:x} {int.from_bytes(ddr.read(base+off,32), "little"):064x}\n')
            frame_number += 1
            return descriptor, last_state

        for rgba, packed in itertools.product(range(2), repeat=2):
            descriptor, state_address = frame(rgba, packed, 7, 7, True)
            for mask in range(16):
                for load in range(8):
                    frame(rgba, packed, 7, 7, mask=mask)
                    descriptor, state_address = frame(rgba, packed, load, (mask+load) % 8,
                                                      mask=mask, variant=1)
            f.write('W 1 0 0\nJ 0 0\nV\nD\n')
        for mode in range(5):
            f.write(f'A {mode:x} {descriptor:x} {state_address:x}\n')
        f.write('Q\n')
    expected = dict(rgb=8, alpha=6, source=4, operand=4, blend=72, logic=16, compare=8, stencil_path=3)
    counts = {key: len(value) for key, value in coverage.items()}
    if counts != expected:
        raise AssertionError(f'coverage actual={counts} expected={expected}')
    print('Model coverage:', counts, flush=True)
    return frame_number, packets, states, clears
