# 卡 142 结果

- HEAD：60527b6e6bad3e608084e56fece4bc7aee96f7e0；PDS 2022.2-SP6.1 build 138931；PG2L200H-6 FBB676；6.061 ns，默认种子，一次，无比特流。
- 13种IP的IDF/初始化文件复制自卡141；新增ip_lutram_cpu2_btb的IDF来自G:/orca/p130/EdRV32-FPGA/w2_s0/ipcore。
- 按任务卡仅将本卡ip_ram_cpu3_btb IDF的WR_ADDR_WIDTH/RD_ADDR_WIDTH从8改9（512×47），其他选项不变；全部由原流程ip_generate -i重新生成。
- 核对模块、端口、宽深、读延迟与包装一致：小BTB=64×59组合读，主BTB=512×47一拍读且读使能保持、输出寄存器关闭、地址最高位由包装接0；其余12种沿用配置。
- 实例数（详细映射报告）：ip_lutram_cpu2_btb=2；ip_lutram_cpu2_rf=56；ip_lutram_cpu3_flag=100；ip_lutram_cpu3_word6=78；ip_ram_cpu2_base=2；ip_ram_cpu2_base_train=1；ip_ram_cpu2_cache_data64=4；ip_ram_cpu2_cache_dtag=4；ip_ram_cpu2_cache_lru=2；ip_ram_cpu2_cache_tag=2；ip_ram_cpu2_tage=4；ip_ram_cpu2_tage_train=2；ip_ram_cpu3_btb=2；ip_ram_cpu3_itab=1；全部符合任务卡预计。

## 汇总

布局后 WNS | WNS | TNS | 违例端点 | WHS slow/fast | 估算频率 | u_core LUT/FF | 总数 LUT/FF | DRM/APM | 分布式 RAM | CLMA/CLMS | 控制集
---|---|---|---|---|---|---|---|---|---|---|---
+0.110 ns | -0.333 ns | -13.966 ns | 186 | 0.103/0.100 ns | 156.3966 MHz | 13198/6963 | 13420/7809 | 27.5/4 | 1266 (4%) | 3791 (13%)/1328 (14%) | 239
- Slow/Fast THS均0.000 ns，hold违例均0；44轮布线，未布通0；驱动日志13:01—13:08:52，退出码0。
- 卡141 WNS/TNS/违例=-0.413/-24.550/254；估算154.4640 MHz；u_core LUT/FF=12998/6890；本轮时序改善但165 MHz setup仍未满足。
- LUT/FF取原生层次表，PNR CLMA/CLMS子表单独保留在resource_summary，未混算。

## 最差 10 条 setup（起点→终点，裕量，级数）

- 起终点以下相对u_core；完整逐引脚名见setup_top200.txt。
- u_rob/head_r[0]/opit_0_inv_L5Q_perm/CLK → u_lsu/rp1_valid_r/opit_0_inv_L6Q_perm/I2，-0.333 ns，8级
- u_iq/g_int[3].req1_r/opit_0_inv_L6Q_perm/CLK → u_iq/g_int[11].req1_r/opit_0_inv_L6Q_perm/I1，-0.321 ns，8级
- u_iq/g_int[0].req0_r/opit_0_inv_L6Q_perm/CLK → u_iq/g_int[4].req1_r/opit_0_inv_L6Q_perm/I2，-0.286 ns，9级
- u_rename/dp_a_pd_o[2]/opit_0_AQ_perm/CLK → u_iq/g_mem[5].block_r/opit_0_inv_L6Q_perm/I0，-0.268 ns，5级
- u_iq/g_int[0].req0_r/opit_0_inv_L6Q_perm/CLK → u_iq/g_int[6].req1_r/opit_0_inv_L6Q_perm/I4，-0.265 ns，9级
- u_iq/g_int[0].req1_r/opit_0_inv_L6Q_perm/CLK → u_iq/g_mem[5].req_r/opit_0_inv_L6Q_perm/I3，-0.262 ns，7级
- u_align/b_instr_o[2]/opit_0_L6QL5Q_perm/CLK → u_rename/g_map[13].map_r[2]/opit_0_inv_L6Q_perm/CE，-0.237 ns，5级
- u_align/b_instr_o[2]/opit_0_L6QL5Q_perm/CLK → u_rename/g_map[13].map_r[3]/opit_0_inv_L6Q_perm/CE，-0.237 ns，5级
- u_iq/g_int[0].req1_r/opit_0_inv_L6Q_perm/CLK → u_iq/g_mem[2].u_src/wait_r/opit_0_L6Q_perm/I0，-0.211 ns，7级
- u_lsu/sd_ptr_r[1]/opit_0_inv_L6QL5Q_perm/CLK → u_lsu/u_sq_data_a/u_ip/u_ipm_distributed_sdpram_ip_lutram_cpu2_rf/mem_7/ram32x2d/DIH，-0.198 ns，5级

## 第 7 节路径类别：本卡与卡 141 对比

- 1 小BTB/ub_ra→I$ ADB/CEB：不在最差200条；主BTB→任何寄存器：不在最差200条；卡141主BTB→I$为-0.413 ns。
- 2 F2 tgt/next/tdir寄存器→I$地址或PC：不在最差200条。
- 3 TAGE基表/间接跳转表RAM→I$地址：不在最差200条。
- 4 Align→CSR redir_pc_o：卡141 -0.391 ns，本卡不在最差200条。
- 5 IQ→g_mem mark/block/req：-0.269→-0.262 ns；exec→D$ state：-0.259→不在最差200条；BTB/小BTB→ras_top：-0.221→不在最差200条。
- 6 本轮最差20条其他类别：ROB head→LSU rp1_valid -0.333 ns/8级；IQ req→req -0.321 ns/8级；rename dp_a_pd→g_mem block -0.268 ns/5级。
- 其他类别续：Align→rename map -0.237 ns/5级；IQ→g_mem wait -0.211 ns/7级；LSU sd_ptr→store数据LUTRAM -0.198 ns/5级；ROB walk→TAGE fold -0.186 ns/6级。
- 类别按原生起终点筛选最差200条；完整证据和逐级信息见path_categories.txt与setup_top20_detail.txt。

## 按模块的 LUT/FF（u_core 下一级），与第 7 节估算对比

模块 | PDS LUT/FF | Yosys LUT估算
---|---|---
u_align | 558/393 | 690
u_cache_ctrl | 54/166 | 与I$合估
u_csr | 702/356 | 880（含串行）
u_dcache | 743/700 | 1070
u_exec | 2759/1196 | 2740
u_fetch | 1633/972 | 本轮1400（另34 RAM64M）
u_icache | 76/131 | 约300（含cache控制）
u_iq | 2280/1119 | 3080
u_lsu | 1927/1260 | 2670
u_prf | 385/0 | 1260（含旁路）
u_rename | 1768/573 | 2170
u_rob | 267/97 | 400

## 问题与偏离

- 无流程错误或IP接口不一致；只修改任务要求的本地BTB IDF地址宽度，未改RTL、约束、流程脚本，未重跑。
- 卡141的IPSpecCheck 04030101/c_WR_ADDR_WIDTH警告在本卡完整run_full.log中未出现；14种IP生成均报告0 errors/0 warnings。
- Flow-0048/Flow-0163两行仍作为任务卡允许的已知行；obs_o/rst_n_i/stim_i未约束警告保留，结果只反映内部时钟域。
- 资源口径不同：PDS层次LUT与Yosys LUT不可直接等同；u_core LUT 13198低于总预算14.6K，模块预算超出项仍由协调者决定。
- 原生逐级报告有位置、实例/引脚、增量延迟和扇出；独立单元类型列未取得，未推算补列。

## 本地路径

- Worktree：G:/orca/p142/EdRV32-Competition-2026；工程：G:/orca/p142/EdRV32-FPGA/w3，均保留。
- 命令：pds_shell.exe -file G:/orca/p142/EdRV32-FPGA/w3/run.tcl -work_dir G:/orca/p142/EdRV32-FPGA/w3 -project_name w3；run.ps1逐行加时间戳写run_full.log。
- 原生：report_timing/*.rtr、device_map/*.dmr、place_route/*.prr、synthesize/*controlsets.txt；本卡提取脚本G:/orca/p142/extract.py、categories.py。
