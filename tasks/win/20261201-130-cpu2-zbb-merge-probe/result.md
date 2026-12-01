# 卡 130 结果
- 按协调者缩减范围：w1k_s0已取消且未启动，不再重跑；36K版不采用。仅指定4工程整理完整setup/资源产物和路径类别，其他只新整理timing_summary；缩减前已生成的产物直接保留提交。
- 输入HEAD（两worktree）：957189fa546828acc1fa8e9a87fc1a93aba22406；新RTL最后提交66020986；PDS2022.2-SP6.1 build138931，PG2L200H-6 FBB676，FPU=NONE，约束6.061 ns。
- p130b按任务卡checkout 1390d23c0的rtl/cpu2及rtl/filelists/cpu2.f；git status：M  rtl/cpu2/edrv32_cpu2_alu.v；M  rtl/cpu2/edrv32_cpu2_backend.v；M  rtl/cpu2/edrv32_cpu2_backend2.v；M  rtl/cpu2/edrv32_cpu2_csr.v；M  rtl/cpu2/edrv32_cpu2_ib2.v；M  rtl/cpu2/edrv32_cpu2_top.v；M  rtl/filelists/cpu2.f；原文见artifacts/baseline_status.txt，基线worktree不提交。
- pnr -help只列-gplace_seed integer_number，取值范围及默认值均未取得；0/1/2本轮均被pnr接受。默认0来自任务卡所引PDS手册及脚本注释，不是本次help实测；原文见artifacts/pnr_help.txt。
- 10种IP由卡129正式版对应配置工程复制，重新生成后核对模块名、端口、宽度、深度、byte enable及读延迟；36K版仅改data64的CAS_MODE。4个36K工程预生成均为GTP_DRM36K_E1×4、ADDR_LOOP=1、DATA_LOOP=4、DRM=4；参数/端口和读延迟不变，符合期望，无地址分区。原生生成文件保留在对应本地工程。
## 汇总（布局WNS原文单位ps，最终时序单位ns，频率MHz；资源为LUT/FF）
| 工程 | 布局WNS ps | WNS | TNS | setup违例端点 | WHS slow/fast | 估算MHz | u_core LUT/FF | 总LUT/FF | DRM/APM |
|---|---:|---:|---:|---:|---|---:|---|---|---|
| w2_s0 | 281 | 0.026 | 0.000 | 0 | 0.148/0.101 | 165.7001 | 8732/5316 | 8964/6162 | 24.5/4 |
| w2_s1 | -10 | 0.049 | 0.000 | 0 | 0.143/0.100 | 166.3340 | 8732/5316 | 8964/6162 | 24.5/4 |
| w2_s2 | 171 | -0.009 | -0.009 | 1 | 0.107/0.104 | 164.7446 | 8732/5316 | 8964/6162 | 24.5/4 |
| w2k_s0 | 288 | -0.013 | -0.017 | 2 | 0.145/0.101 | 164.6362 | 8759/5315 | 8991/6161 | 24.5/4 |
| w2k_s1 | 132 | -0.429 | -6.853 | 49 | 0.142/0.101 | 154.0832 | 8759/5315 | 8991/6161 | 24.5/4 |
| w2k_s2 | 628 | 0.124 | 0.000 | 0 | 0.150/0.101 | 168.4352 | 8759/5315 | 8991/6161 | 24.5/4 |
| base_s0 | 392 | -0.029 | -0.029 | 1 | 0.143/0.102 | 164.2036 | 8665/5307 | 8899/6153 | 24.5/4 |
| base_s1 | 323 | 0.016 | 0.000 | 0 | 0.141/0.101 | 165.4260 | 8665/5307 | 8899/6153 | 24.5/4 |
| base_s2 | 436 | 0.074 | 0.000 | 0 | 0.146/0.101 | 167.0286 | 8665/5307 | 8899/6153 | 24.5/4 |
| w1_s0 | 457 | 0.133 | 0.000 | 0 | 0.133/0.100 | 168.6910 | 6971/4766 | 7172/5612 | 23.5/4 |
| w1k_s0 | 已取消（未启动） | — | — | — | — | — | — | — | — |
- 不再要求hold/clm/stages/ip_data64；已生成文件保留。w2k_*只留原结果及原任务要求的三种子统计，不做额外路径或模块分析。
- 各工程timing_summary.txt保留完整时序原文；resource_summary只要求指定4工程，既有文件保留。CLM的u_core占用未取得；仅缩减前已生成的clm.txt含P&R总CLMA/CLMS和综合控制集，未为其余工程补做。
## W2种子波动（原生WNS的顺序统计，不拟合频率）
| 组 | 最小WNS ns | 中位WNS ns | 最大WNS ns |
|---|---:|---:|---:|
| 新18K | -0.009 | 0.026 | 0.049 |
| 新36K | -0.429 | -0.013 | 0.124 |
| 基线18K | -0.029 | 0.016 | 0.074 |
- base_s0与卡129正式W2的WNS -0.029 ns、u_core8665/5307：相同。
- 新18K与基线的WNS中位数分别为0.026和0.016 ns，仅描述本轮3个种子，不外推为稳定改善；36K版按协调者要求不采用。
## 每工程最差5条setup（起点→终点，裕量ns/级数）
别名：B2=u_core/g_dual.u_backend；B1=u_core/g_single.u_backend；I2=u_core/g_dual.u_ib；I1=u_core/g_single.u_ib；D=u_core/u_dcache；F=u_core/u_frontend；C=u_core/u_cache_ctrl；完整原生名见指定4工程的setup_top5.txt/setup_top200.txt，其他工程按缩减范围未整理。
| 工程 | 最差5条（按裕量） |
|---|---|
| w2_s0 | 1) `F/btb_valid_r[49]/opit_0_inv_L6Q_perm/CLK`→`F/ras_wa_data_r[31:0]_2[8]/opit_0_L6Q_perm/RS` 0.026/7<br>2) `F/btb_valid_r[49]/opit_0_inv_L6Q_perm/CLK`→`F/ras_wa_data_r[31:0]_2[15]/opit_0_L6Q_perm/RS` 0.026/7<br>3) `F/btb_valid_r[49]/opit_0_inv_L6Q_perm/CLK`→`F/ras_wa_data_r[31:0]_2[16]/opit_0_L6Q_perm/RS` 0.026/7<br>4) `D/g_way[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k_inv/CLKB`→`B2/mw0_res_r[17]/opit_0_L6Q_perm/I2` 0.045/4<br>5) `F/btb_valid_r[49]/opit_0_inv_L6Q_perm/CLK`→`F/ras_wa_data_r[31:0]_2[11]/opit_0_L6Q_perm/RS` 0.055/7 |
| w2_s1 | 1) `I2/h0_r[24]/opit_0_L6Q_perm/CLK`→`B2/de0_op2_r[10]/opit_0_L6Q_perm/I3` 0.049/5<br>2) `F/u_tage/u_base0/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_base/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB`→`F/ras_wa_data_r[31:0]_2[20]/opit_0_L6Q_perm/RS` 0.051/4<br>3) `B2/em1_rd_r[1]/opit_0/CLK`→`D/g_way[0].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k/CEB` 0.083/9<br>4) `B2/de0_sel2_r_reg[0]/opit_0_inv_L6Q_perm/CLK`→`B2/u_mul/N18/gopapm/Y[5]` 0.137/3<br>5) `B2/em1_fwd_r[24]/opit_0_AQ_perm/CLK`→`B2/em0_res_r[29]/opit_0/D` 0.146/6 |
| w2_s2 | 1) `D/sq_count_r[2]/opit_0_inv_L6Q_perm/CLK`→`B2/u_csr/instret_r[60]/opit_0_inv_AQ_perm/CIN` -0.009/18<br>2) `D/g_way[1].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dtag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB`→`B2/em0_res_r[24]/opit_0/D` 0.071/6<br>3) `D/e_fresh_r/opit_0_inv_L6QL5Q1_perm/CLK`→`I2/fifo_r_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_0/ram32x2d/WE` 0.077/6<br>4) `D/e_fresh_r/opit_0_inv_L6QL5Q1_perm/CLK`→`I2/fifo_r_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_1_0/ram32x2d/WE` 0.077/6<br>5) `D/sq_count_r[2]/opit_0_inv_L6Q_perm/CLK`→`B2/u_csr/instret_r[56]/opit_0_inv_AQ_perm/CIN` 0.079/17 |
| w2k_s0 | 未取得（按缩减范围未整理） |
| w2k_s1 | 未取得（按缩减范围未整理） |
| w2k_s2 | 未取得（按缩减范围未整理） |
| base_s0 | 未取得（按缩减范围未整理） |
| base_s1 | 未取得（按缩减范围未整理） |
| base_s2 | 未取得（按缩减范围未整理） |
| w1_s0 | 1) `C/maint_size_o[4]/opit_0/CLK`→`D/maint_count_r[8]/opit_0_L6Q_perm/I0` 0.133/15<br>2) `C/maint_size_o[4]/opit_0/CLK`→`D/maint_count_r[6]/opit_0_L6Q_perm/I5` 0.134/14<br>3) `C/maint_size_o[4]/opit_0/CLK`→`D/maint_count_r[7]/opit_0_L6Q_perm/I4` 0.169/15<br>4) `C/maint_size_o[4]/opit_0/CLK`→`D/maint_count_r[5]/opit_0_L6Q_perm/I4` 0.176/14<br>5) `C/maint_size_o[4]/opit_0/CLK`→`D/maint_count_r[4]/opit_0_L6Q_perm/I3` 0.195/14 |
## 第7节路径类别追踪（对应工程最差200条；未出现不代表路径不存在或已满足时序）
RAM类别按原生D$ data64/dtag实例识别；移位类按起止寄存器匹配，u_zbb类额外要求中间节点/终点属于u_zbb；展开的多起点/多终点分别列示。
| 路径类别 | w2_s0 | w2_s1 | w2_s2 | w1_s0 |
|---|---|---|---|---|
| `de0_sel1_r`→`em0_res_r` | 不在最差 200 条 | 不在最差 200 条 | 0.139 | — |
| `de0_sel1_r`→`em0_fwd_r` | 不在最差 200 条 | 不在最差 200 条 | 不在最差 200 条 | — |
| `em0_fwd_r`→`em0_res_r` | 不在最差 200 条 | 0.220 | 0.207 | — |
| `em0_fwd_r`→`em0_fwd_r` | 不在最差 200 条 | 不在最差 200 条 | 不在最差 200 条 | — |
| `mw1_valid_r`→`redir_pc_r` | 不在最差 200 条 | 不在最差 200 条 | 不在最差 200 条 | — |
| `mw1_valid_r`→`hpm_count_r` | 不在最差 200 条 | 不在最差 200 条 | 不在最差 200 条 | — |
| `mw1_valid_r`→`cycle_r` | 不在最差 200 条 | 不在最差 200 条 | 不在最差 200 条 | — |
| `de0_sel2_r`→`em_tval_r` | 不在最差 200 条 | 不在最差 200 条 | 不在最差 200 条 | — |
| `de1_sel2_r`→`em_tval_r` | 不在最差 200 条 | 不在最差 200 条 | 不在最差 200 条 | — |
| `em1_rd_r`→`数据RAM` | 不在最差 200 条 | 0.083 | 不在最差 200 条 | — |
| `h1_r`→`数据RAM` | 不在最差 200 条 | 不在最差 200 条 | 0.335 | — |
| `em0_res_r`→`mw0_res_r/u_zbb` | 0.285 | 0.216 | 不在最差 200 条 | — |
| `数据或tagRAM`→`em0_res_r` | 0.129 | 0.254 | 0.071 | — |
| `数据或tagRAM`→`mw0_res_r` | 0.045 | 0.303 | 0.227 | — |
| `数据或tagRAM`→`em_res_r` | — | — | — | 0.362 |
| `数据或tagRAM`→`mw_res_r` | — | — | — | 0.274 |
## 种子0模块资源与Yosys（LUT/FF；PDS层次含子模块，独占值未取得，不通过减法推算）
| 模块 | W2新Yosys | W2基线Yosys | W1新Yosys | w2_s0 | w2k_s0 | base_s0 | w1_s0 | w1k_s0 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| backend | 2992/1861 | 2924/1854 | 1371/1341 | 5395/2667 | 未取得（不再整理） | 未取得（不再整理） | 3726/2191 | 已取消 |
| alu（各） | 258/0 | 539/0 | 258/0 | 374/0；342/0 | 未取得（不再整理） | 未取得（不再整理） | 382/0 | 已取消 |
| shift（各） | 197/0 | — | 197/0 | 124/0；145/0 | 未取得（不再整理） | 未取得（不再整理） | 121/0 | 已取消 |
| zbb | 147/0 | — | 147/0 | 89/0 | 未取得（不再整理） | 未取得（不再整理） | 100/0 | 已取消 |
| csr | 1190/589 | 1157/589 | 1190/589 | 873/580 | 未取得（不再整理） | 未取得（不再整理） | 903/580 | 已取消 |
| csr_check | 20/0 | 20/0 | 20/0 | 10/0 | 未取得（不再整理） | 未取得（不再整理） | 9/0 | 已取消 |
| div | 716/384 | 716/384 | 715/384 | 622/385 | 未取得（不再整理） | 未取得（不再整理） | 623/385 | 已取消 |
| mul | 147/69 | 147/69 | 147/69 | 119/69 | 未取得（不再整理） | 未取得（不再整理） | 85/37 | 已取消 |
| cache_pma（各） | 16/0 | 16/0 | 16/0 | 7/0；4/0 | 未取得（不再整理） | 未取得（不再整理） | 10/0；4/0 | 已取消 |
| ib | 757/425 | 708/425 | 457/365 | 512/421 | 未取得（不再整理） | 未取得（不再整理） | 447/361 | 已取消 |
| frontend | 1161/820 | 1161/820 | 1133/818 | 1325/1120 | 未取得（不再整理） | 未取得（不再整理） | 1337/1106 | 已取消 |
| tage | 433/371 | 433/371 | 433/371 | 303/332 | 未取得（不再整理） | 未取得（不再整理） | 304/319 | 已取消 |
| dcache | 1963/806 | 1976/806 | 1927/806 | 1354/817 | 未取得（不再整理） | 未取得（不再整理） | 1329/817 | 已取消 |
| icache | 197/124 | 209/124 | 197/124 | 89/130 | 未取得（不再整理） | 未取得（不再整理） | 77/130 | 已取消 |
| cache_ctrl | 164/166 | 164/166 | 164/166 | 57/161 | 未取得（不再整理） | 未取得（不再整理） | 55/161 | 已取消 |
- Yosys合计：W2新10829/5615、W2基线10725/5608、W1新8388/5033；打平合计分别10251/5188、10177/5178、8068/4656，PDS同口径独占/打平资源未取得；W1分模块MUL估算包含可删低位输出。
- 以u_core比较目标：实际运行的10工程均满足各自LUT/FF/DRM/APM目标。
## 问题与偏离
- w2_s0/s1/s2时间戳日志误命名为run.log，与PDS原生日志冲突，多次报Unable to open file，后续8工程经协调者授权仅改本地驱动日志名为run_full.log；流程脚本未改。首3工程pnr/report_timing已完成，原生rtr/dmr/prr完整且成功提取，按协调者指示有效、不重跑；因冲突未写入PDS全局run.log的内容：未取得。
- 冲突原文示例：2026-12-01T15:50:46.3534212+08:00 Unable to open file 'G:/orca/p130/EdRV32-FPGA/w2_s0/run.log'.
- 已知Flow-0048/Flow-0163仍出现，按任务卡继续；各工程IP生成均0 error(s), 0 warning(s)，未自行停止或重跑；原生Timing-4086/4087的未约束IO警告沿用探针原约束。
- 所有时序/资源数值取自原生报告；中位数和极值只对本轮3个WNS样本排序。未修改RTL（除基线按授权checkout）、约束、导入/流程脚本；未递归删除，历史卡目录未写入。
## 本地路径
| 工程 | 工程与原生报告目录（均保留） |
|---|---|
| w2_s0 | G:/orca/p130/EdRV32-FPGA/w2_s0 |
| w2_s1 | G:/orca/p130/EdRV32-FPGA/w2_s1 |
| w2_s2 | G:/orca/p130/EdRV32-FPGA/w2_s2 |
| w2k_s0 | G:/orca/p130/EdRV32-FPGA/w2k_s0 |
| w2k_s1 | G:/orca/p130/EdRV32-FPGA/w2k_s1 |
| w2k_s2 | G:/orca/p130/EdRV32-FPGA/w2k_s2 |
| base_s0 | G:/orca/p130b/EdRV32-FPGA/base_s0 |
| base_s1 | G:/orca/p130b/EdRV32-FPGA/base_s1 |
| base_s2 | G:/orca/p130b/EdRV32-FPGA/base_s2 |
| w1_s0 | G:/orca/p130/EdRV32-FPGA/w1_s0 |
- 各工程原生文件：report_timing/edrv32_fpga_probe_cpu2_coreN_top.rtr、device_map/edrv32_fpga_probe_cpu2_coreN_top.dmr、place_route/edrv32_fpga_probe_cpu2_coreN_top.prr；N为W2的2或W1的1；日志首3个run.log、其余run_full.log；种子0另有synthesize/*controlsets.txt。
- worktree：G:/orca/p130/EdRV32-Competition-2026、G:/orca/p130b/EdRV32-Competition-2026；帮助原文G:/orca/p130/EdRV32-FPGA/help/pnr_help.log；本轮两个worktree和全部已建工程目录均保留，w1k_s0只做了IP预生成、未启动整核流程。
