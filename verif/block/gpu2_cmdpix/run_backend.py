"""T-boundary model packets, real target DMA/pixel path, and byte-exact frame comparison."""
import subprocess
import sys
from pathlib import Path
from backend_reference import vectors

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / 'tools'))
from regress import expand_files

OUT = ROOT / 'build/grp/backend'
OUT.mkdir(parents=True, exist_ok=True)
print('Model frames/packets/states/clears:', *vectors(OUT / 'vectors.txt'), flush=True)
files = [f for f in expand_files(ROOT / 'rtl/filelists/gpu2_probe_pixel.f') if 'fpga_probe' not in f]
files += ['rtl/gpu2/edrv32_gpu2_' + n + '.v' for n in
          ('pix_address', 'pix_row', 'pix_dma', 'pix_stream', 'pix_backend')]
files += ['verif/block/gpu2_cmdpix/backend_tb.sv']
subprocess.run(['verilator', '--binary', '--timing', '--timescale', '1ns/1ps', '-j', '1',
                '--top-module', 'backend_tb', '--Mdir', str(OUT / 'obj'), '-o', 'sim',
                '+define+SIM_MODE', *files], cwd=ROOT, check=True)
subprocess.run([str(OUT / 'obj/sim'), '+VECTORS=' + str(OUT / 'vectors.txt')],
               cwd=ROOT, check=True)
