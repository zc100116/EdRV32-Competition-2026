"""C03-B/C05 paired LUT6 estimates on sim-vm; RAM/APM wrappers remain black boxes."""
from pathlib import Path
import subprocess
import sys

root = Path(__file__).resolve().parents[4]
output = root / 'build/codex/c05-estimate'
baseline_dir = root / 'build/codex/c05-baseline'
output.mkdir(parents=True, exist_ok=True)
baseline_dir.mkdir(parents=True, exist_ok=True)
changed = tuple(f'edrv32_gpu2_tile_{name}.v' for name in
                ('front', 'rect_walk', 'raster', 'tex_addr', 'tex_axis', 'norm48'))
for filename in changed:
    result = subprocess.run(['git', 'show', f'4faf85302:rtl/gpu2/{filename}'],
                            cwd=root, capture_output=True, check=True)
    (baseline_dir / filename).write_bytes(result.stdout)

filelist = root / 'rtl/filelists/gpu2_tile.f'
sources = [(filelist.parent / name).resolve() for name in filelist.read_text().split()
           if name.startswith('../gpu2/') or name.startswith('../common/')]
blackbox = root / 'tasks/win/20261203-c04-gpu2-codex-structure/src/bb.v'
tops = sys.argv[1:] or [f'edrv32_gpu2_tile_{name}' for name in
                        ('front', 'shade', 'tex', 'setup_attr', 'rect_walk', 'raster', 'tex_addr')]
for top in tops:
    for variant in ('baseline', 'candidate'):
        # Unchanged module sources are shared; only the six changed modules use C03 RTL.
        inputs = [str(baseline_dir / path.name) if variant == 'baseline' and
                  path.name in changed else str(path)
                  for path in sources]
        report = output / f'{top}-{variant}.txt'
        script = f'read_verilog -Irtl/include {blackbox} ' + ' '.join(inputs)
        script += f'; synth -top {top} -flatten -noabc; abc -lut 6; opt_clean;'
        script += f' tee -o {report} stat'
        with (output / f'{top}-{variant}.log').open('w') as log:
            subprocess.run(['yosys', '-Q', '-q', '-p', script], cwd=root,
                           stdout=log, stderr=subprocess.STDOUT, check=True)
        print(top, variant, report.read_text(), flush=True)
