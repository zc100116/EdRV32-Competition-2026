#!/usr/bin/env python3
# File: run_cpu2_spike.py; Spec: cpu-v2-testplan CV01-CV10/CV14, section 4; Clock: host.
"""Compare every retirement of each CPU2 configuration with Spike, with and without bus
delays. FP writes come back out of order, so they are compared for each FP register.

Programs: the core suite, the riscv-arch-test I/M/Zba/Zifencei groups and random streams;
with F also the F group and random FP streams, and with FD the F and D groups and random
streams of both formats.
"""
from concurrent.futures import ThreadPoolExecutor
import json
from pathlib import Path
import re
import subprocess
import sys

from build_cpu2_tests import build, isa_name
from randgen import cpu2_fp_program, cpu2_program
from run_cpu2_core import CONFIGS, PARALLEL, build_sim

ROOT = Path(__file__).resolve().parents[2]
ARCH = ROOT / 'third_party/riscv-arch-test/riscv-test-suite/rv32i_m'
OUT = ROOT / 'build/cpu2_spike'
# maint_device, fetch_err, fd_device and fd_maint use testbench device windows; the others
# raise interrupts.
SKIP = ('maint_device', 'irq', 'wb_irq', 'fetch_err', 'fp_irq', 'fp_irq-fd', 'fd_device',
        'fd_irq', 'fd_maint')
COUNTERS = (0xb00, 0xb02, 0xb80, 0xb82, 0xc00, 0xc01, 0xc02, 0xc80, 0xc81, 0xc82)
COMMIT = re.compile(r'^core\s+0:\s+3\s+0x([\da-f]+)\s+\(0x([\da-f]+)\)(.*)$')
FREG = re.compile(r'\bf(\d+)\s+0x([\da-f]+)')
REG = re.compile(r'\bx(\d+)\s+0x([\da-f]+)')
MEM = re.compile(r'\bmem\s+0x([\da-f]+)(?:\s+0x([\da-f]+))?')


def record(pc, instr, rd, value, addr, data):
    """Counter reads depend on timing; store data is compared at the access size."""
    if instr & 0x7f == 0x73 and instr >> 20 in COUNTERS:
        value = 0
    if instr & 0x7b == 0x23:
        data &= (1 << (8 << (instr >> 12 & 3))) - 1
    else:
        data = 0
    return pc, instr, rd, value if rd else 0, addr, data


def reference(program, fmt):
    """Run Spike once; return its records from the entry to the tohost store, and the
    values written to each FP register."""
    out = OUT / program['name'] / fmt
    out.mkdir(parents=True, exist_ok=True)
    names = {}
    for line in subprocess.check_output(['riscv-none-elf-nm', str(ROOT / program['elf'])],
                                        text=True).splitlines():
        fields = line.split()
        if len(fields) == 3:
            names[fields[2]] = int(fields[0], 16)
    entry = names.get('rvtest_entry_point', names.get('_start'))
    # Spike's debug module covers address 0, so Spike runs a copy without the reset jump.
    elf = out / 'spike.elf'
    subprocess.run(['riscv-none-elf-objcopy', '-R', '.boot', str(ROOT / program['elf']),
                    str(elf)], check=True)
    records = []
    floats = [[] for _ in range(32)]
    # Programs without fromhost never stop Spike, so the log is read from a pipe and Spike
    # is stopped at the tohost store. Each trap uses up 5000 of the instruction limit.
    with (out / 'spike.out').open('w') as console, subprocess.Popen(
            ['spike', '--isa=' + isa_name(fmt).replace('_zifencei', '_zicntr_zifencei'),
             '--priv=m', '--pmpregions=0', '--triggers=0', '--disable-dtb',
             '-m0x10000000:0x100000,0x40007000:0x1000,0x80000000:0x10000000',
             f'--pc={entry:#x}', '--instructions=3000000', '-l', '--log-commits',
             '--log=/dev/stdout', str(elf)],
            stdout=subprocess.PIPE, stderr=console, text=True) as spike:
        for line in spike.stdout:
            match = COMMIT.match(line)
            if not match:
                continue
            pc, instr = int(match[1], 16), int(match[2], 16)
            if not records and pc != entry:
                continue
            freg = FREG.search(match[3])
            if freg:
                floats[int(freg[1])].append(int(freg[2], 16))
            reg = REG.search(match[3])
            mem = MEM.search(match[3])
            records.append(record(pc, instr, int(reg[1]) if reg else 0,
                                  int(reg[2], 16) if reg else 0, int(mem[1], 16) if mem else 0,
                                  int(mem[2], 16) if mem and mem[2] else 0))
            if mem and mem[2] and int(mem[1], 16) == names['tohost'] and int(mem[2], 16):
                spike.kill()
                return entry, records, floats
    raise RuntimeError(f'{program["name"]}: no Spike tohost store, see {out / "spike.out"}')


def compare(program, fmt, expected, width, sim, stall):
    entry, records, floats = expected
    name = f'{program["name"]} width={width} format={fmt} stall={stall}'
    trace = OUT / program['name'] / fmt / f'w{width}_{stall}.trace'
    command = [str(sim), '+MEM_HEX=' + str(ROOT / program['image']),
               '+TOHOST_ADDR=' + program['tohost'], '+MAX_CYCLES=20000000',
               '+TRACE=' + str(trace)]
    if stall:
        command.append(f'+STALL_MAX={stall}')
    result = subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    actual = []
    actual_floats = [[] for _ in range(32)]
    with trace.open() as lines:
        for line in lines:
            # {cycle, pc, instr, rd, value} and {address, data} for a load or store,
            # or {"F", rd, value} for an FP write.
            fields = line.split()
            if fields[0] == 'F':
                actual_floats[int(fields[1])].append(int(fields[2], 16))
                continue
            fields = fields[1:] + ['0', '0']
            pc, instr = int(fields[0], 16), int(fields[1], 16)
            if actual or pc == entry:
                actual.append(record(pc, instr, int(fields[2]), int(fields[3], 16),
                                     int(fields[4], 16), int(fields[5], 16)))
    trace.unlink()
    for index, (got, want) in enumerate(zip(actual, records)):
        if got != want:
            raise RuntimeError(f'{name}: record {index}\n'
                               f'  Spike {[hex(v) for v in want]}\n  RTL   {[hex(v) for v in got]}')
    for reg in range(32):
        for index, (got, want) in enumerate(zip(actual_floats[reg], floats[reg])):
            if got != want:
                raise RuntimeError(f'{name}: f{reg} write {index}\n'
                                   f'  Spike {want:08x}\n  RTL   {got:08x}')
        if len(actual_floats[reg]) != len(floats[reg]):
            raise RuntimeError(f'{name}: f{reg} RTL {len(actual_floats[reg])} writes, '
                               f'Spike {len(floats[reg])}')
    if result.returncode or len(actual) != len(records):
        raise RuntimeError(f'{name}: RTL {len(actual)} records, Spike {len(records)}\n'
                           + result.stdout[-400:])
    return len(actual)


def check(program, fmt, sims):
    """Compare one program on every width with this format; return {runs, records}."""
    expected = reference(program, fmt)
    # cpu-v2-testplan 6: streams of at least 10000 retirements for each configuration.
    if program['name'].startswith('random-') and len(expected[1]) < 10000:
        raise RuntimeError(f'{program["name"]}: only {len(expected[1])} retirements')
    runs = 0
    failures = 0
    total = 0
    for (width, sim_format), sim in sims.items():
        if sim_format != fmt:
            continue
        for stall in (0, 12):
            runs += 1
            try:
                total += compare(program, fmt, expected, width, sim, stall)
            except RuntimeError as error:
                failures += 1
                print('FAIL', error, flush=True)
    return runs, failures, total


def programs():
    subprocess.run([sys.executable, str(ROOT / 'tools/cpu/build_cpu2_tests.py')], check=True)
    core = json.loads((ROOT / 'build/cpu2_core/programs/programs.json').read_text())
    jobs = []
    for group, fmt in (('I', 'NONE'), ('M', 'NONE'), ('B', 'NONE'), ('Zifencei', 'NONE'),
                       ('F', 'F'), ('F', 'FD'), ('D', 'FD')):
        suffix = '-fd' if group == 'F' and fmt == 'FD' else ''
        for source in sorted((ARCH / group / 'src').rglob('*.S')):
            jobs.append((source, f'arch-{group}{suffix}-{source.stem}', True, fmt))
    OUT.mkdir(parents=True, exist_ok=True)
    for seed in range(10):
        source = OUT / f'random-{seed}.S'
        source.write_text(cpu2_program(seed, 1024))
        jobs.append((source, f'random-{seed}', False, 'NONE'))
        source = OUT / f'random-fp-{seed}.S'
        source.write_text(cpu2_fp_program(seed, 1024))
        jobs.append((source, f'random-fp-{seed}', False, 'F'))
        source = OUT / f'random-fd-{seed}.S'
        source.write_text(cpu2_fp_program(seed, 1024, double=True))
        jobs.append((source, f'random-fd-{seed}', False, 'FD'))
    with ThreadPoolExecutor(PARALLEL) as pool:
        built = pool.map(lambda job: build(job[0], job[1], arch=job[2], fmt=job[3],
                                           output=OUT / 'programs', program_only=True), jobs)
        return [p for p in core if p['name'] not in SKIP] + list(built)


def main():
    tests = programs()
    with ThreadPoolExecutor(PARALLEL) as pool:
        sims = dict(zip(CONFIGS, pool.map(lambda config: build_sim(*config), CONFIGS)))
        formats = sorted({fmt for _, fmt in CONFIGS})
        jobs = [pool.submit(check, test, fmt, sims) for fmt in formats for test in tests
                if test['format'] in ('NONE', fmt)]
        runs, failures, total = map(sum, zip(*(job.result() for job in jobs)))
    if failures:
        raise SystemExit(f'FAIL {failures} of {runs} runs')
    print(f'PASS {len(tests)} programs, {runs} runs, {total} retirements match Spike')


if __name__ == '__main__':
    main()
