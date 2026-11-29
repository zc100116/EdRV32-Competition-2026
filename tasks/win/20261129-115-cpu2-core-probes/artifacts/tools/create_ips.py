from pathlib import Path
import xml.etree.ElementTree as E
base=Path('G:/Program/pango/PDS_2022.2-SP6.1/ip/module_ip')
models={'lut':base/'ipm_flex_distributed_ram/ipm_flex_distributed_ram_eval/ipm_distributed_sdpram','drm':base/'ipm2l_flex_ram/ipm2l_flex_ram_eval/ipm2l_sdpram'}
# Parse both complete example IDFs, including all section structures.
for p in Path('G:/Program/pango/PDS_2022.2-SP6.1/example').rglob('*.idf'):
 r=E.parse(p).getroot(); print(p,[(s.tag,len(s)) for s in r])
items=[('lut','rf',5,32,0,None),('lut','btb',6,59,0,None),('lut','fast',10,2,0,'1'),('drm','base',11,2,0,'1'),('drm','base_train',12,2,0,'1'),('drm','tage',8,16,0,'0000'),('drm','tage_train',9,16,0,'0000'),('drm','cache_tag',9,19,0,None),('drm','cache_dtag',9,20,0,None),('drm','cache_lru',9,1,0,None),('drm','cache_data64',11,64,8,None),('drm','cache_data',11,32,0,None),('drm','cache_word_bank',10,32,4,None)]
for kind,short,addr,width,be,init in items:
 model=models[kind]; ix=E.parse(model/'index.xml').getroot(); name=('ip_lutram_cpu2_' if kind=='lut' else 'ip_ram_cpu2_')+short
 out=Path('G:/orca/EdRV32-FPGA/cpu2_ips')/name; out.mkdir(parents=True,exist_ok=True)
 params={p.findtext('name'):p.findtext('default') for p in ix.find('param_list')}
 changes=({'ADDR_WIDTH':str(addr),'DATA_WIDTH':str(width),'OUT_REG':'false','RST_TYPE':'ASYNC','INIT_ENABLE':str(bool(init)).lower(),'INIT_FILE':name+'.dat' if init else 'NONE','FILE_FORMAT':'HEX'} if kind=='lut' else {'WR_ADDR_WIDTH':str(addr),'RD_ADDR_WIDTH':str(addr),'WR_DATA_WIDTH':str(width),'RD_DATA_WIDTH':str(width),'WR_BYTE_EN':str(bool(be)).lower(),'BE_WIDTH':str(be or 1),'RD_BE_WIDTH':str(be or 1),'BYTE_SIZE':'8','RD_CLK_EN':'true','WR_CLK_EN':'false','OUTPUT_REG':'false','INIT_EN':str(bool(init)).lower(),'INIT_FILE':name+'.dat' if init else 'NONE','INIT_FORMAT':'HEX','RESET_TYPE':'ASYNC'})
 for k,v in changes.items():
  assert k in params,k
  params[k]=v
 root=E.Element('ip_inst'); h=E.SubElement(root,'header')
 for k,v in {'vendor':'Pango','name':ix.findtext('header/name'),'version':ix.findtext('header/version'),'instance':name,'family':'Logos2','device':'PG2L200H','package':'FBB676','speedgrade':'-6'}.items(): E.SubElement(h,k).text=v
 E.SubElement(h,'generator',version='2022.2-SP6.1',build='138931').text='IP Compiler'
 pl=E.SubElement(root,'param_list')
 for k,v in params.items():
  p=E.SubElement(pl,'param'); E.SubElement(p,'name').text=k; E.SubElement(p,'value').text=v
 E.SubElement(root,'pin_list'); syn=E.SubElement(root,'synthesis')
 for s in ['set_option -vlog_std v2001','set_option -disable_io_insertion 1']: E.SubElement(syn,'script').text=s
 E.SubElement(root,'file_list'); E.indent(root); E.ElementTree(root).write(out/(name+'.idf'),encoding='utf-8',xml_declaration=True)
 if init: (out/(name+'.dat')).write_text((init+'\n')*(2**addr),encoding='ascii')
 print(name,model)
