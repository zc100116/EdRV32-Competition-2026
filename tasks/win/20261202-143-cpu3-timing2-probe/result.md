# 卡 143 结果

- w3a HEAD：d4272f60a16e9892a7052f3aa8af5e0b1644dab4；w3b detached HEAD：6f63fd15ddacb955858a1e37ea75c6c66a768e35。
- PDS 2022.2-SP6.1 build138931，PG2L200H-6 FBB676，周期6.061 ns，默认种子，两个工程同时运行；无比特流。
- IP全部从卡142复制IDF/初始化文件，各自由原流程ip_generate -i重新生成；模块名、端口、宽深、LUTRAM组合读和DRM一拍读/读使能保持/关闭输出寄存器均与包装核对一致。
- 两工程IP实例均与卡142相同：ip_lutram_cpu2_btb=2；ip_lutram_cpu2_rf=56；ip_lutram_cpu3_flag=100；ip_lutram_cpu3_word6=78；ip_ram_cpu2_base=2；ip_ram_cpu2_base_train=1；ip_ram_cpu2_cache_data64=4；ip_ram_cpu2_cache_dtag=4；ip_ram_cpu2_cache_lru=2；ip_ram_cpu2_cache_tag=2；ip_ram_cpu2_tage=4；ip_ram_cpu2_tage_train=2；ip_ram_cpu3_btb=2；ip_ram_cpu3_itab=1。

## 汇总（最终授权重跑）

工程 | 布局后WNS | WNS | TNS | 违例端点 | WHS slow/fast | 估算频率 | u_core LUT/FF | 总数LUT/FF | DRM/APM | 分布式RAM | CLMA/CLMS | 控制集
---|---|---|---|---|---|---|---|---|---|---|---|---
w3a | +0.297 | -0.196 | -3.544 | 53 | 0.143/0.100 | 159.8210 MHz | 13134/7035 | 13357/7881 | 27.5/4 | 1266 (4%) | 3769 (13%)/1317 (14%) | 240
w3b | +0.061 | -0.089 | -0.437 | 9 | 0.145/0.100 | 162.6016 MHz | 13049/6969 | 13272/7815 | 27.5/4 | 1266 (4%) | 3777 (13%)/1257 (13%) | 240
- 裕量/TNS单位ns；两工程slow/fast THS均0.000、hold违例均0。w3a布线42轮、w3b54轮，未布通均0，最终退出码均0。
- LUT/FF取原生层次表；CLMA/CLMS子表另见resource_summary，不混算。两者setup均未满足165 MHz；本次位置选择实验比主线裕量更好，性能仿真由协调者另核对。

## 最差10条setup（每工程；起点→终点，ns，级数）

- 以下相对u_core，完整逐引脚端点和逐级信息见各工程artifacts。
- w3a：
- u_iq/g_int[10].g_older[1].older_r/opit_0_L6Q_perm/CLK → u_iq/g_int[5].u_src2/wait_r/opit_0/D，-0.196，8
- u_iq/g_int[10].g_older[1].older_r/opit_0_L6Q_perm/CLK → u_iq/g_int[2].u_src1/mark_o[1]/opit_0_L6Q_perm/I4，-0.192，7
- u_iq/g_int[10].g_older[1].older_r/opit_0_L6Q_perm/CLK → u_iq/g_int[2].req0_r/opit_0_inv_L6Q_perm/I2，-0.171，8
- u_iq/g_int[10].g_older[1].older_r/opit_0_L6Q_perm/CLK → u_iq/g_int[11].req1_r/opit_0_inv_L6Q_perm/I5，-0.170，8
- u_iq/g_int[10].g_older[1].older_r/opit_0_L6Q_perm/CLK → u_iq/g_int[6].u_src1/wait_r/opit_0_L6Q_perm/I2，-0.158，7
- u_iq/g_int[10].g_older[1].older_r/opit_0_L6Q_perm/CLK → u_iq/g_int[6].req1_r/opit_0_inv_L6Q_perm/I0，-0.149，7
- u_iq/g_int[2].g_older[0].older_r/opit_0_L6QL5Q_perm/CLK → u_iq/rr0_data_o[74]/opit_0_L6Q_perm/I3，-0.148，6
- u_iq/g_int[10].g_older[1].older_r/opit_0_L6Q_perm/CLK → u_iq/g_int[10].req0_r/opit_0_inv_AQ_perm/I2，-0.127，7
- u_iq/g_int[10].g_older[1].older_r/opit_0_L6Q_perm/CLK → u_iq/g_mem[5].u_src/wait_r/opit_0_L6Q_perm/I5，-0.121，7
- u_iq/g_int[10].g_older[1].older_r/opit_0_L6Q_perm/CLK → u_iq/g_int[5].u_src2/N17/gateop_perm/I1，-0.119，7
- w3b：
- u_dcache/mr_valid_r[0]/opit_0_inv_L5Q_perm/CLK → u_lsu/rr_rp_rob_r[3]/opit_0_L6QQ_perm/I1，-0.089，7
- u_exec/ex0_rob_r[1]/opit_0_srl/CLK → u_iq/g_mem[5].u_src/mark_o[1]/opit_0_L6Q_perm/I0，-0.085，7
- u_rename/b_ps1_r[6]/opit_0_L6Q_perm/CLK → u_iq/g_mem[9].block_r/opit_0_inv_L6Q_perm/I4，-0.064，5
- u_rob/walk_r/opit_0_inv_L5Q_perm/CLK → u_fetch/u_tage/fold_i_r[17]/opit_0_inv_L6Q_perm/I1，-0.057，6
- u_rename/b_ps1_r[6]/opit_0_L6Q_perm/CLK → u_iq/g_mem[6].block_r/opit_0_inv_L6Q_perm/I5，-0.042，5
- u_exec/ex0_rob_r[1]/opit_0_srl/CLK → u_iq/g_mem[1].block_r/opit_0_inv_L6Q_perm/I2，-0.031，7
- u_rob/walk_r/opit_0_inv_L5Q_perm/CLK → u_fetch/u_tage/fold_t_r[12]/opit_0_inv_L6Q_perm/I0，-0.030，5
- u_exec/ex0_rob_r[1]/opit_0_srl/CLK → u_iq/g_int[10].req0_r/opit_0_inv_L6Q_perm/I1，-0.028，7
- u_rob/walk_r/opit_0_inv_L5Q_perm/CLK → u_fetch/u_tage/fold_t_r[13]/opit_0_inv_L6Q_perm/I1，-0.011，5
- u_exec/ex0_rob_r[1]/opit_0_srl/CLK → u_iq/g_int[11].req1_r/opit_0_inv_L6Q_perm/I2，0.002，8

## 第7节路径类别：w3a、w3b与卡142对比

类别 | 卡142 | w3a | w3b
---|---|---|---
ROB head→LSU rp1_valid | -0.333 | 不在最差200条 | 不在最差200条
IQ整数req→req/g_mem状态 | -0.321 | -0.094 | 0.150
rename dp_a_pd→mem block | -0.268 | 不在最差200条 | 不在最差200条
Align/ROB tail/head→rename map | -0.237 | 不在最差200条 | 0.208
LSU sd_ptr→数据RAM/dev_wdata | -0.198 | 不在最差200条 | 不在最差200条
ROB walk→TAGE fold | -0.186 | -0.078 | -0.057
exec ex1→LSU ag_base/exec ex0 | -0.167 | 不在最差200条 | 0.069
fetch f1_pc→I$ | -0.119 | 0.013 | 0.180
ROB头部提交cm0/head（单列） | 未单列 | 不在最差200条 | 不在最差200条
- 正裕量也照原文列出；类别只按起终点匹配，详细证据见各工程path_categories.txt。
- 其他最差20条：w3a年龄矩阵older_r→wait/mark/req最差-0.196 ns（8级），older→rr_data -0.148（6级）；IQ mem valid→Align lanes -0.075（6级）。
- w3b其他路径：D$ mr_valid→LSU rr_rp_rob -0.089（7级）；exec ex0_rob→mem mark -0.085（7级）；rename b_ps1→mem block -0.064（5级）；TAGE基表→I$地址+0.007（4级）。

## 按模块LUT/FF（u_core下一级），与卡142对比

模块 | 卡142 | w3a | w3b
---|---|---|---
u_align | 558/393 | 561/393 | 562/393
u_cache_ctrl | 54/166 | 55/166 | 55/166
u_csr | 702/356 | 700/356 | 701/356
u_dcache | 743/700 | 737/699 | 776/700
u_exec | 2759/1196 | 2760/1196 | 2761/1196
u_fetch | 1633/972 | 1622/972 | 1627/972
u_icache | 76/131 | 76/131 | 76/131
u_iq | 2280/1119 | 2246/1119 | 2056/1053
u_lsu | 1927/1260 | 1924/1321 | 1934/1321
u_prf | 385/0 | 385/0 | 385/0
u_rename | 1768/573 | 1730/573 | 1782/573
u_rob | 267/97 | 290/109 | 289/108
- 主线u_core 13134/7035，与任务卡约13.2K/7.05K估计接近；实验u_core 13049/6969，年龄矩阵移除后FF减少符合预期，映射LUT变化见层次原文。

## 问题与偏离

- 第一次启动run.ps1的-work_dir错误为p143/FPGA/w3、p143b/FPGA/w3，两个进程继承了p143 worktree工作目录；w3b在dev_map报FileSystem-0003读取p143仓库synthesize/*.adf失败，w3a结果亦可能被污染。
- 经ask授权停止w3a（进程39356/50128及包装55768），未采用第一次结果；删除命令被自动审批拒绝（blocked by policy），后经协调者明确授权将生成文件归档，未删除任何跟踪文件。
- 归档G:/orca/p143/failed-run1/{p143-worktree,p143-w3,p143b-w3}；两份初次完整日志保留各工程run_initial.log。重启前两个worktree的git status均干净。
- 修正run.ps1的-work_dir为w3a/w3b，打印两条完整命令，并将Start-Process WorkingDirectory设为各自工程；13:47:40同时重启，分别13:56:09/13:56:19完成。
- 残留偏离：run.tcl的edrv32_project_dir仍为各自FPGA/w3，只影响流程cd/末尾提示，IP路径正确；已ask报告，协调者明确确认不再重跑，采用实际w3a/w3b目录原生报告。
- 最终所有阶段Analyzing project file均为p143/FPGA/w3a/w3a.pds及p143b/FPGA/w3b/w3b.pds；edrv32: repo分别指向p143和p143b正确worktree；最终worktree无生成物（仅p143待提交本卡结果）。
- 最终两工程未有阶段错误，14种IP生成均0 errors/0 warnings，BTB IPSpecCheck不再出现；obs_o/rst_n_i/stim_i未约束警告保留，只报告内部时钟域。
- 原生逐级信息有位置、实例/引脚、增量延迟和扇出；独立单元类型列未取得，未推算。未修改RTL/约束/仓库流程脚本；除协调者授权的一次重跑外未再运行。

## 本地路径

- Worktree：G:/orca/p143/EdRV32-Competition-2026与G:/orca/p143b/EdRV32-Competition-2026；工程：G:/orca/p143/EdRV32-FPGA/w3a与G:/orca/p143b/EdRV32-FPGA/w3b，均保留。
- 各工程run.ps1执行pds_shell.exe -file <工程>/run.tcl -work_dir <工程> -project_name w3a或w3b；时间戳日志run_full.log。
- 原生报告在各工程report_timing/*.rtr、device_map/*.dmr、place_route/*.prr、synthesize/*controlsets.txt；提取G:/orca/p143/extract_w3a.py、extract_w3b.py、categories.py。
