"""N48: all input lengths, half ties and carry renormalization, two-edge latency."""
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from tools.gpu.model.v2.setup import normal

output = ROOT / 'build/gpu2rw/norm48'
output.mkdir(parents=True, exist_ok=True)
mags = {0}
for length in range(1, 82):
    mags.update((1 << (length - 1), (1 << length) - 1))
    if length > 47:
        half = 1 << (length - 48)
        carry_tie = (1 << length) - half
        mags.update((carry_tie - 1, carry_tie, carry_tie + 1))
vectors = []
for index, magnitude in enumerate(sorted(mags)):
    for sign in (0, 1):
        exponent = (-196, -47, 0, 128)[index % 4]
        ref = normal(-magnitude if sign else magnitude, exponent)
        vectors.append(f'{sign:x} {magnitude:x} {exponent & 4095:x} '
                       f'{int(ref.m < 0):x} {abs(ref.m):x} {ref.e & 4095:x}')
(output / 'vectors.txt').write_text(str(len(vectors)) + '\n' + '\n'.join(vectors) + '\n')
subprocess.run(['verilator', '--binary', '--timing', '-j', '1', '--top-module', 'tb',
                '--Mdir', str(output / 'obj'), '-o', 'sim', '-F',
                'verif/unit/gpu2_tile_norm48/files.f'], cwd=ROOT, check=True,
               stdout=subprocess.DEVNULL)
subprocess.run([str(output / 'obj/sim'), f'+DIR={output}'], cwd=ROOT, check=True)
