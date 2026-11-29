"""Build four physical target layouts and compare all C/D/S masks with Target.read/write."""
import subprocess
import sys
from pathlib import Path
from dma_reference import vectors

ROOT = Path(__file__).resolve().parents[3]
FILES = ('rtl/tech/edrv32_ram_gpu2_pixel32.v', 'rtl/tech/edrv32_ram_gpu2_tile18.v',
         'rtl/gpu2/edrv32_gpu2_pix_buffer.v', 'rtl/gpu2/edrv32_gpu2_pix_address.v',
         'rtl/gpu2/edrv32_gpu2_pix_row.v', 'rtl/gpu2/edrv32_gpu2_pix_dma.v',
         'verif/block/gpu2_cmdpix/dma_tb.sv')
layouts = [(16, 16), (16, 24), (32, 16), (32, 24)]
if len(sys.argv) == 3:
    layouts = [(int(sys.argv[1]), int(sys.argv[2]))]
for color, depth in layouts:
    out = ROOT / f'build/grp/dma_{color}_{depth}'
    out.mkdir(parents=True, exist_ok=True)
    vectors(out / 'vectors.txt', color, depth)
    subprocess.run(['verilator', '--binary', '--timing', '--timescale', '1ns/1ps', '-j', '1',
                    '--top-module', 'dma_tb', f'-GCOLOR_BITS={color}', f'-GDEPTH_BITS={depth}',
                    '--Mdir', str(out / 'obj'), '-o', 'sim', '+define+SIM_MODE',
                    '+incdir+rtl/include', *FILES], cwd=ROOT, check=True)
    subprocess.run([str(out / 'obj/sim'), '+VECTORS=' + str(out / 'vectors.txt')],
                   cwd=ROOT, check=True)
