"""AXI package boundary checks with independently stalled read/write service models."""
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / 'build/grp/bus'
OUT.mkdir(parents=True, exist_ok=True)
subprocess.run(['verilator', '--binary', '--timing', '--timescale', '1ns/1ps', '-j', '1',
                '--top-module', 'bus_tb', '--Mdir', str(OUT / 'obj'), '-o', 'sim',
                'rtl/gpu2/edrv32_gpu2_bus_arb.v',
                'verif/block/gpu2_cmdpix/bus_tb.sv'], cwd=ROOT, check=True)
subprocess.run([str(OUT / 'obj/sim')], cwd=ROOT, check=True)
