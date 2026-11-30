"""Compare the frozen T-package fragment port against same-DDR v2-model expectations."""
from pathlib import Path
import subprocess
from vectors import generate

ROOT=Path(__file__).resolve().parents[4]
output=ROOT/'build/grt/package'
output.mkdir(parents=True,exist_ok=True)
generate(output)
subprocess.run(['verilator','--lint-only','-Wall','-DSIM_MODE','--top-module','edrv32_gpu2_tile',
                '-F','rtl/filelists/gpu2_tile.f'],check=True,cwd=ROOT)
subprocess.run(['verilator','--binary','--timing','-j','1','-DSIM_MODE','--top-module','tb',
                '--Mdir',str(output/'obj'),'-o','sim','-F','rtl/filelists/gpu2_tile.f',
                'verif/block/gpu2_tile/package/tb.sv'],check=True,cwd=ROOT)
subprocess.run([str(output/'obj/sim')],check=True,cwd=ROOT)
generate(output,aligned=True)
subprocess.run([str(output/'obj/sim')],check=True,cwd=ROOT)
generate(output,aligned=True,native_layout=False)
subprocess.run([str(output/'obj/sim')],check=True,cwd=ROOT)
