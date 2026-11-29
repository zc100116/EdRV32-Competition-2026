"""Read-only gpu-v2 env model adapter; enumerated functions, sources and operands."""
import random
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / 'tools'))
from gpu.model.v2 import env


def vectors(path):
    rng = random.Random(20261129)
    lines = []

    def case(enabled, base, mode, control):
        colors = [tuple(rng.choice((0, 1, 63, 127, 128, 254, 255, rng.randrange(256)))
                        for _ in range(4)) for _ in range(4)]
        previous, texture, primary, constant = colors
        combine = env.Combine(
            env.FUNCTIONS[control & 7], env.FUNCTIONS[control >> 3 & 7],
            tuple(env.SOURCES[control >> b & 3] for b in (6, 8, 10)),
            tuple(env.SOURCES[control >> b & 3] for b in (12, 14, 16)),
            tuple(env.OPERANDS[control >> b & 3] for b in (18, 20, 22)),
            tuple(env.OPERANDS[2 + (control >> b & 1)] for b in (24, 25, 26)),
            1 << (control >> 27 & 3), 1 << (control >> 29 & 3))
        result = (env.apply(previous, texture, ('A', 'L', 'LA', 'RGB', 'RGBA')[base],
                            ('MODULATE', 'DECAL', 'BLEND', 'REPLACE', 'ADD', 'COMBINE')[mode],
                            constant, primary, combine) if enabled else previous)

        def word(color):
            return sum(c << (8 * k) for k, c in enumerate(color))

        fields = [*(word(c) for c in colors), enabled, base, mode, control, word(result)]
        lines.append(' '.join(f'{value:x}' for value in fields))

    for enabled in range(2):
        for mode in range(5):
            for base in range(5):
                if mode == 1 and base not in (3, 4):
                    continue
                for _ in range(80):
                    case(enabled, base, mode, 0)
    for rgb in range(8):
        for alpha in range(6):
            for source in range(4):
                for operand in range(4):
                    for scale in range(3):
                        for argument in range(3):
                            control = rgb | alpha << 3 | scale << 27 | (2 - scale) << 29
                            for k in range(3):
                                sc = source if k == argument else rng.randrange(4)
                                op = operand if k == argument else rng.randrange(4)
                                control |= sc << (6 + 2 * k) | sc << (12 + 2 * k)
                                control |= op << (18 + 2 * k) | (op & 1) << (24 + k)
                            case(1, rng.randrange(5), 5, control)
    path.write_text('\n'.join(lines) + '\n')
    return len(lines)


if __name__ == '__main__':
    print(vectors(Path(sys.argv[1])))
