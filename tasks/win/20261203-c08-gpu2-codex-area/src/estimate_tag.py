"""C08 paired parent-tex LUT6 proxy; only the tagram source differs."""
from pathlib import Path
import subprocess

root = Path(__file__).resolve().parents[4]
output = root / 'build/codex173/c08/tag'
baseline = output / 'baseline-tagram.v'
filelist = root / 'rtl/filelists/gpu2_tile.f'
sources = [(filelist.parent / name).resolve() for name in filelist.read_text().split()
           if name.startswith('../gpu2/') or name.startswith('../common/')]
blackbox = root / 'tasks/win/20261203-c04-gpu2-codex-structure/src/bb.v'
for variant in ('baseline', 'candidate'):
    inputs = [str(baseline) if variant == 'baseline' and
              path.name == 'edrv32_gpu2_tile_tex_tagram.v' else str(path)
              for path in sources]
    report = output / f'tex-{variant}.txt'
    script = f'read_verilog -Irtl/include {blackbox} ' + ' '.join(inputs)
    script += '; synth -top edrv32_gpu2_tile_tex -flatten -noabc; abc -lut 6; opt_clean;'
    script += f' tee -o {report} stat'
    (output / f'tex-{variant}.ys').write_text(script + '\n')
    with (output / f'tex-{variant}.log').open('w') as log:
        subprocess.run(['yosys', '-Q', '-q', '-p', script], cwd=root,
                       stdout=log, stderr=subprocess.STDOUT, check=True)
    print(variant, report.read_text(), flush=True)
