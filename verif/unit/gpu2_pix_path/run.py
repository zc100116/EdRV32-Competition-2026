"""Four physical C/D layouts; serial model comparisons and measured paired throughput."""
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / 'tools'))
from regress import expand_files
from reference import vectors


def main():
    layouts = [(16, 16), (16, 24), (32, 16), (32, 24)]
    if len(sys.argv) == 3:
        layouts = [(int(sys.argv[1]), int(sys.argv[2]))]
    for color, depth in layouts:
        out = ROOT / f'build/grp/path_{color}_{depth}'
        out.mkdir(parents=True, exist_ok=True)
        vectors(out / 'vectors.txt', color, depth)
        subprocess.run(['verilator', '--binary', '--timing', '-j', '1', '--top-module', 'tb',
                        f'-GCOLOR_BITS={color}', f'-GDEPTH_BITS={depth}',
                        '--Mdir', str(out / 'obj'), '-o', 'sim', '+define+SIM_MODE',
                        *expand_files(ROOT / 'verif/unit/gpu2_pix_path/files.f')],
                       cwd=ROOT, check=True)
        subprocess.run([str(out / 'obj/sim'), '+VECTORS=' + str(out / 'vectors.txt')],
                       cwd=ROOT, check=True)


if __name__ == '__main__':
    main()
