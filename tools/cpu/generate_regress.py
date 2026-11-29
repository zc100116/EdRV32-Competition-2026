#!/usr/bin/env python3
# File: generate_regress.py; Spec: cpu-testplan 2-6; Clock: host.
# Materialize test.yaml cases for the real-core B1 regression.
"""Generate B1 descriptors, or CPU2 six-configuration descriptors with --cpu2."""
import json
import os
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[2]
DEST = ROOT / 'verif/block/cpu'


def emit(directory, case, tier):
    out = DEST / directory
    out.mkdir(parents=True, exist_ok=True)
    (out / 'case.json').write_text(json.dumps(case, indent=2) + '\n')
    (out / 'files.f').write_text('-f ../b1/core.f\n')
    runner = f'python3 tools/cpu/run_b1.py {out.relative_to(ROOT)}/case.json'
    (out / 'test.yaml').write_text(
        'top: edrv32_cpu_b1_core_tb\nfiles: files.f\ndefines: SIM_MODE\n'
        'parameters:\nsoftware:\ntimeout: 240\n'
        f'pass: PASS\nsimulator: runner\ntier: {tier}\nrunner: {runner}\n')


def main():
    count = 0
    for group in ('rv32ui', 'rv32um', 'rv32mi'):
        sources = [p for p in sorted((ROOT / 'third_party/riscv-tests/isa' / group).glob('*.S'))
                   if (group, p.stem) not in (('rv32ui', 'ma_data'), ('rv32mi', 'pmpaddr'), ('rv32mi', 'breakpoint'))]
        for index, source in enumerate(sources):
            name = group + '-p-' + source.stem
            for compressed in (False,):
                variant = 'c' if compressed else 'no-c'
                emit(f'isa-{name}-{variant}', dict(suite='riscv-tests', name=name,
                     source=str(source.relative_to(ROOT)), rvc=compressed),
                     'smoke' if index < 3 else 'full')
                count += 1
    arch = ROOT / 'third_party/riscv-arch-test/riscv-test-suite/rv32i_m'
    for group in ('I', 'M', 'Zifencei', 'privilege'):
        for source in sorted((arch / group / 'src').glob('*.S')):
            required = re.search(r'RVTEST_ISA\("([^"]+)"\)', source.read_text())[1]
            if not re.fullmatch(r'RV32I[MC]*(_Zicsr|_Zifencei)*', required):
                continue
            name = group + '-' + source.stem
            for compressed in (False,):
                variant = 'c' if compressed else 'no-c'
                emit(f'arch-{name.lower()}-{variant}', dict(suite='arch-test', name=name,
                     source=str(source.relative_to(ROOT)), rvc=compressed), 'full')
                count += 1
    for path in sorted((ROOT / 'sw/tests/cpu').glob('*/b1.json')):
        config = json.loads(path.read_text())
        for compressed in (False,):
            name = path.parent.name
            variant = 'c' if compressed else 'no-c'
            emit(f'{name}-{variant}', dict(suite='directed', name=name, rvc=compressed),
                 config['tier'])
            count += 1
    for compressed in (False,):
        variant = 'c' if compressed else 'no-c'
        emit(f'm-04-{variant}-irq', dict(suite='directed', name='m-04',
             rvc=compressed, fence_irq=True), 'full')
        count += 1
    for name in ('high-dep', 'low-dep', 'memory', 'branch'):
        for compressed in (False,):
            for seed in range(50):
                variant = 'c' if compressed else 'no-c'
                emit(f'random-{name}-{variant}-{seed:02}', dict(suite='random', name=name,
                     seed=seed, rvc=compressed), 'smoke' if seed < 2 else 'full')
                count += 1
    print(f'Generated {count} CPU B1 regression cases')


def cpu2():
    """V02/V03 descriptors reuse the standard regression entry and shared builds."""
    dest = ROOT / 'verif/block/cpu2_matrix'
    arch = ROOT / 'third_party/riscv-arch-test/riscv-test-suite/rv32i_m'

    def emit(case, tier, coverage, pending=False):
        directory = dest / f'w{case["width"]}-{case["format"].lower()}' / case['name']
        directory.mkdir(parents=True, exist_ok=True)
        (directory / 'case.json').write_text(json.dumps(case, indent=2) + '\n')
        files = '-f ../../files.f\n'
        if case['kind'] == 'unit':
            source_test = ROOT / case['test']
            source_files = next(line.split(':', 1)[1].strip()
                                for line in source_test.read_text().splitlines()
                                if line.startswith('files:'))
            files = '-f ' + os.path.relpath(source_test.parent / source_files, directory) + '\n'
        (directory / 'files.f').write_text(files)
        runner = f'python3 tools/cpu/run_cpu2_matrix.py {directory.relative_to(ROOT)}/case.json'
        group = (f'cpu2-matrix-unit-{Path(case["test"]).parts[2]}' if case['kind'] == 'unit'
                 else f'cpu2-matrix-w{case["width"]}-{case["format"].lower()}')
        software = case.get('source', '' if case['kind'] == 'unit' else 'generated:' + case['kind'])
        source_line = f'source_test: {case["test"]}\n' if case['kind'] == 'unit' else ''
        (directory / 'test.yaml').write_text(
            'top: tb\nfiles: files.f\ndefines: SIM_MODE\n'
            f'parameters: ISSUE_WIDTH={case["width"]} FPU_FORMAT={case["format"]}\n'
            f'software: {software}\n{source_line}'
            f'timeout: {60 if tier == "smoke" else 600}\npass: PASS\nsimulator: runner\n'
            f'tier: {"pending-F07" if pending else tier}\nplanned_tier: {tier}\n'
            f'status: {"待 F07" if pending else "active"}\ncoverage: {coverage}\n'
            f'group: {group}\n'
            f'seed: {case.get("seed", "n/a")}\n'
            f'generator: blocks={case.get("blocks", 0)} delay={case.get("delay", 0)} '
            f'retire_budget={case.get("retire_budget", 0)}\nrunner: {runner}\n')

    for width in (1, 2):
        for fmt in ('NONE', 'F', 'FD'):
            base = dict(width=width, format=fmt)
            pending = fmt != 'NONE'
            for kind in ('build', 'lint'):
                emit(dict(base, kind=kind, name=kind), 'full', 'CV16 FV18', pending)
            groups = ['I', 'M', 'B', 'Zifencei']
            if fmt != 'NONE':
                groups += ['F']
            if fmt == 'FD':
                groups += ['D']
            for group in groups:
                for index, source in enumerate(sorted((arch / group / 'src').rglob('*.S'))):
                    name = group + '-' + str(source.relative_to(arch / group / 'src'))[:-2]
                    name = name.replace('/', '-')
                    case = dict(base, kind='arch', name='arch-' + name,
                                extension='Zba' if group == 'B' else group,
                                source=str(source.relative_to(ROOT)))
                    emit(case, 'smoke' if index == 0 else 'full', 'CV01 FV01', pending)
            for seed in range(10):
                # Full has >=10000 always-retired body instructions, even across traps.
                emit(dict(base, kind='random', name=f'random-full-{seed}', seed=seed,
                          blocks=1024, delay=7, retire_budget=10000), 'full',
                     'CV01 CV02 CV03 CV04 CV05 CV06 CV07 CV08 CV09 CV10 CV14', pending)
            emit(dict(base, kind='random', name='random-smoke', seed=0, blocks=160,
                      delay=3, retire_budget=0), 'smoke',
                 'CV01 CV02 CV03 CV04 CV05 CV06 CV07 CV08 CV09 CV14', pending)
            emit(dict(base, kind='csr', name='zicsr'), 'smoke', 'CV01 CV10', pending)
            if fmt == 'NONE':
                emit(dict(base, kind='illegal-fp', name='illegal-fp'), 'smoke',
                     'CV01 CV13 FV01 FV13')
            if fmt == 'F':
                emit(dict(base, kind='illegal-d', name='illegal-d'), 'smoke',
                     'CV01 CV13 FV01', True)
            for workload in ('coremark', 'vision', 'render'):
                begin, end = (('100049c0', '10004a4c') if workload == 'coremark' else
                              ('80000018', '8000001c'))
                emit(dict(base, kind='perf', name='perf-' + workload,
                          image=f'build/coord/r1-b-observe/{workload}/mem.hex',
                          begin=begin, end=end, input_commit='1a26a7924'),
                     'perf', 'CV15 CV16 FV17 FV18', pending)
            variant = f'w{width}_{fmt.lower()}'
            split = variant if width == 1 or fmt != 'NONE' else ''
            cache = variant if width == 1 else {'NONE': 'none', 'F': 'f', 'FD': 'fd'}[fmt]
            front = f'width{width}' if fmt == 'NONE' else variant
            tage = (variant if width == 1 else
                    {'NONE': '', 'F': 'format_f', 'FD': 'format_fd'}[fmt])
            unit_cases = {
                'decode': ({'NONE': '', 'F': 'f', 'FD': 'fd'}[fmt], 'CV01 FV01 FV03'),
                'issue': (split, 'CV02 CV05 FV10'),
                'rf': ('single' if width == 1 else '', 'CV03'),
                'id_agu': (split, 'CV04'),
                'alu': (split, 'CV05'),
                'branch': (split, 'CV07 CV14'),
                'mul': (variant, 'CV06'),
                'div': (variant, 'CV06'),
                'predictor': (front, 'CV07'),
                'tage': (tage, 'CV07'),
                'frontend': (front, 'CV08'),
                'ib': (f'width{width}', 'CV08'),
                'snapshot': (split, 'CV08'),
                'completion': ('', 'CV09 FV11 FV12'),
                'commit': ('', 'CV09 CV10 CV14 FV13 FV15'),
                'csr': ('', 'CV10 FV03 FV13'),
                'icache': (f'issue{width}', 'CV11'),
                'dcache': (cache, 'CV11 CV12'),
                'lsu': (cache, 'CV11 CV14 FV14'),
                'cache_ctrl': ('', 'CV12'),
                'trace_check': (f'i{width}_{fmt.lower()}', 'CV16 FV18'),
            }
            if fmt != 'NONE':
                for module in ('fma32', 'short', 'convert', 'divsqrt'):
                    unit_cases['fpu_' + module] = ('', 'FV02 FV04 FV05 FV06 FV07 FV08 FV09 FV16')
                if fmt == 'FD':
                    unit_cases['fpu_fma64'] = ('', 'FV06 FV07 FV09 FV16')
            for module, (suffix, coverage) in unit_cases.items():
                test = Path('verif/unit/cpu2_' + module) / suffix / 'test.yaml'
                emit(dict(base, kind='unit', name='unit-' + module, test=str(test)),
                     'smoke' if module in ('rf', 'commit', 'cache_ctrl') else 'full',
                     coverage, pending)
                if module.startswith('fpu_'):
                    emit(dict(base, kind='unit', name='unit-' + module + '-full',
                              test=str(test.parent / 'full/test.yaml')),
                         'full', coverage, pending)
    print('PASS generated CPU2 six-configuration descriptors')


if __name__ == '__main__':
    cpu2() if '--cpu2' in sys.argv else main()
