#!/usr/bin/env python3
# File: run_cpu2_matrix.py; cpu-v2-testplan CV01-CV16/T02; fpu-testplan FV01.
# Independent signature/Spike runner using the existing CPU2 build and V01 checker.
# Clock: host; DUT clk_sys. F/FD descriptors remain pending until F07.
"""Run one registered CPU2 matrix case, or explicitly build a configuration."""
import argparse
import json
from pathlib import Path
import random
import re
import shlex
import subprocess
import sys

from build_cpu2_tests import build
from cpu2_spike_trace import ISA, convert
from randgen import cpu2_program, cpu2_wrap
from run_spike import symbols

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'build/cpu2_matrix'
sys.path.insert(0, str(ROOT / 'tools'))
from regress import expand_files, read_test, run_test


def simulator(width, fmt, trace, lint=False):
    directory = OUT / f'w{width}-{fmt.lower()}' / ('trace' if trace else 'signature')
    directory.mkdir(parents=True, exist_ok=True)
    files = expand_files(ROOT / 'verif/block/cpu2_matrix/files.f')
    params = [f'-GISSUE_WIDTH={width}', f'-GFPU_FORMAT="{fmt}"',
              f'-GTRACE_COMPARE={int(trace)}']
    base = ['--timing', '-Wall', '-DSIM_MODE', '--top-module', 'tb', *params, *files]
    binary = directory / 'obj/sim'
    if lint:
        with (directory / 'lint.log').open('w') as log:
            subprocess.run(['verilator', '--lint-only', *base], stdout=log,
                           stderr=subprocess.STDOUT, check=True)
    else:
        sources = [Path(p) for p in files if not p.startswith('+')]
        if not binary.exists() or any(p.stat().st_mtime > binary.stat().st_mtime
                                      for p in sources):
            with (directory / 'compile.log').open('w') as log:
                subprocess.run(['verilator', '--binary', '-j', '4', '--Mdir',
                                str(directory / 'obj'), '-o', 'sim', *base], stdout=log,
                               stderr=subprocess.STDOUT, check=True)
    return binary


def reference(elf, out, fmt, signature):
    names = symbols(elf)
    entry = names['rvtest_entry_point' if signature else '_start']
    args = ['spike', '--isa=' + ISA[fmt], '--priv=m', '--pmpregions=0',
            '-m0x10000000:0x10000,0x80000000:0x40000000',
            f'--pc={entry:#x}', '--disable-dtb', '-l', '--log-commits',
            '--log=' + str(out / 'spike.log')]
    if signature:
        args += ['+signature=' + str(out / 'reference.signature'), '+signature-granularity=4']
    with (out / 'spike-console.log').open('w') as log:
        subprocess.run([*args, str(elf)], stdout=log, stderr=subprocess.STDOUT,
                       timeout=60, check=True)
    lines = []
    for line in (out / 'spike.log').read_text().splitlines(keepends=True):
        lines.append(line)
        match = re.search(r' mem 0x([0-9a-f]+) 0x([0-9a-f]+)', line)
        if match and int(match[1], 16) == names['tohost'] and int(match[2], 16):
            break
    else:
        raise RuntimeError(f'{elf}: no Spike tohost store')
    (out / 'spike.log').write_text(''.join(lines))
    if not signature:
        events = convert(''.join(lines).splitlines(), fmt)
        (out / 'expected.txt').write_text(events)
    return names


def run_program(program, width, fmt, signature=False, seed=0, delay=0, budget=0):
    elf = ROOT / program['elf']
    out = elf.parent
    names = reference(elf, out, fmt, signature)
    binary = simulator(width, fmt, not signature)
    args = [str(binary), '+MEM_HEX=' + str(ROOT / program['image']),
            f'+TOHOST_ADDR={names["tohost"]:x}', f'+SEED={seed}', f'+DELAY={delay}']
    if signature:
        args += [f'+SIGNATURE_BEGIN={names["begin_signature"]:x}',
                 f'+SIGNATURE_END={names["end_signature"]:x}',
                 '+SIGNATURE_FILE=' + str(out / f'w{width}.signature')]
    else:
        args += ['+TRACE_EXPECT=' + str(out / 'expected.txt'),
                 f'+TRACE_ENTRY={names["_start"]:x}']
    logpath = out / f'w{width}.log'
    with logpath.open('w') as log:
        result = subprocess.run(args, stdout=log, stderr=subprocess.STDOUT, timeout=60)
    if result.returncode:
        print(logpath.read_text(), end='')
        raise RuntimeError(f'{program["name"]} width={width} seed={seed}: {logpath}')
    if signature:
        subprocess.run([sys.executable, str(ROOT / 'tools/cpu/compare_signatures.py'),
                        str(out / f'w{width}.signature'), str(out / 'reference.signature')],
                       check=True)
    if budget:
        retired = int(re.search(r'retired=(\d+)', logpath.read_text())[1])
        if retired < budget:
            raise RuntimeError(f'seed={seed}: retired={retired}, required={budget}')
    print(f'PASS {program["name"]} width={width} format={fmt} seed={seed}', flush=True)


def illegal_fp(d_only=False):
    body = []
    for suffix in (('d',) if d_only else ('s', 'd')):
        body += [f'{op}.{suffix} f0, f1, f2' for op in
                 ('fadd', 'fsub', 'fmul', 'fdiv', 'fsgnj', 'fsgnjn', 'fsgnjx',
                  'fmin', 'fmax')]
        body += [f'{op}.{suffix} f0, f1, f2, f3' for op in
                 ('fmadd', 'fmsub', 'fnmadd', 'fnmsub')]
        body += [f'fsqrt.{suffix} f0, f1', f'fclass.{suffix} x3, f0']
        body += [f'{op}.{suffix} x3, f0, f1' for op in ('feq', 'flt', 'fle')]
        for integer in ('w', 'wu'):
            body += [f'fcvt.{integer}.{suffix} x3, f0',
                     f'fcvt.{suffix}.{integer} f0, x3']
    body += ['fld f0, 0(x8)', 'fsd f0, 0(x8)', 'fcvt.s.d f0, f1', 'fcvt.d.s f0, f1']
    if d_only:
        body = ['li x4, 0x6000', 'csrs mstatus, x4', *body]
    else:
        body += ['flw f0, 0(x8)', 'fsw f0, 0(x8)', 'fmv.x.w x3, f0', 'fmv.w.x f0, x3']
        for csr in ('fflags', 'frm', 'fcsr'):
            body += [f'csrrs x3, {csr}, x0', f'csrrw x0, {csr}, x0']
        body += ['.word 0x00000001', '.word 0x0800202f',
                 '.word 0x40007033', '.word 0x0000001b']
    return cpu2_wrap(body, random.Random(0))


def execute(case):
    width, fmt = case['width'], case['format']
    kind = case['kind']
    if kind == 'unit':
        path = ROOT / case['test']
        fields = read_test(path)
        for engine in shlex.split(fields['simulator']):
            if not run_test(path, fields, engine, 'full', jobs=1, builds={}):
                raise RuntimeError(f'{path}: {engine} failed')
        print('PASS unit ' + case['name'])
        return
    if kind in ('build', 'lint'):
        for trace in (False, True):
            simulator(width, fmt, trace, lint=kind == 'lint')
        print('PASS ' + kind)
        return
    if kind == 'perf':
        binary = simulator(width, fmt, False)
        directory = OUT / f'w{width}-{fmt.lower()}'
        args = [str(binary), '+MEM_HEX=' + str(ROOT / case['image']), '+PERF_ONLY',
                '+PERF_BEGIN=' + case['begin'], '+PERF_END=' + case['end'],
                '+MAX_CYCLES=20000000']
        with (directory / (case['name'] + '.log')).open('w') as log:
            subprocess.run(args, stdout=log, stderr=subprocess.STDOUT,
                           timeout=600, check=True)
        print('PASS ' + case['name'])
        return
    name = case['name']
    programs = OUT / 'programs' / f'w{width}-{fmt.lower()}'
    if kind == 'arch':
        program = build(ROOT / case['source'], name, arch=True, fmt=fmt,
                        output=programs, program_only=True)
        if case.get('build_only'):
            print('PASS build-only ' + name)
            return
        run_program(program, width, fmt, signature=True)
    elif kind in ('random', 'illegal-fp', 'illegal-d', 'csr'):
        directory = OUT / 'sources' / f'w{width}-{fmt.lower()}'
        directory.mkdir(parents=True, exist_ok=True)
        source = directory / (name + '.S')
        if kind == 'random':
            text = cpu2_program(case['seed'], case['blocks'])
        elif kind in ('illegal-fp', 'illegal-d'):
            text = illegal_fp(d_only=kind == 'illegal-d')
        else:
            body = []
            for op in ('csrrw', 'csrrs', 'csrrc', 'csrrwi', 'csrrsi', 'csrrci'):
                body += [f'{op} x3, mscratch, ' + ('7' if op.endswith('i') else 'x4')]
            text = cpu2_wrap(['li x4, 123', *body], random.Random(0))
        source.write_text(text)
        program = build(source, name, fmt='FD' if kind in ('illegal-fp', 'illegal-d') else fmt,
                        output=programs, program_only=True)
        run_program(program, width, fmt, seed=case.get('seed', 0),
                    delay=case.get('delay', 0), budget=case.get('retire_budget', 0))
    else:
        raise ValueError(kind)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('case', type=Path)
    parser.add_argument('--build-only', action='store_true', help='prepare an arch ELF; no run')
    args = parser.parse_args()
    case = json.loads(args.case.read_text())
    if args.build_only:
        if case['kind'] != 'arch':
            raise ValueError('--build-only requires an arch case')
        case['build_only'] = True
    execute(case)


if __name__ == '__main__':
    main()
