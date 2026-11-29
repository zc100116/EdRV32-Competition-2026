"""Run command-side package boundary checks with behavioral service substitutes."""
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
for name in ('control', 'regs', 'bus', 'dma', 'backend', 'package'):
    subprocess.run([sys.executable, f'verif/block/gpu2_cmdpix/run_{name}.py'],
                   cwd=ROOT, check=True)
