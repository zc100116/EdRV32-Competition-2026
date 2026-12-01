# 卡 133 结果

- HEAD：7f86c38971c157f9851c777c1f4d77a6cd215851；PDS 2022.2-SP6.1，PG2L200H-6 FBB676，165 MHz（6.061 ns）；默认布局种子，各一次。
- IP：w1d 来自卡132 w1f，w2d 来自卡131 w2f；10种模块名、端口、位宽、深度、读延迟一致，data64 CAS_MODE=18K；RF实例总数w1d=8、w2d=14，FP RF低/高两半共6份，S/D乘法器APM为2/3颗。
## 汇总表

工程 | 布局WNS(ps) | WNS/TNS(ns) | setup违例端点 | WHS慢/快(ns) | 估算MHz | 核LUT/FF | 总LUT/FF | DRM/APM | CLMA/CLMS | 控制集
---|---|---|---|---|---|---|---|---|---|---
w1d | 434 | 0.085/0.000 | 0 | 0.140/0.100 | 167.3360 | 12308/7575 | 12510/8421 | 23.5/9 | 3590/1048 | 134
w2d | 108 | -0.239/-3.646 | 50 | 0.110/0.100 | 158.7302 | 14133/8131 | 14375/8977 | 24.5/9 | 4002/1338 | 142

- 核/总 DRM、APM相同；THS及hold违例端点见timing_summary.txt。与F基线比：w1d 核增加 3569 LUT/1892 FF、3 APM；w2d 核增加 3562 LUT/1892 FF、3 APM。
## 各工程最差10条setup

省略共同前缀 u_probe/u_core/；裕量单位ns。

- w1d #1：g_single.u_backend/g_fpu.u_fpu/u_arith/u_product/u_tail/u_apm/gopapm/CLK → g_single.u_backend/g_fpu.u_fpu/u_arith/t2_shift_r[6]/opit_0_L6Q_perm/I3；0.085；6级
- w1d #2：g_single.u_backend/g_fpu.u_fpu/u_arith/t3_sig_r[7]/opit_0_L6Q_perm/CLK → g_single.u_backend/g_fpu.u_fpu/fwb_data_r[31:0]_1[7]/opit_0_L6Q_perm/I4；0.098；12级
- w1d #3：g_single.u_backend/g_fpu.u_fpu/u_arith/u_product/u_tail/u_apm/gopapm/CLK → g_single.u_backend/g_fpu.u_fpu/u_arith/t1_value_r[19]/opit_0_L6Q_perm/I2；0.116；16级
- w1d #4：g_single.u_backend/g_fpu.u_fpu/u_arith/u_product/u_tail/u_apm/gopapm/CLK → g_single.u_backend/g_fpu.u_fpu/u_arith/t2_shift_r[1]/opit_0_L6Q_perm/I5；0.118；6级
- w1d #5：u_frontend/f1_pc_r[4]/opit_0_L6Q_perm/CLK → u_frontend/u_tage/g_pred[1].u_bank0/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_tage/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/ADB[8]；0.118；7级
- w1d #6：g_single.u_backend/g_fpu.u_fpu/u_arith/u_product/u_tail/u_apm/gopapm/CLK → g_single.u_backend/g_fpu.u_fpu/u_arith/t2_shift_r[3]/opit_0_L6Q_perm/I5；0.135；6级
- w1d #7：g_single.u_backend/redir_valid_r/opit_0_inv_L6QL5Q1_perm/CLK → g_single.u_backend/g_fpu.u_fpu/g_double.u_arith64/h1_mc_r[5]/opit_0/CE；0.139；3级
- w1d #8：g_single.u_backend/redir_valid_r/opit_0_inv_L6QL5Q1_perm/CLK → g_single.u_backend/g_fpu.u_fpu/g_double.u_arith64/h1_mc_r[14]/opit_0/CE；0.139；3级
- w1d #9：g_single.u_backend/g_fpu.u_fpu/g_double.u_arith64/t2_shift_r[1]/opit_0_L6Q_perm/CLK → g_single.u_backend/g_fpu.u_fpu/g_double.u_arith64/t3_sticky_r/opit_0_L6Q_perm/I5；0.141；7级
- w1d #10：g_single.u_backend/g_fpu.u_fpu/wait_r/opit_0_inv_L6Q_perm/CLK → g_single.u_backend/de_op1_r[23]/opit_0_L6Q_perm/CE；0.144；4级
- w2d #1：g_dual.u_ib/h0_r[19]/opit_0_L6Q_perm/CLK → u_dcache/g_way[1].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dtag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/ADB[12]；-0.239；9级
- w2d #2：g_dual.u_ib/h0_r[19]/opit_0_L6Q_perm/CLK → u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k_inv/ADB[13]；-0.235；9级
- w2d #3：g_dual.u_ib/h0_r[19]/opit_0_L6Q_perm/CLK → u_dcache/g_way[1].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dtag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/ADB[8]；-0.180；8级
- w2d #4：g_dual.u_ib/h0_r[19]/opit_0_L6Q_perm/CLK → u_dcache/g_way[0].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dtag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/ADB[8]；-0.163；8级
- w2d #5：g_dual.u_ib/h0_r[19]/opit_0_L6Q_perm/CLK → u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k_inv/ADB[12]；-0.162；9级
- w2d #6：g_dual.u_ib/h0_r[19]/opit_0_L6Q_perm/CLK → u_dcache/g_way[0].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dtag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/ADB[11]；-0.150；9级
- w2d #7：g_dual.u_backend/g_fpu.u_fpu/g_double.u_arith64/t3_sig_r[8]/opit_0_L6QL5Q_perm/CLK → g_dual.u_backend/g_fpu.u_fpu/fwb_data_r[31:0]_1[13]/opit_0_L6Q_perm/I3；-0.130；21级
- w2d #8：g_dual.u_backend/g_fpu.u_fpu/m_a_r[3]/opit_0_L6Q_perm/CLK → g_dual.u_backend/g_fpu.u_fpu/u_arith/w_big_r[19]/opit_0_L6Q_perm/I2；-0.128；12级
- w2d #9：g_dual.u_backend/g_fpu.u_fpu/g_double.u_arith64/t3_sig_r[8]/opit_0_L6QL5Q_perm/CLK → g_dual.u_backend/g_fpu.u_fpu/fwb_data_r[31:0]_1[6]/opit_0_L6Q_perm/I4；-0.126；21级
- w2d #10：g_dual.u_ib/h0_r[19]/opit_0_L6Q_perm/CLK → u_dcache/g_way[1].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dtag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/ADB[11]；-0.118；9级
## 第7节路径类别

类别 | w1d最差(ns) | w2d最差(ns)
---|---|---
1 | 判断→wait=0.291；wait/conflict→后端/D$=0.144 | 判断→wait=不在最差 200 条；wait/conflict→后端/D$=不在最差 200 条
2 | RF/整数前递→操作数/store=不在最差 200 条 | RF/整数前递→操作数/store=不在最差 200 条
3 | 低字/started控制=不在最差 200 条；mw_instr→维护接收=不在最差 200 条 | 低字/started控制=不在最差 200 条；mw_instr→维护接收=不在最差 200 条
4 | APM输出→累加=不在最差 200 条；164位对齐=不在最差 200 条；加法=0.212；前导零/规格化=0.141；舍入→结果/flags=0.209 | APM输出→累加=不在最差 200 条；164位对齐=不在最差 200 条；加法=不在最差 200 条；前导零/规格化=0.129；舍入→结果/flags=-0.130
5 | S arith=0.085；D div=0.153；S/D short→M/W=0.230 | S arith=不在最差 200 条；D div=0.122；S/D short→M/W=0.037
6 | flags/提交→fflags/fs=不在最差 200 条 | flags/提交→fflags/fs=不在最差 200 条
7 | I$RAM→IB=不在最差 200 条；FP译码→D/E=不在最差 200 条 | I$RAM→IB=不在最差 200 条；FP译码→D/E=不在最差 200 条
## 模块LUT/FF与估算

PDS为含子模块的层次资源，Yosys不含子模块及分布式RAM，不能直接相减；独占值未取得。

模块 | W1估算→实测 | W2估算→实测
---|---|---
backend/2 | 1603/1386 → 9317/5123 | 3077/1906 → 10972/5599
alu | 258/0 → 383/0 | 各258/0 → 371/0；345/0
shift | 197/0 → 120/0 | 各197/0 → 121/0；148/0
zbb | 147/0 → 121/0 | 147/0 → 116/0
csr | 1214/599 → 886/590 | 1214/599 → 898/590
csr_check | 27/0 → 11/0 | 27/0 → 10/0
整数div | 710/379 → 655/380 | 710/379 → 653/380
mul | 147/69 → 85/37 | 147/69 → 118/69
cache_pma后端/前端 | 各16/0 → 10/0；4/0 | 各16/0 → 8/0；4/0
ib/2 | 458/365 → 445/361 | 768/431 → 556/427
frontend | 1109/696 → 1131/984 | 1011/698 → 1118/998
tage | 421/371 → 296/319 | 433/371 → 303/331
dcache | 2015/806 → 1282/816 | 2026/806 → 1345/816
icache | 197/124 → 77/130 | 197/124 → 87/130
cache_ctrl | 164/166 → 56/161 | 164/166 → 55/161
fpu顶层 | 974/456 → 5463/2919 | 941/456 → 5418/2919
fpu_arith32 | 1478/673 → 1251/649 | 1478/673 → 1187/649
fpu_arith64 | 3334/1631 → 2601/1647 | 3334/1631 → 2586/1647
fpu_div64 | 953/203 → 665/203 | 916/203 → 658/203
fpu_short32 | 94/0 → 6/0 | 94/0 → 6/0
fpu_short64 | 137/0 → 109/0 | 137/0 → 113/0
fpu_predecode | 20/0 → 10/0 | 各20/0 → 10/0；10/0
## 问题与偏离

- 两工程完成pnr与report_timing；w1d满足时序，w2d有50个setup违例端点（WNS -0.239 ns）；已知Flow-0048（RF IDF不受支持）及Flow-0163（驱动第4行）后流程继续，错误原文见run.log。
## 本地路径

- worktree：G:/orca/p133/EdRV32-Competition-2026；工程：G:/orca/p133/EdRV32-FPGA/w1d、w2d，均保留。
- 各工程原生完整报告在report_timing/*.rtr、device_map/*.dmr、place_route/*.prr、synthesize/*controlsets.txt；完整日志为run_full.log。
