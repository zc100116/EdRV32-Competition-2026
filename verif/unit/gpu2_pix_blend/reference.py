"""All 72 legal ES BlendFunc pairs, both target formats and direct quantization."""
import random
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / 'tools'))
from gpu.model.v2 import pixel


def vectors(path):
    rng = random.Random(72001129)
    lines = []

    def word(color, rgba):
        return (sum(v << (8 * k) for k, v in enumerate(color)) if rgba else
                color[0] << 11 | color[1] << 5 | color[2])

    for rgba in range(2):
        target = 'RGBA8' if rgba else 'RGB565'
        for sf in (0, 1, 4, 5, 6, 7, 8, 9, 10):
            for df in (0, 1, 2, 3, 6, 7, 8, 9):
                for k in range(64):
                    source = tuple(rng.choice((0, 1, 127, 128, 254, 255, rng.randrange(256)))
                                   for _ in range(4))
                    native = tuple(rng.randrange(1 << b) for b in
                                   ((8, 8, 8, 8) if rgba else (5, 6, 5)))
                    destination = pixel.destination_rgba8(native, target)
                    enabled = k % 9 != 0
                    result = (pixel.blend(source, destination, pixel.FACTORS[sf],
                                          pixel.FACTORS[df], target) if enabled else
                              pixel.output(source, target))
                    values = (word(source, True), word(native, rgba), rgba, enabled,
                              sf, df, word(result, rgba))
                    lines.append(' '.join(f'{v:x}' for v in values))
    # Every possible UNORM8 conversion code is exercised with blend disabled.
    for rgba in range(2):
        for c in range(256):
            color = (c, c, c, c)
            result = pixel.output(color, 'RGBA8' if rgba else 'RGB565')
            values = (word(color, True), 0, rgba, 0, 1, 0, word(result, rgba))
            lines.append(' '.join(f'{v:x}' for v in values))
    path.write_text('\n'.join(lines) + '\n')
    return len(lines)
