#!/usr/bin/env python3
"""GP-C3 register-boundary alignment equivalence for every shift and product bit."""
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from tools.regress import expand_files

out = ROOT / 'build/gpu2_fp32/align'
out.mkdir(parents=True, exist_ok=True)
files = [p for p in expand_files(ROOT / 'verif/unit/gpu2_fp32/files.f')
         if not p.endswith('/tb.sv')]
subprocess.run(['verilator', '--binary', '--timing', '--timescale', '1ns/1ps',
                '-j', '1', '--top-module', 'tb_align', '--Mdir', str(out), '-o', 'sim',
                *files, str(ROOT / 'verif/unit/gpu2_fp32/tb_align.sv')], cwd=ROOT, check=True)
subprocess.run([str(out / 'sim')], cwd=ROOT, check=True)
