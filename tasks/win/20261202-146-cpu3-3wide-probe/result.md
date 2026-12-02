# 卡 146 结果
- worktree HEAD：86fbdcb95254ba205deb9a7bfc3b1b14c6f39ad9；分支 win/20261202-146-cpu3-3wide-probe。
- PDS 2022.2-SP6.1 build 138931，PG2L200H-6 FBB676，6.061 ns（165 MHz目标），默认种子，单次运行，不生成比特流。
- 14种IP的.idf及初始化文件复制自卡143 w3a/ipcore；全部经本卡流程 ip_generate.exe -i 生成，均0错误0警告。
- 新IP以 ip_ram_cpu2_cache_data64.idf 为样板，模块名改为 ip_ram_cpu3_icache_data128，读写地址宽11→10，数据宽64→128；按ask回复 WR_BYTE_EN=true→false，BE_WIDTH/RD_BE_WIDTH=8→16。CAS_MODE=18K保持，OUTPUT_REG=false、INIT_EN=false、INIT_FILE=NONE保持。
- 已逐个核对15种IP的模块名/端口/宽深/读延迟：LUTRAM组合读，DRM同步一拍读且关闭输出寄存器，与包装一致；新IP无wr_byte_en端口，地址[9:0]、数据[127:0]、rd_clk_en及其余命名连接均一致。
- 各IP实例（详细device_map层次表叶节点计数）：ip_lutram_cpu2_btb=2，ip_lutram_cpu2_rf=78，ip_lutram_cpu3_flag=240，ip_lutram_cpu3_word6=177；ip_ram_cpu2_base=4，ip_ram_cpu2_base_train=1，ip_ram_cpu2_cache_data64=2（仅D$），ip_ram_cpu2_cache_dtag=4，ip_ram_cpu2_cache_lru=2，ip_ram_cpu2_cache_tag=2，ip_ram_cpu2_tage=8，ip_ram_cpu2_tage_train=2，ip_ram_cpu3_btb=2，ip_ram_cpu3_icache_data128=2，ip_ram_cpu3_itab=1。

## 汇总
布局后WNS | WNS | TNS | 违例端点 | WHS slow/fast | 估算频率 | u_core LUT/FF | 总数LUT/FF | DRM/APM | 分布式RAM | CLMA/CLMS | 控制集
---|---|---|---|---|---|---|---|---|---|---|---|---
-1.671 | -2.391 | -6261.227 | 7445 | 0.140/0.100 | 118.3152 MHz | 18686/8289 | 18911/9135 | 30.5/4 | 1988 (6%) | 5398 (18%)/1830 (19%) | 253
- 裕量和TNS单位ns；slow/fast THS均0.000、hold违例均0；clk_cpu3_core fast setup WNS=1.107、TNS=0.000。
- 布局详细优化后日志为-1.662 ns，布局结束/布线前为-1.671 ns；布线general iteration52为0未布通，最终iteration53为0。退出码0，21:04:31开始，21:17:41完成。
- 未满足165 MHz；核LUT接近卡片18.8K估算，超过规格16.4K预算；FF接近8.3K估算。PRF实测1048 LUT高于640估算，明细见层次表。
- 总数LUT/FF取device_map原生合计（12%/3%）；PNR的CLMA/CLMS子表分别列出LUT 15297/4786与FF 7321/1814，不混算为device_map总数；APM为1%、DRM为8%。

## 最差10条setup（起点→终点，ns，级数）
- 完整引脚路径如下；逐级增量延迟与扇出见 setup_top20_detail.txt。
- u_core/u_iq/g_int[9].unit_r[1]/opit_0/CLK | u_core/u_iq/g_int[6].req_r[0]/opit_0_inv_L6Q_perm/I1 | -2.391 | 8
- u_core/u_iq/g_mem[3].valid_r/opit_0_inv_L6Q_perm/CLK | u_core/u_rename/g_map[24].map_r[2]/opit_0_inv_L6Q_perm/CE | -2.389 | 9
- u_core/u_iq/g_mem[3].valid_r/opit_0_inv_L6Q_perm/CLK | u_core/u_rename/g_map[24].map_r[3]/opit_0_inv_L6Q_perm/CE | -2.389 | 9
- u_core/u_iq/g_int[9].unit_r[1]/opit_0/CLK | u_core/u_iq/g_int[6].req_r[2]/opit_0_inv_L6Q_perm/I2 | -2.345 | 8
- u_core/u_iq/g_int[9].unit_r[1]/opit_0/CLK | u_core/u_iq/g_int[6].req_r[1]/opit_0_inv_L6Q_perm/I3 | -2.288 | 8
- u_core/u_iq/g_int[14].req_r[1]/opit_0_inv_L6Q_perm/CLK | u_core/u_iq/g_int[15].req_r[0]/opit_0_inv_L6Q_perm/I0 | -2.253 | 10
- u_core/u_iq/g_int[14].req_r[1]/opit_0_inv_L6Q_perm/CLK | u_core/u_iq/g_int[15].req_r[1]/opit_0_inv_L6Q_perm/I0 | -2.253 | 10
- u_core/u_iq/g_int[6].req_r[2]/opit_0_inv_L6Q_perm/CLK | u_core/u_iq/g_int[0].req_r[0]/opit_0_inv_L6Q_perm/I2 | -2.202 | 9
- u_core/u_iq/g_int[14].req_r[1]/opit_0_inv_L6Q_perm/CLK | u_core/u_iq/g_int[12].req_r[1]/opit_0_inv_L6Q_perm/I0 | -2.201 | 10
- u_core/u_iq/g_int[1].req_r[1]/opit_0_inv_L6Q_perm/CLK | u_core/u_iq/g_int[16].req_r[1]/opit_0_inv_L6Q_perm/I3 | -2.200 | 9

## 第7节路径类别（与卡143 w3a对比）
类别 | 卡143 w3a | 本卡
---|---|---
1 整数req→wait/req闭环 | -0.093（整个整数年龄/唤醒环最差-0.196） | -2.253，10级
2 访存req/block/wait/mark | -0.121 | -2.154，9级
3 rename接收/map/free/dp（含上游队列背压到map） | -0.024 | -2.389，9级，g_mem[3].valid→g_map[24].map CE
4 旁路/执行→执行操作数/LSU ag_base | 0.008 | 不在最差200条
5 Align窗口 | 不在最差200条 | 不在最差200条
6 fetch→I$/F1/F2预测 | 0.013 | 不在最差200条
7 ROB头部→free/rename/LSU提交 | 不在最差200条 | 不在最差200条
- 类别按起终点匹配，匹配原文见path_categories.txt；第3类最差是队列有效位引发的重命名接收使能，不是Align寄存器起点。
- 第8类其他最差20条：整数unit_r→req最差-2.391（8级），unit_r→mem mark为-2.154（9级），mem valid→rename map为-2.389（9级）。req→wait最差-2.181（10级），req→mark为-2.149（10级），req→mem block为-2.142（10级）。

## 按模块的LUT/FF（u_core下一级，与卡143 w3a和第7节估算对比）
模块 | 卡143 w3a LUT/FF | 本卡 LUT/FF | 第7节LUT估算
---|---|---|---
u_align | 561/393 | 1294/617 | 约1500
u_cache_ctrl | 55/166 | 55/166 | 与csr/dcache合计约1490
u_csr | 700/356 | 698/357 | 同上
u_dcache | 737/699 | 756/700 | 同上
u_exec | 2760/1196 | 3278/1362 | 约3660
u_fetch | 1622/972 | 1765/1047 | 与icache合计约2030
u_icache | 76/131 | 140/256 | 同上
u_iq | 2246/1119 | 4378/1603 | 约4190
u_lsu | 1924/1321 | 1919/1321 | 约1920
u_prf | 385/0 | 1048/0 | 约640
u_rename | 1730/573 | 2778/739 | 约2980
u_rob | 290/109 | 531/121 | 约435
u_core | 13134/7035 | 18686/8289 | 约18.8K/8.3K

## 问题与偏离
- 未改RTL、约束或仓库脚本，未重跑；全部阶段项目为本卡w3.pds，edrv32: repo指向本卡worktree。已知Flow-0048/Flow-0163按任务豁免，其余无阶段错误。
- 原生setup/hold逐级表包含实例/引脚、位置、增量延迟和扇出；独立单元类型字段未取得。未推算缺失字段。
- 层次资源为device_map详细报告原文，保留全部深度，包含u_core下一级和二级；资源百分比保留工具原文。

## 本地路径
- Worktree：G:/orca/p146/EdRV32-Competition-2026；工程：G:/orca/p146/EdRV32-FPGA/w3，均保留。
- 驱动：工程内run.tcl设置edrv32_project_dir/edrv32_ip_dir并source本卡flow_probe_cpu3_core.tcl；run.ps1设置PDS bin PATH后后台执行pds_shell.exe -file G:/orca/p146/EdRV32-FPGA/w3/run.tcl -work_dir G:/orca/p146/EdRV32-FPGA/w3 -project_name w3。
- 完整时间戳日志：工程内run_full.log；原生report_timing/*.rtr、device_map/*.dmr、place_route/*.prr、synthesize/*controlsets.txt；提取脚本G:/orca/p146/extract.py和categories.py。
