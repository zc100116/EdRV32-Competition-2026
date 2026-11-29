"""Fog Q12 endpoints, intermediate factors, disabled fog and coverage rounding."""
import random
import sys
from fractions import Fraction
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / 'tools'))
from gpu.model.v2 import pixel


def vectors(path):
    rng = random.Random(12001129)
    lines = []
    for enabled in range(2):
        for factor in (0, 1, 1024, 2047, 2048, 2049, 4095, 4096):
            for coverage in (1, 2, 63, 127, 128, 254, 255):
                for _ in range(32):
                    color = tuple(rng.randrange(256) for _ in range(4))
                    fog = tuple(rng.randrange(256) for _ in range(3))
                    result = (pixel.fog(color, Fraction(factor, 4096), fog)
                              if enabled else color)
                    result = (*result[:3], pixel.coverage_alpha(result[3],
                                                                Fraction(coverage, 255)))

                    def word(values):
                        return sum(v << (8 * k) for k, v in enumerate(values))

                    values = (word(color), enabled, factor, word(fog), coverage, word(result))
                    lines.append(' '.join(f'{v:x}' for v in values))
    path.write_text('\n'.join(lines) + '\n')
    return len(lines)
