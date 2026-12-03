"""Run RC09 on sim-vm."""
from pathlib import Path
import subprocess
from vectors import generate

ROOT = Path(__file__).resolve().parents[3]
output = ROOT / 'build/gpu2rw/rect_walk'
output.mkdir(parents=True, exist_ok=True)
print('vectors', generate(output / 'vectors.txt'), flush=True)
subprocess.run(['verilator', '--binary', '--timing', '-j', '1', '--top-module', 'tb',
                '--Mdir', str(output / 'obj'), '-o', 'sim', '-F',
                'verif/unit/gpu2_tile_rect_walk/files.f'], cwd=ROOT, check=True,
               stdout=subprocess.DEVNULL)
subprocess.run([str(output / 'obj/sim'), f'+DIR={output}'], cwd=ROOT, check=True)
