"""Run the triangle edge datapath test once through Verilator."""
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(Path(__file__).parent))
from vectors import generate

output = ROOT / 'build/grt/raster'
output.mkdir(parents=True, exist_ok=True)
generate(output / 'vectors.txt')
subprocess.run(['verilator', '--binary', '--timing', '-j', '1', '--top-module', 'tb',
                '--Mdir', str(output / 'obj'), '-o', 'sim',
                str(ROOT / 'rtl/gpu2/edrv32_gpu2_tile_raster.v'),
                str(Path(__file__).parent / 'tb.sv')], check=True, cwd=ROOT)
subprocess.run([str(output / 'obj/sim')], check=True, cwd=ROOT)
