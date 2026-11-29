"""Exact normal-depth and PolygonOffset packet quantization through the real RTL."""
from pathlib import Path
import subprocess
from vectors import generate

ROOT=Path(__file__).resolve().parents[3]
output=ROOT/'build/grt/depth'
output.mkdir(parents=True,exist_ok=True)
generate(output)
source='rtl/gpu2/edrv32_gpu2_tile_depth.v'
subprocess.run(['verilator','--lint-only','-Wall','--top-module','edrv32_gpu2_tile_depth',source],
               check=True,cwd=ROOT)
subprocess.run(['verilator','--binary','--timing','-j','2','--top-module','tb',
                '--Mdir',str(output/'obj'),'-o','sim',source,
                'verif/unit/gpu2_tile_depth/tb.sv'],check=True,cwd=ROOT)
subprocess.run([str(output/'obj/sim')],check=True,cwd=ROOT)
