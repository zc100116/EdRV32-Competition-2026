# 卡 120 结果
- HEAD：`e2aaadf218cf937c4bb0e6420703f7fe1f03df70`；任务卡 `7f49ab5c17556e734975cad74e1638802bf5f73f`，被测基线RTL/探针 `896bd33a8`，依指示cherry-pick `f2aacb061`→`ee0cda5d`、`b8b895cd9`→`e2aaadf2`。
- PDS 2022.2-SP6.1 build 138931，PG2L200H-6 FBB676，clk_i 4.545 ns；未生成位流、未上板。
- IP：8种均生成且逐个核对模块名、端口名、数据/地址位宽和深度。6种LUTRAM依次为16×92、16×32、32×32、64×32、256×20、256×2，OUT_REG=0、组合读；包装提供一拍读。RAM双口1024×32、ROM双口1024×18，地址/输出额外寄存关闭、阵列同步读1拍，独立clock enable；无byte enable。ROM INIT_FORMAT=HEX、INIT_FILE=gpu_recip_p18.dat相对路径，1024行5位HEX；其余不初始化。最终map APM88、DRM19与18个data RAM及1个ROM相符。
## 时序
- 未完成布线。协调者于11:53左右指示并停止本轮pnr；pnr自07:17:32运行约4小时35分，最后日志07:34:01。两分钟CPU仅增加14.9375秒，私有内存约7.4GB；协调者判断大概率换页且布局已有结构性超长路径，停止以资源为主要线索。
- 仅布局后日志（布线前估计）：`Worst slack is -14423, TNS after placement is -370081397.`；协调者将worst slack解释为-14.423 ns。正式WNS/TNS/WHS/THS及估算频率未取得，不据此推算频率。
- 最差5条、最差路径起终点/级数/逐级明细、前200条按起点分类：未取得。按协调者指示保留三个路径文件的缺失说明及timing_summary.txt的布局原文。
- 只取map时序所用命令（帮助来源pds_shell -help、help open_project、help report_timing；未再次pnr）：
```tcl
open_project {G:/orca/EdRV32-FPGA/gpu2_tile/gpu2_tile.pds}
report_timing -input_db_file {G:/orca/EdRV32-FPGA/gpu2_tile/device_map/edrv32_fpga_probe_gpu2_tile_top_map.adf} -force_to_run -delay_type min_max -max_path 200 -nworst 1 -input_pins TRUE
```
- 执行：`pds_shell.exe -file run_timing_map.tcl -work_dir G:/orca/EdRV32-FPGA/gpu2_tile -project_name gpu2_tile`。原文错误：`E: Flow-0013: The input DB 'G:/orca/EdRV32-FPGA/gpu2_tile/device_map/edrv32_fpga_probe_gpu2_tile_top_map.adf' should be of phase 'PNR'.`；报告只接受PNR阶段数据库。协调者确认不再尝试其他流程。
## 资源
- device_map：LUT **127391**（80%）、FF **47306**、分布式RAM **6904**、APM **88**、DRM **19**、IO3，GPLL/PPLL均0；CLMA/CLMS未取得；综合唯一控制集996。
- 综合阶段：LUT127393（其中logic120489、dram6904）、Registers47412、APM88、DRM19；与map阶段数值分开列示。完整各级资源与全路径LUT前30实例见artifacts/resource_hier.txt；层次为包含子层的总数，不能跨层相加。
- 以下为T包一级及功能子模块原生map数值（包含每lane及顶层层次，无额外资源推算）：

| 实例全路径 | LUT | FF | 分布式RAM | APM | DRM |
|---|---:|---:|---:|---:|---:|
| `edrv32_fpga_probe_gpu2_tile_top` | 127391 | 47306 | 6904 | 88 | 19 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile` | 127238 | 45834 | 6904 | 88 | 19 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw` | 29171 | 21573 | 2268 | 64 | 17 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_interpolate` | 2645 | 3345 | 0 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_offset` | 1855 | 941 | 0 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_perspective` | 5355 | 5399 | 199 | 8 | 1 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_perspective/g_coordinates[0].u_words` | 32 | 32 | 32 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_perspective/g_coordinates[1].u_words` | 32 | 32 | 32 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_perspective/g_coordinates[2].u_words` | 32 | 32 | 32 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_perspective/g_coordinates[3].u_words` | 20 | 20 | 20 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_perspective/u_coordinates0` | 412 | 506 | 0 | 2 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_perspective/u_coordinates1` | 410 | 506 | 0 | 2 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_perspective/u_delay0_0` | 16 | 32 | 16 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_perspective/u_delay0_1` | 13 | 26 | 13 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_perspective/u_delay1_0` | 16 | 32 | 16 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_perspective/u_delay1_1` | 13 | 26 | 13 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_perspective/u_header` | 4 | 7 | 4 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_perspective/u_inverse` | 475 | 1054 | 0 | 4 | 0.5 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_perspective/u_lambda` | 10 | 20 | 10 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_perspective/u_lod` | 2056 | 1935 | 0 | 0 | 0.5 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_perspective/u_metadata` | 11 | 21 | 11 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_perspective/u_normal0` | 288 | 174 | 0 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_perspective/u_normal1` | 287 | 173 | 0 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_perspective/u_normal2` | 288 | 175 | 0 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_perspective/u_normal3` | 276 | 164 | 0 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_perspective/u_normal4` | 275 | 164 | 0 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_perspective/u_normal5` | 274 | 164 | 0 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_quantize` | 5222 | 2152 | 0 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_quantize/g_lane[0].g_component[0].u_quantize` | 484 | 102 | 0 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_quantize/g_lane[0].g_component[1].u_quantize` | 485 | 102 | 0 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_quantize/g_lane[0].g_component[2].u_quantize` | 483 | 102 | 0 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_quantize/g_lane[0].g_component[3].u_quantize` | 484 | 102 | 0 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_quantize/g_lane[0].g_component[4].u_quantize` | 378 | 104 | 0 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_quantize/g_lane[0].u_depth` | 1129 | 567 | 0 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_quantize/g_lane[1].g_component[0].u_quantize` | 158 | 94 | 0 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_quantize/g_lane[1].g_component[1].u_quantize` | 155 | 94 | 0 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_quantize/g_lane[1].g_component[2].u_quantize` | 155 | 94 | 0 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_quantize/g_lane[1].g_component[3].u_quantize` | 158 | 94 | 0 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_quantize/g_lane[1].g_component[4].u_quantize` | 140 | 94 | 0 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_quantize/g_lane[1].u_depth` | 1000 | 561 | 0 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_raster` | 801 | 502 | 0 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_relocate` | 868 | 806 | 0 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_retirement` | 1577 | 1097 | 560 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_retirement/g_word[0].g_bank[0].u_storage` | 14 | 14 | 14 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_retirement/g_word[0].g_bank[1].u_storage` | 14 | 14 | 14 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_retirement/g_word[1].g_bank[0].u_storage` | 24 | 24 | 24 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_retirement/g_word[1].g_bank[1].u_storage` | 24 | 24 | 24 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_retirement/g_word[2].g_bank[0].u_storage` | 24 | 24 | 24 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_retirement/g_word[2].g_bank[1].u_storage` | 24 | 24 | 24 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_retirement/g_word[3].g_bank[0].u_storage` | 32 | 32 | 32 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_retirement/g_word[3].g_bank[1].u_storage` | 32 | 32 | 32 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_retirement/g_word[4].g_bank[0].u_storage` | 32 | 32 | 32 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_retirement/g_word[4].g_bank[1].u_storage` | 32 | 32 | 32 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_retirement/g_word[5].g_bank[0].u_storage` | 26 | 26 | 26 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_retirement/g_word[5].g_bank[1].u_storage` | 26 | 26 | 26 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_retirement/g_word[6].g_bank[0].u_storage` | 32 | 32 | 32 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_retirement/g_word[6].g_bank[1].u_storage` | 32 | 32 | 32 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_retirement/g_word[7].g_bank[0].u_storage` | 32 | 32 | 32 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_retirement/g_word[7].g_bank[1].u_storage` | 32 | 32 | 32 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_retirement/g_word[8].g_bank[0].u_storage` | 32 | 32 | 32 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_retirement/g_word[8].g_bank[1].u_storage` | 32 | 32 | 32 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_retirement/g_word[9].g_bank[0].u_storage` | 32 | 32 | 32 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_retirement/g_word[9].g_bank[1].u_storage` | 32 | 32 | 32 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_sampler` | 10070 | 6429 | 1454 | 56 | 16 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_sampler/g_bases[0].u_bases` | 89 | 85 | 13 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_sampler/g_bases[1].u_bases` | 90 | 85 | 13 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_sampler/g_decode[0].u_decode` | 336 | 0 | 0 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_sampler/g_lane[0].u_address` | 593 | 606 | 13 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_sampler/g_lane[0].u_filter` | 420 | 644 | 0 | 20 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_sampler/g_lane[0].u_first_mip` | 32 | 32 | 32 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_sampler/g_lane[0].u_mix` | 87 | 32 | 0 | 8 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_sampler/g_lane[0].u_result` | 32 | 32 | 32 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_sampler/g_lane[1].u_address` | 564 | 482 | 13 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_sampler/g_lane[1].u_filter` | 420 | 644 | 0 | 20 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_sampler/g_lane[1].u_first_mip` | 32 | 32 | 32 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_sampler/g_lane[1].u_mix` | 80 | 32 | 0 | 8 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_sampler/g_lane[1].u_result` | 32 | 32 | 32 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_sampler/u_address_control` | 12 | 23 | 12 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_sampler/u_batches` | 198 | 326 | 148 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_sampler/u_cache` | 6575 | 2524 | 1000 | 0 | 16 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_sampler/u_descriptors` | 83 | 85 | 27 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_sampler/u_filter_control` | 8 | 16 | 8 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_sampler/u_mip` | 49 | 18 | 0 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_sampler/u_plans` | 118 | 172 | 71 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_draw/u_sampler/u_result_metadata` | 8 | 8 | 8 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_fragments` | 160 | 296 | 142 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_frontend` | 288 | 1067 | 0 | 0 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_setup` | 94856 | 21371 | 4392 | 24 | 0 |
| `edrv32_fpga_probe_gpu2_tile_top/u_tile/u_vertices` | 2474 | 1519 | 102 | 0 | 2 |

- 顶层激励/观察未作为独立命名子模块列资源；保留top与u_tile原生两行，不把差值伪装成原生字段。
## 各阶段用时
- 日志时间戳差：project0秒、ip_generate50秒、compile171秒、synthesize817秒、dev_map78秒；pnr约16528秒后人工停止（停止时刻只精确到分钟）；时序单独请求11:53:56—11:54:09，13秒，失败。各IP子阶段详见stages.tsv。
## 问题与偏离
- 首次综合原文：`E: DRC-0006: The pin DIA[0] of inst u_tile/u_setup/u_setup_math/u_issue/N10639_1_b_1_1_1_1 (bmsDPRAM) is used and can not be floating.`；协调者提供f2aacb061的动态数组读取写法修复。
- 修复后第二次原文：`E: DRC-0006: The pin DIA[0] of inst u_tile/u_setup/u_setup_math/u_issue/N8716_1_b_0 (bmsDPRAM) is used and can not be floating.`；协调者再提供b8b895cd9全局syn_romstyle=logic、syn_ramstyle=registers。
- 最终综合成功，无DRC-0006；26条`Packing ... into one dual port dpram`仍存在。原文26行、RAM/ROM推断及属性/registers/logic分组各最多60行见ram_rom_diagnostics.txt。综合日志没有取得模块LUT排名或明确RAM/ROM展开警告，附map排名并明确来源。
- fetch首次尚未取到f2aacb061时命令误启动旧HEAD，已于ip_generate早期终止；随后显式fetch并cherry-pick成功才重跑。未擅自修改RTL/约束/IP说明/仓库脚本。
- 每次启动首个EDRV32_STAGE前Flow-0048/0163已知预解析错误照录；单独时序脚本亦有open_project预解析错误但实际open_project成功，最终在Flow-0013停止。帮助探查曾尝试同时-file/-project（工具报只允许其一）及read_design（不支持），未据此执行其他设计流程。
- 本卡按协调者最新指示以资源与失败证据收尾，未满足原始“跑完布局布线”判据；缺失时序如实标注。
## 本地路径
- 工程及IP：`G:/orca/EdRV32-FPGA/gpu2_tile/`、`ipcore/<名称>/`；驱动run_tile.tcl/launch.ps1、run_timing_map.tcl/launch_timing.ps1保留。
- 原生综合：`G:/orca/EdRV32-FPGA/gpu2_tile/synthesize/edrv32_fpga_probe_gpu2_tile_top.snr`、run.log、*_controlsets.txt；map：`G:/orca/EdRV32-FPGA/gpu2_tile/device_map/edrv32_fpga_probe_gpu2_tile_top.dmr`；pnr：place_route/run.log（prr为空）；失败时序：run_timing_map.log。
- 清理：临时extract.py/report.py/finish.py及timing_help.tcl删除；工程目录、ipcore、原生报告/日志、驱动保留；仓库原有未跟踪QQ20261129-192115.mp4未动；提交后切回main核对。
