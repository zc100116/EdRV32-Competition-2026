"""Exact inverse and full-product datapath checks against immutable P18 arithmetic."""
from pathlib import Path
import subprocess
from vectors import generate

ROOT = Path(__file__).resolve().parents[3]
output = ROOT / 'build/grt/inverse18'
output.mkdir(parents=True, exist_ok=True)
generate(output / 'vectors.txt')
sources = ['rtl/tech/edrv32_apm_gpu2_head.v', 'rtl/tech/edrv32_rom_gpu2_tile_p18.v',
           'rtl/gpu/edrv32_gpu_perspective_normal.v',
           'rtl/gpu2/edrv32_gpu2_tile_inverse18_pair.v',
           'rtl/gpu2/edrv32_gpu2_tile_product18.v', 'rtl/gpu2/edrv32_gpu2_tile_inverse18.v']
subprocess.run(['verilator', '--lint-only', '-Wall', '-DSIM_MODE', '-Irtl/include',
                '--top-module', 'edrv32_gpu2_tile_inverse18_pair', *sources], check=True, cwd=ROOT)
subprocess.run(['verilator', '--binary', '--timing', '-DSIM_MODE', '-Irtl/include',
                '-j', '1', '--top-module', 'tb', '--Mdir', str(output / 'obj'), '-o', 'sim',
                *sources, 'verif/unit/gpu2_tile_inverse18/tb.sv'], check=True, cwd=ROOT)
subprocess.run([str(output / 'obj/sim')], check=True, cwd=ROOT)
