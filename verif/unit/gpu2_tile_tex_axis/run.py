"""Texture axis unit test: model Q8 rounding, REPEAT/CLAMP and mirrored taps."""
from pathlib import Path
import subprocess
from vectors import generate

ROOT = Path(__file__).resolve().parents[3]
output = ROOT / 'build/gpu2rw/tex_axis'
output.mkdir(parents=True, exist_ok=True)
generate(output / 'vectors.txt')
sources = ['rtl/gpu2/edrv32_gpu2_tile_msb.v', 'rtl/gpu2/edrv32_gpu2_tile_tex_axis_mag.v',
           'rtl/gpu2/edrv32_gpu2_tile_tex_axis_shift.v', 'rtl/gpu2/edrv32_gpu2_tile_tex_axis_rect.v',
           'rtl/gpu2/edrv32_gpu2_tile_tex_axis_offset.v', 'rtl/gpu2/edrv32_gpu2_tile_tex_axis.v']
subprocess.run(['verilator', '--binary', '--timing', '-j', '1', '--top-module', 'tb',
                '--Mdir', str(output / 'obj'), '-o', 'sim', *sources,
                'verif/unit/gpu2_tile_tex_axis/tb.sv'], check=True, cwd=ROOT)
subprocess.run([str(output / 'obj/sim')], check=True, cwd=ROOT)
