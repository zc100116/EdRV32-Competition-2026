"""APB register boundary tests including setup capture and precise IRQ priority."""
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / 'build/grp/regs'
OUT.mkdir(parents=True, exist_ok=True)
subprocess.run(['verilator', '--binary', '--timing', '--timescale', '1ns/1ps', '-j', '1',
                '--top-module', 'regs_tb', '--Mdir', str(OUT / 'obj'), '-o', 'sim',
                'rtl/gpu2/edrv32_gpu2_cmd_regs.v',
                'verif/block/gpu2_cmdpix/regs_tb.sv'], cwd=ROOT, check=True)
subprocess.run([str(OUT / 'obj/sim')], cwd=ROOT, check=True)
