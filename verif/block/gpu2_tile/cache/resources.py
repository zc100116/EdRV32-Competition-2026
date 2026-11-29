"""Reproduce generic LUT6/FF counts with native memory/APM cells left as black boxes."""
from pathlib import Path
import subprocess
ROOT = Path(__file__).resolve().parents[4]
output = ROOT/'build/grt/cache_resources'
output.mkdir(parents=True, exist_ok=True)
# Native IP ports match fpga/ip/ip_ram_gpu2_tile_* documentation; distributed
# wrappers remain visible so their external one-edge read registers are counted.
ip = '''
module ip_lutram_gpu2_tile_16x32 (
 input wr_clk,rd_clk,rst,wr_en, input [3:0] wr_addr, input [31:0] wr_data,
 input [3:0] rd_addr, output [31:0] rd_data); endmodule
module ip_lutram_gpu2_tile_256x20 (
 input wr_clk,rd_clk,rst,wr_en, input [7:0] wr_addr, input [19:0] wr_data,
 input [7:0] rd_addr, output [19:0] rd_data); endmodule
module ip_lutram_gpu2_tile_256x2 (
 input wr_clk,rd_clk,rst,wr_en, input [7:0] wr_addr, input [1:0] wr_data,
 input [7:0] rd_addr, output [1:0] rd_data); endmodule
module ip_ram_gpu2_tile_data (
 input a_clk,a_rst,a_clk_en,a_wr_en, input [9:0] a_addr, input [31:0] a_wr_data,
 output [31:0] a_rd_data,
 input b_clk,b_rst,b_clk_en,b_wr_en, input [9:0] b_addr, input [31:0] b_wr_data,
 output [31:0] b_rd_data); endmodule
'''
(output/'ip.v').write_text(ip)
wrappers = ['rtl/tech/edrv32_ram_gpu2_tile_16x32.v',
            'rtl/tech/edrv32_ram_gpu2_tile_256x20.v',
            'rtl/tech/edrv32_ram_gpu2_tile_256x2.v',
            'rtl/tech/edrv32_ram_gpu2_tile_data.v']
rtl = ['rtl/gpu2/edrv32_gpu2_tile_product18.v']
rtl += [str(p.relative_to(ROOT)) for p in sorted((ROOT/'rtl/gpu2').glob(
    'edrv32_gpu2_tile_cache*.v'))]
script = ('read_verilog -lib -DFPGA_MODE -Irtl/include '
          'rtl/tech/edrv32_apm_gpu2_head.v '+str(output/'ip.v')+'\n')
script += 'read_verilog -DFPGA_MODE -Irtl/include '+' '.join(wrappers)+'\n'
script += 'read_verilog '+' '.join(rtl)+'\n'
script += 'synth -top edrv32_gpu2_tile_cache -flatten -lut 6\nstat\nltp -noff\n'
(output/'cache.ys').write_text(script)
with (output/'yosys.log').open('w') as log:
    subprocess.run(['yosys','-s',str(output/'cache.ys')],check=True,cwd=ROOT,
                   stdout=log,stderr=subprocess.STDOUT)
print(output/'yosys.log')
