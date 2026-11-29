"""Serial Python pixel oracle for tile RAM, paired RMW hazards and native formats."""
import random
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / 'tools'))
from gpu.model.v2 import pixel


def vectors(path, color_bits=16, depth_bits=16):
    rng = random.Random(20261129 + color_bits * 100 + depth_bits)
    lines = []

    def line(*fields):
        lines.append(' '.join(f'{value:x}' for value in fields))

    def color_word(color, rgba):
        return (sum(c << (8 * k) for k, c in enumerate(color)) if rgba else
                color[0] << 11 | color[1] << 5 | color[2])

    def run(rgba, depth24, scenario, count=96, performance=False):
        target = 'RGBA8' if rgba else 'RGB565'
        maximum_depth = (1 << (24 if depth24 else 16)) - 1
        size = 512 if performance else 64
        base = 0 if performance else ((scenario * 64) & 2047)
        pixels = {}
        for pair in range(size):
            values = []
            for lane in range(2):
                color = tuple(rng.randrange(1 << b) for b in
                              ((8, 8, 8, 8) if rgba else (5, 6, 5)))
                value = pixel.Pixel(color, rng.randrange(maximum_depth + 1), rng.randrange(256))
                pixels[pair, lane] = value
                values.append(value)
            a, b = values
            line(0, base + pair, color_word(a.color, rgba), color_word(b.color, rgba),
                 a.depth, b.depth, a.stencil, b.stencil)
        af, sf, df = scenario % 8, scenario * 5 % 8, scenario * 3 % 8
        ae, se, de = (scenario % 7 != 0, True, scenario % 5 != 0)
        ref, stencil_ref = rng.randrange(256), rng.randrange(256)
        read_mask = (0, 255, 0x55, 0xaa)[scenario % 4]
        write_mask = (255, 0, 0xaa, 0x55)[scenario % 4]
        ops = tuple((scenario + n) % 6 for n in range(3))
        src = (0, 1, 4, 5, 6, 7, 8, 9, 10)[scenario % 9]
        dst = (0, 1, 2, 3, 6, 7, 8, 9)[scenario % 8]
        logic = scenario % 3 == 0
        blend = scenario % 4 != 0
        mask = scenario % 16
        dm = scenario % 3 != 1
        if performance:
            ae, se, de, dm, blend, logic, mask, df = False, False, True, True, True, False, 15, 7
            src, dst = 6, 7
        flags = (ae << 11 | de << 12 | dm << 13 | se << 14 | blend << 15 | logic << 16 |
                 mask << 18 | af << 22 | df << 25 | (scenario % 16) << 28)
        stencil = sf | stencil_ref << 3 | read_mask << 11 | write_mask << 19 | ops[0] << 27
        operations = ops[1] | ops[2] << 3 | src << 6 | dst << 10
        state = pixel.State(target=target, alpha_enabled=ae, alpha_func=pixel.COMPARES[af],
            alpha_ref=ref, stencil_enabled=se, stencil_func=pixel.COMPARES[sf],
            stencil_ref=stencil_ref, stencil_read_mask=read_mask, stencil_write_mask=write_mask,
            sfail=pixel.STENCIL_OPS[ops[0]], zfail=pixel.STENCIL_OPS[ops[1]],
            zpass=pixel.STENCIL_OPS[ops[2]], depth_enabled=de, depth_func=pixel.COMPARES[df],
            depth_write=dm, logic_enabled=logic, logic_op=pixel.LOGIC_OPS[scenario % 16],
            color_mask=tuple(bool(mask & (1 << c)) for c in range(4)))
        line(1, flags, ref, stencil, operations, rgba, depth24)
        if performance:
            line(4)
        for fragment in range(count):
            pair = fragment if performance else (0 if fragment < 24 else rng.randrange(size))
            valid = 3 if performance else (1, 2, 3, 3)[fragment % 4]
            sources = [tuple(rng.randrange(256) for _ in range(4)) for _ in range(2)]
            depths = [rng.randrange(maximum_depth + 1) for _ in range(2)]
            line(2, base + pair, valid, color_word(sources[0], True) |
                 color_word(sources[1], True) << 32, depths[0] | depths[1] << 24)
            for lane in range(2):
                if not valid & (1 << lane):
                    continue
                old, color = pixels[pair, lane], sources[lane]
                source = pixel.output(color, target)
                blended = (pixel.blend(color, pixel.destination_rgba8(old.color, target),
                                      pixel.FACTORS[src], pixel.FACTORS[dst], target)
                           if blend and not logic else source)
                pixels[pair, lane] = pixel.fragment(old, state, color[3], depths[lane],
                                                    source, blended)
        if performance:
            line(5)
        for pair in range(size):
            a, b = pixels[pair, 0], pixels[pair, 1]
            line(3, base + pair, color_word(a.color, rgba), color_word(b.color, rgba),
                 a.depth, b.depth, a.stencil, b.stencil)

    for rgba in ((0, 1) if color_bits == 32 else (0,)):
        for depth24 in ((0, 1) if depth_bits == 24 else (0,)):
            for scenario in range(16):
                run(rgba, depth24, scenario)
            run(rgba, depth24, 7, 512, True)
    path.write_text('\n'.join(lines) + '\n')
    return len(lines)
