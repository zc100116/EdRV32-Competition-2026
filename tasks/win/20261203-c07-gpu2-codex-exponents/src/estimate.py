"""C05/C07 paired LUT6 estimates on sim-vm, using exported C05 baseline files."""
from pathlib import Path
import subprocess

root = Path(__file__).resolve().parents[4]
output = root / 'build/codex/c07-estimate'
baseline = root / 'build/codex/c07-baseline/rtl/gpu2'
output.mkdir(parents=True, exist_ok=True)
changed = tuple(f'edrv32_gpu2_tile_{name}.v' for name in ('shade', 'tex', 'setup_attr'))
filelist = root / 'rtl/filelists/gpu2_tile.f'
sources = [(filelist.parent / name).resolve() for name in filelist.read_text().split()
           if name.startswith('../gpu2/') or name.startswith('../common/')]
blackbox = root / 'tasks/win/20261203-c04-gpu2-codex-structure/src/bb.v'
for filename in changed:
    top = Path(filename).stem
    for variant in ('baseline', 'candidate'):
        inputs = [str(baseline / path.name) if variant == 'baseline' and
                  path.name in changed else str(path) for path in sources]
        report = output / f'{top}-{variant}.txt'
        script = f'read_verilog -Irtl/include {blackbox} ' + ' '.join(inputs)
        script += f'; synth -top {top} -flatten -noabc; abc -lut 6; opt_clean;'
        script += f' tee -o {report} stat'
        with (output / f'{top}-{variant}.log').open('w') as log:
            subprocess.run(['yosys', '-Q', '-q', '-p', script], cwd=root,
                           stdout=log, stderr=subprocess.STDOUT, check=True)
        print(top, variant, report.read_text(), flush=True)
