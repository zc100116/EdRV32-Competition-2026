# 卡 115 结果
- HEAD：`a6bc3800d8159dce330f1cbd6a2ec8eed4c9e4e5`；初始任务卡 `57c1214e991b2f112c4376bb4c0b9cf529668bb7`。
- 工具：PDS 2022.2-SP6.1 build 138931；PG2L200H-6 FBB676；clk_i 6.061 ns；无位流、未上板。
- 复现：在各工程运行 `powershell -NoProfile -ExecutionPolicy Bypass -File run_coreN.ps1`；驱动调用 `pds_shell.exe -file run_coreN.tcl -work_dir G:/orca/EdRV32-FPGA/cpu2_coreN -project_name cpu2_coreN`。
- IP：根据安装库 index.xml/ui.tcl/Verilog模板参数与两份example PLL IDF结构无GUI创建，`ip_generate.exe -i`默认输出；W1 11种、W2 12种均生成成功，0错误0告警；逐个核对模块名/端口/位宽/深度、LUTRAM组合读0拍、DRM同步读1拍和rd_clk_en保持、byte enable通过。
- 实际IP目录：`G:/orca/EdRV32-FPGA/cpu2_core1/ipcore/<名称>/`与`G:/orca/EdRV32-FPGA/cpu2_core2/ipcore/<名称>/`；IDF、HEX、生成源文件/综合产物均在对应实例目录。
- ipcore依据：本机PDS手册5.4的 `add_design F:/ipcore/rom/inst.idf` 示例及修订任务卡；安装example工程采用 `../ip/pll_tx/`，未据此改动卡片指定的ipcore。
## 工程 1（W1 NONE）
- 布通：是，流程完成到report_timing，最终未布通0。
- Slow Corner：WNS -5.115 ns；TNS -16714.659 ns；WHS 0.104 ns；THS 0.000 ns。
- Fast Corner：WNS -0.503 ns；TNS -66.114 ns；WHS 0.103 ns；THS 0.000 ns。
- 原生Estimated Frequency：89.4775 MHz；165 MHz约束未满足。
- 资源（原生map汇总，含探针）：LUT 11996（8%）；FF 7672（3%）；DRM 26.5（7%）；APM 4（1%）；Distributed RAM 821（3%）；IO 4（1%）。
- P&R占用：CLMA 3358（12%）；CLMS 1069（11%）；综合控制集 227。详细map未列出CLMA/CLMS，原生P&R数值见clm.txt；未求和推算LUT。
- 最差5条setup（全原生路径，跨Slow/Fast候选按slack排序；表中Logic Levels为原文）：

| 起点 → 终点 | Slack(ns) | 级数 |
|---|---:|---:|
| `u_core/u_icache/g_way[1].u_tag0/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_tag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB` → `u_core/u_dcache/g_way[0].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dtag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/ADB[10]` | -5.115 | 17 |
| `u_core/u_icache/g_way[1].u_tag0/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_tag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB` → `u_core/u_dcache/g_way[1].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dtag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/ADB[5]` | -5.107 | 17 |
| `u_core/u_icache/g_way[1].u_tag0/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_tag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB` → `u_core/u_dcache/g_way[1].u_tag/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_dtag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/ADB[10]` | -5.066 | 17 |
| `u_core/u_icache/g_way[1].u_tag0/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_tag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB` → `u_core/u_dcache/g_way[0].g_single_read.u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[0].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k_inv/ADB[7]` | -5.030 | 17 |
| `u_core/u_icache/g_way[1].u_tag0/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_tag/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB` → `u_core/u_dcache/g_way[1].g_single_read.u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data64/ADDR_LOOP[1].DATA_LOOP[3].U_GTP_DRM18K_E1/gopdrm_18k/ADB[9]` | -5.020 | 17 |

- 阶段用时（日志行PowerShell时间戳差，秒）：project 0.004；ip_generate 61.728；compile 11.726；synthesize 53.021；dev_map 16.385；pnr 272.293；report_timing 27.053。各IP子阶段见stages.tsv。
- GUI转换：`tcl2prj -tcl G:/orca/EdRV32-FPGA/cpu2_core1/impl.tcl`成功；保留 `G:/orca/EdRV32-FPGA/cpu2_core1/impl.pds`（源/IP/约束及器件已写入；未手动打开GUI验证）。原文警告：`W: Flow-4074: File "G:/orca/EdRV32-FPGA/cpu2_core1/impl.pds" already exists,new file will cover it.`
## 工程 2（W2 NONE）
- 布通：是，流程完成到report_timing，最终未布通0。
- Slow Corner：WNS -8.223 ns；TNS -65078.829 ns；WHS 0.097 ns；THS 0.000 ns。
- Fast Corner：WNS -2.183 ns；TNS -5957.069 ns；WHS 0.100 ns；THS 0.000 ns。
- 原生Estimated Frequency：70.0084 MHz；165 MHz约束未满足。
- 资源（原生map汇总，含探针）：LUT 18747（12%）；FF 9885（4%）；DRM 29（7%）；APM 4（1%）；Distributed RAM 1426（4%）；IO 4（1%）。
- P&R占用：CLMA 5225（18%）；CLMS 1775（18%）；综合控制集 294。详细map未列出CLMA/CLMS，原生P&R数值见clm.txt；未求和推算LUT。
- 最差5条setup（全原生路径，跨Slow/Fast候选按slack排序；表中Logic Levels为原文）：

| 起点 → 终点 | Slack(ns) | 级数 |
|---|---:|---:|
| `u_core/u_icache/g_way[0].g_dual.u_even/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data/ADDR_LOOP[0].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k/CLKB` → `u_core/u_dcache/early_grant_r/opit_0_inv_L6Q_perm/I1` | -8.223 | 20 |
| `u_core/u_icache/g_way[0].g_dual.u_even/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data/ADDR_LOOP[0].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k/CLKB` → `u_core/u_dcache/g_way[0].g_word_banks.g_bank[2].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_word_bank/ADDR_LOOP[0].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k/CEB` | -8.112 | 20 |
| `u_core/u_icache/g_way[0].g_dual.u_even/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data/ADDR_LOOP[0].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k/CLKB` → `u_core/u_dcache/g_way[0].g_word_banks.g_bank[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_word_bank/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CEB` | -7.964 | 20 |
| `u_core/u_icache/g_way[0].g_dual.u_even/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data/ADDR_LOOP[0].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k/CLKB` → `u_core/u_dcache/g_way[0].g_word_banks.g_bank[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_word_bank/ADDR_LOOP[0].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k/CEB` | -7.956 | 20 |
| `u_core/u_icache/g_way[0].g_dual.u_even/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_data/ADDR_LOOP[0].DATA_LOOP[2].U_GTP_DRM18K_E1/gopdrm_18k/CLKB` → `u_core/u_dcache/g_way[1].g_word_banks.g_bank[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_word_bank/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CEB` | -7.938 | 20 |

- 阶段用时（日志行PowerShell时间戳差，秒）：project 0.002；ip_generate 68.479；compile 16.429；synthesize 91.573；dev_map 19.732；pnr 749.747；report_timing 33.412。各IP子阶段见stages.tsv。
- GUI转换：`tcl2prj -tcl G:/orca/EdRV32-FPGA/cpu2_core2/impl.tcl`成功；保留 `G:/orca/EdRV32-FPGA/cpu2_core2/impl.pds`（源/IP/约束及器件已写入；未手动打开GUI验证）。原文警告：`W: Flow-4074: File "G:/orca/EdRV32-FPGA/cpu2_core2/impl.pds" already exists,new file will cover it.`
## 问题与偏离
- DRM 无 Read During Write 选项，WRITE_MODE 为库固定 NORMAL_WRITE；协调者确认按此生成。
- 初次W1因PDS Tcl无clock在阶段标记前退出；同步137f3bd92后第二次W1在Compile成功后的save_project报Flow-4055并退出；同步a6bc3800d去掉save_project后从头完成两工程。未自行改RTL/约束/仓库脚本。
- 有原生警告：Loop was found during constant probe；stim_i/rst_n_i/obs_o无时序约束；均未擅自变更约束。最终完整流程无E:错误。
- setup_top200从Slow/Fast原生各200条setup候选按裕量选最差200，detail为相同排序最差20；hold为Slow/Fast各200条候选最差20，保留原生逐级原文。资源完整分层已取得。
- 自动审批拒绝删除旧共享IP目录，原文 `rejected: blocked by policy`；依协调者指示保留，由用户手动删除以下唯一已确认不用的路径：
  - `G:/orca/EdRV32-FPGA/cpu2_ips/`（旧共享IP及全部生成物）。
- 两工程根目录未发现初次IP生成散落源文件：初次生成实际均位于旧cpu2_ips实例目录；compile/device_map/place_route/report_timing等属于已完成流程的原生工程产物，保留。
- 原有未跟踪视频QQ20261129-192115.mp4未动；原仓库根impl.pds/run.log已确认来自当天help查询，经指示删除。
## 本地路径
- W1工程：`G:/orca/EdRV32-FPGA/cpu2_core1/`；GUI入口`G:/orca/EdRV32-FPGA/cpu2_core1/impl.pds`；驱动`run_core1.tcl`/`run_core1.ps1`。
- W1原生报告：`G:/orca/EdRV32-FPGA/cpu2_core1/report_timing/edrv32_fpga_probe_cpu2_core1_top.rtr`；`G:/orca/EdRV32-FPGA/cpu2_core1/device_map/edrv32_fpga_probe_cpu2_core1_top.dmr`；`G:/orca/EdRV32-FPGA/cpu2_core1/place_route/edrv32_fpga_probe_cpu2_core1_top.prr`；`G:/orca/EdRV32-FPGA/cpu2_core1/synthesize/edrv32_fpga_probe_cpu2_core1_top_controlsets.txt`。
- W1日志：`G:/orca/EdRV32-FPGA/cpu2_core1/run_core1.log`、`G:/orca/EdRV32-FPGA/cpu2_core1/convert_gui.log`；完整原生报告及日志不入库。
- W2工程：`G:/orca/EdRV32-FPGA/cpu2_core2/`；GUI入口`G:/orca/EdRV32-FPGA/cpu2_core2/impl.pds`；驱动`run_core2.tcl`/`run_core2.ps1`。
- W2原生报告：`G:/orca/EdRV32-FPGA/cpu2_core2/report_timing/edrv32_fpga_probe_cpu2_core2_top.rtr`；`G:/orca/EdRV32-FPGA/cpu2_core2/device_map/edrv32_fpga_probe_cpu2_core2_top.dmr`；`G:/orca/EdRV32-FPGA/cpu2_core2/place_route/edrv32_fpga_probe_cpu2_core2_top.prr`；`G:/orca/EdRV32-FPGA/cpu2_core2/synthesize/edrv32_fpga_probe_cpu2_core2_top_controlsets.txt`。
- W2日志：`G:/orca/EdRV32-FPGA/cpu2_core2/run_core2.log`、`G:/orca/EdRV32-FPGA/cpu2_core2/convert_gui.log`；完整原生报告及日志不入库。


## 清理结果与复用脚本
- 已按协调者确认保留、交用户手动删除：
  - `G:/orca/EdRV32-FPGA/cpu2_ips/`
  - `G:/orca/EdRV32-Competition-2026/build/card115/`
- 上述删除均遭自动审批拒绝（`blocked by policy`），未换其他删除方式；两个工程和各自ipcore、驱动及原生报告保留，未发现工程根目录旧IP散落文件。
- 已将7个本轮脚本复制至 `artifacts/tools/`；这是本轮实际使用的脚本，含本机固定路径和历史共享目录，复用前按下一轮目录修改；`report.py` 在Windows须用 `python -X utf8` 执行。`ip-guide.txt`、`pds-guide.txt`不入库。
- GUI转换驱动 `convert_gui.tcl`、日志 `convert_gui.log` 与两工程 `impl.pds` 留在各自工程内；无需用户为本轮运行操作GUI。
