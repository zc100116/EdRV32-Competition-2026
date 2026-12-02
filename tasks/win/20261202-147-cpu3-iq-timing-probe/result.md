# 卡 147 结果
- worktree HEAD：eb86230797f3b04880a4a8b94de8201c3459a7df；分支 win/20261202-147-cpu3-iq-timing-probe。
- PDS 2022.2-SP6.1 build 138931，PG2L200H-6 FBB676，6.061 ns（165 MHz目标），默认种子，单次运行，不生成比特流。
- 15种IP的.idf及初始化.dat复制自 G:/orca/p146/EdRV32-FPGA/w3/ipcore，全部经本卡流程 ip_generate.exe -i 生成，均0错误0警告。
- 已核对生成模块名、命名端口、地址/数据位宽、深度与包装一致；LUTRAM为组合读，DRM同步一拍读、OUTPUT_REG=0、rd_clk_en连接rd_en_i。TAGE/BTB包装补零高地址位，I$数据为1024x128整字写；无IP不一致。
- 各IP实例数与卡146完全相同，见 artifacts/ip_instances.txt：
- ip_lutram_cpu2_btb: 2；ip_lutram_cpu2_rf: 78；ip_lutram_cpu3_flag: 240；ip_lutram_cpu3_word6: 177；ip_ram_cpu2_base: 4；ip_ram_cpu2_base_train: 1；ip_ram_cpu2_cache_data64: 2；ip_ram_cpu2_cache_dtag: 4；ip_ram_cpu2_cache_lru: 2；ip_ram_cpu2_cache_tag: 2；ip_ram_cpu2_tage: 8；ip_ram_cpu2_tage_train: 2；ip_ram_cpu3_btb: 2；ip_ram_cpu3_icache_data128: 2；ip_ram_cpu3_itab: 1。

## 汇总
布局后WNS | WNS | TNS | 违例端点 | WHS slow/fast | 估算频率 | u_core LUT/FF | 总数LUT/FF | DRM/APM | 分布式RAM | CLMA/CLMS | 控制集
---|---|---|---|---|---|---|---|---|---|---|---
-1.193 | -1.721 | -3054.560 | 6567 | 0.141/0.100 | 128.5017 MHz | 18702/8412 | 18927/9258 | 30.5/4 | 1988 (6%) | 5424 (19%)/1836 (19%) | 406
- 裕量和TNS单位ns；slow/fast THS均0.000、hold违例均0；fast setup WNS=1.492、TNS=0.000。
- 详细布局后-1.195 ns，布局结束/布线前-1.193 ns；general iteration53未布通2，最终iteration54未布通0；退出码0。
- 日志21:33:04开始、21:46:11完成；未满足165 MHz，较卡146 WNS -2.391 ns改善0.670 ns；TNS由-6261.227改善到-3054.560。
- 核LUT低于本卡约19.2K估算，FF接近约8.4K；u_iq 4285/1726，低于约4.9K LUT估算、FF接近约1.73K估算。
- 总LUT/FF取device_map原文（12%/3%）；PNR的CLMA/CLMS LUT为15207/4979，FF为7258/2000，未混算为device_map总数。DRM/APM为8%/1%。

## 最差10条setup（起点→终点，ns，级数）
- u_core/u_exec/ex0_rob_r[6]/opit_0_srl/CLK | u_core/u_iq/g_int[4].reqa_r/opit_0_inv_L6Q_perm/I0 | -1.721 | 8
- u_core/u_exec/ex0_rob_r[6]/opit_0_srl/CLK | u_core/u_iq/g_int[1].reqa_r/opit_0_inv_L6Q_perm/I1 | -1.647 | 8
- u_core/u_exec/ex0_rob_r[6]/opit_0_srl/CLK | u_core/u_iq/g_int[10].reqa_r/opit_0_inv_L6Q_perm/I1 | -1.630 | 8
- u_core/u_exec/ex0_rob_r[6]/opit_0_srl/CLK | u_core/u_iq/g_int[5].u_src2/mark_o[2]/opit_0_L6Q_perm/I3 | -1.617 | 8
- u_core/u_exec/ex0_rob_r[6]/opit_0_srl/CLK | u_core/u_iq/g_int[3].reqa_r/opit_0_inv_L6Q_perm/I1 | -1.604 | 8
- u_core/u_exec/ex0_rob_r[6]/opit_0_srl/CLK | u_core/u_iq/g_int[8].u_src2/mark_o[2]/opit_0_L6Q_perm/I3 | -1.562 | 8
- u_core/u_exec/ex0_rob_r[6]/opit_0_srl/CLK | u_core/u_iq/g_int[4].u_src2/mark_o[2]/opit_0_L6Q_perm/I2 | -1.556 | 8
- u_core/u_exec/ex0_rob_r[6]/opit_0_srl/CLK | u_core/u_iq/g_int[11].u_src1/mark_o[2]/opit_0_L6Q_perm/I1 | -1.555 | 8
- u_core/u_iq/g_int[17].reqa_r/opit_0_inv_L6Q_perm/CLK | u_core/u_iq/g_int[1].u_src1/mark_o[2]/opit_0_L6Q_perm/I1 | -1.552 | 8
- u_core/u_exec/ex0_rob_r[6]/opit_0_srl/CLK | u_core/u_iq/g_int[5].reqa_r/opit_0_inv_L6Q_perm/I1 | -1.550 | 7

## 第7节路径类别（与卡146对比）
类别 | 卡146最差裕量 | 本卡最差裕量
---|---|---
整数队列reqa/jk/kj→wait/reqa/mark | unit -2.391，req -2.253 | -1.552（reqa→mark，8级）；jk/kj不在最差200条
访存队列req/block/wait/mark | -2.154 | -1.414
队列→重命名接收/map | -2.389 | 不在最差200条
D$数据→执行操作数 | -1.896 | 不在最差200条
LSU m2_fwd_idx→执行 | -1.877 | 不在最差200条
- 其他最差20条：18条为u_exec/ex0_rob_r[6]到整数队列reqa/源mark（最差-1.721，7～10级）；另2条为整数reqa到源mark（-1.552/-1.470，8级）。逐级引脚、增量延迟和扇出见setup_top20_detail.txt。
- 最差200条按起点模块（条数/最差ns）：u_exec 127/-1.721，u_iq 57/-1.552，u_align 6/-1.224，u_rename 5/-1.330，u_rob 5/-1.205；u_cache_ctrl/u_csr/u_dcache/u_fetch/u_icache/u_lsu/u_prf均0条。
- 分类仅针对本次最差200条，匹配起终点原文见path_categories.txt。

## 按模块的LUT/FF（u_core下一级，与卡146和估算对比）
模块 | 卡146 LUT/FF | 本卡 LUT/FF | 本卡估算
---|---|---|---
u_align | 1294/617 | 1432/617 | 其他模块保持
u_cache_ctrl | 55/166 | 55/166 | 其他模块保持
u_csr | 698/357 | 700/357 | 其他模块保持
u_dcache | 756/700 | 771/700 | 其他模块保持
u_exec | 3278/1362 | 3290/1362 | 其他模块保持
u_fetch | 1765/1047 | 1658/1047 | 其他模块保持
u_icache | 140/256 | 142/256 | 其他模块保持
u_iq | 4378/1603 | 4285/1726 | 约4900/1730
u_lsu | 1919/1321 | 1939/1321 | 其他模块保持
u_prf | 1048/0 | 1052/0 | 其他模块保持
u_rename | 2778/739 | 2796/739 | 其他模块保持
u_rob | 531/121 | 534/121 | 其他模块保持
u_core | 18686/8289 | 18702/8412 | 约19200/8400
- u_iq较卡146为-93 LUT/+123 FF；其他模块映射资源有小幅变化，DRM/APM不变。

## 问题与偏离
- 未改RTL、约束或流程脚本，未重跑；edrv32: repo确认为本卡worktree。已知Flow-0048/Flow-0163按任务豁免，其余无阶段错误。
- 原生逐级表含实例/引脚、位置、增量延迟、扇出；独立单元类型字段未取得。层次资源保留详细device_map全部深度，覆盖u_core下一级和二级。
- 时序/资源分析完成；RTL核级仿真由协调者另行核对。

## 本地路径
- Worktree：G:/orca/p147/EdRV32-Competition-2026；工程：G:/orca/p147/EdRV32-FPGA/w3，均保留。
- 工程run.tcl设置edrv32_project_dir、edrv32_ip_dir，source本卡fpga/scripts/flow_probe_cpu3_core.tcl。
- 工程run.ps1在PDS bin PATH下后台执行 pds_shell.exe -file G:/orca/p147/EdRV32-FPGA/w3/run.tcl -work_dir G:/orca/p147/EdRV32-FPGA/w3 -project_name w3，每行加时间戳到run_full.log。
- 完整原生报告：report_timing/*.rtr、device_map/*.dmr、place_route/*.prr、synthesize/*controlsets.txt；本地提取脚本 G:/orca/p147/extract.py、categories.py。
