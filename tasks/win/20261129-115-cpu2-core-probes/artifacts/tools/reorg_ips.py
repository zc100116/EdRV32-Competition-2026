from pathlib import Path
import shutil, subprocess
shared=Path('G:/orca/EdRV32-FPGA/cpu2_ips')
for n in [1,2]:
 root=Path(f'G:/orca/EdRV32-FPGA/cpu2_core{n}/ipcore')
 for p in sorted(shared.glob('*/*.idf')):
  if n==1 and p.stem in ['ip_ram_cpu2_cache_data','ip_ram_cpu2_cache_word_bank']: continue
  if n==2 and p.stem=='ip_ram_cpu2_cache_data64': continue
  dest=root/p.stem; dest.mkdir(parents=True,exist_ok=True); shutil.copy2(p,dest/p.name)
  data=p.with_suffix('.dat')
  if data.exists(): shutil.copy2(data,dest/data.name)
  r=subprocess.run(['G:/Program/pango/PDS_2022.2-SP6.1/bin/ip_generate.exe','-i',str(dest/p.name)],cwd=dest,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True)
  (dest/'cli_generate.log').write_text(r.stdout,encoding='utf-8'); print(n,p.stem,r.returncode,r.stdout[-85:],flush=True)
  if r.returncode or '0 error(s)' not in r.stdout: raise SystemExit(1)
