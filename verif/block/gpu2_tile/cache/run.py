"""Cache package comparison against the same immutable v2 model DDR image."""
from pathlib import Path
import subprocess
from vectors import generate
ROOT = Path(__file__).resolve().parents[4]
output = ROOT / 'build/grt/cache'
output.mkdir(parents=True, exist_ok=True)
sources = ['rtl/tech/edrv32_ram_gpu2_tile_16x32.v',
           'rtl/tech/edrv32_ram_gpu2_tile_256x20.v',
           'rtl/tech/edrv32_ram_gpu2_tile_256x2.v',
           'rtl/tech/edrv32_ram_gpu2_tile_data.v',
           'rtl/tech/edrv32_apm_gpu2_head.v',
           'rtl/gpu2/edrv32_gpu2_tile_product18.v']
sources += [str(p.relative_to(ROOT)) for p in sorted((ROOT/'rtl/gpu2').glob(
    'edrv32_gpu2_tile_cache*.v'))]
for kib in (64, 128, 192):
    generate(output, kib)
    subprocess.run(['verilator', '--lint-only', '-Wall', '-DSIM_MODE', '-Irtl/include',
                    '--top-module', 'edrv32_gpu2_tile_cache', f'-GCACHE_KIB={kib}',
                    *sources], check=True, cwd=ROOT)
    subprocess.run(['verilator', '--binary', '--timing', '-DSIM_MODE', '-Irtl/include',
                    '-j', '1', '--top-module', 'tb', f'-GCACHE_KIB={kib}',
                    '--Mdir', str(output / f'obj{kib}'), '-o', 'sim', *sources,
                    'verif/block/gpu2_tile/cache/tb.sv'], check=True, cwd=ROOT)
    subprocess.run([str(output / f'obj{kib}/sim')], check=True, cwd=ROOT)
