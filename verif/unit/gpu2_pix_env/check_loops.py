"""Check the complete pixel probe, including actual behavioral APM register cuts."""
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / 'tools'))
from regress import expand_files


def main():
    output = ROOT / 'build/grp/pixel_loops.log'
    output.parent.mkdir(parents=True, exist_ok=True)
    files = expand_files(ROOT / 'rtl/filelists/gpu2_probe_pixel.f')
    arguments = ['-I' + p[8:] if p.startswith('+incdir+') else p for p in files]
    script = ('read_verilog -D SIM_MODE ' + ' '.join(arguments) +
              '; hierarchy -check -top edrv32_fpga_probe_gpu2_pixel_top; proc; flatten; '
              'opt_clean; check -assert; scc -expect 0')
    with output.open('w') as log:
        subprocess.run(['yosys', '-p', script], cwd=ROOT, stdout=log,
                       stderr=subprocess.STDOUT, check=True)
    print('PASS pixel probe: zero combinational SCCs, including behavioral APM pipelines')
    print('Log:', output)


if __name__ == '__main__':
    main()
