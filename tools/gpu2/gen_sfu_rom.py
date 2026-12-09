#!/usr/bin/env python3
"""Generate the SFU ROM images of edrv32_gpu2_geom_sfu: seed.hex (128 x 32: RCP, RSQ) and
step.hex (256 x 32: LOG, INV, EXP, zero padded), one single-read-port ROM each."""
from pathlib import Path
import sys
ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.gpu2.sfu import RCP, RSQ, LOG, INV, EXP  # noqa: E402


def write(path, words, rows):
    path.write_text(''.join(f'{word:08x}\n' for word in words + [0] * (rows - len(words))))


out = ROOT / 'build/gpu2_sfu'
out.mkdir(parents=True, exist_ok=True)
seed = list(RCP + RSQ)
step = list(LOG + INV + EXP)
assert len(seed) == 128 and len(step) == 162
write(out / 'seed.hex', seed, 128)
write(out / 'step.hex', step, 256)
print('SFU ROM: seed 128 words, step 162 of 256 rows')
