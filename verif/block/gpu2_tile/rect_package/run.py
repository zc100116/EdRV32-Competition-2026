"""run.py — gpu-v2 v0.44 §§2.11/7, RC06–RC08; host, no clock domain.
Generate DDR and expected fragments, then build and run one T-package bench.
"""
from pathlib import Path
import subprocess

from rect_vectors import generate

ROOT = Path(__file__).resolve().parents[4]
OUTPUT = ROOT / 'build/grt/rect_package'


def main():
    generate(OUTPUT)
    subprocess.run(['verilator', '--lint-only', '-Wall', '-DSIM_MODE', '--top-module',
                    'edrv32_gpu2_tile', '-F', 'rtl/filelists/gpu2_tile.f'], check=True, cwd=ROOT)
    subprocess.run(['verilator', '--binary', '--timing', '-j', '1', '-DSIM_MODE',
                    '--top-module', 'tb', '--Mdir', str(OUTPUT / 'obj'), '-o', 'sim',
                    '-F', 'rtl/filelists/gpu2_tile.f',
                    'verif/block/gpu2_tile/rect_package/tb.sv'], check=True, cwd=ROOT)
    subprocess.run([str(OUTPUT / 'obj/sim')], check=True, cwd=ROOT)


if __name__ == '__main__':
    main()
