# 卡 155 结果
- HEAD：3d45c80ebc7743d0a0775ac6dabc0a95fdfbd67e；PDS 2022.2-SP6.1；六配置均完成比特流，未下载上板。
- 16 个 IP：按厂商库模板重建；10 个 CPU IP 参数逐项匹配卡 144 对应 W1/W2 原生记录；DDR 使用仓库 IDF，其余按 fpga/ip 规格。模块及端口/位宽/深度/读延迟核对见各工程 ip.txt。
- PLL 实际 150.000 MHz，VCO 843.750 MHz，I=1、M=2、F=15.625、O0=5.625；INTERNAL_FB=CLKOUTF；单独生成 0 错误/0 警告，只有 clkin1/clkout0/lock。
## 比特流位置
配置 | .sbit 路径 | 工程目录
---|---|---
w1_none | G:/orca/p155/bitstreams/min_soc_w1_none.sbit | G:/orca/p155/EdRV32-FPGA/w1n
w1_f | G:/orca/p155/bitstreams/min_soc_w1_f.sbit | G:/orca/p155/EdRV32-FPGA/w1f
w1_fd | G:/orca/p155/bitstreams/min_soc_w1_fd.sbit | G:/orca/p155/EdRV32-FPGA/w1d
w2_none | G:/orca/p155/bitstreams/min_soc_w2_none.sbit | G:/orca/p155/EdRV32-FPGA/w2n
w2_f | G:/orca/p155/bitstreams/min_soc_w2_f.sbit | G:/orca/p155/EdRV32-FPGA/w2f
w2_fd | G:/orca/p155/bitstreams/min_soc_w2_fd.sbit | G:/orca/p155/EdRV32-FPGA/w2d
## 汇总表
时序单位 ns；setup 为 Slow Corner，WHS 为 Fast Corner；违例端点按 sys/mem 的 setup、hold 分列。总 LUT/FF、DRM/APM 采用综合报告原文总数，CLMA/CLMS 采用布局布线报告；不混算。
工程 | sys WNS/TNS | mem WNS/TNS | WHS sys/mem | setup违例 sys/mem；hold违例 sys/mem | sys估算MHz | 总LUT/FF | DRM/APM | u_core LUT/FF | CLMA/CLMS
---|---|---|---|---|---|---|---|---|---
w1n | -0.097/-0.181 | 0.719/0.000 | 0.101/0.101 | 4/0；0/0 | 147.8487 | 14867/13528 | 64.0/4.00 | 未取得 | 4402/1395
w1f | -0.274/-2.723 | 0.839/0.000 | 0.100/0.100 | 40/0；0/0 | 144.0780 | 16835/14567 | 64.0/6.00 | 未取得 | 5028/1479
w1d | -0.135/-1.046 | 0.739/0.000 | 0.100/0.100 | 29/0；0/0 | 147.0226 | 19934/16458 | 64.0/9.00 | 未取得 | 5637/1839
w2n | -0.220/-3.146 | 1.153/0.000 | 0.101/0.100 | 39/0；0/0 | 145.2078 | 16857/14057 | 65.0/4.00 | 未取得 | 5078/1480
w2f | -0.371/-4.837 | 0.889/0.000 | 0.100/0.100 | 38/0；0/0 | 142.0919 | 18757/15103 | 65.0/6.00 | 未取得 | 5470/1603
w2d | -0.222/-1.437 | 0.749/0.000 | 0.100/0.100 | 17/0；0/0 | 145.1657 | 21912/16995 | 65.0/9.00 | 未取得 | 5980/1964
## 每个工程 clk_sys 最差 5 条 setup
起点→终点、裕量与逻辑级数均摘自原生 report_timing 报告。
### w1n
- u_board/u_soc/u_sys/u_sram/u_memory/u_ip/U_ipml_spram_ip_ram_sram128/ADDR_LOOP[8].DATA_LOOP[3].U_GTP_DRM18K/gopdrm_18k/CLKA -> u_board/u_soc/u_cpu/u_dcache/dev_rdata_r[21]/opit_0_L6Q_perm/I0 | -0.097 ns | levels 5
- u_board/u_soc/u_sys/u_sram/u_memory/u_ip/U_ipml_spram_ip_ram_sram128/ADDR_LOOP[13].DATA_LOOP[1].U_GTP_DRM18K/gopdrm_18k/CLKA -> u_board/u_soc/u_cpu/u_icache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k_inv/DA[9] | -0.038 ns | levels 2
- u_board/u_soc/u_sys/u_sram/u_memory/u_ip/U_ipml_spram_ip_ram_sram128/ADDR_LOOP[15].DATA_LOOP[3].U_GTP_DRM18K/gopdrm_18k/CLKA -> u_board/u_soc/u_cpu/u_dcache/dev_rdata_r[8]/opit_0_L6Q_perm/I3 | -0.024 ns | levels 4
- u_board/u_soc/u_sys/u_sram/u_memory/u_ip/U_ipml_spram_ip_ram_sram128/ADDR_LOOP[15].DATA_LOOP[3].U_GTP_DRM18K/gopdrm_18k/CLKA -> u_board/u_soc/u_cpu/u_icache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k/DA[11] | -0.022 ns | levels 2
- u_board/u_soc/u_sys/u_rom/u_memory/u_ip/U_ipm2l_rom_ip_rom_boot/U_ipm2l_spram/ADDR_LOOP[0].DATA_LOOP[4].U_GTP_DRM18K/gopdrm_18k/CLKA -> u_board/u_soc/u_cpu/u_icache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k_inv/DA[5] | 0.006 ns | levels 1
### w1f
- u_board/u_soc/u_sys/u_sram/u_memory/u_ip/U_ipml_spram_ip_ram_sram128/ADDR_LOOP[13].DATA_LOOP[0].U_GTP_DRM18K/gopdrm_18k/CLKA -> u_board/u_soc/u_cpu/u_dcache/dev_rdata_r[27]/opit_0_L6Q_perm/I4 | -0.274 ns | levels 5
- u_board/u_soc/u_sys/u_sram/u_memory/u_ip/U_ipml_spram_ip_ram_sram128/ADDR_LOOP[13].DATA_LOOP[0].U_GTP_DRM18K/gopdrm_18k/CLKA -> u_board/u_soc/u_cpu/u_dcache/dev_rdata_r[19]/opit_0_L6Q_perm/I2 | -0.186 ns | levels 5
- u_board/u_soc/u_sys/u_sram/u_memory/u_ip/U_ipml_spram_ip_ram_sram128/ADDR_LOOP[13].DATA_LOOP[0].U_GTP_DRM18K/gopdrm_18k/CLKA -> u_board/u_soc/u_cpu/u_dcache/dev_rdata_r[21]/opit_0_L6Q_perm/I2 | -0.186 ns | levels 5
- u_board/u_soc/u_sys/u_sram/u_memory/u_ip/U_ipml_spram_ip_ram_sram128/ADDR_LOOP[13].DATA_LOOP[0].U_GTP_DRM18K/gopdrm_18k/CLKA -> u_board/u_soc/u_cpu/u_dcache/dev_rdata_r[16]/opit_0_L6Q_perm/I2 | -0.169 ns | levels 5
- u_board/u_soc/u_cpu/u_frontend/f1_pc_r[7]/opit_0_AQ_perm/CLK -> u_board/u_soc/u_cpu/u_icache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k/CEB | -0.147 ns | levels 6
### w1d
- u_board/u_soc/u_cpu/u_dcache/g_way[1].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_tag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB -> u_board/u_soc/u_cpu/g_single.u_backend/em_res_r[11]/opit_0/D | -0.135 ns | levels 5
- u_board/u_soc/u_sys/u_sram/u_memory/u_ip/U_ipml_spram_ip_ram_sram128/ADDR_LOOP[13].DATA_LOOP[0].U_GTP_DRM18K/gopdrm_18k/CLKA -> u_board/u_soc/u_cpu/u_dcache/N2299_11[0]_1/gateop_perm/I1 | -0.128 ns | levels 4
- u_board/u_soc/u_cpu/u_dcache/g_way[1].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_tag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB -> u_board/u_soc/u_cpu/g_single.u_backend/em_res_r[13]/opit_0/D | -0.095 ns | levels 5
- u_board/u_soc/u_cpu/u_dcache/g_way[1].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_tag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB -> u_board/u_soc/u_cpu/g_single.u_backend/em_res_r[2]/opit_0/D | -0.091 ns | levels 4
- u_board/u_soc/u_cpu/u_dcache/g_way[1].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_tag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB -> u_board/u_soc/u_cpu/g_single.u_backend/em_res_r[12]/opit_0/D | -0.081 ns | levels 5
### w2n
- u_board/u_soc/u_sys/u_sram/u_memory/u_ip/U_ipml_spram_ip_ram_sram128/ADDR_LOOP[8].DATA_LOOP[0].U_GTP_DRM18K/gopdrm_18k/CLKA -> u_board/u_soc/u_cpu/u_dcache/dev_rdata_r[17]/opit_0_L6Q_perm/I1 | -0.220 ns | levels 5
- u_board/u_soc/u_sys/u_sram/u_memory/u_ip/U_ipml_spram_ip_ram_sram128/ADDR_LOOP[8].DATA_LOOP[0].U_GTP_DRM18K/gopdrm_18k/CLKA -> u_board/u_soc/u_cpu/u_dcache/dev_rdata_r[31]/opit_0_L6Q_perm/I2 | -0.192 ns | levels 5
- u_board/u_soc/u_sys/u_sram/u_memory/u_ip/U_ipml_spram_ip_ram_sram128/ADDR_LOOP[8].DATA_LOOP[0].U_GTP_DRM18K/gopdrm_18k/CLKA -> u_board/u_soc/u_cpu/u_dcache/dev_rdata_r[23]/opit_0_L6Q_perm/I2 | -0.191 ns | levels 5
- u_board/u_soc/u_sys/u_sram/u_memory/u_ip/U_ipml_spram_ip_ram_sram128/ADDR_LOOP[12].DATA_LOOP[0].U_GTP_DRM18K/gopdrm_18k/CLKA -> u_board/u_soc/u_cpu/u_dcache/dev_rdata_r[12]/opit_0_L6Q_perm/I0 | -0.170 ns | levels 4
- u_board/u_soc/u_sys/u_sram/u_memory/u_ip/U_ipml_spram_ip_ram_sram128/ADDR_LOOP[8].DATA_LOOP[0].U_GTP_DRM18K/gopdrm_18k/CLKA -> u_board/u_soc/u_cpu/u_dcache/dev_rdata_r[21]/opit_0_L6Q_perm/I2 | -0.170 ns | levels 5
### w2f
- u_board/u_soc/u_sys/u_sram/u_memory/u_ip/U_ipml_spram_ip_ram_sram128/ADDR_LOOP[3].DATA_LOOP[2].U_GTP_DRM18K/gopdrm_18k/CLKA -> u_board/u_soc/u_cpu/u_dcache/dev_rdata_r[12]/opit_0_L6Q_perm/I2 | -0.371 ns | levels 3
- u_board/u_soc/u_sys/u_sram/u_memory/u_ip/U_ipml_spram_ip_ram_sram128/ADDR_LOOP[15].DATA_LOOP[3].U_GTP_DRM18K/gopdrm_18k/CLKA -> u_board/u_soc/u_cpu/u_dcache/dev_rdata_r[10]/opit_0_L7Q_perm/B4 | -0.350 ns | levels 4
- u_board/u_soc/u_sys/u_sram/u_memory/u_ip/U_ipml_spram_ip_ram_sram128/ADDR_LOOP[3].DATA_LOOP[2].U_GTP_DRM18K/gopdrm_18k/CLKA -> u_board/u_soc/u_cpu/u_dcache/N868_4_98[4]/gateop_perm/I4 | -0.322 ns | levels 2
- u_board/u_soc/u_sys/u_sram/u_memory/u_ip/U_ipml_spram_ip_ram_sram128/ADDR_LOOP[13].DATA_LOOP[2].U_GTP_DRM18K/gopdrm_18k/CLKA -> u_board/u_soc/u_cpu/u_dcache/dev_rdata_r[12]/opit_0_L6Q_perm/I5 | -0.255 ns | levels 4
- u_board/u_soc/u_sys/u_sram/u_memory/u_ip/U_ipml_spram_ip_ram_sram128/ADDR_LOOP[3].DATA_LOOP[2].U_GTP_DRM18K/gopdrm_18k/CLKA -> u_board/u_soc/u_cpu/u_dcache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k/DA[13] | -0.213 ns | levels 2
### w2d
- u_board/u_soc/u_sys/u_sram/u_memory/u_ip/U_ipml_spram_ip_ram_sram128/ADDR_LOOP[15].DATA_LOOP[3].U_GTP_DRM18K/gopdrm_18k/CLKA -> u_board/u_soc/u_cpu/u_icache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k/DA[9] | -0.222 ns | levels 2
- u_board/u_soc/u_sys/u_sram/u_memory/u_ip/U_ipml_spram_ip_ram_sram128/ADDR_LOOP[15].DATA_LOOP[3].U_GTP_DRM18K/gopdrm_18k/CLKA -> u_board/u_soc/u_cpu/u_icache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k/DA[9] | -0.191 ns | levels 2
- u_board/u_soc/u_sys/u_sram/u_memory/u_ip/U_ipml_spram_ip_ram_sram128/ADDR_LOOP[15].DATA_LOOP[3].U_GTP_DRM18K/gopdrm_18k/CLKA -> u_board/u_soc/u_cpu/u_icache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k/DA[15] | -0.147 ns | levels 2
- u_board/u_soc/u_sys/u_sram/u_memory/u_ip/U_ipml_spram_ip_ram_sram128/ADDR_LOOP[15].DATA_LOOP[3].U_GTP_DRM18K/gopdrm_18k/CLKA -> u_board/u_soc/u_cpu/u_icache/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k_inv/DA[9] | -0.145 ns | levels 2
- u_board/u_soc/u_sys/u_sram/u_memory/u_ip/U_ipml_spram_ip_ram_sram128/ADDR_LOOP[15].DATA_LOOP[3].U_GTP_DRM18K/gopdrm_18k/CLKA -> u_board/u_soc/u_cpu/u_icache/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k_inv/DA[9] | -0.141 ns | levels 2
## 各阶段用时
工程 | compile/synthesize/dev_map/pnr/report_timing/gen_bit_stream（秒）
---|---
w1n | 67 / 121 / 27 / 367 / 56 / 56
w1f | 68 / 131 / 28 / 404 / 58 / 53
w1d | 73 / 153 / 33 / 506 / 55 / 55
w2n | 77 / 127 / 27 / 484 / 61 / 55
w2f | 78 / 140 / 27 / 565 / 54 / 54
w2d | 79 / 155 / 31 / 546 / 58 / 56
## 问题与偏离
- 六工程 clk_sys setup 均有违例，照常生成比特流；clk_mem 和 hold 结果见表及原生 timing_summary.txt。
- 用户暂停后全部 PDS 已停止；原 p155 目录后被其他会话删除。经协调者授权从同一提交重建、复用已验证的 PDS PLL 计算值，再次单独验证 PLL 后运行。
- 来源工程已清理，协调者授权以厂商模板重建 IDF；全部六套 16 个 IDF 已备份 artifacts/idf/。未修改 RTL、约束、流程脚本或包装模块。
- 原生流程未输出完整分层 LUT/FF 统计，u_core 及 u_soc/u_cpu、u_sys、u_mem、DDR 总资源标为未取得；resource_hier.txt 保留原生分实例 APM/DRM/分布式 RAM 映射。GUI 截图未取得（使用无界面生成）。
## 本地路径
- worktree：G:/orca/p155/EdRV32-Competition-2026；工程：G:/orca/p155/EdRV32-FPGA；比特流：G:/orca/p155/bitstreams；各工程 run_full.log 保留。
- 上板测试由用户按 task.md 第 10 节执行；本卡未下载。


## W1/NONE r2 ??????2026-12-04?

- ??? w1n????????????????? min_soc_w1_none.sbit ???
- ????? 89ed94be/cd39b9bc ?? 15 ?? DDR IP ? IDF????????????? SP6.1 ??????? true/false?GUI DDR IDF ????? 1.10??????
- ?? PLL ?????? 1.4?????????? 1.5?I=1?M=2?F=15.625?O0=5.625?VCO=843.75 MHz???=150 MHz???? clkin1/clkout0/lock?
- PLL ?? advancedPage ? STATIC_FRAC ????? 5????????? 16 IP ??? generate.log ?? 0 error(s), 0 warning(s)?? 1051?unset?unknown?not set ?????????????? artifacts/ip.txt?
- ??????? ROM ? 4 ??SRAM ? 32 ? GTP_DRM36K_E1??? INIT_00..INIT_7F ? x/z??? 2048 ? 16 ???????? .dat ??????? 73,728 ?????????? 0?1 ???????????????????? artifacts/init_r2.txt?
- ????ROM/SRAM ???? 36K ??????? IDF ? CAS_MODE=18K?ROM ???? 8 ? 8 ? DRM???? 4 ????? x?r2 ?????? .dat ?????
- ???python G:/orca/p155/generate_r2.py?16 IP?????PLL????? ip_generate.exe -i G:/orca/p155/EdRV32-FPGA/w1n/ipcore/ip_pll_cpu150/ip_pll_cpu150.idf?python G:/orca/p155/check_all_ip_r2.py?python G:/orca/p155/run_r2.py w1n?
- ?? driver_r2.tcl ?? flow_board_min.tcl ??? flow_board_min_r2.tcl??????????? add_design?synthesize ??? python G:/orca/p155/verify_init_r2.py?????? dev_map/pnr/report_timing/gen_bit_stream??? fpga/scripts ????
- ????? 0????? All Constraints Met?clk_sys setup WNS/TNS=0.022/0 ns?hold WHS/THS=0.145/0 ns?clk_mem setup WNS/TNS=0.795/0 ns?hold WHS/THS=0.144/0 ns?
- ??? G:/orca/p155/bitstreams/min_soc_w1_none_r2.sbit?9,188,552 ?????? 2026-12-04 00:04:10????? w1n/run_full_r2.log????????????? w1n/synthesize ? w1n/report_timing?
- ??????add_design IDF ?? Flow-0048 ? Flow-0163???????????????????????????? IP ???????????????? PLL ????????????????
- ??????????? r2 ???

## 第 3 轮
- Source HEAD: eb45e3c6341656f72fd53d657ea3d37191fb1ab7; rebased onto f51394f1003e7d27b8bb59084a6d7dde71cd812f.
- Preserved existing uncommitted round 2 results in a commit before rebase; no RTL, constraints or repository scripts changed.
- All 16 IPs regenerated from round 2 w1n IDFs; only SRAM INIT_FILE varies per configuration; IDFs archived under artifacts/r3/idf.
- ROM 2048 and SRAM 16384 64-bit words compared exhaustively against synthesis DRM INIT data: PASS, including first four words and midpoint.
- PLL: 150 MHz, VCO 843.75 MHz, I=1 M=2 F=15.625 O0=5.625.
Project | Bitstream | sys WNS/TNS ns | mem WNS/TNS ns | sys/mem estimated MHz | LUT/FF/DRM | Init
---|---|---|---|---|---|---
w1n | G:/orca/p155/bitstreams/min_soc_w1_none_r3.sbit | 0.010/0.000 | 0.939/0.000 | 150.2255/141.6230 | 14757/13526/64.0 | PASS
w1f | G:/orca/p155/bitstreams/min_soc_w1_f_r3.sbit | 0.063/0.000 | 0.794/0.000 | 151.4313/138.7732 | 16728/14566/64.0 | PASS
w1d | G:/orca/p155/bitstreams/min_soc_w1_fd_r3.sbit | -0.073/-0.277 | 0.611/0.000 | 148.3753/135.3363 | 19750/16461/64.0 | PASS
w2n | G:/orca/p155/bitstreams/min_soc_w2_none_r3.sbit | 0.018/0.000 | 0.945/0.000 | 150.4063/141.7434 | 16792/14056/65.0 | PASS
w2f | G:/orca/p155/bitstreams/min_soc_w2_f_r3.sbit | 0.007/0.000 | 1.042/0.000 | 150.1578/143.7195 | 18656/15101/65.0 | PASS
w2d | G:/orca/p155/bitstreams/min_soc_w2_fd_r3.sbit | -0.173/-0.699 | 0.800/0.000 | 146.2057/138.8889 | 21739/16993/65.0 | PASS
- Native hierarchy LUT/FF totals and control set counts: unavailable; native per-instance APM/DRM/distributed RAM mappings retained in resource_hier.txt. Timing violations, if any, are retained in the table and timing_summary.txt.
- Board instructions updated locally for _r3 bitstreams, W2 ~11 s / W1 ~17 s CoreMark, and RUN/details/time_us/TEST output. No board download performed.
- Stage times and detailed timing/resource/IP reports: artifacts/r3/<project>/.
