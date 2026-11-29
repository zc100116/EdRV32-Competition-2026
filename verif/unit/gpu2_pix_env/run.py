"""Run a single gpu2_pix datapath unit using the immutable Python v2 oracle."""
import importlib.util
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / 'tools'))
from regress import expand_files


def main():
    name = sys.argv[1]
    unit = ROOT / 'verif/unit' / ('gpu2_pix_' + name)
    output = ROOT / 'build/grp' / name
    output.mkdir(parents=True, exist_ok=True)
    spec = importlib.util.spec_from_file_location('reference', unit / 'reference.py')
    reference = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(reference)
    reference.vectors(output / 'vectors.txt')
    subprocess.run(['verilator', '--binary', '--timing', '-j', '1', '--top-module', 'tb',
                    '--Mdir', str(output / 'obj'), '-o', 'sim', '+define+SIM_MODE',
                    *expand_files(unit / 'files.f')], cwd=ROOT, check=True)
    subprocess.run([str(output / 'obj/sim'), '+VECTORS=' + str(output / 'vectors.txt')],
                   cwd=ROOT, check=True)


if __name__ == '__main__':
    main()
