# 卡 182 结果
- HEAD：15f0a540ef097491f0bb6580f5b394257b022c39；PDS 2022.2-SP6.1 build 138931；PG2L200H-6 FBB676；开工 G: 可用54.68GB。
- 复现：工程目录运行 powershell -NoProfile -ExecutionPolicy Bypass -File run_geom.ps1；调用 pds_shell.exe -file run_geom.tcl -work_dir G:/orca/p182/EdRV32-FPGA/gpu2_geom -project_name gpu2_geom。
- 七种IP生成成功，最终各0错误0告警；模块、端口、宽度、深度符合说明；SDP36/72同步读1拍，RF512读2拍，LUTRAM组合读，ROM双口同步读1拍。
- Map层次中的IP实例：SDP72=7、SDP36=6、RF512=12、SFU ROM=1、LUTRAM16x32=34（源码预估36）、32x32=3、64x32=8；RF512每实例0.5 DRM，ROM=1 DRM。
- 综合网表唯一非零 INIT_00 按36位字分组、每9位去除1位校验位后，前4字为3f7e03f8 / 3f7a232d / 3f76603e / 3f72b9d6，与rom.hex前4行一致。
## 时序
- 布通：是；第55轮最终未布通0；流程完成report_timing；未生成位流。
- Slow WNS +0.175ns / TNS 0 / WHS +0.109ns / THS 0；Fast WNS +2.459ns / TNS 0 / WHS +0.100ns / THS 0。
- 估算频率169.8947MHz；布局后WNS +0.938ns（原文Worst slack is 938, TNS after placement is 0.）；满足6.061ns，但未达到+0.3ns目标。
- 最差5条setup（原生起点→终点，裕量，级数）：
  - u_geom/u_draw/u_lookup/half_r[2]/opit_0_L6Q_perm/CLK → u_geom/u_draw/u_lookup/idx_r[31]/opit_0_AQ_perm/CIN；0.175ns；6级。
  - u_geom/u_draw/u_fetch/q_stride_r[1]/opit_0_L6Q_perm/CLK → u_geom/u_draw/u_fetch/q_acc_r[30]/opit_0_L6Q_perm/I4；0.214ns；4级。
  - u_geom/u_draw/u_fetch/q_stride_r[1]/opit_0_L6Q_perm/CLK → u_geom/u_draw/u_fetch/q_acc_r[29]/opit_0_L6Q_perm/I2；0.242ns；4级。
  - u_geom/u_draw/u_lookup/half_r[2]/opit_0_L6Q_perm/CLK → u_geom/u_draw/u_lookup/idx_r[27]/opit_0_AQ_perm/CIN；0.264ns；5级。
  - u_geom/u_draw/u_lookup/half_r[2]/opit_0_L6Q_perm/CLK → u_geom/u_draw/u_lookup/idx_r[23]/opit_0_AQ_perm/CIN；0.353ns；4级。
- 前200条按起点模块：u_draw/(self)=9；u_draw/u_engine=9；u_draw/u_fetch=112；u_draw/u_lookup=7；u_draw/u_sfu=40；u_geom/(self)=7；u_post/(self)=15；u_post/u_clip=1。
- 前2000条setup中裕量<+0.3ns共4条；Slow/Fast候选合并排序，完整分桶见slack_hist.txt。
## 资源
- 总计（Map）：LUT 16146 / FF 19995 / APM 17 / DRM 20 / 分布式RAM 862。P&R按site列LUT：CLMA 13082、CLMS 4568，不与map口径混算。
- CLMA 5023/30075（17%）；CLMS 1692/9875（18%）；控制集416。
- 下表PDS列按Map层次，格式LUT/FF/APM/DRM；分布式RAM另见resource_hier.txt。

| 部分 | Yosys LUT/FF | 参考LUT | PDS LUT/FF/APM/DRM |
|---|---:|---:|---:|
| front lookup+fetch | 4920/2734 | 2600含命令 | 2518/3305/0/0 |
| 引擎 | 6678/6381 | 5500 | 4995/6642/9/10 |
| SFU | 3209/1902 | 2400 | 2094/2004/3/1 |
| post | 8539/4246 | 1800 | 4519/4418/5/4 |
| draw本层+四个整数转换 | 728/851 | — | 353/807/0/0 |
| bin | 1121/818 | 2000含写出 | 759/807/0/5 |
| 命令状态u_geom本层（父减直接子） | 1281/443 | 见front | 289/437/0/0 |
| G合计（不含探针） | 26476/17375 | 14300 | 15682/18759/17/20 |
| 探针总计 | — | — | 16146/19995/17/20 |

- record=155/339/0/0；所有引擎lane的u_fma/u_short及SFU u_fma、post各子实例的原生逐实例数字见resource_hier.txt。
- 旧G卡118第3轮：27662 LUT / 23530 FF / 14 APM / 27 DRM，162.3MHz；新G探针16146 / 19995 / 17 / 20，169.8947MHz。
- APM实测17较预估14多3：engine=9，SFU=3，post=5，原生层次保留；未修改RTL或强制映射。
- slack_hist分桶（<0 / [0,.3) / [.3,.5) / [.5,1) / >=1）：
- top / 0 / 0 / 0 / 0 / 0
- u_draw/(self) / 0 / 0 / 0 / 33 / 197
- u_draw/u_engine / 0 / 0 / 0 / 34 / 84
- u_draw/u_fetch / 0 / 2 / 3 / 476 / 720
- u_draw/u_lookup / 0 / 2 / 2 / 9 / 73
- u_draw/u_offset_x / 0 / 0 / 0 / 0 / 0
- u_draw/u_offset_y / 0 / 0 / 0 / 0 / 0
- u_draw/u_record / 0 / 0 / 0 / 0 / 0
- u_draw/u_scale_x / 0 / 0 / 0 / 0 / 0
- u_draw/u_scale_y / 0 / 0 / 0 / 0 / 0
- u_draw/u_sfu / 0 / 0 / 1 / 66 / 73
- u_geom/(self) / 0 / 0 / 0 / 14 / 6
- u_geom/u_bin / 0 / 0 / 0 / 2 / 1
- u_post/(self) / 0 / 0 / 0 / 41 / 110
- u_post/u_clip / 0 / 0 / 0 / 1 / 5
- u_post/u_emit / 0 / 0 / 0 / 0 / 0
- u_post/u_lane / 0 / 0 / 0 / 7 / 38
- u_post/u_q4 / 0 / 0 / 0 / 0 / 0
## 扇出
- 原生Map Other High Fanout Signal的前50条见fanout.txt；最大为时钟ntclkbufg_0=20954，其次u_geom/u_draw/N108=750、SFU/N110=647。原生表只列100项，扇出>16的全设计总数未取得。
## 各阶段用时
- 秒：project 0.006；ip_generate 40.847；compile 13.467；synthesize 63.898；dev_map 19.903；pnr 238.208；report_timing 42.691。
## 问题与偏离
- p118最初不存在；恢复前p181也被清理。经协调者授权，SDP36/72按origin/win/20261202-155-min-soc-board中tasks/win/20261202-155-min-soc-board/artifacts/idf/w2n/ip_ram_cpu2_cache_data64/ip_ram_cpu2_cache_data64.idf修改所需选项。
- 恢复后，三种LUTRAM直接复制G:/orca/p181/EdRV32-FPGA/gpu2_tile/ipcore/<同名>/<同名>.idf；RF512从该目录ip_ram_gpu2_tile_data36/ip_ram_gpu2_tile_data36.idf只改模块名与地址位宽9。恢复目录只读。
- SFU ROM用真双口IDF（按安装目录ip/module_ip/ipm2l_flex_ram/ipm2l_flex_ram_eval/ipm2l_dpram/index.xml定义自己写，id04100201/version1.9）；之后RTL会改为两个单读口ROM；本次经协调者确认继续跑完。
- Distributed ROM定义：G:/Program/pango/PDS_2022.2-SP6.1/ip/module_ip/ipm_flex_distributed_ram/ipm_flex_distributed_ram_eval/ipm_distributed_rom/index.xml；id06100105/version1.4；单口LUT实现，可HEX/BIN初始化；OUT_REG可选，端口addr/clk/rst/rd_data，无时钟使能。仅只读查询，未生成。
- 初次RAM输出捕获日志与厂商generate.log冲突，获准改为工程根generate_capture_<IP>.log；ROM准备脚本git工作目录遗漏致IDF未创建、工具报IPCompiler0025，获准修正后生成成功。
- 主流程首个EDRV32_STAGE前已知Flow-0048/0163照录run.log；之后无E:。原生告警包括fold_o/rst_n_i未约束及常量/冗余逻辑优化，未修改RTL、约束、仓库脚本。
- 任务曾通知暂停时本次已经启动，未自行终止；协调者随后要求继续完成。
- 收尾删除命令被自动审批拒绝，原文 rejected: blocked by policy；命令未执行，未换其他删除方式。worktree及工程中间文件保留，待人工清理。
## 本地路径
- 工程：G:/orca/p182/EdRV32-FPGA/gpu2_geom；驱动run_geom.tcl/run_geom.ps1，完整时间戳日志run_geom.log，IP在ipcore。
- 完整原生报告收集在G:/orca/p182/EdRV32-FPGA/gpu2_geom/reports/；仓库仅保留提取产物。


