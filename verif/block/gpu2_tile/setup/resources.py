"""Yosys reference counts for real setup control/arithmetic and pinned vertex storage."""
from pathlib import Path
import subprocess

ROOT=Path(__file__).resolve().parents[4]
output=ROOT/'build/grt/setup_resources'
output.mkdir(parents=True,exist_ok=True)
native='''
module ip_lutram_gpu2_setup92 (
 input wr_clk,rd_clk,rst,wr_en, input [3:0] wr_addr, input [91:0] wr_data,
 input [3:0] rd_addr, output [91:0] rd_data); endmodule
module ip_lutram_gpu2_tile_16x32 (
 input wr_clk,rd_clk,rst,wr_en, input [3:0] wr_addr, input [31:0] wr_data,
 input [3:0] rd_addr, output [31:0] rd_data); endmodule
module ip_lutram_gpu2_tile_256x20 (
 input wr_clk,rd_clk,rst,wr_en, input [7:0] wr_addr, input [19:0] wr_data,
 input [7:0] rd_addr, output [19:0] rd_data); endmodule
module ip_lutram_gpu2_tile_64x32 (
 input wr_clk,rd_clk,rst,wr_en, input [5:0] wr_addr, input [31:0] wr_data,
 input [5:0] rd_addr, output [31:0] rd_data); endmodule
module ip_ram_gpu2_tile_data (
 input a_clk,a_rst,a_clk_en,a_wr_en, input [9:0] a_addr, input [31:0] a_wr_data,
 output [31:0] a_rd_data,
 input b_clk,b_rst,b_clk_en,b_wr_en, input [9:0] b_addr, input [31:0] b_wr_data,
 output [31:0] b_rd_data); endmodule
'''
(output/'ip.v').write_text(native)
files=[]
for line in (ROOT/'rtl/filelists/gpu2_tile.f').read_text().splitlines():
    if line.startswith('../'):
        files.append(str((ROOT/'rtl/filelists'/line).resolve().relative_to(ROOT)))
apms=['rtl/tech/edrv32_apm_gpu2_head.v','rtl/tech/edrv32_apm_gpu2_setup_head.v',
      'rtl/tech/edrv32_apm_gpu2_setup_shift16.v']
script='read_verilog -lib -DFPGA_MODE -Irtl/include '+' '.join(apms)+f' {output}/ip.v\n'
script+='read_verilog -defer -DFPGA_MODE -Irtl/include '+' '.join(p for p in files if p not in apms)+'\n'
for name in ('vertices','setup'):
    # Keep the declared operators explicit and avoid SAT sharing of the control crossbar.
    selected=script+f'synth -top edrv32_gpu2_tile_{name} -flatten -noshare -lut 6\nstat\nltp -noff\n'
    (output/f'{name}.ys').write_text(selected)
    with (output/f'{name}.log').open('w') as log:
        subprocess.run(['yosys','-s',str(output/f'{name}.ys')],check=True,cwd=ROOT,
                       stdout=log,stderr=subprocess.STDOUT)
    print(output/f'{name}.log',flush=True)
