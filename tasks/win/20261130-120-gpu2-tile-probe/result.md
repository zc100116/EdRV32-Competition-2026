# 卡 120 第 2 轮结果
- HEAD：`96dfe5cb406b2099752d770919ce2e757af845bb`，被测 RTL `868b010ef`。
- PDS 2022.2-SP6.1 build138931，PG2L200H-6/FBB676，clk_gpu2_tile 6.061ns（原生164.9893MHz），无位流、未上板。
- 复现：工程目录运行 `powershell -NoProfile -File launch.ps1`；驱动执行 `pds_shell.exe -file run_tile.tcl -work_dir G:/orca/p120/EdRV32-FPGA/gpu2_tile -project_name gpu2_tile`，source本HEAD的flow_probe_gpu2.tcl。
## IP生成与核对
9种全部在新工程重新生成，核对模块、端口、位宽、深度和寄存选项一致；LUTRAM组合读0拍（包装提供读寄存），DRM阵列读1拍，无额外地址/输出寄存；SDP72读使能开启，TDP两口独立使能；均整字写，无byte enable。ROM使用相对路径gpu_recip_p18.dat、INIT_FORMAT=HEX、1024行5位HEX，其余无初始化；未执行新的厂商行为仿真。
实例数来自本轮综合syn.vm从顶层递归展开保留模块（包括_unq）；不是任务卡预期数。

| IP | 深度×宽度 | 综合实例数 |
|---|---|---:|
| ip_lutram_gpu2_setup92 | 16×92 | 0 |
| ip_ram_gpu2_sdp72 | 512×72 | 7 |
| ip_rom_gpu2_tile_p18 | 1024×18双口 | 1 |
| ip_lutram_gpu2_tile_16x32 | 16×32 | 113 |
| ip_lutram_gpu2_tile_32x32 | 32×32 | 3 |
| ip_lutram_gpu2_tile_64x32 | 64×32 | 32 |
| ip_lutram_gpu2_tile_256x2 | 256×2 | 1 |
| ip_lutram_gpu2_tile_256x20 | 256×20 | 8 |
| ip_ram_gpu2_tile_data | 1024×32双口 | 18 |

## 时序
- 布通，最终迭代70未布通0；原生Estimated Frequency **116.1710MHz**，165MHz约束未满足。
- 布局原文：`Worst slack is -1810, TNS after placement is -1693726.`；已立即ask，协调者确认继续。
- Slow：WNS/TNS -2.547/-2173.503ns；WHS/THS 0.117/0.000ns。
- Fast：WNS/TNS 1.132/0.000ns；WHS/THS 0.100/0.000ns。
- 最差5条setup（全路径，Slow/Fast候选按slack排序）：

| 起点 → 终点 | Slack(ns) | Logic Levels |
|---|---:|---:|
| `u_tile/u_draw/u_sampler/u_cache/tag_mask_r[2]/opit_0_L6Q_perm/CLK` → `u_tile/u_draw/u_sampler/u_cache/g_slot[9].g_tap[1].tap_state_r[2]/opit_0_L6Q_perm/CE` | -2.547 | 16 |
| `u_tile/u_draw/u_sampler/u_cache/tag_mask_r[2]/opit_0_L6Q_perm/CLK` → `u_tile/u_draw/u_sampler/u_cache/g_slot[9].g_tap[1].tap_state_r[0]/opit_0_L6Q_perm/CE` | -2.539 | 16 |
| `u_tile/u_draw/u_sampler/u_cache/tag_mask_r[2]/opit_0_L6Q_perm/CLK` → `u_tile/u_draw/u_sampler/u_cache/g_slot[9].g_tap[1].tap_state_r[1]/opit_0_L6Q_perm/CE` | -2.539 | 16 |
| `u_tile/u_draw/u_sampler/u_cache/tag_mask_r[2]/opit_0_L6Q_perm/CLK` → `u_tile/u_draw/u_sampler/u_cache/g_slot[9].g_tap[6].tap_state_r[2]/opit_0_L6Q_perm/CE` | -2.445 | 16 |
| `u_tile/u_draw/u_sampler/u_cache/tag_mask_r[2]/opit_0_L6Q_perm/CLK` → `u_tile/u_draw/u_sampler/u_cache/g_slot[12].g_tap[6].tap_state_r[1]/opit_0_L6Q_perm/CE` | -2.383 | 16 |

- 前200条起点模块分类：`u_tile/u_draw/u_sampler/u_cache` 200条（全部由tag_mask_r[2]寄存器起始）。明细见setup_start_modules.txt；逐级setup20与hold20保留原生报告原文。
## 资源
- 原生device_map：LUT **40013**、FF **33596**、APM **94**、DRM **24.5**、分布式RAM **3031**、IO3、GPLL/PPLL0。DRM半片计数照原文，不取整。
- 原生P&R：CLMA **11154**、CLMS **3741**（各38%）；P&R site LUT CLMA33000/CLMS10900，FF22836/10760；与map LUT口径分列，未混加。综合唯一控制集 **714**。
- 层次数字含子层，不能跨层相加；完整map全路径及原生P&R层次见resource_hier.txt，包含lane、列表/状态、cache、过滤、输出及探针顶层。
- 顶层激励/观察未独立命名；map top 40013/33596与u_tile 39868/32124原生两行保留，不把差值当原生统计。

| 模块（map） | 本轮LUT/FF/APM/DRM | Yosys估算LUT/FF/APM/DRM | 第1轮map LUT/FF/APM/DRM |
|---|---|---|---|
| 完整T `u_tile` | 39868/32124/94/24.5 | 59023/32277/94/26 | 127238/45834/88/19 |
| frontend `u_tile/u_frontend` | 286/1067/0/0 | 568/1093/0/0 | 288/1067/0/0 |
| vertices `u_tile/u_vertices` | 2450/1517/0/2 | 3506/1535/0/2 | 2474/1519/0/2 |
| setup `u_tile/u_setup` | 7905/7666/30/5.5 | 12529/7645/30/7 | 94856/21371/24/0 |
| draw `u_tile/u_draw` | 28777/21570/64/17 | 42472/21791/64/17 | 29171/21573/64/17 |
| fragments `u_tile/u_fragments` | 160/296/0/0 | 186/324/0/0 | 160/296/0/0 |
| fixed_plane `u_tile/u_setup/u_plane` | 6178/5631/24/0 | 9596/5492/24/0 | 未取得（第1轮无同名层次） |
| interpolate `u_tile/u_draw/u_interpolate` | 2708/3345/0/0 | 5584/3348/0/0 | 2645/3345/0/0 |
| quantize_pair `u_tile/u_draw/u_quantize` | 4308/2137/0/0 | 6748/2137/0/0 | 5222/2152/0/0 |
| perspective `u_tile/u_draw/u_perspective` | 5367/5399/8/1 | 7570/5468/8/1 | 5355/5399/8/1 |
| sampler `u_tile/u_draw/u_sampler` | 10553/6445/56/16 | 13462/6562/56/16 | 10070/6429/56/16 |
| cache `u_tile/u_draw/u_sampler/u_cache` | 7060/2541/0/16 | 8132/2565/0/16 | 6575/2524/0/16 |

- 第1轮含探针map LUT127391/FF47306/APM88/DRM19，本轮40013/33596/94/24.5；第1轮setup LUT94856，本轮7905。Yosys为LUT4代理且含LUTRAM估算，PDS为器件映射口径，不视为等价计数；第1轮与本轮内部结构不同，同名层次仅作并列。
## 各阶段用时
- 日志北京时间，stages.tsv转UTC；时间戳差（秒）：project0、IP生成51、compile29、synthesize167、dev_map34、pnr658、report_timing50，总989秒。各IP子阶段见stages.tsv。
## 问题与偏离
- 首个EDRV32_STAGE之前已知预解析：`E: Flow-0048: The format of file {G:/orca/p120/EdRV32-FPGA/gpu2_tile/ipcore/ip_lutram_gpu2_setup92/ip_lutram_gpu2_setup92.idf} is not supported.`；`E: Flow-0163: Failed to parse file "G:/orca/p120/EdRV32-FPGA/gpu2_tile/run_tile.tcl" at line 4. Check if the command options or arguments are valid.`
- 首个阶段之后无E:；存在constant probe loop、无IO约束、fold_o/rst_n_i未约束告警，未修改RTL、约束、IP说明或仓库流程脚本。
- setup92生成成功但综合实例为0；SDP72为7实例，综合优化后的半片使用按报告记录。
- 未递归删除；原有未跟踪视频未动。
## 本地路径
- 工程与ipcore：`G:/orca/p120/EdRV32-FPGA/gpu2_tile/`；保留run_tile.tcl和launch.ps1。
- 原生报告：该目录`synthesize/edrv32_fpga_probe_gpu2_tile_top.snr`、`*_controlsets.txt`、`*_syn.vm`；`device_map/edrv32_fpga_probe_gpu2_tile_top.dmr`；`place_route/edrv32_fpga_probe_gpu2_tile_top.prr`；`report_timing/edrv32_fpga_probe_gpu2_tile_top.rtr`；完整时间戳日志run_tile.log。
