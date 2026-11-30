from pathlib import Path
import re
base=Path('tasks/win/20261129-115-cpu2-core-probes')
p=base/'result.md'
s=p.read_text(encoding='utf-8').replace('\\`','`').replace('## Round 1 comparison','## 与第 1 轮对比').replace('## Notes and local paths','## 问题与偏离')
s += '\n### compile 阶段 IPSpecCheck\n'
s += '- 两工程 IP 生成本身均为 0 error、0 warning；以下为 compile 阶段 W 级消息。256 深度、8 位地址映射18K DRM与库检查范围冲突，协调者确认照录结果，由协调者修正说明；本轮不修改、不重跑。\n'
for n in (1,2):
 root=Path(f'G:/orca/p115/EdRV32-FPGA/cpu2_core{n}')
 lines=(root/f'run_core{n}.log').read_text(encoding='utf-8-sig').splitlines()
 warnings=[l for l in lines if 'IPSpecCheck:' in l]
 hier=(base/f'artifacts/core{n}/resource_hier.txt').read_text(encoding='utf-8')
 instances=re.findall(r'\+ (g_table\[\d+\]\.g_bank\[\d+\]\.u_predict)\s*\|',hier)
 s += f'\nW{n} 日志实际输出 {len(warnings)} 条，消息点名1个实例；相同配置的展开预测RAM共 {len(instances)} 个（原生资源层次报告）。\n\n```text\n'+'\n'.join(warnings)+'\n```\n\n相同配置实例名：\n\n'
 s += '\n'.join(f'- `edrv32_fpga_probe_cpu2_core{n}_top/u_core/u_frontend/g_tage.u_tage/{i}/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_tage`' for i in instances)+'\n'
s += '\n## 清理\n- 工程、ipcore、原生报告及驱动保留；未尝试递归删除目录。临时提取/整理脚本归档到 artifacts/tools，临时副本已删除。\n'
p.write_text(s,encoding='utf-8')
