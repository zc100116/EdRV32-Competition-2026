from pathlib import Path
import subprocess
root=Path('G:/orca/EdRV32-FPGA/cpu2_ips')
for p in sorted(root.glob('*/*.idf')):
 if p.stem=='ip_lutram_cpu2_rf': continue
 kind='ipm_flex_distributed_ram/ipm_flex_distributed_ram_eval/ipm_distributed_sdpram' if 'lutram' in p.stem else 'ipm2l_flex_ram/ipm2l_flex_ram_eval/ipm2l_sdpram'
 model='G:/Program/pango/PDS_2022.2-SP6.1/ip/module_ip/'+kind
 r=subprocess.run(['G:/Program/pango/PDS_2022.2-SP6.1/bin/ip_generate.exe','-i',str(p),'-m',model],stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True)
 (p.parent/'cli_generate.log').write_text(r.stdout,encoding='utf-8')
 print(p.stem,r.returncode,r.stdout[-250:],flush=True)
 if r.returncode or '0 error(s)' not in r.stdout: raise SystemExit(1)
