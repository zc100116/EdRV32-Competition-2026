# 卡 132 结果

- HEAD：4d9b1d7b99ea3065f60cca53e3e41d3b7c748550；PDS 2022.2-SP6.1，PG2L200H-6 FBB676，165 MHz（6.061 ns）；默认布局种子，各一次。
- IP 来自卡 130 w1_s0，10 种生成模块名、端口、位宽、深度、读延迟符合对应说明；data64 CAS_MODE=18K。RF 实例 w1f=5、w1n=2；FP 乘法器 GTP_APM_E2×2，总 APM=6/4。
## 汇总表

工程 | 布局后WNS(ps) | WNS/TNS(ns) | setup违例端点 | WHS慢/快(ns) | 估算MHz | 核LUT/FF | 总LUT/FF | DRM/APM | CLMA/CLMS | 控制集
---|---|---|---|---|---|---|---|---|---|---
w1f | 825 | 0.153/0.000 | 0 | 0.101/0.100 | 169.2620 | 8739/5683 | 8939/6529 | 23.5/6 | 2549/746 | 122
w1n | 496 | 0.181/0.000 | 0 | 0.150/0.100 | 170.0680 | 6736/4645 | 6939/5491 | 23.5/4 | 1937/654 | 107

- w1f 核比 w1n 多 2003 LUT，APM 多 2，均在新增资源目标内；核/总 DRM、APM 相同。THS、hold违例端点见 timing_summary.txt。
## 两个工程各最差 10 条 setup

以下省略核前缀：w1f 为 u_probe/u_core/，w1n 为 u_core/；裕量单位 ns。

- w1f #1：u_frontend/f1_pc_r[3]/opit_0_L6Q_perm/CLK → u_icache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k_inv/CEB；0.153；5 级
- w1f #2：u_frontend/f1_pc_r[3]/opit_0_L6Q_perm/CLK → u_icache/g_way[1].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_tag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/ADB[13]；0.224；5 级
- w1f #3：g_single.u_backend/de_sel_m2_r/opit_0_inv_L6Q_perm/CLK → g_single.u_backend/em_exc_r/opit_0_L6Q_perm/I3；0.227；10 级
- w1f #4：g_single.u_backend/em_fwd_r[28]/opit_0_L6Q_perm/CLK → g_single.u_backend/N1352_10[2]/gateop_perm/I4；0.262；4 级
- w1f #5：u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k_inv/CLKB → g_single.u_backend/mw_res_r[23]/opit_0_L6Q_perm/I2；0.267；4 级
- w1f #6：g_single.u_backend/em_fwd_r[7]/opit_0_L6Q_perm/CLK → g_single.u_backend/em_res_r[23]/opit_0/D；0.271；9 级
- w1f #7：u_dcache/g_way[0].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dtag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB → u_dcache/rdata_r[20]/opit_0_L6Q_perm/CE；0.281；4 级
- w1f #8：g_single.u_backend/de_imm_r[1]/opit_0_L6Q_perm/CLK → g_single.u_backend/em_res_r[19]/opit_0/D；0.302；6 级
- w1f #9：g_single.u_ib/head_instr_r[14]/opit_0_AQ_perm/CLK → g_single.u_backend/de_op2_r[29]/opit_0_L6Q_perm/CE；0.306；6 级
- w1f #10：u_frontend/f1_pc_r[3]/opit_0_L6Q_perm/CLK → u_icache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k_inv/CEB；0.312；5 级
- w1n #1：u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k_inv/CLKB → g_single.u_backend/em_res_r[9]/opit_0/D；0.181；4 级
- w1n #2：u_dcache/g_way[0].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dtag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB → u_dcache/rdata_r[0]/opit_0_L7Q_perm/CE；0.182；3 级
- w1n #3：u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k_inv/CLKB → g_single.u_backend/em_res_r[8]/opit_0/D；0.190；4 级
- w1n #4：u_dcache/g_way[0].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dtag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB → u_dcache/rdata_r[2]/opit_0_L7Q_perm/CE；0.195；3 级
- w1n #5：u_frontend/f1_pc_r[4]/opit_0_L6Q_perm/CLK → u_icache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k_inv/CEB；0.209；4 级
- w1n #6：u_frontend/f1_pc_r[5]/opit_0_L6Q_perm/CLK → u_icache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k_inv/ADB[12]；0.213；3 级
- w1n #7：g_single.u_ib/head_instr_r[0]/opit_0_AQ_perm/CLK → g_single.u_backend/de_op2_r[15]/opit_0_L6Q_perm/CE；0.217；6 级
- w1n #8：g_single.u_ib/head_instr_r[0]/opit_0_AQ_perm/CLK → g_single.u_backend/de_op2_r[31]/opit_0_L6Q_perm/CE；0.217；6 级
- w1n #9：g_single.u_ib/head_instr_r[0]/opit_0_AQ_perm/CLK → g_single.u_ib/head_bp_r[90]/opit_0_L6Q_perm/CE；0.221；6 级
- w1n #10：g_single.u_ib/head_instr_r[0]/opit_0_AQ_perm/CLK → g_single.u_ib/head_bp_r[41]/opit_0_L6Q_perm/CE；0.223；6 级
## 第 7 节路径类别

类别 | w1f最差(ns) | w1n最差(ns)
---|---|---
冲突判断→wait_r | 不在最差 200 条 | 不在最差 200 条
wait_r→后端/D$数据RAM | 不在最差 200 条 | 不在最差 200 条
conflict_r→后端 | 不在最差 200 条 | 不在最差 200 条
FP RF→m_a/b/c_r或em_sdata_r | 不在最差 200 条 | 不在最差 200 条
整数前递→m_a_r | 不在最差 200 条 | 不在最差 200 条
u_arith内部 | 0.374 | 不在最差 200 条
FPU u_div内部 | 不在最差 200 条 | 不在最差 200 条
u_short→mw_res_r | 0.380 | 不在最差 200 条
flags_r/提交→fflags_r/fs_r | 不在最差 200 条 | 不在最差 200 条
IB头→de_exc/wen/own_r | 不在最差 200 条 | 不在最差 200 条
IB头→de_eaddr_r/D$数据RAM | 0.359 | 0.289
## 模块 LUT/FF 与估算对比

PDS 层次资源含子模块，Yosys 估算不含子模块且不含分布式 RAM，不能直接相减；独占值未取得。

模块 | 估算LUT/FF | w1f实测LUT/FF | w1n实测LUT/FF
---|---|---|---
backend | 1464/1351 | 5710/3230 | 3696/2192
alu | 265/0 | 382/0 | 366/0
shift | 209/0 | 117/0 | 119/0
zbb | 147/0 | 94/0 | 98/0
csr | 1220/599 | 873/590 | 858/580
csr_check | 28/0 | 2/0 | 8/0
整数div | 717/379 | 655/380 | 622/380
mul | 147/69 | 85/37 | 85/37
cache_pma后端；前端 | 各16/0 | 10/0；4/0 | 9/0；4/0
ib | 458/365 | 448/361 | 443/361
frontend | 1104/696 | 1132/984 | 1143/985
tage | 408/371 | 298/319 | 303/320
dcache | 2059/806 | 1315/817 | 1322/816
icache | 199/124 | 79/130 | 78/130
cache_ctrl | 163/166 | 55/161 | 54/161
fpu顶层 | 467/277 | 1894/1030 | 未取得
fpu_arith32 | 1440/672 | 1133/679 | 未取得
fpu_div32 | 422/110 | 291/110 | 未取得
fpu_short32 | 97/0 | 64/0 | 未取得
fpu_predecode | 17/0 | 11/0 | 未取得
## 问题与偏离

- 两工程均完成 pnr 和 report_timing。均有已知 Flow-0048（RF IDF format is not supported）及 Flow-0163（驱动第4行解析失败），后续流程继续；错误原文见 artifacts 下 run.log。
## 本地路径

- worktree：G:/orca/p132/EdRV32-Competition-2026；工程：G:/orca/p132/EdRV32-FPGA/w1f、w1n；均保留。
- 原生完整报告：各工程 report_timing/*.rtr、device_map/*.dmr、place_route/*.prr、synthesize/*controlsets.txt；完整时间戳日志 run_full.log。
