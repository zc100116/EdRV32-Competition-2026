"""Compare the complete sampler against the same immutable v2-model texture DDR."""
from pathlib import Path
import subprocess
from vectors import generate

ROOT=Path(__file__).resolve().parents[4]
output=ROOT/'build/grt/sampler'
output.mkdir(parents=True,exist_ok=True)
generate(output)
sources=[]
subprocess.run(['verilator','--lint-only','-Wall','-DSIM_MODE','--top-module',
                'edrv32_gpu2_tile_sampler','-F','rtl/filelists/gpu2_tile.f',*sources],check=True,cwd=ROOT)
subprocess.run(['verilator','--binary','--timing','-j','2','-DSIM_MODE','--top-module','tb',
                '--Mdir',str(output/'obj'),'-o','sim','-F','rtl/filelists/gpu2_tile.f',*sources,
                'verif/block/gpu2_tile/sampler/tb.sv'],check=True,cwd=ROOT)
subprocess.run([str(output/'obj/sim')],check=True,cwd=ROOT)
