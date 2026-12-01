#!/usr/bin/env python3
# File: run.py; Spec: cpu-v2-testplan CV01/CV06/CV15; Clock: host.
"""Run the CPU core smoke or short CoreMark measurement in every configuration."""
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / 'tools/cpu'))
from run_cpu2_core import CONFIGS

mode = sys.argv[1]
subprocess.run([sys.executable, str(ROOT / 'tools/cpu/build_cpu2_tests.py'),
                '--suite', 'coremark' if mode == 'perf' else 'isa'], check=True)
for width, fmt in CONFIGS:
    command = [sys.executable, str(ROOT / 'tools/cpu/run_cpu2_core.py'), '--width', str(width),
               '--format', fmt]
    if mode == 'perf':
        command += ['--program', 'coremark']
    subprocess.run(command, check=True)
print('PASS CPU2 ' + mode)
