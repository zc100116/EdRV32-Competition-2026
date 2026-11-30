"""Reuse the existing full-precision setup corpus without modifying either model."""
from pathlib import Path
import importlib.util

ROOT = Path(__file__).resolve().parents[4]
spec = importlib.util.spec_from_file_location(
    'setup_corpus', ROOT/'verif/block/gpu2_tile/setup_math/vectors.py')
corpus = importlib.util.module_from_spec(spec)
spec.loader.exec_module(corpus)


def generate(output):
    corpus.generate(output, count=512)
    lines = iter((output/'vectors.txt').read_text().splitlines())
    count = int(next(lines))
    rows = []
    for triangle in range(count):
        header = [int(word,16) for word in next(lines).split()]
        inverse, exponent, dx1, dy1, dx2, dy2, ox, oy, swapped = header
        geometry = dx1 | dy1<<18 | dx2<<36 | dy2<<54
        offset = ox | oy<<18
        for attr in range(16):
            raw, expected = (int(word,16) for word in next(lines).split())
            if swapped:
                words = [(raw>>(32*k)) & 0xffffffff for k in range(3)]
                raw = words[0] | words[2]<<32 | words[1]<<64
            tag = ((triangle%10)<<4)|attr
            rows.append(f'{tag:02x} {raw:024x} {geometry:018x} {offset:09x} '
                        f'{((exponent<<32)|inverse):011x} {expected:039x}')
    (output/'rows.txt').write_text(str(len(rows))+'\n'+'\n'.join(rows)+'\n')
