"""Command controller package boundary tests with geometry/pixel service substitutes."""
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / 'build/grp/control'
OUT.mkdir(parents=True, exist_ok=True)
subprocess.run(['verilator', '--binary', '--timing', '--timescale', '1ns/1ps', '-j', '1',
                '--top-module', 'control_tb', '--Mdir', str(OUT / 'obj'), '-o', 'sim',
                'rtl/gpu2/edrv32_gpu2_cmd_control.v',
                'verif/block/gpu2_cmdpix/control_tb.sv'], cwd=ROOT, check=True)
subprocess.run([str(OUT / 'obj/sim')], cwd=ROOT, check=True)
