#!/usr/bin/env python3
# File: run_cancel_id.py; Spec: R1 7.3; Clock: host.
"""Build and run IRQ-at-ID cancellation for cached store, device store and CSR."""
from pathlib import Path
import subprocess
import struct
import sys

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT/'build/cpu2-cancel-id'
ENV = ROOT/'verif/block/cpu2_core/env'


def main():
    for case in range(4):
        out = OUT/f'case{case}'
        out.mkdir(parents=True, exist_ok=True)
        elf = out/'program.elf'
        subprocess.run(['riscv-none-elf-gcc', '-march=rv32im_zicsr_zifencei_zba', '-mabi=ilp32',
            '-mcmodel=medany', '-nostdlib', '-nostartfiles', '-static', '-Wl,--no-relax',
            '-T'+str(ENV/'link.ld'), '-Wl,-e,_start', '-DTEST_ENTRY=_start', '-DCASE='+str(case),
            *([] if case == 3 else [str(ENV/'boot.S')]),
            str(ENV/('retire_boundary.S' if case == 3 else 'cancel_id.S')), '-o', str(elf)], check=True)
        subprocess.run([sys.executable, str(ROOT/'tools/elf2mem.py'), str(elf), str(out)],
                       check=True, stdout=subprocess.DEVNULL)
        image = []
        if case == 3:
            image = ['@00000000'] + [f'{byte:02x}' for byte in
                struct.pack('<II', 0x800002b7, 0x00028067)]
        for region, base in [('rom', 0), ('sram', 0x10000000), ('ddr', 0x80000000)]:
            for line in (out/(region+'.hex')).read_text().splitlines():
                image.append(f'@{int(line[1:],16)+base:08x}' if line.startswith('@') else line)
        (out/'mem.hex').write_text('\n'.join(image)+'\n')
    # Spike independently executes the same JAL/minstret retirement assertion.
    with (OUT/'case3/spike.stdout').open('w') as log:
        subprocess.run(['spike', '--isa=rv32im_zicsr_zifencei_zicntr_zba', '--priv=m',
            '--pmpregions=0', '-m0x10000000:0x10000,0x80000000:0x100000',
            '--pc=0x80000000', '--disable-dtb', '-l', '--log-commits',
            '--log='+str(OUT/'case3/spike.log'), str(OUT/'case3/program.elf')],
            stdout=log, stderr=subprocess.STDOUT, check=True)
    print('PASS Spike JAL/minstret retirement boundary', flush=True)
    for width in (1, 2):
        out = OUT/f'w{width}'
        out.mkdir(exist_ok=True)
        with (out/'compile.log').open('w') as log:
            subprocess.run(['verilator', '--binary', '--timing', '-Wall', '-DSIM_MODE', '-j', '1',
                '--top-module', 'tb', f'-GISSUE_WIDTH={width}', '-f', 'files.f', '--Mdir', str(out)],
                cwd=ENV.parent, stdout=log, stderr=subprocess.STDOUT, check=True)
        for case in range(4):
            program = OUT/f'case{case}'
            symbols = {parts[2]: parts[0] for line in subprocess.check_output(
                ['riscv-none-elf-nm', str(program/'program.elf')], text=True).splitlines()
                if len(parts := line.split()) == 3}
            with (out/f'case{case}.log').open('w') as log:
                command = [str(out/'Vtb'), '+MEM_HEX='+str(program/'mem.hex'),
                    '+TOHOST_ADDR='+symbols['tohost'], '+MAX_CYCLES=100000']
                if case < 3:
                    command.append('+CANCEL_ID_PC='+symbols['cancel_id_target'])
                subprocess.run(command, cwd=ROOT, stdout=log, stderr=subprocess.STDOUT, check=True)
            print(f'PASS cancellation width={width} case={case}', flush=True)


if __name__ == '__main__':
    main()
