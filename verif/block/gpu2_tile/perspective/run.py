"""Full perspective sub-block; complete T-package DDR fragment test remains separate."""
from pathlib import Path
import subprocess
from vectors import generate

ROOT = Path(__file__).resolve().parents[4]
output = ROOT / 'build/grt/perspective'
output.mkdir(parents=True, exist_ok=True)
generate(output / 'vectors.txt')
common = ['-DSIM_MODE', '-F', 'rtl/filelists/gpu2_tile.f']
subprocess.run(['verilator', '--lint-only', '-Wall', '--top-module',
                'edrv32_gpu2_tile_perspective', *common], check=True, cwd=ROOT)
subprocess.run(['verilator', '--binary', '--timing', '-j', '1', '--top-module', 'tb',
                '--Mdir', str(output / 'obj'), '-o', 'sim', *common,
                'verif/block/gpu2_tile/perspective/tb.sv'], check=True, cwd=ROOT)
subprocess.run([str(output / 'obj/sim')], check=True, cwd=ROOT)
