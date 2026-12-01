#!/usr/bin/env python3
# File: run.py
# Spec: cpu-v3-testplan CW01.
# Description: Generates the reference table, then builds and runs the C expansion test.
# Clock domain: host tool.
"""Run the exhaustive RV32C expansion check."""
from pathlib import Path
import subprocess
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
OUT = ROOT / 'build' / 'cpu3_decode'

OUT.mkdir(parents=True, exist_ok=True)
subprocess.run([sys.executable, HERE / 'rvc_ref.py', OUT / 'rvc.txt'], check=True)
subprocess.run(['verilator', '--binary', '--timing', '-Wall', '-Wno-fatal', '-Wno-BLKSEQ',
                '-Wno-PINCONNECTEMPTY', '--top-module', 'tb', '-Mdir', OUT / 'obj', '-f', 'files.f'],
               cwd=HERE, check=True, stdout=subprocess.DEVNULL)
subprocess.run([OUT / 'obj' / 'Vtb', f'+REF={OUT / "rvc.txt"}'], check=True)
