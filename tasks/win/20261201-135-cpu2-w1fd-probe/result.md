# 卡 135 结果

- HEAD：3809a8824f96e72a579b9640208f55dc06a27560；PDS 2022.2-SP6.1，PG2L200H-6 FBB676，165 MHz（6.061 ns）；默认布局种子，一次运行。
- IP来自卡134 w1d；10种模块名、端口、位宽、深度、读延迟一致，data64 CAS_MODE=18K；S/D乘法器分别2/3颗APM。
## 汇总表

工程 | 布局WNS(ps) | WNS/TNS(ns) | setup违例端点 | WHS慢/快(ns) | 估算MHz | 核LUT/FF | 总LUT/FF | DRM/APM | CLMA/CLMS | 控制集
---|---|---|---|---|---|---|---|---|---|---
w1d | 752 | 0.127/0.000 | 0 | 0.125/0.100 | 168.5204 | 11890/7575 | 12099/8421 | 23.5/9 | 3416/1045 | 131

- 核/总DRM、APM相同；THS及hold违例端点见timing_summary.txt；相对卡134核LUT/FF变化 -53/+0。
## 最差10条setup

省略共同前缀 u_probe/u_core/；裕量单位ns。

- #1：g_single.u_backend/g_fpu.u_fpu/m_b_r[18]/opit_0_L6Q_perm/CLK → g_single.u_backend/mw_res_r[0]/opit_0_L7Q_perm/B0；0.127；10级
- #2：u_dcache/g_way[0].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dtag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB → u_dcache/rdata_r[3]/opit_0_L7Q_perm/CE；0.157；3级
- #3：u_dcache/g_way[0].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dtag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB → u_dcache/rdata_r[0]/opit_0_L7Q_perm/CE；0.172；3级
- #4：g_single.u_backend/g_fpu.u_fpu/m_b_r[18]/opit_0_L6Q_perm/CLK → g_single.u_backend/mw_res_r[4]/opit_0_L6Q_perm/I2；0.176；10级
- #5：u_dcache/g_way[0].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dtag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB → u_dcache/rdata_r[26]/opit_0_L6Q_perm/CE；0.187；3级
- #6：g_single.u_backend/wb_wen_r/opit_0/CLK → u_dcache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k_inv/CEB；0.207；8级
- #7：u_frontend/ras_r[0][13]/opit_0_L6QL5Q_perm/CLK → u_icache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k/CEB；0.224；6级
- #8：g_single.u_backend/g_fpu.u_fpu/m_b_r[18]/opit_0_L6Q_perm/CLK → g_single.u_backend/mw_res_r[31]/opit_0_L6Q_perm/I1；0.227；10级
- #9：u_dcache/g_way[0].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dtag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB → u_dcache/rdata_r[23]/opit_0_L6Q_perm/CE；0.238；3级
- #10：u_dcache/g_way[0].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dtag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB → u_dcache/rdata_r[30]/opit_0_L6Q_perm/CE；0.239；3级
## head_instr_r相关路径

类别 | 最差裕量(ns)
---|---
1 | de_op1 CE=不在最差 200 条；de_op2 CE=不在最差 200 条；其他D/E CE=0.325
2 | IB内部 CE=0.499
3 | D$ tag=不在最差 200 条；D$ data=不在最差 200 条；D$ LRU=不在最差 200 条
## 第7节路径类别

类别 | 最差裕量(ns)
---|---
1 | 判断→wait=不在最差 200 条；wait/conflict→后端/D$=0.361
2 | RF/整数前递→操作数/store=不在最差 200 条
3 | 低字/started控制=不在最差 200 条；mw_instr→维护接收=不在最差 200 条
4 | APM输出→累加=不在最差 200 条；164位对齐=不在最差 200 条；加法=不在最差 200 条；前导零/规格化=不在最差 200 条；舍入→结果/flags=不在最差 200 条
5 | S arith=0.370；FPU div=0.384；S/D short→M/W=0.127
6 | flags/提交→fflags/fs=不在最差 200 条
7 | I$RAM→IB=不在最差 200 条；FP译码→D/E=不在最差 200 条
## 模块LUT/FF与估算

PDS为含子模块的层次资源，Yosys不含子模块及分布式RAM，不能直接相减；独占值未取得。

模块 | 估算LUT/FF | 实测LUT/FF
---|---|---
backend | 1545/1386 | 8860/5123
alu | 258/0 | 379/0
shift | 197/0 | 115/0
zbb | 147/0 | 122/0
csr | 1214/599 | 874/590
csr_check | 27/0 | 11/0
整数div | 710/379 | 655/380
mul | 147/69 | 84/37
cache_pma后端/前端 | 各16/0 | 11/0；4/0
ib | 458/365 | 446/361
frontend | 1109/696 | 1140/984
tage | 421/371 | 300/319
dcache | 2015/806 | 1311/816
icache | 197/124 | 77/130
cache_ctrl | 164/166 | 56/161
fpu顶层 | 973/456 | 5019/2919
fpu_arith32 | 1391/673 | 1132/649
fpu_arith64 | 2725/1631 | 2255/1647
fpu_div64 | 916/203 | 664/203
fpu_short32 | 94/0 | 7/0
fpu_short64 | 137/0 | 104/0
fpu_predecode | 20/0 | 6/0
## 问题与偏离

- 工程完成pnr及report_timing，时序通过，setup违例端点0个；已知Flow-0048（RF IDF不受支持）及Flow-0163（驱动第4行）后流程继续，错误原文见run.log。
## 本地路径

- worktree：G:/orca/p135/EdRV32-Competition-2026；工程：G:/orca/p135/EdRV32-FPGA/w1d，均保留。
- 原生完整报告在工程report_timing/*.rtr、device_map/*.dmr、place_route/*.prr、synthesize/*controlsets.txt；完整日志为run_full.log。
- 复现命令：pds_shell.exe -file G:/orca/p135/EdRV32-FPGA/w1d/run.tcl -work_dir G:/orca/p135/EdRV32-FPGA/w1d -project_name w1d
