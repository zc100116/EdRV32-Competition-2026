"""C08/C09 paired front and setup LUT6 proxy; run only on sim-vm."""
from pathlib import Path
import subprocess

root = Path.cwd()
output = root / 'build/codex173/c09/front'
baseline = output / 'baseline/rtl/gpu2'
changed = ('edrv32_gpu2_tile_front.v', 'edrv32_gpu2_tile_setup_attr.v',
           'edrv32_gpu2_tile.v')
filelist = root / 'rtl/filelists/gpu2_tile.f'
sources = [(filelist.parent / name).resolve() for name in filelist.read_text().split()
           if name.startswith('../gpu2/') or name.startswith('../common/')]
blackbox = root / 'tasks/win/20261203-c04-gpu2-codex-structure/src/bb.v'
for top in ('edrv32_gpu2_tile_front', 'edrv32_gpu2_tile_setup_attr'):
    for variant in ('baseline', 'candidate'):
        inputs = [str(baseline / path.name) if variant == 'baseline' and
                  path.name in changed else str(path) for path in sources]
        report = output / '{}-{}.txt'.format(top, variant)
        script = 'read_verilog -Irtl/include {} '.format(blackbox) + ' '.join(inputs)
        script += '; synth -top {} -flatten -noabc; abc -lut 6; opt_clean;'.format(top)
        script += ' tee -o {} stat'.format(report)
        (output / '{}-{}.ys'.format(top, variant)).write_text(script + '\n')
        with (output / '{}-{}.log'.format(top, variant)).open('w') as log:
            subprocess.run(['yosys', '-Q', '-p', script], cwd=root,
                           stdout=log, stderr=subprocess.STDOUT, check=True)
        print(top, variant, report.read_text(), flush=True)
