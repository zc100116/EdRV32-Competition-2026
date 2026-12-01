# 卡 131 结果

- HEAD：cc89f0bf130cbd6b2703d19260fff16d8c9d6f58；PDS 2022.2-SP6.1，PG2L200H-6 FBB676，165 MHz（6.061 ns）；默认布局种子，各一次。
- IP 来自卡 130 w2_s0，10 种生成模块名、端口、位宽、深度、读延迟符合对应说明；data64 CAS_MODE=18K。RF 实例 w2f=11、w2n=8；FP 乘法器 GTP_APM_E2×2，总 APM=6/4。
## 汇总表

工程 | 布局后WNS(ps) | WNS/TNS(ns) | setup违例端点 | WHS慢/快(ns) | 估算MHz | 核LUT/FF | 总LUT/FF | DRM/APM | CLMA/CLMS | 控制集
---|---|---|---|---|---|---|---|---|---|---
w2f | 407 | 0.042/0.000 | 0 | 0.145/0.103 | 166.1406 | 10571/6239 | 10802/7085 | 24.5/6 | 3221/941 | 130
w2n | 347 | 0.073/0.000 | 0 | 0.144/0.100 | 167.0007 | 8537/5195 | 8767/6041 | 24.5/4 | 2497/831 | 114

- w2f 核比 w2n 多 2034 LUT，APM 多 2，均在新增资源目标内；核/总 DRM、APM 相同。THS、hold违例端点见 timing_summary.txt。
## 两个工程各最差 10 条 setup

以下省略核前缀：w2f 为 u_probe/u_core/，w2n 为 u_core/；裕量单位 ns。

- w2f #1：g_dual.u_backend/g_fpu.u_fpu/u_arith/u_product/u_tail/u_apm/gopapm/CLK → g_dual.u_backend/g_fpu.u_fpu/u_arith/t1_value_r[75]/opit_0_L6Q_perm/I4；0.042；22 级
- w2f #2：g_dual.u_backend/g_fpu.u_fpu/u_arith/u_product/u_tail/u_apm/gopapm/CLK → g_dual.u_backend/g_fpu.u_fpu/u_arith/t1_value_r[73]/opit_0_L6Q_perm/I1；0.047；21 级
- w2f #3：g_dual.u_backend/de0_sel2_r_reg[2]/opit_0_inv_L6Q_perm/CLK → g_dual.u_backend/em0_res_r[29]/opit_0/D；0.074；8 级
- w2f #4：g_dual.u_backend/de0_sel2_r_reg[1]/opit_0_inv_L6Q_perm/CLK → g_dual.u_backend/em1_valid_r/opit_0_inv_L6Q_perm/I0；0.085；9 级
- w2f #5：u_frontend/f2_data_r[36]/opit_0_L6QL5Q_perm/CLK → g_dual.u_ib/h0_r[33]/opit_0_L6Q_perm/I4；0.088；6 级
- w2f #6：g_dual.u_backend/g_fpu.u_fpu/u_arith/u_product/u_tail/u_apm/gopapm/CLK → g_dual.u_backend/g_fpu.u_fpu/u_arith/t1_value_r[72]/opit_0_L6Q_perm/I1；0.110；21 级
- w2f #7：g_dual.u_backend/g_fpu.u_fpu/u_arith/u_product/u_tail/u_apm/gopapm/CLK → g_dual.u_backend/g_fpu.u_fpu/u_arith/t2_shift_r[5]/opit_0_L6Q_perm/I3；0.118；5 级
- w2f #8：g_dual.u_backend/g_fpu.u_fpu/m_b_r[7]/opit_0_L6QL5Q_perm/CLK → g_dual.u_backend/mw0_res_r[9]/opit_0_L6Q_perm/I2；0.118；8 级
- w2f #9：u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k_inv/CLKB → g_dual.u_backend/em0_res_r[13]/opit_0/D；0.119；4 级
- w2f #10：g_dual.u_backend/u_mul/N22/gopapm/CLK → g_dual.u_backend/de0_op1_r[25]/opit_0_L6Q_perm/I0；0.128；4 级
- w2n #1：g_dual.u_backend/mw1_rd_r[1]/opit_0/CLK → g_dual.u_backend/de0_sel2_r_reg[3]/opit_0_inv_L6Q_perm/I3；0.073；7 级
- w2n #2：u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k/CLKB → g_dual.u_backend/em0_res_r[8]/opit_0/D；0.076；4 级
- w2n #3：u_dcache/g_way[0].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dtag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB → u_dcache/rdata_r[23]/opit_0_L6Q_perm/CE；0.099；4 级
- w2n #4：u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k/CLKB → g_dual.u_backend/em0_res_r[10]/opit_0/D；0.105；4 级
- w2n #5：u_dcache/g_way[0].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dtag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB → u_dcache/rdata_r[20]/opit_0_L6Q_perm/CE；0.109；4 级
- w2n #6：u_dcache/g_way[0].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dtag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB → u_dcache/rdata_r[19]/opit_0_L6Q_perm/CE；0.113；4 级
- w2n #7：g_dual.u_backend/de0_sel1_r_reg[2]/opit_0_inv_L6Q_perm/CLK → g_dual.u_backend/em0_valid_r/opit_0_inv_L6Q_perm/I5；0.123；9 级
- w2n #8：g_dual.u_backend/em1_wen_r/opit_0/CLK → g_dual.u_backend/de0_op2_r[31]/opit_0_L6Q_perm/I2；0.126；5 级
- w2n #9：u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k_inv/CLKB → g_dual.u_backend/em0_res_r[11]/opit_0/D；0.130；4 级
- w2n #10：u_dcache/g_way[1].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dtag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB → g_dual.u_backend/em0_res_r[12]/opit_0/D；0.130；6 级
## 第 7 节路径类别

类别 | w2f最差(ns) | w2n最差(ns)
---|---|---
冲突判断→wait_r | 不在最差 200 条 | 不在最差 200 条
wait_r→后端/D$数据RAM | 不在最差 200 条 | 不在最差 200 条
conflict_r→后端 | 不在最差 200 条 | 不在最差 200 条
FP RF→m_a/b/c_r或em0_sdata_r | 不在最差 200 条 | 不在最差 200 条
整数前递→m_a_r | 不在最差 200 条 | 不在最差 200 条
u_arith内部 | 0.042 | 不在最差 200 条
FPU u_div内部 | 0.309 | 不在最差 200 条
u_short→mw0_res_r | 0.118 | 不在最差 200 条
flags_r/提交→fflags_r/fs_r | 不在最差 200 条 | 不在最差 200 条
I$数据RAM→IB寄存器/FIFO | 不在最差 200 条 | 不在最差 200 条
## 模块 LUT/FF 与估算对比

PDS 层次资源含子模块，Yosys 估算不含子模块且不含分布式 RAM，不能直接相减；独占值未取得。

模块 | 估算LUT/FF | w2f实测LUT/FF | w2n实测LUT/FF
---|---|---|---
backend2 | 3067/1871 | 7413/3707 | 5392/2669
alu0；alu1 | 各265/0 | 373/0；337/0 | 373/0；340/0
shift0；shift1 | 各209/0 | 128/0；140/0 | 121/0；143/0
zbb | 147/0 | 99/0 | 97/0
csr | 1220/599 | 901/590 | 879/580
csr_check | 28/0 | 2/0 | 9/0
整数div | 717/379 | 655/380 | 621/380
mul | 147/69 | 118/69 | 118/69
cache_pma后端；前端 | 各16/0 | 9/0；4/0 | 9/0；4/0
ib2 | 763/431 | 550/427 | 512/421
frontend | 1044/698 | 1132/998 | 1134/998
tage | 408/371 | 303/331 | 306/334
dcache | 2021/806 | 1321/816 | 1354/816
icache | 199/124 | 99/130 | 89/130
cache_ctrl | 163/166 | 56/161 | 56/161
fpu顶层 | 467/277 | 1875/1030 | 未取得
fpu_arith32 | 1440/672 | 1136/679 | 未取得
fpu_div32 | 422/110 | 283/110 | 未取得
fpu_short32 | 97/0 | 62/0 | 未取得
fpu_predecode各2个 | 各17/0 | 12/0；11/0 | 未取得；未取得
## 问题与偏离

- 两工程均完成 pnr 和 report_timing。均有已知 Flow-0048（RF IDF format is not supported）及 Flow-0163（驱动第4行解析失败），后续流程继续；错误原文见 artifacts 下 run.log。
## 本地路径

- worktree：G:/orca/p131/EdRV32-Competition-2026；工程：G:/orca/p131/EdRV32-FPGA/w2f、w2n；均保留。
- 原生完整报告：各工程 report_timing/*.rtr、device_map/*.dmr、place_route/*.prr、synthesize/*controlsets.txt；完整时间戳日志 run_full.log。
