"""Full P package with G/T interface substitutes, model APB snapshots and target bytes."""
import subprocess
import sys
from pathlib import Path
from package_reference import vectors

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / 'tools'))
from regress import expand_files
OUT = ROOT / 'build/grp/package'
OUT.mkdir(parents=True, exist_ok=True)
print('Pixel model frames/packets/states/clears:', *vectors(OUT / 'vectors.txt'), flush=True)
subprocess.run(['verilator', '--binary', '--timing', '--timescale', '1ns/1ps', '-j', '1',
                '--top-module', 'package_tb', '--Mdir', str(OUT / 'obj'), '-o', 'sim',
                '+define+SIM_MODE', *expand_files(ROOT / 'rtl/filelists/gpu2_cmdpix.f'),
                'verif/block/gpu2_cmdpix/package_tb.sv'], cwd=ROOT, check=True)
subprocess.run([str(OUT / 'obj/sim'), '+VECTORS=' + str(OUT / 'vectors.txt')], cwd=ROOT, check=True)
