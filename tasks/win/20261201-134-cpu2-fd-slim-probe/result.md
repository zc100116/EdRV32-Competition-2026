# 卡 134 结果

- HEAD：c3aaaf62011e0222d21826b93b520d6bb6dda826；PDS 2022.2-SP6.1，PG2L200H-6 FBB676，165 MHz（6.061 ns）；默认布局种子，各一次。
- IP：FD来自卡133同名工程，w2f来自卡131 w2f；10种模块名、端口、位宽、深度、读延迟一致，data64 CAS_MODE=18K；FP RF低/高两半共6份（F为3份），S/D乘法器APM为2/3颗。
## 汇总表

工程 | 布局WNS(ps) | WNS/TNS(ns) | setup违例端点 | WHS慢/快(ns) | 估算MHz | 核LUT/FF | 总LUT/FF | DRM/APM | CLMA/CLMS | 控制集
---|---|---|---|---|---|---|---|---|---|---
w1d | 184 | -0.148/-0.328 | 4 | 0.146/0.100 | 161.0565 | 11943/7575 | 12152/8421 | 23.5/9 | 3493/1021 | 131
w2d | 332 | 0.006/0.000 | 0 | 0.142/0.100 | 165.1528 | 13630/8131 | 13866/8977 | 24.5/9 | 3873/1207 | 139
w2f | 376 | -0.010/-0.010 | 1 | 0.147/0.100 | 164.7175 | 10504/6239 | 10735/7085 | 24.5/6 | 3068/906 | 129

- 核/总 DRM、APM相同；THS及hold违例端点见timing_summary.txt。与修改前同配置比（FD为卡133，F为卡131）：w1d 核LUT/FF变化 -365/+0；w2d 核LUT/FF变化 -503/+0；w2f 核LUT/FF变化 -67/+0。
## 各工程最差10条setup

省略共同前缀 u_probe/u_core/；每格为起点→终点，裕量(ns)，逻辑级数。
排名 | w1d | w2d | w2f
---|---|---|---
1 | g_single.u_ib/head_instr_r[29]/opit_0_L6Q_perm/CLK → g_single.u_backend/de_op2_r[23]/opit_0_L6Q_perm/CE；-0.148；7级 | g_dual.u_backend/g_fpu.u_fpu/u_arith/t3_sig_r[6]/opit_0_L6Q_perm/CLK → g_dual.u_backend/g_fpu.u_fpu/cvt_data_r[13]/opit_0_L6Q_perm/I2；0.006；13级 | g_dual.u_backend/rf_bank_r[30]/opit_0_inv_L6Q_perm/CLK → u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k/ADB[11]；-0.010；7级
2 | g_single.u_ib/head_instr_r[29]/opit_0_L6Q_perm/CLK → g_single.u_backend/de_op2_r[4]/opit_0_L6Q_perm/CE；-0.087；7级 | g_dual.u_backend/g_fpu.u_fpu/u_arith/t3_sig_r[6]/opit_0_L6Q_perm/CLK → g_dual.u_backend/g_fpu.u_fpu/cvt_data_r[29]/opit_0_L6Q_perm/I1；0.048；11级 | g_dual.u_backend/de0_sel1_r_reg[3]/opit_0_inv_L6Q_perm/CLK → g_dual.u_backend/em1_valid_r/opit_0_inv_L6Q_perm/I4；0.009；9级
3 | g_single.u_ib/head_instr_r[29]/opit_0_L6Q_perm/CLK → g_single.u_backend/de_op2_r[25]/opit_0_L6Q_perm/CE；-0.073；7级 | g_dual.u_backend/u_mul/N22/gopapm/CLK → g_dual.u_backend/de1_op1_r[29]/opit_0_L6Q_perm/I1；0.055；6级 | g_dual.u_backend/rf_bank_r[30]/opit_0_inv_L6Q_perm/CLK → u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k/CEB；0.021；8级
4 | g_single.u_ib/head_instr_r[29]/opit_0_L6Q_perm/CLK → g_single.u_backend/de_op2_r[27]/opit_0_L6Q_perm/CE；-0.020；7级 | g_dual.u_backend/redir_valid_r/opit_0_inv_L6Q_perm/CLK → g_dual.u_backend/g_fpu.u_fpu/g_double.u_arith64/t1_value_r[160]/opit_0_L6Q_perm/I3；0.064；11级 | g_dual.u_backend/de0_sel1_r_reg[3]/opit_0_inv_L6Q_perm/CLK → g_dual.u_backend/em1_valid_r/opit_0_inv_L6Q_perm/I3；0.028；9级
5 | g_single.u_ib/head_instr_r[29]/opit_0_L6Q_perm/CLK → g_single.u_backend/de_op1_r[5]/opit_0_L6Q_perm/CE；0.022；7级 | u_frontend/f1_pc_r[3]/opit_0_L6Q_perm/CLK → u_icache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k_inv/ADB[6]；0.097；5级 | g_dual.u_backend/rf_bank_r[30]/opit_0_inv_L6Q_perm/CLK → u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k/ADB[13]；0.036；8级
6 | g_single.u_ib/head_instr_r[29]/opit_0_L6Q_perm/CLK → g_single.u_backend/de_op2_r[13]/opit_0_L6Q_perm/CE；0.025；7级 | g_dual.u_backend/g_fpu.u_fpu/u_arith/t3_sig_r[6]/opit_0_L6Q_perm/CLK → g_dual.u_backend/g_fpu.u_fpu/cvt_data_r[12]/opit_0_L6Q_perm/I3；0.108；13级 | g_dual.u_backend/rf_bank_r[30]/opit_0_inv_L6Q_perm/CLK → u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k/ADB[11]；0.069；7级
7 | g_single.u_ib/head_instr_r[29]/opit_0_L6Q_perm/CLK → g_single.u_backend/de_op1_r[4]/opit_0_L6Q_perm/CE；0.037；7级 | u_frontend/f1_pc_r[3]/opit_0_L6Q_perm/CLK → u_frontend/pc_r[19]/opit_0_inv_L6QL5Q_perm/I4；0.117；6级 | g_dual.u_backend/rf_bank_r[30]/opit_0_inv_L6Q_perm/CLK → u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k_inv/ADB[13]；0.073；8级
8 | g_single.u_ib/head_instr_r[29]/opit_0_L6Q_perm/CLK → g_single.u_backend/de_op1_r[25]/opit_0_L6Q_perm/CE；0.050；7级 | g_dual.u_backend/u_mul/N15/gopapm/CLK → g_dual.u_backend/de1_op1_r[25]/opit_0_L6Q_perm/I1；0.118；8级 | u_dcache/sq_count_r[1]/opit_0_inv_L6QL5Q_perm/CLK → g_dual.u_backend/u_csr/instret_r[33]/opit_0_inv_AQ_perm/CE；0.083；5级
9 | g_single.u_ib/head_instr_r[29]/opit_0_L6Q_perm/CLK → g_single.u_backend/de_op1_r[29]/opit_0_L6Q_perm/CE；0.050；7级 | g_dual.u_backend/g_fpu.u_fpu/u_arith/t3_sig_r[6]/opit_0_L6Q_perm/CLK → g_dual.u_backend/g_fpu.u_fpu/cvt_data_r[29]/opit_0_L6Q_perm/I3；0.123；13级 | u_dcache/sq_count_r[1]/opit_0_inv_L6QL5Q_perm/CLK → g_dual.u_backend/u_csr/instret_r[61]/opit_0_inv_AQ_perm/CE；0.087；5级
10 | g_single.u_ib/head_instr_r[29]/opit_0_L6Q_perm/CLK → g_single.u_backend/de_op2_r[1]/opit_0_L6Q_perm/CE；0.050；7级 | g_dual.u_backend/de0_instr_r[28]/opit_0_L6Q_perm/CLK → g_dual.u_backend/g_fpu.u_fpu/m_c_r[18]/opit_0_L6Q_perm/I3；0.130；5级 | g_dual.u_backend/rf_bank_r[30]/opit_0_inv_L6Q_perm/CLK → u_dcache/g_way[0].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dtag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/ADB[12]；0.091；8级
## 第7节路径类别

类别 | w1d最差(ns) | w2d最差(ns) | w2f最差(ns)
---|---|---|---
1 | 判断→wait=不在最差 200 条；wait/conflict→后端/D$=不在最差 200 条 | 判断→wait=不在最差 200 条；wait/conflict→后端/D$=不在最差 200 条 | 判断→wait=不在最差 200 条；wait/conflict→后端/D$=不在最差 200 条
2 | RF/整数前递→操作数/store=不在最差 200 条 | RF/整数前递→操作数/store=不在最差 200 条 | RF/整数前递→操作数/store=不在最差 200 条
3 | 低字/started控制=不在最差 200 条；mw_instr→维护接收=不在最差 200 条 | 低字/started控制=不在最差 200 条；mw_instr→维护接收=不在最差 200 条 | 低字/started控制=不适用；mw_instr→维护接收=不适用
4 | APM输出→累加=不在最差 200 条；164位对齐=不在最差 200 条；加法=不在最差 200 条；前导零/规格化=不在最差 200 条；舍入→结果/flags=0.330 | APM输出→累加=不在最差 200 条；164位对齐=不在最差 200 条；加法=0.146；前导零/规格化=0.266；舍入→结果/flags=0.323 | APM输出→累加=不适用；164位对齐=不适用；加法=不适用；前导零/规格化=不适用；舍入→结果/flags=不适用
5 | S arith=0.260；FPU div=0.105；S/D short→M/W=0.186 | S arith=不在最差 200 条；FPU div=0.205；S/D short→M/W=0.147 | S arith=不在最差 200 条；FPU div=不在最差 200 条；S/D short→M/W=不在最差 200 条
6 | flags/提交→fflags/fs=不在最差 200 条 | flags/提交→fflags/fs=不在最差 200 条 | flags/提交→fflags/fs=不在最差 200 条
7 | I$RAM→IB=不在最差 200 条；FP译码→D/E=不在最差 200 条 | I$RAM→IB=不在最差 200 条；FP译码→D/E=不在最差 200 条 | I$RAM→IB=不在最差 200 条；FP译码→D/E=不在最差 200 条
## W2新增路径类别

类别 | w2d最差(ns) | w2f最差(ns)
---|---|---
h0→D$ tag | 不在最差 200 条 | 不在最差 200 条
h0→D$ data | 不在最差 200 条 | 不在最差 200 条
h0→D$ LRU | 不在最差 200 条 | 不在最差 200 条
t3_sig→fwb_data/high | 不在最差 200 条 | 不适用
m_a→w_big/small | 不在最差 200 条 | 不在最差 200 条
em0_res→Zbb→mw0_res | 0.250 | 0.157
de0_sel1/2→em1_valid | 不在最差 200 条 | 0.009
## 模块LUT/FF与估算

PDS为含子模块的层次资源，Yosys不含子模块及分布式RAM，不能直接相减；独占值未取得。

模块 | W1/FD估算→实测 | W2/FD估算→实测 | W2/F估算→实测
---|---|---|---
backend/2 | 1603/1386 → 8902/5123 | 3077/1906 → 10495/5599 | 3067/1871 → 7316/3707
alu | 258/0 → 382/0 | 各258/0 → 368/0；338/0 | 各265/0 → 370/0；339/0
shift | 197/0 → 121/0 | 各197/0 → 118/0；142/0 | 各209/0 → 120/0；143/0
zbb | 147/0 → 122/0 | 147/0 → 117/0 | 147/0 → 100/0
csr | 1214/599 → 874/591 | 1214/599 → 891/590 | 1220/599 → 902/590
csr_check | 27/0 → 11/0 | 27/0 → 2/0 | 28/0 → 2/0
整数div | 710/379 → 656/380 | 710/379 → 653/380 | 717/379 → 655/380
mul | 147/69 → 84/37 | 147/69 → 118/69 | 147/69 → 119/69
cache_pma后端/前端 | 各16/0 → 10/0；4/0 | 各16/0 → 6/0；4/0 | 各16/0 → 9/0；4/0
ib/2 | 458/365 → 448/361 | 768/431 → 549/427 | 763/431 → 549/427
frontend | 1109/696 → 1137/984 | 1011/698 → 1125/998 | 1044/698 → 1131/998
tage | 421/371 → 306/319 | 433/371 → 298/331 | 408/371 → 303/331
dcache | 2015/806 → 1313/816 | 2026/806 → 1317/816 | 2021/806 → 1353/816
icache | 197/124 → 87/130 | 197/124 → 89/130 | 199/124 → 99/130
cache_ctrl | 164/166 → 56/161 | 164/166 → 55/161 | 163/166 → 56/161
fpu顶层 | 978/456 → 5059/2918 | 978/456 → 4950/2919 | 475/277 → 1810/1030
fpu_arith32 | 1391/673 → 1142/649 | 1391/673 → 1114/649 | 1383/673 → 1056/679
fpu_arith64 | 2725/1631 → 2261/1647 | 2725/1631 → 2225/1646 | 不适用
fpu_div64 / F为div32 | 945/203 → 678/203 | 945/203 → 661/203 | 390/110 → 290/110
fpu_short32 | 94/0 → 9/0 | 94/0 → 4/0 | 94/0 → 62/0
fpu_short64 | 137/0 → 107/0 | 137/0 → 113/0 | 不适用
fpu_predecode | 20/0 → 11/0 | 各20/0 → 10/0；10/0 | 各17/0 → 12/0；11/0
## 问题与偏离

- 三工程完成pnr与report_timing；w2d满足时序，w1d/w2f分别有4/1个setup违例端点；已知Flow-0048（RF IDF不受支持）及Flow-0163（驱动第4行）后流程继续，错误原文见run.log。
## 本地路径

- worktree：G:/orca/p134/EdRV32-Competition-2026；工程：G:/orca/p134/EdRV32-FPGA/w1d、w2d、w2f，均保留。
- 各工程原生完整报告在report_timing/*.rtr、device_map/*.dmr、place_route/*.prr、synthesize/*controlsets.txt；完整日志为run_full.log。
