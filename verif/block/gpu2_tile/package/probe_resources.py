"""Elaborate the default whole-T probe and count native RAM/ROM/APM instances."""
from pathlib import Path
import re
import subprocess

root=Path(__file__).resolve().parents[4]
output=root/'build/grt/tile_probe_counts'
output.mkdir(parents=True,exist_ok=True)
blocks=[]
for name,depth,width in [('ip_lutram_gpu2_setup92',16,92),
                         ('ip_lutram_gpu2_tile_16x32',16,32),
                         ('ip_lutram_gpu2_tile_32x32',32,32),
                         ('ip_lutram_gpu2_tile_64x32',64,32),
                         ('ip_lutram_gpu2_tile_256x20',256,20),
                         ('ip_lutram_gpu2_tile_256x2',256,2)]:
    bits=(depth-1).bit_length()
    blocks.append(f'''module {name} (
 input wr_clk,rd_clk,rst,wr_en, input [{bits-1}:0] wr_addr,
 input [{width-1}:0] wr_data, input [{bits-1}:0] rd_addr,
 output [{width-1}:0] rd_data); endmodule''')
blocks.append('''module ip_ram_gpu2_tile_data (
 input a_clk,a_rst,a_clk_en,a_wr_en, input [9:0] a_addr, input [31:0] a_wr_data,
 output [31:0] a_rd_data,
 input b_clk,b_rst,b_clk_en,b_wr_en, input [9:0] b_addr, input [31:0] b_wr_data,
 output [31:0] b_rd_data); endmodule''')
blocks.append('''module ip_rom_gpu2_tile_p18 (
 input a_clk,a_rst,a_clk_en,a_wr_en, input [9:0] a_addr, input [17:0] a_wr_data,
 output [17:0] a_rd_data,
 input b_clk,b_rst,b_clk_en,b_wr_en, input [9:0] b_addr, input [17:0] b_wr_data,
 output [17:0] b_rd_data); endmodule''')
blocks.append('''module ip_ram_gpu2_sdp72 (
 input wr_clk,wr_rst,wr_en,input [8:0] wr_addr,input [71:0] wr_data,
 input rd_clk,rd_rst,rd_clk_en,input [8:0] rd_addr,
 output [71:0] rd_data); endmodule''')
(output/'ip.v').write_text('\n'.join(blocks)+'\n')
apms=['rtl/tech/edrv32_apm_gpu2_head.v','rtl/tech/edrv32_apm_gpu2_setup_head.v',
      'rtl/tech/edrv32_apm_gpu2_setup_shift16.v']
sources=[]
for line in (root/'rtl/filelists/gpu2_tile.f').read_text().splitlines():
    if line.startswith('../'):
        sources.append(str((root/'rtl/filelists'/line).resolve().relative_to(root)))
sources.append('fpga/rtl/edrv32_fpga_probe_gpu2_tile_top.v')
script='read_verilog -lib -DFPGA_MODE -Irtl/include '+' '.join(apms)+f' {output}/ip.v\n'
script+='read_verilog -defer -DFPGA_MODE -Irtl/include '+' '.join(s for s in sources if s not in apms)+'\n'
script+='hierarchy -check -top edrv32_fpga_probe_gpu2_tile_top\nproc\nflatten\nopt_clean\nstat\n'
(output/'counts.ys').write_text(script)
with (output/'yosys.log').open('w') as log:
    subprocess.run(['yosys','-s',str(output/'counts.ys')],check=True,
                   cwd=root,stdout=log,stderr=subprocess.STDOUT)
text=(output/'yosys.log').read_text().rsplit('Printing statistics.',1)[1]
counts={name:int(count) for count,name in re.findall(r'^\s+(\d+)\s+((?:ip_|edrv32_apm_)\w+)\s*$',
                                                   text,re.M)}
report='\n'.join(f'{name} {count}' for name,count in sorted(counts.items()))+'\n'
report+=f'APM {sum(v for k,v in counts.items() if k.startswith("edrv32_apm_"))}\n'
drm=sum(counts.get(name,0) for name in
        ('ip_ram_gpu2_tile_data','ip_rom_gpu2_tile_p18','ip_ram_gpu2_sdp72'))
report+=f'DRM {drm}\n'
report+=f'LUTRAM_INSTANCES {sum(v for k,v in counts.items() if k.startswith("ip_lutram_"))}\n'
(output/'counts.txt').write_text(report)
print(report,end='')
