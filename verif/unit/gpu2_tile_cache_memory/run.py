"""Cache memory/layout datapaths for all specified capacities; no replacement-policy model."""
from pathlib import Path
import subprocess
from vectors import generate

ROOT = Path(__file__).resolve().parents[3]
output = ROOT / 'build/grt/cache_memory'
output.mkdir(parents=True, exist_ok=True)
sources = ['rtl/tech/edrv32_ram_gpu2_tile_data.v',
           'rtl/tech/edrv32_ram_gpu2_tile_256x20.v', 'rtl/tech/edrv32_ram_gpu2_tile_256x2.v',
           'rtl/gpu2/edrv32_gpu2_tile_cache_data.v', 'rtl/gpu2/edrv32_gpu2_tile_cache_tags.v']
for kib in (64, 128, 192):
    generate(output / f'vectors{kib}.txt', kib)
    for top in ('edrv32_gpu2_tile_cache_data', 'edrv32_gpu2_tile_cache_tags'):
        subprocess.run(['verilator', '--lint-only', '-Wall', '-DSIM_MODE', '-Irtl/include',
                        '--top-module', top, f'-GCACHE_KIB={kib}', *sources], check=True, cwd=ROOT)
    subprocess.run(['verilator', '--binary', '--timing', '-DSIM_MODE', '-Irtl/include', '-j', '1',
                    '--top-module', 'tb', f'-GCACHE_KIB={kib}', '--Mdir', str(output / f'obj{kib}'),
                    '-o', 'sim', *sources, 'verif/unit/gpu2_tile_cache_memory/tb.sv'],
                   check=True, cwd=ROOT)
    subprocess.run([str(output / f'obj{kib}/sim')], check=True, cwd=ROOT)
