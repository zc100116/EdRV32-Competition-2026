"""Run list-only package frontend checks, not the complete fragment package test."""
from pathlib import Path
import subprocess
from vectors import generate

ROOT = Path(__file__).resolve().parents[4]
output = ROOT / 'build/grt/list'
output.mkdir(parents=True, exist_ok=True)
generate(output)
subprocess.run(['verilator', '--lint-only', '-Wall', '--top-module',
                'edrv32_gpu2_tile_list', 'rtl/gpu2/edrv32_gpu2_tile_list.v'],
               check=True, cwd=ROOT)
subprocess.run(['verilator', '--binary', '--timing', '-j', '1',
                '--top-module', 'tb', '--Mdir', str(output / 'obj'), '-o', 'sim',
                'rtl/gpu2/edrv32_gpu2_tile_list.v',
                'verif/block/gpu2_tile/list/tb.sv'], check=True, cwd=ROOT)
subprocess.run([str(output / 'obj/sim')], check=True, cwd=ROOT)
