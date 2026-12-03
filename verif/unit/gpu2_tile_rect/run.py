"""RC01-RC05 rectangle front unit regression, run on sim-vm."""
from pathlib import Path
import subprocess
from vectors import generate

ROOT = Path(__file__).resolve().parents[3]
output = ROOT / 'build/gpu2rw/rect'
output.mkdir(parents=True, exist_ok=True)
print('vectors', generate(output), flush=True)
subprocess.run(['verilator', '--binary', '--timing', '-j', '1', '-Wno-fatal', '-Wno-lint',
                '-Wno-style', '--top-module', 'tb', '--Mdir', str(output / 'obj'), '-o', 'sim',
                '-F', 'verif/unit/gpu2_tile_rect/files.f'],
               cwd=ROOT, check=True, stdout=subprocess.DEVNULL)
subprocess.run([str(output / 'obj/sim'), f'+DIR={output}'], cwd=ROOT, check=True)
