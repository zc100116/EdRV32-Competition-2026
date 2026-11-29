#!/usr/bin/env python3
# File: audit_early_bank.py; Spec: cpu-v2-spec 3.7/5.3; Clock: host.
"""Compare a denied early read with the identical stream using another word bank.

Build the conformance cores first. This audit adds two CASE=38 images without
changing the 38 standard streams or any reference-model defaults.
"""
import json
from pathlib import Path
import re
import struct
import sys

ROOT = Path(__file__).resolve().parents[4]
sys.path.insert(0, str(ROOT/'tools/cpu'))
from run_model_conformance import check_trace, execute, model, reference, symbols

OUT = ROOT/'build/cpu2-early-bank'
PERF = ROOT/'verif/block/cpu2_core/perf'


def main():
    rows = []
    for different in (0, 1):
        directory = OUT/('different' if different else 'same')
        directory.mkdir(parents=True, exist_ok=True)
        elf = directory/'coremark.elf'
        execute(['riscv-none-elf-gcc', '-march=rv32im_zicsr_zifencei_zba', '-mabi=ilp32',
            '-mcmodel=medany', '-nostdlib', '-nostartfiles', '-static', '-Wl,--no-relax',
            '-T'+str(PERF.parent/'env/link.ld'), '-Wl,-e,_start', '-DCASE=38',
            '-DEARLY_BANK_DIFFERENT='+str(different), str(PERF/'kernels.S'), '-o', str(elf)])
        execute([sys.executable, str(ROOT/'tools/elf2mem.py'), str(elf), str(directory)],
                directory/'image.log')
        entry = symbols(elf)['_start']
        boot = struct.pack('<II', (((entry+0x800)>>12)<<12)|0x2b7,
                           ((entry&0xfff)<<20)|0x28067)
        image = ['@00000000']+[f'{byte:02x}' for byte in boot]
        for region, base in [('rom', 0), ('sram', 0x10000000), ('ddr', 0x80000000)]:
            for line in (directory/(region+'.hex')).read_text().splitlines():
                image.append(f'@{int(line[1:],16)+base:08x}' if line.startswith('@') else line)
        (directory/'mem.hex').write_text('\n'.join(image)+'\n')
        reference(directory)
        result = model(directory, 2, 0)
        (directory/'model.json').write_text(json.dumps(result, indent=2)+'\n')
        names = symbols(elf)
        execute([str(ROOT/'build/cpu2-conformance/w2/obj/sim'),
            '+MEM_HEX='+str(directory/'mem.hex'), '+TOHOST_ADDR='+f'{names["tohost"]:x}',
            '+PERF_BEGIN='+f'{names["start_time"]:x}', '+PERF_END='+f'{names["stop_time"]:x}',
            '+TRACE='+str(directory/'w2.trace'), '+PROBE='+str(directory/'w2.csv')],
            directory/'w2.log')
        check_trace(directory, 'w2')
        log = (directory/'w2.log').read_text()
        cycles = int(re.search(r'PERF width=2 cycles=(\d+)', log)[1])
        waits = re.search(r'OPERAND_WAIT ex=(\d+) mem=(\d+)', log)
        misses = re.search(r'MISS_CYCLES ic=(\d+) dc=(\d+)', log)
        row = dict(banks='different' if different else 'same', model=result['cycles'],
            rtl=cycles, delta=cycles-result['cycles'], ex_wait=int(waits[1]),
            mem_wait=int(waits[2]), ic_miss_cycles=int(misses[1]), dc_miss_cycles=int(misses[2]))
        rows.append(row)
        print(json.dumps(row), flush=True)
    (OUT/'results.json').write_text(json.dumps(rows, indent=2)+'\n')
    for row in rows:
        if row['ic_miss_cycles'] or row['dc_miss_cycles']:
            raise ValueError('bank audit is not warm: '+str(row))
        if row['rtl'] > row['model']+2:
            raise ValueError('bank audit exceeds model allowance: '+str(row))
    print('PASS warm bank reservations: both architectural traces and cycle budgets.')


if __name__ == '__main__':
    main()
