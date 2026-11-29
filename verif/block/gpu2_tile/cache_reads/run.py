"""Check physical bank selection independently of cache replacement and DDR refill."""
from pathlib import Path
import subprocess
ROOT = Path(__file__).resolve().parents[4]
output = ROOT / 'build/grt/cache_reads'
output.mkdir(parents=True, exist_ok=True)
source = 'rtl/gpu2/edrv32_gpu2_tile_cache_reads.v'
subprocess.run(['verilator', '--lint-only', '-Wall', '--top-module',
                'edrv32_gpu2_tile_cache_reads', source], check=True, cwd=ROOT)
subprocess.run(['verilator', '--binary', '--timing', '-j', '1', '--top-module', 'tb',
                '--Mdir', str(output / 'obj'), '-o', 'sim', source,
                'verif/block/gpu2_tile/cache_reads/tb.sv'], check=True, cwd=ROOT)
subprocess.run([str(output / 'obj/sim')], check=True, cwd=ROOT)
