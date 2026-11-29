"""Read FP32 rows from one immutable record image, including flat/back selection."""
from pathlib import Path
import random
import subprocess
import sys

ROOT=Path(__file__).resolve().parents[4]
sys.path.insert(0,str(ROOT))
from tools.gpu.model.v2 import tile

output=ROOT/'build/grt/vertex_rows'
output.mkdir(parents=True,exist_ok=True)
rng=random.Random(0x64f4)
image=bytearray(rng.getrandbits(8192*8).to_bytes(8192,'little'))


class DDR:
    def read(self,address,count):
        return image[address:address+count]


physical=[0]*2048
for handle in range(64):
    bank=(handle&1)^((handle>>2)&1)
    for word,value in enumerate(tile.words(DDR(),handle*128,32)):
        physical[bank*1024+(handle>>1)*32+word]=value
(output/'memory.hex').write_text(''.join(f'{v:08x}\n' for v in physical))
with (output/'vectors.txt').open('w') as f:
    f.write('8 160\n')
    for group in range(8):
        flat=bool(group&1)
        double=bool(group&2)
        back=bool(group&4)
        handles=[[rng.randrange(64) for _ in range(3)] for _ in range(10)]
        handles[0]=[0,2,8]  # Three distinct words in one bank.
        handles[1]=[0,0,0]  # Duplicate vertices coalesce to one read.
        handles[2]=[0,1,2]  # Two banks service all three words together.
        provoking=[rng.randrange(3) for _ in range(10)]
        packed_handles=[sum(row[v]<<(6*c) for c,row in enumerate(handles)) for v in range(3)]
        packed_provoking=sum(v<<(2*c) for c,v in enumerate(provoking))
        f.write(' '.join(f'{v:x}' for v in (*packed_handles,packed_provoking,
                                         1023 if back else 0,int(flat),int(double)))+'\n')
        for request in range(160):
            ctx=request%10
            attribute=(request//10)%16
            local_slot=(request//10)%4
            chosen=handles[ctx]
            if flat and 10<=attribute<=13:chosen=[chosen[provoking[ctx]]]*3
            word=attribute+6 if double and back and 10<=attribute<=13 else attribute
            expected=sum(tile.words(DDR(),h*128,24)[word]<<(32*v) for v,h in enumerate(chosen))
            f.write(f'{ctx*4+local_slot:x} {attribute:x} {int(attribute==15):x} {expected:024x}\n')
sources=['rtl/tech/edrv32_ram_gpu2_tile_16x32.v',
         'rtl/gpu2/edrv32_gpu2_tile_vertex_rows.v']
subprocess.run(['verilator','--lint-only','-Wall','-DSIM_MODE','-Irtl/include',
                '--top-module','edrv32_gpu2_tile_vertex_rows',*sources],check=True,cwd=ROOT)
subprocess.run(['verilator','--binary','--timing','-j','2','-DSIM_MODE','-Irtl/include',
                '--top-module','tb','--Mdir',str(output/'obj'),'-o','sim',*sources,
                'verif/block/gpu2_tile/vertex_rows/tb.sv'],check=True,cwd=ROOT)
subprocess.run([str(output/'obj/sim')],check=True,cwd=ROOT)
