"""Lint P and frozen top ports; check P SCCs including behavioral RAM/APM pipelines.
The port-only G/T declarations are used for lint, not functional simulation.
"""
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / 'tools'))
from regress import expand_files

files = expand_files(ROOT / 'rtl/filelists/gpu2_cmdpix.f')
for parameters in ([], ['-GCOLOR_BITS=32', '-GDEPTH_BITS=24']):
    subprocess.run(['verilator', '--lint-only', '-Wall', '+define+SIM_MODE',
                    '--top-module', 'edrv32_gpu2_cmdpix', *parameters, *files],
                   cwd=ROOT, check=True)
subprocess.run(['verilator', '--lint-only', '-Wall', '+define+SIM_MODE',
                '--top-module', 'edrv32_gpu2_top', *files, 'rtl/gpu2/edrv32_gpu2_top.v',
                'verif/block/gpu2_cmdpix/ports/edrv32_gpu2_geom.v',
                'verif/block/gpu2_cmdpix/ports/edrv32_gpu2_tile.v'], cwd=ROOT, check=True)
output = ROOT / 'build/grp/cmdpix_loops.log'
output.parent.mkdir(parents=True, exist_ok=True)
arguments = ['-I' + p[8:] if p.startswith('+incdir+') else p for p in files]
script = ('read_verilog -D SIM_MODE ' + ' '.join(arguments) +
          '; hierarchy -check -top edrv32_gpu2_cmdpix; proc; flatten; opt_clean; '
          'check -assert; scc -expect 0')
with output.open('w') as log:
    subprocess.run(['yosys', '-p', script], cwd=ROOT, stdout=log,
                   stderr=subprocess.STDOUT, check=True)
print('PASS P default/full-format lint, frozen top port lint, zero combinational SCCs')
