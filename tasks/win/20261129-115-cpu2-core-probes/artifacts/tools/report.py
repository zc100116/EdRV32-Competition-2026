from pathlib import Path
import re
base=Path('tasks/win/20261129-115-cpu2-core-probes')
s=['# 卡 115 结果','- HEAD：`a6bc3800d`（完整提交见下）；初始任务卡 `57c1214e991b2f112c4376bb4c0b9cf529668bb7`。','- 工具：PDS 2022.2-SP6.1 build 138931；PG2L200H-6 FBB676；clk_i 6.061 ns；无位流、未上板。','- 复现：在各工程运行 `powershell -NoProfile -ExecutionPolicy Bypass -File run_coreN.ps1`；驱动调用 `pds_shell.exe -file run_coreN.tcl -work_dir G:/orca/EdRV32-FPGA/cpu2_coreN -project_name cpu2_coreN`。','- IP：根据安装库 index.xml/ui.tcl/Verilog模板参数与两份example PLL IDF结构无GUI创建，`ip_generate.exe -i`默认输出；W1 11种、W2 12种均生成成功，0错误0告警；逐个核对模块名/端口/位宽/深度、LUTRAM组合读0拍、DRM同步读1拍和rd_clk_en保持、byte enable通过。','- 实际IP目录：`G:/orca/EdRV32-FPGA/cpu2_core1/ipcore/<名称>/`与`G:/orca/EdRV32-FPGA/cpu2_core2/ipcore/<名称>/`；IDF、HEX、生成源文件/综合产物均在对应实例目录。','- ipcore依据：本机PDS手册5.4的 `add_design F:/ipcore/rom/inst.idf` 示例及修订任务卡；安装example工程采用 `../ip/pll_tx/`，未据此改动卡片指定的ipcore。']
for n in [1,2]:
 a=base/f'artifacts/core{n}'; root=Path(f'G:/orca/EdRV32-FPGA/cpu2_core{n}'); top=f'edrv32_fpga_probe_cpu2_core{n}_top'; tim=(a/'timing_summary.txt').read_text(); res=(a/'resource_summary.txt').read_text(); ctrl=(a/'clm.txt').read_text()
 def vals(title):
  t=tim[tim.index(title):]; m=re.search(r'clk_cpu2_core'+str(n)+r'\s+clk_cpu2_core'+str(n)+r'\s+([-\d.]+)\s+([-\d.]+)',t); return m.group(1),m.group(2)
 s += [f'## 工程 {n}（W{n} NONE）','- 布通：是，流程完成到report_timing，最终未布通0。']
 for corner in ['Slow','Fast']:
  w,t=vals(f'Setup Summary({corner} Corner)'); h,th=vals(f'Hold Summary({corner} Corner)'); s.append(f'- {corner} Corner：WNS {w} ns；TNS {t} ns；WHS {h} ns；THS {th} ns。')
 freq=re.search(r'clk_cpu2_core'+str(n)+r'\s+[\d.]+ MHz\s+([\d.]+) MHz',tim).group(1); s.append(f'- 原生Estimated Frequency：{freq} MHz；165 MHz约束未满足。')
 rows=[]
 for k in ['LUT','FF','DRM','APM','Distributed RAM','IO']:
  m=re.search(r'^\| '+k+r'\s*\|\s*([\d.]+)\s*\|\s*([\d.]+)\s*\|\s*([\d.]+)',res,re.M); rows.append(f'{k} {m[1]}（{m[3]}%）')
 s.append('- 资源（原生map汇总，含探针）：'+'；'.join(rows)+'。')
 cl=[]
 for k in ['CLMA','CLMS']:
  m=re.search(r'Use of '+k+r'\s*\|\s*(\d+)\s*\|\s*(\d+)\s*\|\s*(\d+)',ctrl); cl.append(f'{k} {m[1]}（{m[3]}%）')
 m=re.search(r'Number of unique control sets : (\d+)',ctrl); s.append('- P&R占用：'+'；'.join(cl)+f'；综合控制集 {m[1]}。详细map未列出CLMA/CLMS，原生P&R数值见clm.txt；未求和推算LUT。')
 s += ['- 最差5条setup（全原生路径，跨Slow/Fast候选按slack排序；表中Logic Levels为原文）：','','| 起点 → 终点 | Slack(ns) | 级数 |','|---|---:|---:|']
 for line in (a/'setup_top200.txt').read_text().splitlines()[1:6]:
  p=line.split('\t'); s.append(f'| `{p[0]}` → `{p[1]}` | {p[2]} | {p[3]} |')
 stages=[l.split('\t') for l in (a/'stages.tsv').read_text().splitlines()[1:] if not l.startswith('ip:')]; s += ['','- 阶段用时（日志行PowerShell时间戳差，秒）：'+'；'.join(f'{p[0]} {p[2]}' for p in stages)+'。各IP子阶段见stages.tsv。',f'- GUI转换：`tcl2prj -tcl {root.as_posix()}/impl.tcl`成功；保留 `{root.as_posix()}/impl.pds`（源/IP/约束及器件已写入；未手动打开GUI验证）。原文警告：`W: Flow-4074: File "{root.as_posix()}/impl.pds" already exists,new file will cover it.`']
s += ['## 问题与偏离','- DRM 无 Read During Write 选项，WRITE_MODE 为库固定 NORMAL_WRITE；协调者确认按此生成。','- 初次W1因PDS Tcl无clock在阶段标记前退出；同步137f3bd92后第二次W1在Compile成功后的save_project报Flow-4055并退出；同步a6bc3800d去掉save_project后从头完成两工程。未自行改RTL/约束/仓库脚本。','- 有原生警告：Loop was found during constant probe；stim_i/rst_n_i/obs_o无时序约束；均未擅自变更约束。最终完整流程无E:错误。','- setup_top200从Slow/Fast原生各200条setup候选按裕量选最差200，detail为相同排序最差20；hold为Slow/Fast各200条候选最差20，保留原生逐级原文。资源完整分层已取得。','- 自动审批拒绝删除旧共享IP目录，原文 `rejected: blocked by policy`；依协调者指示保留，由用户手动删除以下唯一已确认不用的路径：','  - `G:/orca/EdRV32-FPGA/cpu2_ips/`（旧共享IP及全部生成物）。','- 两工程根目录未发现初次IP生成散落源文件：初次生成实际均位于旧cpu2_ips实例目录；compile/device_map/place_route/report_timing等属于已完成流程的原生工程产物，保留。','- 原有未跟踪视频QQ20261129-192115.mp4未动；原仓库根impl.pds/run.log已确认来自当天help查询，经指示删除。','## 本地路径']
for n in [1,2]:
 r=f'G:/orca/EdRV32-FPGA/cpu2_core{n}'; t=f'edrv32_fpga_probe_cpu2_core{n}_top'; s += [f'- W{n}工程：`{r}/`；GUI入口`{r}/impl.pds`；驱动`run_core{n}.tcl`/`run_core{n}.ps1`。',f'- W{n}原生报告：`{r}/report_timing/{t}.rtr`；`{r}/device_map/{t}.dmr`；`{r}/place_route/{t}.prr`；`{r}/synthesize/{t}_controlsets.txt`。',f'- W{n}日志：`{r}/run_core{n}.log`、`{r}/convert_gui.log`；完整原生报告及日志不入库。']
(base/'result.md').write_text('\n'.join(s)+'\n',encoding='utf-8')
