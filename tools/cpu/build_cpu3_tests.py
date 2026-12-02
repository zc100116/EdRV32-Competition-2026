#!/usr/bin/env python3
# File: build_cpu3_tests.py; Spec: cpu-v3-testplan CW02, CW16; Clock: host.
"""Build the W3 core programs with GCC 15.2: riscv-tests with C, the W2 core programs
without C (their trap handlers step over 4-byte instructions), and CoreMark."""
import argparse
import json
import re
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools/cpu'))
import build_cpu2_tests as w2  # noqa: E402

OUT = ROOT / 'build/cpu3_core/programs'
ISA_C = 'rv32imc_zicsr_zifencei_zba_zbb'
ISA_NO_C = 'rv32im_zicsr_zifencei_zba_zbb'
# W2 core programs that do not use FP or W2 internals. target_align is left out: with C,
# 2-byte targets are legal (cpu-v3-spec 5.6.2).
W2_PROGRAMS = ('smoke', 'trap', 'redirect', 'dispatch', 'load_stream', 'stall_load',
               'drain_load', 'fill_victim', 'evict', 'maint_device', 'csr_illegal', 'zbb',
               'irq', 'wb_irq', 'fetch_err', 'zba')


def build(source, name, isa, **kwargs):
    w2.ISA = isa
    return w2.build(source, name, output=OUT, **kwargs)


def build_arch(source, name):
    """riscv-arch-test program with C enabled (the W2 build removes RVC from the env)."""
    out = OUT / name
    out.mkdir(parents=True, exist_ok=True)
    elf = out / (name + '.elf')
    upstream = ROOT / 'third_party/riscv-arch-test/riscv-test-suite/env'
    text = source.read_text()
    flags = ['-DXLEN=32', '-DFLEN=32']
    flags += ['-D' + define + '=1' for define in sorted(set(
        re.findall(r'def (TEST_CASE_\d+)=True', text)))]
    if 'rvtest_mtrap_routine=True' in text:
        flags += ['-Drvtest_mtrap_routine=1']
    subprocess.run(['riscv-none-elf-gcc', '-march=' + ISA_C, '-mabi=ilp32', '-mcmodel=medany',
                    '-nostdlib', '-nostartfiles', '-static', '-Wl,--no-relax',
                    '-T' + str(ROOT / 'verif/block/cpu2_matrix/arch.ld'),
                    '-DTEST_ENTRY=rvtest_entry_point', '-I' + str(ROOT / 'verif/block/cpu/env'),
                    '-I' + str(upstream), *flags, '-Wl,-e,rvtest_entry_point', str(source),
                    '-o', str(elf)], check=True)
    tohost = w2.make_image(elf, out, 'rvtest_entry_point')
    return {'name': name, 'image': str(out.relative_to(ROOT) / 'mem.hex'),
            'elf': str(elf.relative_to(ROOT)), 'tohost': f'{tohost:08x}', 'format': 'NONE'}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--suite', choices=['short', 'isa', 'coremark'], default='isa')
    args = parser.parse_args()
    OUT.mkdir(parents=True, exist_ok=True)
    if args.suite == 'coremark':
        w2.ISA = ISA_C
        w2.OUT = OUT
        sys.argv = [sys.argv[0], '--suite', 'coremark']
        w2.main()
        return
    manifest = [build(w2.ENV / (name + '.S'), name, ISA_NO_C) for name in W2_PROGRAMS]
    if args.suite == 'isa':
        for group in ('rv32ui', 'rv32um', 'rv32uc', 'rv32uzba', 'rv32uzbb'):
            for source in sorted((ROOT / 'third_party/riscv-tests/isa' / group).glob('*.S')):
                # Natural alignment is required (spec 5.6.2); ma_data expects emulation.
                if source.stem != 'ma_data':
                    manifest.append(build(source, group + '-' + source.stem, ISA_C))
    (OUT / 'programs.json').write_text(json.dumps(manifest, indent=2) + '\n')
    version = subprocess.check_output(['riscv-none-elf-gcc', '-dumpfullversion'],
                                      text=True).strip()
    print(f'PASS built {len(manifest)} programs GCC={version}')


if __name__ == '__main__':
    main()
