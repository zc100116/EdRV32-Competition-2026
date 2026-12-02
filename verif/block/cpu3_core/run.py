#!/usr/bin/env python3
# File: run.py; Spec: cpu-v3-testplan CW02, CW16; Clock: host.
"""Run the W3 core programs and the Spike comparison (smoke), or CoreMark (perf)."""
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[3]
mode = sys.argv[1]
suite = 'coremark' if mode == 'perf' else 'isa'
subprocess.run([sys.executable, str(ROOT / 'tools/cpu/build_cpu3_tests.py'), '--suite', suite],
               check=True)
command = [sys.executable, str(ROOT / 'tools/cpu/run_cpu3_core.py')]
if mode == 'perf':
    command += ['--program', 'coremark']
subprocess.run(command, check=True)
if mode != 'perf':
    subprocess.run([sys.executable, str(ROOT / 'tools/cpu/run_cpu3_spike.py')], check=True)
print('PASS CPU3 ' + mode)
