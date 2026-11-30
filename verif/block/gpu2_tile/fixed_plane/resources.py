"""Native-macro LUT6 counts, mapped logic levels and fanout for one T module."""
from collections import Counter, defaultdict
from pathlib import Path
import argparse
import json
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[4]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('name',nargs='?',default='fixed_plane')
name = parser.parse_args().name
top = 'edrv32_gpu2_tile' if name == 'whole' else 'edrv32_gpu2_tile_'+name
output = ROOT/'build/grt'/f'{name}_resources'
output.mkdir(parents=True,exist_ok=True)
blocks = []
lr_sizes = {}
for depth,width in ((16,32),(32,32),(64,32),(256,20),(256,2)):
    bits = (depth-1).bit_length()
    macro = f'ip_lutram_gpu2_tile_{depth}x{width}'
    blocks.append(f'''module {macro} (
 input wr_clk,rd_clk,rst,wr_en,input [{bits-1}:0] wr_addr,input [{width-1}:0] wr_data,
 input [{bits-1}:0] rd_addr,output [{width-1}:0] rd_data); endmodule''')
    lr_sizes[macro] = max((width+1)//2,(depth*width+63)//64)
blocks.append('''module ip_ram_gpu2_sdp72 (
 input wr_clk,wr_rst,wr_en,input [8:0] wr_addr,input [71:0] wr_data,
 input rd_clk,rd_rst,rd_clk_en,input [8:0] rd_addr,output [71:0] rd_data); endmodule''')
for macro,width in (('ip_ram_gpu2_tile_data',32),('ip_rom_gpu2_tile_p18',18)):
    blocks.append(f'''module {macro} (
 input a_clk,a_rst,a_clk_en,a_wr_en,input [9:0] a_addr,input [{width-1}:0] a_wr_data,
 output [{width-1}:0] a_rd_data,
 input b_clk,b_rst,b_clk_en,b_wr_en,input [9:0] b_addr,input [{width-1}:0] b_wr_data,
 output [{width-1}:0] b_rd_data); endmodule''')
(output/'ip.v').write_text('\n'.join(blocks)+'\n')
apms = ['rtl/tech/edrv32_apm_gpu2_head.v','rtl/tech/edrv32_apm_gpu2_setup_head.v',
        'rtl/tech/edrv32_apm_gpu2_setup_shift16.v']
sources = []
filelist = ROOT/'rtl/filelists/gpu2_tile.f'
for line in filelist.read_text().splitlines():
    if line.startswith('../'):
        path = (filelist.parent/line).resolve().relative_to(ROOT)
        if str(path) not in apms:
            sources.append(str(path))
script = 'read_verilog -lib -DFPGA_MODE -Irtl/include '+' '.join(apms)+f' {output}/ip.v\n'
script += 'read_verilog -defer -DFPGA_MODE -Irtl/include '+' '.join(sources)+'\n'
script += f'synth -top {top} -flatten -noshare -noabc\n'
script += 'abc -lut 6 -script "+strash; if -K 6"\nopt_clean\nstat\n'
script += f'write_json {output}/mapped.json\n'
(output/'run.ys').write_text(script)
with (output/'yosys.log').open('w') as log:
    subprocess.run(['yosys','-Q','-T','-s',str(output/'run.ys')],check=True,cwd=ROOT,
                   stdout=log,stderr=subprocess.STDOUT)
module = json.loads((output/'mapped.json').read_text())['modules'][top]
counts = Counter(cell['type'] for cell in module['cells'].values())
fanout = Counter()
aliases = defaultdict(list)
for name,net in module['netnames'].items():
    if net.get('hide_name',0):
        continue
    for k,bit in enumerate(net['bits']):
        aliases[bit].append(f'{name}[{k}]')
for cell in module['cells'].values():
    for port,direction in cell['port_directions'].items():
        if direction == 'input' and port not in ('C','CLK','clk_i','wr_clk','rd_clk','a_clk','b_clk'):
            fanout.update(bit for bit in cell['connections'][port] if isinstance(bit,int))
drivers = {}
starts = {}
ends = []
for name,port in module['ports'].items():
    if port['direction'] == 'input':
        starts.update((bit,name) for bit in port['bits'])
for name,cell in module['cells'].items():
    kind = cell['type']
    pins = cell['connections']
    if kind == '$lut':
        drivers[pins['Y'][0]] = pins['A']
    elif 'DFF' in kind:
        for bit in pins['Q']:
            starts[bit] = name
        for port,direction in cell['port_directions'].items():
            if direction == 'input' and port != 'C':
                ends.extend((bit,name+'.'+port) for bit in pins[port])
    elif kind.startswith(('ip_','edrv32_apm_')):
        for port,direction in cell['port_directions'].items():
            if direction == 'output':
                starts.update((bit,name+'.'+port) for bit in pins[port])
            elif port not in ('clk_i','wr_clk','rd_clk','a_clk','b_clk'):
                ends.extend((bit,name+'.'+port) for bit in pins[port])
depths = {}
sys.setrecursionlimit(10000)
def depth(bit):
    if bit not in depths:
        if bit in drivers:
            previous = max((depth(b) for b in drivers[bit]),key=lambda row:row[0])
            depths[bit] = (previous[0]+1,previous[1])
        else:
            depths[bit] = (0,bit)
    return depths[bit]
paths = []
for bit,end in ends:
    levels,start = depth(bit)
    paths.append(dict(levels=levels,start=aliases[start] or [starts.get(start,str(start))],
                      end=aliases[bit] or [end]))
paths.sort(key=lambda row:-row['levels'])
report = dict(lut6=counts['$lut'],ff=sum(v for k,v in counts.items() if 'DFF' in k),
              apm=sum(v for k,v in counts.items() if k.startswith('edrv32_apm_')),
              drm=sum(counts[k] for k in ('ip_ram_gpu2_sdp72','ip_ram_gpu2_tile_data',
                                         'ip_rom_gpu2_tile_p18')),
              lr=sum(counts[k]*size for k,size in lr_sizes.items()),
              native=dict((k,v) for k,v in counts.items() if k.startswith(('ip_','edrv32_apm_'))),
              max_lut_levels=paths[0]['levels'],worst_paths=paths[:10],
              top_fanout=[dict(loads=n,names=aliases[b]) for b,n in fanout.most_common(30)])
(output/'counts.json').write_text(json.dumps(report,indent=2)+'\n')
print(json.dumps(report,indent=2))
