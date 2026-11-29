"""Build and run exact guarded P18 subtraction."""
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(Path(__file__).parent))
from vectors import generate

output = ROOT / 'build/grt/subtract18'
output.mkdir(parents=True, exist_ok=True)
generate(output / 'vectors.txt')
sources = ['rtl/gpu/edrv32_gpu_perspective_normal.v',
           'rtl/gpu2/edrv32_gpu2_tile_subtract18.v']
subprocess.run(['verilator', '--lint-only', '-Wall', '--top-module',
                'edrv32_gpu2_tile_subtract18', *sources], check=True, cwd=ROOT)
sources.append('verif/unit/gpu2_tile_subtract18/tb.sv')
subprocess.run(['verilator', '--binary', '--timing', '-j', '1', '--top-module', 'tb',
                '--Mdir', str(output / 'obj'), '-o', 'sim', *sources], check=True, cwd=ROOT)
subprocess.run([str(output / 'obj/sim')], check=True, cwd=ROOT)
