#!/usr/bin/env python3
# File: build_cpu2_tests.py; Spec: cpu-v2-testplan CV01/CV06/CV15; Clock: host.
"""Build CPU2 software and adapted architectural tests with GCC 15.2 and fixed Zba and Zbb."""
import argparse
import json
from pathlib import Path
import re
import struct
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
ENV = ROOT / 'verif/block/cpu2_core/env'
OUT = ROOT / 'build/cpu2_core/programs'
ISA = 'rv32im_zicsr_zifencei_zba_zbb'


def isa_name(fmt):
    return ISA.replace('rv32im_', 'rv32im' + {'NONE': '', 'F': 'f', 'FD': 'fd'}[fmt] + '_')


def make_image(elf, out, entry):
    """Write mem.hex; with an entry symbol, add a reset jump to it. Return tohost."""
    subprocess.run([sys.executable, str(ROOT / 'tools/elf2mem.py'), str(elf), str(out)],
                   check=True, stdout=subprocess.DEVNULL)
    image = []
    for region, base in [('rom', 0), ('sram', 0x10000000), ('ddr', 0x80000000)]:
        for line in (out / (region + '.hex')).read_text().splitlines():
            image.append(f'@{int(line[1:], 16) + base:08x}' if line.startswith('@') else line)
    symbols = subprocess.check_output(['riscv-none-elf-nm', str(elf)], text=True)
    if entry:
        address = next(int(line.split()[0], 16) for line in symbols.splitlines()
                       if line.split()[-1] == entry)
        # The same program ELF goes to Spike and DUT. Only DUT executes reset ROM;
        # Spike's debug module reserves that address range (V02 approved window).
        boot = struct.pack('<III', (((address + 0x800) >> 12) << 12) | 0x297,
                           ((address & 0xfff) << 20) | 0x28293, 0x28067)
        image += ['@00000000', *[f'{byte:02x}' for byte in boot]]
    (out / 'mem.hex').write_text('\n'.join(image) + '\n')
    return next(int(line.split()[0], 16) for line in symbols.splitlines()
                if line.split()[-1] == 'tohost')


def build(source, name, *, arch=False, fmt='NONE', output=OUT, program_only=False):
    out = output / name
    out.mkdir(parents=True, exist_ok=True)
    elf = out / (name + '.elf')
    isa = isa_name(fmt)
    includes = [ENV, ROOT / 'third_party/riscv-tests/env',
                ROOT / 'third_party/riscv-tests/isa/macros/scalar']
    entry = '_start'
    flags = []
    if arch:
        entry = 'rvtest_entry_point'
        upstream = ROOT / 'third_party/riscv-arch-test/riscv-test-suite/env'
        adaptation = out / 'env-no-c'
        adaptation.mkdir(exist_ok=True)
        for header in ('arch_test.h', 'test_macros.h'):
            text = (upstream / header).read_text()
            text = text.replace('.option rvc', '.option norvc').replace('c.nop', 'nop')
            (adaptation / header).write_text(text)
        includes = [adaptation, ROOT / 'verif/block/cpu/env', upstream]
        flags = ['-DXLEN=32', '-DFLEN=' + ('64' if fmt == 'FD' else '32')]
        flags += ['-D' + define + '=1' for define in sorted(set(
            re.findall(r'def (TEST_CASE_\d+)=True', source.read_text())))]
        if 'rvtest_mtrap_routine=True' in source.read_text():
            flags += ['-Drvtest_mtrap_routine=1']
    cmd = ['riscv-none-elf-gcc', '-march=' + isa, '-mabi=ilp32', '-mcmodel=medany',
           '-nostdlib', '-nostartfiles', '-static', '-Wl,--no-relax',
           '-T' + str(ROOT / 'verif/block/cpu2_matrix/arch.ld'
                      if arch or program_only else ENV / 'link.ld'),
           '-DTEST_ENTRY=' + entry,
           *['-I' + str(path) for path in includes], *flags,
           *(['-Wl,-e,' + entry] if program_only else [str(ENV / 'boot.S')]),
           str(source), '-o', str(elf)]
    subprocess.run(cmd, check=True)
    tohost = make_image(elf, out, entry if program_only else None)
    return {'name': name, 'image': str(out.relative_to(ROOT) / 'mem.hex'),
            'elf': str(elf.relative_to(ROOT)), 'tohost': f'{tohost:08x}', 'format': fmt}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--suite', choices=['minimal', 'isa', 'coremark'], default='isa')
    args = parser.parse_args()
    version = subprocess.check_output(['riscv-none-elf-gcc', '-dumpfullversion'], text=True).strip()
    if args.suite == 'coremark':
        out = OUT / 'coremark'
        flags = (f'-march={ISA} -mabi=ilp32 -std=c11 -Wall -Wextra -Werror '
                 '-O3 -funroll-all-loops -finline-limit=600 -falign-functions=8 '
                 '-falign-jumps=8 -falign-loops=8 -mbranch-cost=1 '
                 '-ffreestanding -fno-builtin '
                 '-ffunction-sections -fdata-sections '
                 f'-I{ROOT}/sw/bsp/include -I{ROOT}/sw/apps/coremark '
                 f'-I{ROOT}/third_party/coremark -DITERATIONS=10')
        command = ['make', '-j', '1', '-C', str(ROOT / 'sw'), 'PROGRAM=coremark',
                   'MEMORY=sram', f'OUT={out}', f'ARCH={ISA}', 'CFLAGS=' + flags,
                   'BSP=sw/bsp/start.S verif/block/cpu2_core/env/coremark_host.c',
                   'LDFLAGS=-nostdlib -Wl,--gc-sections -Wl,-T,sw/bsp/ld/sram.ld '
                   '-Wl,--defsym,cpu2_console=0x40007000']
        subprocess.run(command, cwd=ROOT, check=True)
        elf = out / 'coremark.elf'
        entry = struct.unpack_from('<I', elf.read_bytes(), 24)[0]
        boot = struct.pack('<II', (((entry + 0x800) >> 12) << 12) | 0x2b7,
                           ((entry & 0xfff) << 20) | 0x28067)
        image = ['@00000000'] + [f'{byte:02x}' for byte in boot]
        for region, base in [('sram', 0x10000000), ('ddr', 0x80000000)]:
            for line in (out / (region + '.hex')).read_text().splitlines():
                image.append(f'@{int(line[1:], 16) + base:08x}' if line.startswith('@') else line)
        (out / 'mem.hex').write_text('\n'.join(image) + '\n')
        symbols = {}
        for line in subprocess.check_output(['riscv-none-elf-nm', str(elf)],
                                            text=True).splitlines():
            fields = line.split()
            if len(fields) == 3:
                symbols[fields[2]] = fields[0]
        manifest = [{'name': 'coremark', 'image': str(out.relative_to(ROOT) / 'mem.hex'),
                     'tohost': symbols['tohost'], 'format': 'NONE', 'begin': symbols['start_time'],
                     'end': symbols['stop_time'], 'iterations': 10}]
        (OUT / 'coremark.json').write_text(json.dumps(manifest, indent=2) + '\n')
        return
    sources = [(ENV / 'smoke.S', 'smoke'), (ENV / 'trap.S', 'trap'),
               (ENV / 'redirect.S', 'redirect'), (ENV / 'dispatch.S', 'dispatch'),
               (ENV / 'load_stream.S', 'load_stream'),
               (ENV / 'stall_load.S', 'stall_load'),
               (ENV / 'drain_load.S', 'drain_load'),
               (ENV / 'fill_victim.S', 'fill_victim'),
               (ENV / 'ram_collide.S', 'ram_collide'),
               (ENV / 'fetch_collide.S', 'fetch_collide'),
               (ENV / 'evict.S', 'evict'),
               (ENV / 'maint_device.S', 'maint_device'),
               (ENV / 'csr_illegal.S', 'csr_illegal'),
               (ENV / 'zbb.S', 'zbb'),
               (ENV / 'target_align.S', 'target_align'),
               (ENV / 'irq.S', 'irq'),
               (ENV / 'wb_irq.S', 'wb_irq'),
               (ENV / 'fetch_err.S', 'fetch_err')]
    if args.suite == 'isa':
        for group in ['rv32ui', 'rv32um', 'rv32uzbb']:
            for source in sorted((ROOT / 'third_party/riscv-tests/isa' / group).glob('*.S')):
                # Natural alignment is required by CPU2.1; ma_data expects emulation.
                if source.stem != 'ma_data':
                    sources.append((source, group + '-' + source.stem))
        sources.append((ROOT / 'verif/block/cpu2_core/env/zba.S', 'zba'))
    manifest = [build(source, name) for source, name in sources]
    if args.suite == 'isa':
        # FD runs its own builds of the F programs.
        riscv_tests = ROOT / 'third_party/riscv-tests/isa'
        for fmt, suffix in (('F', ''), ('FD', '-fd')):
            manifest.append(build(ENV / 'fp_irq.S', 'fp_irq' + suffix, fmt=fmt))
            for source in sorted((riscv_tests / 'rv32uf').glob('*.S')):
                manifest.append(build(source, 'rv32uf-' + source.stem + suffix, fmt=fmt))
        for name in ('fd_mem', 'fd_device', 'fd_irq', 'fd_maint'):
            manifest.append(build(ENV / (name + '.S'), name, fmt='FD'))
        for source in sorted((riscv_tests / 'rv32ud').glob('*.S')):
            # Not in the upstream rv32ud list: it uses FMV.X.D and FMV.D.X.
            if source.stem != 'move':
                manifest.append(build(source, 'rv32ud-' + source.stem, fmt='FD'))
    (OUT / 'programs.json').write_text(json.dumps(manifest, indent=2) + '\n')
    print(f'PASS built {len(manifest)} programs GCC={version} ISA={ISA}')


if __name__ == '__main__':
    main()
