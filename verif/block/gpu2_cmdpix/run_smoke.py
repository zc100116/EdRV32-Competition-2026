"""Full committed GPU smoke: one textured triangle, model target bytes/APB/IRQ."""
import subprocess
import sys
from pathlib import Path
from smoke_reference import vectors

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / 'tools'))
from regress import expand_files

OUT = ROOT / 'build/grp/gpu_smoke'
OUT.mkdir(parents=True, exist_ok=True)
subprocess.run([sys.executable, '-B', 'tools/gpu2/gen_sfu_rom.py'], cwd=ROOT, check=True)
print('Model smoke:', vectors(OUT / 'vectors.txt'), flush=True)
sources = expand_files(ROOT / 'rtl/filelists/gpu2.f')
subprocess.run(['verilator', '--lint-only', '-Wall', '+define+SIM_MODE',
                '--top-module', 'edrv32_gpu2_top', *sources], cwd=ROOT, check=True)
subprocess.run(['verilator', '--binary', '--timing', '--timescale', '1ns/1ps', '-j', '4',
                '--output-groups', '16',
                '--top-module', 'smoke_tb', '--Mdir', str(OUT / 'obj'), '-o', 'sim',
                '+define+SIM_MODE', *sources, 'verif/block/gpu2_cmdpix/smoke_tb.sv'],
               cwd=ROOT, check=True)
subprocess.run([str(OUT / 'obj/sim'), '+VECTORS=' + str(OUT / 'vectors.txt')],
               cwd=ROOT, check=True)
