#!/usr/bin/env python3
# File: run.py
# Spec: min-soc-spec 1, 4, 5, 7.1; min-soc-testplan 2, MS01; task MS-V.
# Description: Run W2/FD smoke, or --w1-none / --w2-fd for complete programs.
# Clock domain: host.
from pathlib import Path
import subprocess
import sys
import time

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from tools.regress import expand_files
from verif.soc.soc_connect.run import command, pack_image

HERE = Path(__file__).resolve().parent
OUT = ROOT / 'build/min_soc'


def main():
    global OUT
    w1_none = '--w1-none' in sys.argv
    full = w1_none or '--w2-fd' in sys.argv
    config = 'w1_none' if w1_none else 'w2_fd'
    if full:
        OUT = OUT / config
    OUT.mkdir(parents=True, exist_ok=True)
    files = expand_files(HERE / 'files.f')
    common = ['--timing', '-Wall', '+define+SIM_MODE',
              '--top-module', 'edrv32_min_soc_tb']
    if full:
        common += ["-GFULL_PROGRAM=1'b1"]
    if w1_none:
        common += ["-GW1_NONE=1'b1"]
    if '--lint-only' in sys.argv:
        command(['verilator', '--lint-only', *common, *files], OUT / 'lint.log')
        print(f'PASS min_soc {config} lint (0 warnings)')
        return 0
    # build.py emits BIOS separately; the SRAM ELF has an empty ROM segment image.
    pack_image(ROOT / 'build/sw/min_soc_boot/rom.hex', OUT / 'rom.hex')
    pack_image(ROOT / f'build/sw/min_soc_board_sim/{config}/sram.hex', OUT / 'sram.hex')
    command(['verilator', '--binary', *common, '-j', '1',
             '--output-split', '10000', '--output-split-cfuncs', '100',
             '-CFLAGS', '-O2', '--Mdir', str(OUT / 'obj'), '-o', 'sim', *files],
            OUT / 'compile.log')
    started = time.monotonic()
    with (OUT / 'run.log').open('w') as output:
        result = subprocess.run([str(OUT / 'obj/sim'),
                                 '+ROM_HEX=' + str(OUT / 'rom.hex'),
                                 '+SRAM_HEX=' + str(OUT / 'sram.hex')],
                                cwd=ROOT, stdout=output, stderr=subprocess.STDOUT)
    elapsed = time.monotonic() - started
    print((OUT / 'run.log').read_text(), end='')
    summary = f'MS-V {config} simulation elapsed={elapsed:.3f}s exit={result.returncode}\n'
    (OUT / 'elapsed.log').write_text(summary)
    print(summary, end='')
    return result.returncode


if __name__ == '__main__':
    sys.exit(main())
