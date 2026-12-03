"""C10 paired complete setup proxy; execute only in the sim-vm snapshot."""
from pathlib import Path
import subprocess

root = Path.cwd()
output = root / 'build/codex173/c10/signed'
baseline = output / 'baseline/rtl/gpu2'
changed = ('edrv32_gpu2_tile_setup_attr.v', 'edrv32_gpu2_tile_plus48.v')
filelist = root / 'rtl/filelists/gpu2_tile.f'
sources = [(filelist.parent / name).resolve() for name in filelist.read_text().split()
           if name.startswith('../gpu2/') or name.startswith('../common/')]
blackbox = root / 'tasks/win/20261203-c04-gpu2-codex-structure/src/bb.v'
for variant in ('baseline', 'candidate'):
    inputs = [str(baseline / path.name) if variant == 'baseline' and
              path.name in changed else str(path) for path in sources]
    report = output / ('setup-' + variant + '.txt')
    script = 'read_verilog -Irtl/include {} '.format(blackbox) + ' '.join(inputs)
    script += '; synth -top edrv32_gpu2_tile_setup_attr -flatten -noabc'
    script += '; abc -lut 6; opt_clean; tee -o {} stat'.format(report)
    (output / ('setup-' + variant + '.ys')).write_text(script + '\n')
    with (output / ('setup-' + variant + '.log')).open('w') as log:
        subprocess.run(['yosys', '-Q', '-p', script], cwd=root,
                       stdout=log, stderr=subprocess.STDOUT, check=True)
    print(variant, report.read_text(), flush=True)
