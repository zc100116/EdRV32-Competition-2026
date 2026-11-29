"""Real 49x33 arithmetic, streamed exact offset packet and pipelined final depth."""
from pathlib import Path
import subprocess
from vectors import generate

ROOT=Path(__file__).resolve().parents[3]
output=ROOT/'build/grt/offset'
output.mkdir(parents=True,exist_ok=True)
generate(output)
source='rtl/gpu2/edrv32_gpu2_tile_offset.v'
subprocess.run(['verilator','--lint-only','-Wall','--top-module','edrv32_gpu2_tile_offset',
                source],check=True,cwd=ROOT)
subprocess.run(['verilator','--binary','--timing','-j','2','-DSIM_MODE','--top-module','tb',
                '--Mdir',str(output/'obj'),'-o','sim','-F','rtl/filelists/gpu2_tile.f',
                'verif/unit/gpu2_tile_offset/tb.sv'],check=True,cwd=ROOT)
subprocess.run([str(output/'obj/sim')],check=True,cwd=ROOT)
