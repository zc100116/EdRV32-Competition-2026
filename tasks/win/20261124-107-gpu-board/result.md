# 卡 107 结果

## 第 13 轮降频版结果

**187,125 条网全部布通并生成比特流。上板后出现重复串口乱码，BIOS 菜单和 GPU 芯片 ID 尚未读出，四个 GPU ELF 均未加载。**

| 项 | 记录 |
|---|---|
| 任务卡和实测源码 | `e3df884365e62c99d8e6f66655080321482816cd`，包含 `08c014e7` 的 SYS 复位释放修复 |
| PDS 和器件 | 2022.2-SP6.1 build 138931，ADS，Logos2 PG2L200H-6 FBB676 |
| 工程 | `G:/codex_project/EdRV32-FPGA/board_gpu_round13/board_gpu_round13.pds` |
| 时钟目标 | SYS 100 MHz、GPU 100 MHz、DDR 125 MHz。SYS 和 GPU 的生成 PLL 参数均为 100 MHz 配置，板上时钟未直接测量。 |
| P&R 设置 | Placement Decongestion 4、Slack Weight 10、Pin Cost Increasing Speed 600、LUT6D Strategy 0、拥塞导出开启 |
| 比特流 | `generate_bitstream/edrv32_fpga_board_gpu_top.sbit`，9,188,552 字节，2026-11-29 02:26:57（北京时间） |

### PDS 流程和资源

Compile、Synthesize 和 Device Map 的墙钟时间分别为 3 分 19 秒、12 分 28 秒和 2 分 28 秒。Place & Route 用了 **4 小时 25 分 13 秒**，第 12 轮为 6 小时 12 分 13 秒。本轮布局 57.56 秒、预布线 106.217 秒、详细布线 14,300.98 秒、路由总用时 14,840.39 秒。时钟网第 5 轮归零，通用布线第 120 轮归零，收尾第 125 轮全部布通。114 份拥塞图中，首份有 23,479 个正值网格，末份为 0。Report Timing 和 Generate Bitstream 分别用时 2 分 14 秒和 2 分 12 秒。[阶段节选](artifacts/round13/flow-excerpts.log) · [逐轮布线](artifacts/round13/route-iterations.txt) · [拥塞统计](artifacts/round13/congestion-summary.txt)

布线后层次汇总为 LUT 97,689、FF 143,935、分布式 RAM LUT 13,089、APM 212、DRM 250、I/O 115。器件表为 CLMA 28,117/30,075（94%）、CLMS 9,392/9,875（96%）、APM 212/740（29%）、DRM 250/415（61%）、GPLL 7/10、PPLL 2/10。[器件资源](artifacts/round13/resource_use_of.txt) · [布线后资源层次](artifacts/round13/resource_hier.txt)

### 布线后时序

PDS 显示 `Some Constraints Violated`。以下为 Slow Corner，裕量单位 ns，失败端点取 setup 表。

| 路径组 | 目标 MHz | 估算 MHz | WNS | TNS | setup 失败端点 | WHS | THS |
|---|---:|---:|---:|---:|---:|---:|---:|
| `clk_sys → clk_sys` | 100.0001 | 98.8631 | −0.115 | −0.141 | 2 | +0.143 | 0.000 |
| `clk_gpu → clk_gpu` | 100.0001 | 98.7362 | −0.128 | −0.361 | 6 | +0.063 | 0.000 |
| `clk_mem → clk_mem` | 125.0000 | 120.8167 | −0.277 | −0.395 | 4 | +0.107 | 0.000 |
| `clk_rgmii_ref → clk_eth` | — | — | −0.168 | −0.767 | 5 | −0.361 | −1.698 |

相较第 12 轮，GPU 在目标 120→100 MHz 后，WNS 由 −0.304 到 −0.128 ns，setup 失败端点从 29 减至 6。SYS 的 WNS 由 +0.165 到 −0.115 ns，DDR 由 −0.141 到 −0.277 ns。RGMII 输入到 ETH 的 Slow Corner hold 仍为 −0.361 ns。这次未进入 ETH 加载，网口功能未验证。[时序汇总](artifacts/round13/timing_summary.txt)

扩展导出使用本轮已完成的布线数据库副本，`-max_path 200 -nworst 1`。汇总与 GUI 原始报告一致，各重点时钟域均取得 200 个不同 setup 端点。[SYS 200 条](artifacts/round13/setup_top200_clk_sys.txt) · [GPU 200 条](artifacts/round13/setup_top200_clk_gpu.txt) · [DDR 200 条](artifacts/round13/setup_top200_clk_mem.txt) · [SYS 前 20 明细](artifacts/round13/setup_top20_detail_clk_sys.txt) · [GPU 前 20 明细](artifacts/round13/setup_top20_detail_clk_gpu.txt) · [DDR 前 20 明细](artifacts/round13/setup_top20_detail_clk_mem.txt) · [快慢角各 20 条 hold 明细](artifacts/round13/hold_top20.txt)

### 上板串口和网口加载

| 时间（北京时间） | 观察 |
|---|---|
| 2026-11-29 10:36:22 | COM7 以 115200 8N1 读到清晰启动信息，`CHIP_ID=0xED320001`、`CLK_SYS_HZ=125000000`、`MEM_READY=1`，随后进入 SRAM Monitor。这是同一串口上的旧 SoC 样本。 |
| 10:36:54–10:37:57 | 仍用 115200 8N1，先后收到 572、572、572 和 553 字节。开头反复出现 `19 16 C0 C0 09 29 …`，未读出 BIOS 菜单。 |
| 10:42:30–10:42:36 | 重开调试工具后，COM7 显示 92160 8N1。复位后收到 572 字节，仍为乱码。缓冲显示 TX 0 字节。 |
| JTAG 和程序加载 | 本轮 PDS 磁盘配置日志为空，未取得 JTAG Program 原文。未读出 GPU 版 `0xED320002`、MEM_READY 或 BIOS 菜单。 |

[串口现场记录及 92160 完整原始字节](uart/round13-bios.log) · [编译头文件、PLL 和 ROM 配置节选](artifacts/round13/uart-build-evidence.txt)

1. **已确认的构建问题。** `compile/include_relation.txt` 第 43、46 行显示 UART 和 GPU SYSCTRL 都引用了工程根目录的 `edrv32_soc_map.vh`，该头文件中的 `EDRV32_CLK_SYS_HZ=125000000`。`edrv32_gpu_soc_map.vh` 的值为 100000000。UART 的 RTL 复位分频按 125 MHz 算出 17,361（单位为 1/16 个系统时钟周期）。本轮 ROM IP 的初始化文件包含版本 `92b38fd2`，该版 Boot ROM 在打印前读取 SYSCTRL，并按同一个 125 MHz 值重写分频。按 100 MHz PLL 配置计算，线速约 92,160.6 baud。[UART RTL](../../../rtl/periph/edrv32_periph_uart.v#L31) · [GPU SYSCTRL RTL](../../../rtl/periph/edrv32_periph_sysctrl_gpu.v#L54) · [ROM 源码](https://github.com/zc100116/EdRV32-Competition-2026/blob/92b38fd2/sw/boot/main.c#L242)
2. **波形推断。** 将 BIOS 横幅按 TX 92160、RX 115200 模拟 8N1 采样，解出的前 23 字节与本次乱码一致。这支持 CPU 已经开始执行 Boot ROM 并发送横幅。COM7 的 USB 标识为 `VID_10C4&PID_EA60`。老款 CP2102 的 AN205 默认映射表把 77,609–117,028 的请求归到 115200 档，可以解释 GUI 选 92160 后仍见同类乱码。该机桥接芯片的具体型号、实际 RX 波特率和板上 TX 位宽未直接测量。[Silicon Labs AN205](https://www.freecalypso.org/pub/GSM/Pirelli/chips/silabs_an205.pdf)
3. **网口加载的启动条件。** 此 Boot ROM 只有在 UART 菜单收到 `2` 时执行 `eth_load()`，随后才释放 PHY 复位、配置网络并启用 UDP `192.168.1.10:5000`。桌面工具的网口模式通过 UART 发送菜单选择并等待 ready，再把 ELF 写入 DDR。当前 ROM 没有自动进入此模式的入口。完全绕过 UART 需要板端在启动时直接进入网口加载，例如通过 KEY1 触发，并重新生成比特流。[ROM 菜单与网口实现](https://github.com/zc100116/EdRV32-Competition-2026/blob/92b38fd2/sw/boot/main.c#L96)

桌面 `game` 调试工具本地增加过 92160 选项，并把 BIOS 的不切换选项标为「沿用当前串口波特率」。已在 COM7 复测，乱码仍在。后续若继续用此 USB 串口，建议让 GPU 版 UART 分频和 SYSCTRL 回读统一为 100 MHz，并保留旧 SoC 的 125 MHz 配置。也可使用支持实际 92160 的转接器验证已生成的比特流。

| 上板验收 | 本轮结果 |
|---|---|
| BIOS / CHIP_ID / MEM_READY | 复位后可收字节，GPU 版启动信息尚未读出。 |
| `gpu_render.elf`、`gpu_audio.elf`、`gpu_hello.elf` | 未加载，HDMI、声音和帧号未验证。 |
| `gpu_test.elf` 四场景及压力模式 | 未加载，FPS、CPU/GPU 时间和视频未取得。 |

原始报告与阶段日志保留于 `G:/codex_project/EdRV32-FPGA/board_gpu_round13` 下的 `report_timing`、`place_route`、`device_map` 和各阶段日志目录。

## 第 12 轮降频版结果

**布局布线全通，时序仍有违例。JTAG 下载成功，上板停在 BIOS 首次串口输出之前。**

| 项 | 实测 |
|---|---|
| 任务卡 / 工程源码 | `d17e3730` / 本地 `c84fd634`，RTL、FPGA 目录和软件源码一致 |
| PDS / 器件 | 2022.2-SP6.1 build 138931，ADS，Logos2 PG2L200H-6 FBB676 |
| 工程 | `G:/codex_project/EdRV32-FPGA/board_gpu_round12/board_gpu_round12.pds` |
| 时钟目标 | `clk_sys` 100 MHz、`clk_gpu` 120 MHz、`clk_mem` 125 MHz |
| P&R 设置 | Placement Decongestion 4、Slack Weight 10、Pin Cost Increasing Speed 600、LUT6D Strategy 0。单元复制关闭、拥塞导出开启。 |
| 比特流 | `generate_bitstream/edrv32_fpga_board_gpu_top.sbit`，9,188,552 字节，19:04:34 完成 |

### 流程、资源和拥塞

| 阶段 | 结果 | PDS 墙钟用时 |
|---|---|---:|
| Compile | 完成 | 2 分 15 秒 |
| Synthesize | 完成 | 8 分 50 秒 |
| Device Map | 完成 | 1 分 53 秒 |
| Place & Route | 187,293 / 187,293 条网布通 | 6 小时 12 分 13 秒 |
| Report Timing | 完成，Some Constraints Violated | 2 分 17 秒 |
| Generate Bitstream | 完成 | 2 分 14 秒 |

PDS 记录布局 99.27 秒、预布线 128.550 秒、详细布线 21,037.76 秒、路由总用时 21,495.62 秒。时钟网第 5 轮归零，通用布线第 112 轮归零，收尾第 116 轮全部归零。第 115 轮单轮耗时 2,943.916 秒，输出仍有 14 条未布网。106 份拥塞网格中，正值格从通用布线第 7 轮的 23,234 个降到第 112 轮的 0 个。全流程原始日志和报告在附件中。 [阶段记录](artifacts/round12/flow-excerpts.log) · [逐轮布线](artifacts/round12/route-iterations.txt) · [拥塞](artifacts/round12/congestion-summary.txt) · [原始报告及日志](artifacts/round12/raw)

布线后层次汇总为 LUT 97,886、FF 143,937、分布式 RAM LUT 13,089、APM 212、DRM 250、I/O 115。器件表为 CLMA 27,884/30,075（PDS 93%）、CLMS 9,217/9,875（94%）、APM 212/740（29%）、DRM 250/415（61%）。综合为 1,957 组 control set。 [器件资源](artifacts/round12/resource_use_of.txt) · [资源层次](artifacts/round12/resource_hier.txt) · [高扇出](artifacts/round12/high_fanout.txt) · [控制集](artifacts/round12/controlsets.txt)

### 布线后时序

Slow Corner，裕量单位 ns。同域估算频率取 PDS Performance Summary。

| 路径 | 目标 MHz | 估算 MHz | WNS | TNS | WHS | THS |
|---|---:|---:|---:|---:|---:|---:|
| `clk_sys → clk_sys` | 100.0001 | 101.6780 | +0.165 | 0.000 | +0.133 | 0.000 |
| `clk_gpu → clk_gpu` | 120.0001 | 115.7764 | −0.304 | −1.772 | +0.072 | 0.000 |
| `clk_mem → clk_mem` | 125.0000 | 122.8350 | −0.141 | −0.141 | +0.133 | 0.000 |
| `clk_rgmii_ref → clk_eth` | — | — | −0.168 | −0.767 | −0.361 | −1.698 |

相较于第 11 轮 B 组，`clk_sys` 同域 WNS 由 −1.152 ns 改善为 +0.165 ns，`clk_gpu` 由 −1.852 ns 改善为 −0.304 ns，`clk_mem` 由 −0.764 ns 改善为 −0.141 ns。本轮 `clk_gpu` 有 29 个 setup 失败端点，`clk_mem` 有 1 个。完整汇总包含所有路径组、快慢角及恢复/移除检查。 [第 12 轮汇总](artifacts/round12/timing_summary.txt) · [第 11 轮 B 汇总](artifacts/round11/B/timing_summary.txt)

扩展导出与 GUI 原始汇总一致。三个同域各取得 200 个不同 setup 端点。GPU 最差路径从 `u_setup/u_plane/tag_0_r_delay83_r[3]` 到 `u_setup/g_edge[0].output_value_r[0][5]`，1 逻辑级，逻辑/布线延迟为 0.418/7.649 ns。内存域最差路径位于 DDR PHY 内的复位时钟相位调整逻辑。 [GPU 200 条](artifacts/round12/setup_top200_clk_gpu.txt) · [CPU 200 条](artifacts/round12/setup_top200_clk_sys.txt) · [DDR 200 条](artifacts/round12/setup_top200_clk_mem.txt) · [GPU 前 20 明细](artifacts/round12/setup_top20_detail_clk_gpu.txt) · [CPU 前 20 明细](artifacts/round12/setup_top20_detail_clk_sys.txt) · [DDR 前 20 明细](artifacts/round12/setup_top20_detail_clk_mem.txt) · [快慢角保持各 20 条](artifacts/round12/hold_top20.txt)

### 上板日志和启动问题

| 时间（北京时间） | 证据 |
|---|---|
| 20:53:16 | 调试工具已连接 COM7，115200 8N1。 |
| 20:53:40 | 下载前收到了完整启动信息，`CHIP_ID=0xED320001`、`CLK_SYS_HZ=125000000`、`MEM_READY=1`，随后 `Boot SRAM` 并进入 Monitor。 |
| 20:54:22–20:54:31 | PDS 选择本轮 `board_gpu_round12/generate_bitstream/edrv32_fpga_board_gpu_top.sbit`，JTAG Program 成功，`The done bit is 1`。 |
| 21:00:37 | COM7 仍连接，缓冲为 21 条记录（其中 1 条为连接状态），累计 RX 561 字节，最后接收仍为 20:53:40.133。下载后无新增串口字节，Windows 的两个有线网卡在状态快照中显示 Disconnected。板端 Link 灯、LED、复位动作时间未取得。 |
| 用户补充 | 板子网口在测试期间一直连着。Windows 网卡状态保留为主机侧快照，板端协商速率及 RXC 尚未直接测量。 |

[串口原始缓冲及网卡状态](uart/round12-bios.log) · [JTAG 下载记录](artifacts/round12/raw/jtag-configuration.log) · [Programming 控制台](artifacts/round12/raw/jtag-console.log)

**已确认**：旧版输出来自下载前。下载后没有取得 GPU 版预期的 `CHIP_ID=0xED320002`、`CLK_SYS_HZ=100000000` 或 BIOS 菜单。Boot ROM IP 的 IDF 指向原 `board_gpu/init/ip_rom_boot.dat`，已按 DRM 存储布局从本轮生成的 INIT 参数还原全部 2,048 个 64 位字，与原工程和第 12 轮本地 .dat 均逐字一致，含 BIOS 菜单和启动横幅。此检查针对 PDS 工程的 ROM 初值，板上取指情况未取得。

**待板上确认**：GPU 版在四路 PLL 锁定后才放开板级复位，CPU 还等 DDR 就绪和各域的复位副本释放。ETH 收发复位副本也在 CPU 释放条件中，ETH 时钟由 PHY 的 `RGMII_RXC` 经 PLL 提供。若 RXC 无可用时钟，CPU 可在执行 BIOS 前一直受复位。用户报告测试期间网口一直连着。Windows 网卡快照无法判定板端连接或 RXC 状态。板上的 RXC、PLL lock、`ddr_init_done_w`、`mem_ready_r` 和 `rst_sys_n_w` 电平尚未取得。GPU、内存和 RGMII 仍有时序违例，现有证据未定位哪个实际条件首先阻断启动。 [板级复位](../../../fpga/rtl/edrv32_fpga_board_gpu_top.v#L110) · [SoC 复位释放逻辑](../../../rtl/soc/edrv32_soc_reset_ctrl_gpu.v#L155) · [ETH 时钟来源](../../../fpga/rtl/edrv32_fpga_rgmii.v#L50)

后续先观察 CPU 的低有效复位 `rst_sys_n_w`。若持续为低，分别核对四路 PLL lock、板级复位、`ddr_init_done_w` / `mem_ready_r`、ETH 时钟和各域复位副本。若已释放，则检查 Boot ROM 取指和 UART TX 是否有活动。板上探针数据未取得。

| 上板测试 | 结果 |
|---|---|
| BIOS / CHIP_ID | 下载后无串口输出，未取得 GPU CHIP_ID。 |
| `gpu_render.elf` | 未跑，BIOS 无应答。 |
| `gpu_audio.elf` | 未跑，BIOS 无应答。 |
| `gpu_hello.elf` | 未跑，BIOS 无应答。 |
| `gpu_test.elf` — Prism Patrol | 未跑。 |
| `gpu_test.elf` — Candy Canyon | 未跑。 |
| `gpu_test.elf` — 棱炉地宫 | 未跑。 |
| `gpu_test.elf` — 云脊漫游 | 未跑。 |
| 照片 / 视频 | 未取得。 |

## 第 11 轮 Device Map 结果

| 项 | 内容 |
|---|---|
| 实测版本 | 本地 `ced62bb5`，RTL 与任务卡 `b2a27314` 一致 |
| 环境 | Windows PDS 2022.2-SP6.1 build 138931，ADS 综合，Logos2 PG2L200H-6 FBB676 |
| 阶段用时 | Compile 通过（2 分 20 秒），Synthesize 通过（8 分 52 秒），Device Map 通过（1 分 53 秒） |
| 布线门槛 | `clk_gpu` 综合估算 **163.9989 MHz**，WNS **−0.542 ns**，达到 150 MHz 门槛 |
| 回传范围 | A、B 共用的 Compile、Synthesize 和 Device Map。 |

GUI 第一笔 Compile 报 `Flow-0245: There is no top module`；随后重试通过，综合及 Device Map 完成。阶段日志保留该错误原文，未见 APM 级联或列放置错误。[阶段日志](artifacts/round11/flow-excerpts.log)

### Device Map 资源和 APM

| 资源 | 第 10 轮用量 | 第 11 轮用量 | 容量 | 第 11 轮 PDS 占用 |
|---|---:|---:|---:|---:|
| LUT | 103,239 | 98,019 | 159,800 | 62% |
| FF | 157,260 | 143,342 | 319,600 | 45% |
| DRM（36K 等效） | 250 | 250 | 415 | 61% |
| APM | 236 | 212 | 740 | 29% |
| 分布式 RAM | 12,145 | 13,089 | 39,500 | 34% |
| I/O | 115 | 115 | 400 | 29% |
| GPLL | 7 | 7 | 10 | 70% |
| PPLL | 2 | 2 | 10 | 20% |

相较第 10 轮，LUT 少 **5,220**、FF 少 **13,918**、APM 少 **24**，分布式 RAM 增加 **944**。GPU 综合层次为 61,741 LUT、112,575 FF、208 APM。GPU 各子模块中，`u_geometry` 64、`u_setup` 42、`u_texture` 69、`u_pixel` 24、`u_perspective` 8、`u_resolve` 1。[Device Map 资源](artifacts/round11/resource_summary.txt) · [GPU、mem、DISP、AUD 综合层次](artifacts/round11/resource_hier.txt) · [GPU APM 用量](artifacts/round11/apm_usage.txt)

### 综合预估时序

| 时钟域 | 估算 MHz | WNS（ns） | TNS（ns） | WHS（ns） | THS（ns） |
|---|---:|---:|---:|---:|---:|
| `clk_gpu` | 163.9989 | −0.542 | −621.546 | 0.324 | 0.000 |
| `clk_sys` | 112.6621 | −0.876 | −441.123 | 0.324 | 0.000 |
| `clk_mem` | 131.2164 | +0.379 | 0.000 | −0.006 | −0.942 |
| `clk_aud` | 276.6247 | 77.765 | 0.000 | 0.619 | 0.000 |

`clk_mem` 同域 setup WNS 从第 10 轮 **−1.731 ns** 改善至 **+0.379 ns**。两域各有 200 个不同 setup 端点。GPU 最差为 `g_sample[0].span_r[79]/CLK` 到 `u_texture/g_lod[0].amount_r[0]/D`，10 逻辑级。mem 最差为 `u_xbar/u_rbuf/received_r[2][1]/CLK` 到 `u_xbar/u_rbuf/u_ram` 下的 DRM 地址输入，9 逻辑级。[时序汇总](artifacts/round11/timing_summary.txt) · [clk_gpu 200 条](artifacts/round11/setup_top200_clk_gpu.txt) · [clk_mem 200 条](artifacts/round11/setup_top200_clk_mem.txt) · [GPU 前 20 条逐级明细](artifacts/round11/setup_top20_detail.txt)

综合报告记录 **1,953 组 control set**。其 `maximum fanout` 为 31,185，对应控制集表中 `CLK(clk_gpu_w)` 单独时钟项。Device Map 的 GPU 全局时钟网 `ntclkbufg_0` 扇出为 124,721，Other 表中的 GPU 非时钟网 `u_setup/control_enable_w[0]` 为 1,750。[高扇出原表](artifacts/round11/high_fanout.txt)

### A、B 布线设置

| 设置 | A（原工程） | B（副本） |
|---|---:|---:|
| Placement Decongestion | 2 | 4 |
| Slack Weight | 40 | 10 |
| Design Cells Duplication | 开 | 关 |
| Pin Cost Increasing Speed | 600 | 600 |
| LUT6D Packing Strategy | 0 | 0 |
| Dump Router Congestion Plot | 开 | 开 |

A 入口为 `G:/codex_project/EdRV32-FPGA/board_gpu/board_gpu.pds`，B 入口为 `G:/codex_project/EdRV32-FPGA/board_gpu_round11_B/board_gpu_round11_B.pds`。已逐字节核对两份 `_map.adf`、`dmr.db` 和 `.pcf` 一致，两组各自生成 P&R 输出。第 11 轮原始报告快照在 `G:/codex_project/edrv32-card107/build/card107-pds-check/logbackup/round11-device-map`。

### 第 11 轮 B 组最终布局布线结果

**B 组已布通，时序仍有违例。** 测试代码为本地 `ced62bb5`（任务卡 `b2a27314`），使用与 A 相同的 Device Map。PDS 实际参数为 Decongestion 4、Slack Weight 10、关闭单元复制、Pin Cost Increasing Speed 600、LUT6D Packing Strategy 0、开启拥塞导出。P&R 日志于 2026-11-27 21:55:50 完成，随后 GUI 生成布线后时序报告。[P&R 参数和日志原文](artifacts/round11/B/pnr-excerpts.log)

| 阶段 | PDS 报告值 |
|---|---:|
| 布局 | 54.47 秒 |
| 预布线 | 79.243 秒 |
| 详细布线 | 21,199.40 秒 |
| 路由总用时 | 21,831.98 秒 |
| Place & Route 墙钟时间 | 6 小时 24 分 37 秒 |
| Report Timing 墙钟时间 | 3 分 19 秒 |

时钟网在第 5 轮清零，通用布线第 **154** 轮的未布网和 `overused` 均为 0，后续清理在第 **158** 轮归零。PDS 最终确认 **187,014／187,014 条网布通**。拥塞网格从第 7 轮 23,707 个正值格降到第 154 轮 0 个，附件保留了 148 份网格的汇总、首尾原始网格和部分原网名。[逐轮用时及网数](artifacts/round11/B/route-iterations.txt) · [拥塞摘要](artifacts/round11/B/congestion-summary.txt) · [首轮网格](artifacts/round11/B/CongestionPlotMT_0.txt) · [末轮网格](artifacts/round11/B/CongestionPlotMT_147.txt)

布局布线后 **CLMA 28,397／30,075（95%）**、**CLMS 9,290／9,875（95%）**、APM 212／740、DRM 250／415。已保留全部 `Use of` 行及子项。B 组布线日志中未发现涉及 APM 或级联的警告和错误。[全部资源原表](artifacts/round11/B/resource_use_of.txt) · [时钟资源](artifacts/round11/B/clock_utilization.txt) · [APM 日志筛选](artifacts/round11/B/apm-pnr-messages.txt)

#### B 组布线后时序

以下为原 GUI 布线后报告的 Slow Corner 同域数据。Setup 和 hold 的裕量单位均为 ns。

| 时钟域 | 估算 MHz | WNS | TNS | WHS | THS |
|---|---:|---:|---:|---:|---:|
| `clk_gpu` | 134.9941 | −1.852 | −5889.431 | +0.100 | 0.000 |
| `clk_sys` | 109.2641 | −1.152 | −678.162 | +0.104 | 0.000 |
| `clk_mem` | 114.1031 | −0.764 | −89.509 | +0.067 | 0.000 |
| `clk_aud` | 178.3482 | +75.773 | 0.000 | +0.264 | 0.000 |

整片 Slow Corner setup 的 **WNS −1.852 ns、TNS −6657.869 ns**，hold 的 **WHS −0.361 ns、THS −1.698 ns**。最差 hold 出现在 `clk_rgmii_ref → clk_eth`。GPU 最差 setup 从 `u_resolve/fill_y_r[0]` 到 `u_target/u_store/g_segment[10].read_row_r[1]` 的 CE，5 逻辑级。完整报告保留其他时钟域、跨域对和 Fast Corner 数据。[布线后时序汇总](artifacts/round11/B/timing_summary.txt)

用 B 组的 PNR 数据库在独立目录重新导出，汇总表与原 GUI 报告逐项一致。GPU 的 200 条路径为 200 个不同端点，slack 从 −1.852 到 −1.374 ns。各同域 setup 路径按 slack 排序，每域最多 200 条；`clk_serial` 仅有 8 条。另附 GPU 最差 20 条 setup 以及全片最差 20 条 hold 的逐级明细。[GPU 200 条路径](artifacts/round11/B/setup_top200_clk_gpu.txt) · [GPU 前 20 条 setup 明细](artifacts/round11/B/setup_top20_detail.txt) · [前 20 条 hold 明细](artifacts/round11/B/hold_top20.txt) · [导出校验](artifacts/round11/B/timing_export_verification.txt)

原始 B 组日志和 GUI 报告已备份在 `G:/codex_project/edrv32-card107/build/card107-pds-check/logbackup/round11-B-final`。扩大路径数的原始报告保存在 `G:/codex_project/edrv32-card107/build/card107-pds-check/round11-B-post-route-top200/report_timing`。

### 第 11 轮 A 组最终布局布线结果

同第 11 轮 B 组，实测源码本地提交 ced62bb5 对应任务卡 b2a27314，使用同一批 Device Map 产物。PDS 2022.2-SP6.1 build 138931，PG2L200H-6 FBB676。
A 组实际命令为 <code>pnr -plc_decongestion 2 -dump_router_congestion_plot true -slack_weight 40 -pin_cost_increasing_speed 600 -logic_optimize_lut6d_combing_strategy 0</code>。单元复制保持默认开启。P&R 在 2026-11-28 02:15 完成，随后 GUI 导出时序报告。[阶段日志](artifacts/round11/A/pnr-excerpts.log)

**A 组全布通，时序仍有违例。** 总用时 **10 小时 44 分 10 秒**，布局 91.91 秒，预布线 82.785 秒，详细布线 36,286.39 秒，路由总用时 36,850.27 秒。最终布通 **187,322/187,322** 条网络。时钟网第 5 轮清零，通用布线第 281 轮清零，收尾第 286 轮归零。第 284 轮有 65 条未布网，耗时 3,281.441 秒。B 组 P&R 用时 6 小时 24 分 37 秒。
拥塞网格从第 7 轮的 23,383 个正值格降到第 281 轮的 0 个。附每轮未布网、过用数、用时与 275 份拥塞网格统计。[布线逐轮日志](artifacts/round11/A/route-iterations.txt) · [拥塞统计](artifacts/round11/A/congestion-summary.txt)

布线后 CLMA 27896/30075（PDS 93%），CLMS 9152/9875（PDS 93%）。模块层次汇总为 LUT 98184、FF 143505、分布式 RAM LUT 13089、APM 212、DRM 250、I/O 115。P&R 日志中有 0 条匹配的 APM 或级联告警/错误。[器件资源表](artifacts/round11/A/resource_use_of.txt) · [层次资源表](artifacts/round11/A/resource_hier.txt) · [APM 日志核对](artifacts/round11/A/apm-pnr-messages.txt)

#### A 组布线后时序

| 时钟域 | A 估算 MHz | B 估算 MHz | A WNS (ns) | A TNS (ns) | A WHS (ns) | A THS (ns) |
|---|---:|---:|---:|---:|---:|---:|
| clk_gpu | 135.5247 | 134.9941 | -1.823 | -5738.606 | +0.073 | 0.000 |
| clk_sys | 111.8054 | 109.2641 | -0.944 | -267.150 | +0.148 | 0.000 |
| clk_mem | 114.5738 | 114.1031 | -0.728 | -47.662 | +0.068 | 0.000 |
| clk_aud | 234.7414 | 178.3482 | +77.120 | 0.000 | +0.308 | 0.000 |
| clk_eth | 191.3143 | 177.5568 | +2.773 | 0.000 | +0.245 | 0.000 |
| clk_pix | 164.3385 | 169.0046 | +7.383 | 0.000 | +0.243 | 0.000 |
| clk_serial | 720.8199 | 720.8199 | +1.306 | 0.000 | +0.346 | 0.000 |
| rst_clk | 273.2987 | 271.3704 | +4.341 | 0.000 | +0.213 | 0.000 |

慢角最差建立路径为 u_soc/u_gpu/u_core/u_resolve/x0_r[2]/opit_0/CLK → u_soc/u_gpu/u_core/u_target/u_store/tail_read_row_r[3]/opit_0/CE，9 级。慢角最差保持裕量 -0.361 ns，出现在 clk_rgmii_ref → clk_eth。
扩展报告与原 GUI 汇总一致。每个同域最多保留 200 条慢角建立路径，附 clk_gpu 前 20 条建立及快、慢角各 20 条保持明细。[时序汇总](artifacts/round11/A/timing_summary.txt) · [GPU 建立前 200 条](artifacts/round11/A/setup_top200_clk_gpu.txt) · [建立前 20 条明细](artifacts/round11/A/setup_top20_detail.txt) · [保持明细](artifacts/round11/A/hold_top20.txt)

原始工程报告：G:/codex_project/EdRV32-FPGA/board_gpu/place_route、G:/codex_project/EdRV32-FPGA/board_gpu/report_timing。扩展时序报告：G:/codex_project/edrv32-card107/build/card107-pds-check/round11-A-post-route-top200/report_timing/edrv32_fpga_board_gpu_top.rtr。本次只记录 P&R 与时序。

## 第 10 轮 Device Map 结果

| 项 | 内容 |
|---|---|
| 实测版本 | 本地 `74c53048`，RTL 与任务卡 `bfaa8a41` 一致 |
| 环境 | Windows PDS 2022.2-SP6.1 build 138931，ADS 综合，Logos2 PG2L200H-6 FBB676 |
| 工程 | `G:/codex_project/EdRV32-FPGA/board_gpu/board_gpu.pds` |
| 阶段用时 | Compile 通过（2 分 25 秒），Synthesize 通过（9 分 57 秒），Device Map 通过（2 分 02 秒） |
| 布线门槛 | `clk_gpu` 综合估算 **166.0689 MHz**，WNS **−0.466 ns**，满足本轮 150 MHz 门槛 |
| 范围 | 北京时间 2026-11-26 22:43:14 采集。本次回传截至 Device Map。 |

三个阶段的日志均无 `E:` 行。[阶段日志](artifacts/round10/flow-excerpts.log)

### Device Map 资源

| 资源 | 第 9 轮用量 | 第 10 轮用量 | 容量 | 第 10 轮 PDS 占用 |
|---|---:|---:|---:|---:|
| LUT | 116,167 | 103,239 | 159,800 | 65% |
| FF | 174,211 | 157,260 | 319,600 | 50% |
| DRM（36K 等效） | 254 | 250 | 415 | 61% |
| APM | 243 | 236 | 740 | 32% |
| 分布式 RAM | 11,974 | 12,145 | 39,500 | 31% |
| I/O | 115 | 115 | 400 | 29% |
| GPLL | 7 | 7 | 10 | 70% |
| PPLL | 2 | 2 | 10 | 20% |

相较第 9 轮，LUT 少 **12,928**、FF 少 **16,951**、DRM 少 **4**、APM 少 **7**。综合层次中，GPU 使用 66,944 LUT、126,731 FF，`u_mem` 使用 3,559 LUT、4,034 FF，`u_disp` 使用 1,671 LUT、2,168 FF。GPU、mem、DISP 的子模块在层次表中单列。[Device Map 资源原文](artifacts/round10/resource_summary.txt) · [完整综合层次表](artifacts/round10/resource_hier.txt)

### 综合预估时序

| 时钟域 | 估算 MHz | WNS（ns） | TNS（ns） | WHS（ns） | THS（ns） |
|---|---:|---:|---:|---:|---:|
| `clk_gpu` | 166.0689 | −0.466 | −121.927 | 0.324 | 0.000 |
| `clk_sys` | 115.3659 | −0.668 | −79.536 | 0.324 | 0.000 |
| `clk_mem` | 102.7644 | −1.731 | −85.775 | −0.006 | −0.942 |
| `clk_aud` | 276.6247 | 77.765 | 0.000 | 0.619 | 0.000 |

GPU 综合估算从 **153.6182 MHz** 提升至 **166.0689 MHz**。全设计汇总 WNS **−1.731 ns** 对应 `clk_mem`。综合报告包含 200 个不同端点的 GPU setup 路径，slack 从 −0.466 ns 到 −0.141 ns。最差路径为 `u_write_dma/alloc_ptr_r/CLK` 到 `u_write_dma/g_keep[1].first_keep_r[24]/D`，5 逻辑级。[所有时钟域时序](artifacts/round10/timing_summary.txt) · [GPU 最差 200 条 setup 路径](artifacts/round10/setup_top200_clk_gpu.txt) · [前 20 条逐级明细](artifacts/round10/setup_top20_detail.txt)

### 高扇出

综合报告记录 1,880 组控制集，`maximum fanout` 为 36,097，对应控制集表的单独时钟项 `CLK(clk_gpu_w)`。Device Map 中 `ntclkbufg_0` 为 GPU 全局时钟网，扇出 137,957。Other 表中的 GPU 非时钟网包括 `u_setup/control_enable_w[0]`（1,750）、`u_geometry/u_project/pipeline_enable_w[5]`（1,585）和 `u_texture/address_slot_0_r_d5_r[1]`（1,573）。[Clock、Reset、CE、Other 原表](artifacts/round10/high_fanout.txt)

原始阶段报告和日志快照存于 `G:/codex_project/edrv32-card107/build/card107-pds-check/logbackup/round10-device-map-20261126-224314`。

### 第 10 轮布局与布线进度

截至 **2026-11-26 23:06:38（北京时间）**，布局已完成，通用布线最新完成到 **第 11 轮**。PDS 日志最近写入时间为 23:05:20。本次覆盖全部已经写入日志的轮次，尚无本轮 P&R 结束记录或布线后时序。[布局阶段日志](artifacts/round10/placement-excerpts.log) · [布线日志](artifacts/round10/route-progress.log)

PDS 报告布局用时 **92.39 秒**，预布线用时 **86.124 秒**，时钟网在第 **5** 轮全部布通。布局结束的全设计 `Worst slack` 为 `-2394`，`TNS` 为 `-9124844`（PDS 日志原值）。[布局时钟资源](artifacts/round10/placement-clock-utilization.txt)

| 通用布线迭代 | PDS `MT total route time`（秒） | 未布网 | `overused` |
|---:|---:|---:|---:|
| 7 | 23.130 | 171,514 | 1,181,958 |
| 8 | 29.039 | 155,564 | 984,069 |
| 9 | 51.248 | 141,765 | 807,525 |
| 10 | 122.441 | 130,645 | 687,674 |
| 11 | 224.394 | 122,209 | 603,127 |

同为通用布线第 11 轮，第 9 轮用时 2,016.117 秒、未布网 161,152、`overused` 965,636，第 10 轮对应为 224.394 秒、122,209 条和 603,127。本轮最终收敛结果仍待布线结束。

PDS 布线日志已报告迭代的计数原值随附件上传。当前 P&R 日志未见 `E:` 行。[拥塞与轮次摘要](artifacts/round10/route-congestion.txt)

原始快照保存在 `G:/codex_project/edrv32-card107/build/card107-pds-check/logbackup/round10-pnr-20261126-230638`。

### 第 10 轮补充时序

按补充任务，已从本轮原始 ADS 综合报告导出 **50 条 `clk_mem → clk_mem` setup 路径**，包含起点、终点、裕量和逻辑级数。Slack 范围 **−1.731 至 −0.360 ns**。最差路径从 `u_soc/u_aud/u_dma/rd_ptr_o[5]/CLK` 到 `u_soc/u_aud/u_dma/m_axi_araddr_o[5]/CE`，**19 逻辑级**。[clk_mem 最差 50 条路径](artifacts/round10/setup_top50_clk_mem.txt)

### 第 10 轮布局布线结束情况

第 10 轮没有布通。记录到通用布线第 **152 轮**，当轮耗时 **357.824 秒**，剩 **4,828 条未布网**和 **8,685** 个 `overused`。最少未布网出现在第 **145 轮**，为 **4,545 条**，当轮 `overused` 为 **8,115**。路由日志最后写入于 2026-11-27 14:48:38（北京时间），随后 PDS GUI 日志记录 `E: Flow-0127: Process exits abnormally.`。[布线及异常日志](artifacts/round10/final-route.log) · [全部已记录轮次](artifacts/round10/route-final-iterations.txt)

本轮 `.prr` 为 0 字节，目录中的 `fail_route_nets.txt` 仍为第 9 轮文件。第 10 轮未取得最终未布网模块分布、CLMA／CLMS 等 `Use of` 行、P&R 最终总用时和布线后时序。布局与综合数据见本轮前面的报告。

## 第 9 轮资源、时序与布局快照

| 项 | 内容 |
|---|---|
| 实测版本 | 本地 `1f540308`，RTL 与任务卡 `4426bf9e` 一致 |
| 环境 | Windows PDS 2022.2-SP6.1 build 138931，ADS 综合，Logos2 PG2L200H-6 FBB676 |
| 工程 | `G:/codex_project/EdRV32-FPGA/board_gpu/board_gpu.pds` |
| 阶段用时 | Compile 通过（2 分 33 秒），Synthesize 通过（10 分 27 秒），Device Map 通过（2 分 19 秒） |
| 布线门槛 | `clk_gpu` 综合估算 **153.6182 MHz**，WNS **−0.954 ns**，满足本轮 150 MHz 门槛（WNS ≥ −1.11 ns） |
| 截取状态 | 北京时间 2026-11-26 17:29:05。P&R 于 17:27:15 启动，截取时在第 1 次全局布局。最终布线耗时、拥塞和布线后时序未取得。 |

截至快照，Compile、Synthesize、Device Map 和 P&R 日志均无 `E:` 行。[阶段日志](artifacts/round9/flow-excerpts.log)

### Device Map 资源

| 资源 | 第 8 轮用量 | 第 9 轮用量 | 容量 | 第 9 轮 PDS 占用 |
|---|---:|---:|---:|---:|
| LUT | 107,291 | 116,167 | 159,800 | 73% |
| FF | 185,127 | 174,211 | 319,600 | 55% |
| DRM（36K 等效） | 332 | 254 | 415 | 62% |
| APM | 217 | 243 | 740 | 33% |
| 分布式 RAM | 5,999 | 11,974 | 39,500 | 31% |
| I/O | 115 | 115 | 400 | 29% |
| GPLL | 7 | 7 | 10 | 70% |
| PPLL | 2 | 2 | 10 | 20% |

相较第 8 轮，DRM 少 **78** 块，FF 少 **10,916** 个，LUT 多 **8,876** 个，分布式 RAM 多 **5,975** 个，APM 多 **26** 个。综合层次报告显示，GPU 的 DRM 从 **269.5** 降到 **191.5**，其中 `u_perspective` 从 **25** 降到 **1**，`u_setup` 从 **33.5** 降到 **1**。[Device Map 资源原文](artifacts/round9/resource_summary.txt) · [GPU 各子模块及完整综合层次表](artifacts/round9/resource_hier.txt)

`ip_lutram_gpu_table` 生成结果为 0 错误、0 警告，实际 8 个端口与包装一致。确认 **64 × 72、组合读、输出不寄存、无初始化**。综合层次表记录 220 个该 IP 的实现实例，合计 7,467 个分布式 RAM LUT。[IP 生成记录、参数和端口](artifacts/round9/ip_lutram_gpu_table.txt)

### 综合预估时序

| 时钟域 | 估算 MHz | WNS（ns） | TNS（ns） | WHS（ns） | THS（ns） |
|---|---:|---:|---:|---:|---:|
| `clk_gpu` | 153.6182 | −0.954 | −1759.131 | 0.324 | 0.000 |
| `clk_sys` | 116.6444 | −0.573 | −83.752 | 0.324 | 0.000 |
| `clk_mem` | 109.2061 | −1.157 | −69.531 | −0.006 | −0.942 |
| `clk_aud` | 276.6247 | 77.765 | 0.000 | 0.619 | 0.000 |

`clk_gpu` 综合估算由第 8 轮的 **114.9311 MHz** 提升至 **153.6182 MHz**，全设计汇总 WNS **−1.157 ns** 对应 `clk_mem`。原 GUI 综合报告已包含 200 条 GPU setup 路径，核对为 200 个不同端点，slack 从 −0.954 ns 到 −0.557 ns。最差路径从 `u_soc/u_gpu/u_core/sample_quad_select_r/CLK` 到 `u_soc/u_gpu/u_core/u_texture/g_lod[0].amount_r[1]/D`，9 逻辑级。[所有时钟域时序](artifacts/round9/timing_summary.txt) · [GPU 最差 200 条 setup 路径](artifacts/round9/setup_top200_clk_gpu.txt) · [前 20 条逐级明细](artifacts/round9/setup_top20_detail.txt)

### 高扇出

综合报告记录 2,257 组控制集，`maximum fanout` 为 37,705，对应控制集表的单独时钟项 `CLK(clk_gpu_w)`。Device Map 的 GPU 全局时钟网 `ntclkbufg_0` 扇出为 150,511。Other 表中 GPU 的 `u_geometry/project_input_ready_w` 为 3,002，`u_setup/enable_w` 为 2,097。[Clock、Reset、CE、Other 原表](artifacts/round9/high_fanout.txt)

原始日志和报告快照存于 `G:/codex_project/edrv32-card107/build/card107-pds-check/logbackup/round9-20261126-172905`。

### 第 9 轮最终布局布线结果

P&R 于 2026-11-26 20:18:20（北京时间）以 `Route-0039` 和 `Route-0008` 结束。通用布线第 11 轮耗时 **2,016.117 秒**，超过单轮 2,000 秒上限，当轮报告 **161,152 条未布网**、`overused` **965,636**。工具另有 `Total net: 224179, route succeed net: 117774` 的结束统计，其口径与迭代计数分别保留。[逐轮拥塞摘要](artifacts/round9/route-congestion.txt) · [失败日志原文](artifacts/round9/final-route.log)

| 阶段 | PDS 用时 |
|---|---:|
| Compile | 2 分 33 秒 |
| Synthesize | 10 分 27 秒 |
| Device Map | 2 分 19 秒 |
| Place | 1,363.02 秒 |
| Route（失败） | 6,838.25 秒 |
| P&R 阶段墙钟合计 | 2 小时 51 分 06 秒 |

布局结束时，PDS 的全局 `Worst slack` 为 `-2358`、`TNS` 为 `-6274897`（路由日志原值）。布线后各时钟域 WNS/TNS/WHS/THS、clk_gpu 最差路径、比特流及上板结果未取得。可用的各时钟域数据是本轮综合估算。[综合时序](artifacts/round9/timing_summary.txt)

原始最终 P&R 日志、失败资源报告和未布网清单已备份到 `G:/codex_project/edrv32-card107/build/card107-pds-check/logbackup/before-round10/place_route`。

### 第 9 轮未布网模块分布

按 PDS 最终 `fail_route_nets.txt` 的 `design net:` 网名统计，清单共有 **106,405 条不同的网**。该总数等于 PDS 最终 `Total net` 224,179 减去 `route succeed net` 117,774。以下按网名的层次前缀归类。

| 排名 | 一级统计模块 | 网数 | 下一级最多的模块 | 网数 |
|---:|---|---:|---|---:|
| 1 | `u_soc/u_gpu/u_core/u_geometry` | 21,809 | `u_clip` | 12,081 |
| 2 | `u_soc/u_cpu` | 14,358 | `u_core` | 9,663 |
| 3 | `u_soc/u_gpu/u_core/u_perspective` | 8,039 | 模块直接网 | 4,359 |

附件列出所有一级归类、前三组的下一级分布和 50 条 PDS 原网名。[第 9 轮未布网统计](artifacts/round9/unrouted-by-module.txt)

## 第 8 轮 Device Map 结果

| 项 | 内容 |
|---|---|
| 实测版本 | 本地 `18a9395f`，RTL 与任务卡 `38095a12` 一致 |
| 环境 | Windows PDS 2022.2-SP6.1 build 138931，ADS 综合，Logos2 PG2L200H-6 FBB676 |
| 工程 | `G:/codex_project/EdRV32-FPGA/board_gpu/board_gpu.pds` |
| 阶段与用时 | Compile 通过（3 分 33 秒），Synthesize 通过（15 分 37 秒），Device Map 通过（2 分 16 秒） |
| 布线门槛 | `clk_gpu` 综合估算 **114.9311 MHz**，WNS **−3.145 ns**，低于第 8 轮要求的 150 MHz（WNS ≥ −1.11 ns） |
| 采集状态 | 北京时间 2026-11-26 15:05:17。日志显示 15:00:46 已启动 P&R，采集时处于布局，未取得本轮布线后报告。 |

[阶段日志](artifacts/round8/flow-excerpts.log)

### Device Map 资源

| 资源 | 第 7 轮用量 | 第 8 轮用量 | 容量 | 当前 PDS 占用 |
|---|---:|---:|---:|---:|
| LUT | 117,864 | 107,291 | 159,800 | 68% |
| FF | 148,974 | 185,127 | 319,600 | 58% |
| DRM（36K 等效） | 343 | 332 | 415 | 80% |
| APM | 227 | 217 | 740 | 30% |
| 分布式 RAM | 6,328 | 5,999 | 39,500 | 16% |
| I/O | 115 | 115 | 400 | 29% |
| GPLL | 7 | 7 | 10 | 70% |
| PPLL | 2 | 2 | 10 | 20% |

与第 7 轮相比，LUT 少 10,573、DRM 少 11、APM 少 10，FF 多 36,153。综合层次表显示 `u_geometry` 的 FF 从 19,135 增至 40,215，`u_setup` 从 6,317 增至 30,988；`u_perspective` 从 24,407 降至 13,479，DRM 从 41 降至 25，APM 从 16 降至 8。[Device Map 资源原文](artifacts/round8/resource_summary.txt) · [综合层次资源表](artifacts/round8/resource_hier.txt)

### 综合预估时序和高扇出

| 时钟域 | 估算 MHz | WNS（ns） | TNS（ns） |
|---|---:|---:|---:|
| `clk_gpu` | 114.9311 | −3.145 | −10849.357 |
| `clk_sys` | 115.7130 | −0.642 | −82.148 |
| `clk_mem` | 118.7790 | −0.419 | −15.351 |
| `clk_aud` | 276.6247 | 77.765 | 0.000 |

`clk_gpu` 综合估算从第 7 轮的 50.2539 MHz 提升至 114.9311 MHz。补跑时复用第 8 轮的 Compile ADF 和原 FDC，在独立 G 盘目录执行 ADS 综合，设置 `-max_path 200 -nworst 1 -clock_group_limit {clk_gpu}`。PDS 输出并核对了 200 条同域 setup 路径及 200 个不同端点，slack 从 −3.145 ns 到 −2.266 ns。最差路径仍为 `u_geometry/u_project/N788_m1/CLK` 到 `N788_m4/Z[19]`，11 逻辑级。时序和综合资源数字与原 GUI 综合报告一致。[全部时钟域估算](artifacts/round8/timing_summary.txt) · [GPU 最差 200 条 setup 路径](artifacts/round8/setup_top200_clk_gpu.txt) · [GPU 前 20 条逐级明细](artifacts/round8/setup_top20_detail.txt) · [补跑结果对照](artifacts/round8/setup_export_comparison.txt)

综合报告记录 2,110 组控制集，`maximum fanout` 为 35,549，对应控制集表中的 `CLK(clk_gpu_w)` 单独时钟项。Device Map 的全局 GPU 时钟网 `ntclkbufg_0` 扇出为 155,587。Other 表中 GPU 非时钟信号包括 `u_palette/g_current[0].u_ram/rd_en_r`（2,592）和 `u_geometry/polygon_accept_w`（2,129）。Reset、CE 和 Other 三张原表均已回传。[高扇出报告](artifacts/round8/high_fanout.txt)

原始日志和报告快照存于 `G:/codex_project/edrv32-card107/build/card107-pds-check/logbackup/round8-device-map-20261126-150517`。

## 第 7 轮进度快照

| 项 | 内容 |
|---|---|
| 截取时间 | 2026-11-25 21:00:47（北京时间） |
| 实测代码 | 本地 `574b1e39`，RTL 与任务卡 `1ff65121` 一致 |
| 工程 | `G:/codex_project/EdRV32-FPGA/board_gpu/board_gpu.pds` |
| 工具与器件 | PDS 2022.2-SP6.1 build 138931，ADS 综合，Logos2 PG2L200H-6 FBB676 |
| 状态 | Compile、Synthesize、Device Map 和布局已完成。通用布线最新完成到第 12 轮，仍有 120,352 条网未布。 |

### 流程用时和布线进度

| 阶段 | 结果 | 用时 |
|---|---|---:|
| Compile | 完成 | 2 分 22 秒（阶段墙钟） |
| Synthesize | 完成 | 14 分 04 秒（阶段墙钟） |
| Device Map | 完成，第 5 轮的 FF 超限告警未再出现 | 2 分 57 秒（阶段墙钟） |
| Place | 完成 | 327.86 秒（PDS `Total placement takes`） |
| Route | 进行中，时钟网在第 4 轮全部布通 | 总用时未取得，`Pre route` 为 98.673 秒 |

P&R 于 19:44:56 开始。截取时最近一次日志写入为 20:58:56，PDS Shell 进程仍在。各阶段的现有日志均无 `E:` 行。布局日志记录了 `Place-2039`，涉及 `clk_i_ibuf/opit_1` 与 `u_pll_sys/u_gpll/gpll_inst` 的站点不兼容，工具随后完成布局并进入布线。[阶段用时与错误行](artifacts/round7/flow-excerpts.log) · [布局与布线原文](artifacts/round7/route-progress.log)

| 通用布线迭代 | 未布网 | `overused` | PDS `MT total route time`（秒） |
|---:|---:|---:|---:|
| 6 | 196,009 | 1,492,533 | 32.741 |
| 7 | 184,204 | 1,289,628 | 45.550 |
| 8 | 173,990 | 1,106,242 | 95.329 |
| 9 | 164,899 | 975,239 | 240.252 |
| 10 | 158,071 | 886,395 | 314.284 |
| 11 | 133,321 | 783,027 | 794.134 |
| 12 | 120,352 | 682,056 | 1311.289 |

未布网和超用计数均在下降，每轮报告的耗时持续上升。最终布线结果、拥塞图和 P&R 总用时未取得。[布线进度原文](artifacts/round7/route-progress.log)

### 资源和新 IP

| Device Map 资源 | 用量 | 容量 | PDS 占用 |
|---|---:|---:|---:|
| LUT | 117,864 | 159,800 | 74% |
| FF | 148,974 | 319,600 | 47% |
| DRM（36K 等效） | 343 | 415 | 83% |
| APM | 227 | 740 | 31% |
| Distributed RAM | 6,328 | 39,500 | 17% |
| I/O | 115 | 400 | 29% |
| GPLL | 7 | 10 | 70% |
| PPLL | 2 | 10 | 20% |

Device Map 的 FF 比第 5 轮 DRC 计数少 **171,866（53.57%）**。同口径的综合 FF 从 320,874 降到 149,008。GPU 层次从 286,085 降到 114,219 FF，其中 `u_perspective` 从 161,622 降到 24,407 FF，APM 从 48 降到 16；`u_raster` 从 51,448 降到 27,201 FF。综合报告的控制集从 1,544 增至 1,901，`maximum fanout` 从 156,088 降至 39,816。[Device Map 资源表](artifacts/round7/resource_summary.txt) · [综合层次资源表](artifacts/round7/resource_hier.txt)

`ip_ram_gpu_delay` 于 19:25 生成成功，0 错误、0 警告。实际 10 个端口与包装一致，数据 72 位、地址 9 位，读时钟使能开启、输出寄存器关闭、无初始化。综合层次共找到 51 个该 IP 的 DRM36K 实例，每个用 1 块。[IP 日志、参数、端口和综合实例计数](artifacts/round7/ip_ram_gpu_delay.txt)

### 当前时序

下表为 ADS 综合后、布局前的 Slow Corner 同域时序，单位 ns。

| 时钟域 | WNS | TNS | WHS | THS |
|---|---:|---:|---:|---:|
| `clk_gpu` | −14.342 | −67269.698 | 0.324 | 0.000 |
| `clk_sys` | −0.526 | −59.608 | 0.324 | 0.000 |
| `clk_mem` | −0.402 | −18.440 | −0.006 | −0.942 |
| `clk_aud` | 77.765 | 0.000 | 0.619 | 0.000 |

综合报告列出 3 条 `clk_gpu` setup 路径，均为 −14.342 ns、41 逻辑级，从 `u_setup/g_attribute[1].value_r_1/CLKB` 到 `u_setup/u_plane/N156_m2/Y[9]`、`Y[10]`、`Y[11]`。布线后时序、`clk_gpu` 最差 200 条 setup 路径和最差 20 条明细待 P&R 完成。比特流和上板结果未取得。[综合时序汇总](artifacts/round7/timing_summary.txt) · [3 条 GPU setup 路径明细](artifacts/round7/synthesis-clk_gpu-setup.txt)

Windows 上保留了这次快照的原始日志和报告，目录为 `G:/codex_project/edrv32-card107/build/card107-pds-check/logbackup/round7-20261125-210047`。

## 第 5 轮及更早记录

| 项 | 内容 |
|---|---|
| 当前状态 | 第 5 轮 Compile 和 Synthesize 完成，Device Map 因 FF 超出容量报 `DRC-0018` |
| 实测代码 | 本地 HEAD `fd019a94`，RTL 与任务卡提交 `7bb2560e` 一致，包含 `ba1ab19f` 的 8 个 RTL 文件修复 |
| 测试时间 | 2026-11-24，Windows PDS 日志时间 22:09–22:35（北京时间） |
| PDS 版本 | Windows PDS 2022.2-SP6.1 build 138931，ADS 综合 |
| 器件 | Logos2 PG2L200H-6 FBB676 |
| 工程 | `G:/codex_project/EdRV32-FPGA/board_gpu/board_gpu.pds` |
| 输入 | 顶层 `edrv32_fpga_board_gpu_top`、宏 `FPGA_MODE`、GPU 专用 FDC、原工程 IP |

### 第 5 轮流程结果

| 阶段 | 结果 | 墙钟用时 | 进程 CPU 用时 | 峰值内存池 |
|---|---|---:|---:|---:|
| Compile | 完成，`rtl-infer` 通过，本轮无 `E:` 行 | 2 分 55 秒 | 16 秒 | 924 MB |
| Synthesize | 完成，报告寄存器超限警告 | 20 分 13 秒 | 6 分 30 秒 | 5,080 MB |
| Device Map | `DeviceMap-2003`、`DRC-0018`，容量检查失败 | 2 分 33 秒 | 55 秒 | 4,357 MB |
| Place、Route | 未开始 | 未取得 | 未取得 | 未取得 |

第 4 轮在 19 秒时因 `Sdm-4000` 中止。第 5 轮未复现该错误，也未见之前的内部崩溃或多驱动错误。Device Map 使用 320,840 个 FF，器件提供 319,600 个，**超出 1,240 个，约 0.39%**。[阶段日志及全部错误行](artifacts/round5/flow-excerpts.log)

### 资源

| 资源 | 综合用量 | 器件容量 | 占用 |
|---|---:|---:|---:|
| LUT | 141,214 | 159,800 | 88.37% |
| FF | 320,874 | 319,600 | 100.40% |
| LUT 作分布式 RAM（计入 LUT 总数） | 4,613 | 39,500 | 11.68% |
| DRM（36K 等效） | 296 | 415 | 71.33% |
| APM | 271 | 740 | 36.62% |
| I/O | 115 | 400 | 28.75% |
| PLL 基元 | 7 个 GPLL、2 个 PPLL | 未取得 | 未取得 |

综合超出 1,274 个 FF，Device Map 的容量检查使用另一个计数 320,840。最终 Device Map 资源汇总在 `multiseed_summary.csv` 里为 NA，表中其余数字均来自综合。[资源原文](artifacts/resource_summary.txt)

| 综合层次（包含子模块） | LUT | FF | 分布式 RAM LUT | APM | DRM |
|---|---:|---:|---:|---:|---:|
| `u_soc/u_gpu` | 101,007 | 286,085 | 3,372 | 260 | 233.5 |
| `u_soc/u_gpu/u_core/u_perspective` | 32,457 | 161,622 | 0 | 48 | 2 |
| `u_soc/u_gpu/u_core/u_raster` | 12,580 | 51,448 | 0 | 0 | 0 |
| `u_soc/u_gpu/u_core/u_geometry` | 13,724 | 21,346 | 262 | 68 | 1 |
| `u_soc/u_cpu` | 19,189 | 12,109 | 680 | 4 | 27 |

GPU 占全片综合 FF 的 89.16%，其中 `u_perspective` 单独占全片的 50.37%。综合报告有 1,544 组控制集，284,656 个 FF 带 CE 且没有同步或异步置位、复位。综合的 `u_palette` 层次共用 8 个 DRM，与 8 个 `palette_segment` 实例的配置相符。[完整层次资源表](artifacts/resource_hier.txt)

### 综合预估时序

以下为 ADS 综合后、布局前的 Slow Corner 估算。同域路径的 slack 单位为 ns。

| 时钟域 | 请求 MHz | 估算 MHz | WNS | TNS | WHS | THS |
|---|---:|---:|---:|---:|---:|---:|
| `clk_gpu` | 180.0002 | 43.3514 | −17.510 | −163756.564 | 0.324 | 0.000 |
| `clk_sys` | 125.0001 | 115.0076 | −0.695 | −43.644 | 0.324 | 0.000 |
| `clk_mem` | 125.0000 | 119.2464 | −0.386 | −13.246 | −0.006 | −0.942 |
| `clk_aud` | 12.2880 | 276.6247 | 77.765 | 0.000 | 0.619 | 0.000 |

综合估算的 GPU 最差 setup 路径为 `u_soc/u_gpu/u_core/u_texture/log2_w_r[3]/CLK` 到 `u_soc/u_gpu/u_core/u_texture_ram/g_bank[3].read_addr_r[0]/D`，28 逻辑级，slack −17.510 ns。[时序汇总](artifacts/timing_summary.txt) · [已报告的路径索引](artifacts/round5/synthesis-path-index.txt) · [20 条最差 setup 明细](artifacts/round5/synthesis-setup-top20.txt) · [20 条最差 hold 明细](artifacts/round5/synthesis-hold-top20.txt)

布局布线时序、每时钟域布线后最差 200 条路径、拥塞、比特流和上板结果均未取得。原始报告为 `G:/codex_project/EdRV32-FPGA/board_gpu/synthesize/edrv32_fpga_board_gpu_top.snr`，阶段日志在同一工程的 `compile/run.log`、`synthesize/run.log`、`device_map/run.log` 和 `pds.log`。

### IP 与 PLL

13 个新 IP 均在 GUI 生成成功。逐项比对生成的 IDF 端口与当前 RTL 例化，13 项端口名称均一致。13 条原始成功记录见 [PDS GUI 日志节选](artifacts/compile/pds-gui-excerpts.log)。

| IP | 核对结果 |
|---|---|
| `ip_ram_gpu_texture_segment` | PDS 实际为 `a_*` / `b_*` 端口，共 16 个。每端地址 11 位、数据 16 位，字节写使能 2 位。|
| `ip_ram_gpu_palette_segment` | 同样为 `a_*` / `b_*`，共 14 个。每端地址 10 位、数据 20 位，整字写。生成 RTL 的地址和数据各展开一次，单实例为 1 个 `GTP_DRM36K_E1`。设计例化 8 个，整片 Device Map 占用待测。|
| `ip_rom_gpu_recip_q30`、`ip_rom_gpu_recip_p18` | 两个 IDF 都保存 `INIT_EN=true`、`INIT_FORMAT=HEX` 和所选 .dat 绝对路径。生成文件中每个 ROM 的 1024 个 18 位初值均与对应 .dat 逐字相等。|

| 时钟 | 目标 MHz | 生成配置 MHz | VCO / IDIV / MDIV / FDIV / ODIV0 | 误差 ppm |
|---|---:|---:|---|---:|
| clk_gpu | 180 | 180.00000000 | 1147.5 / 1 / 2 / 21.25 / 6.375 | 0.00 |
| clk_aud | 12.288 | 12.28798343 | 1112.0625 / 2 / 1 / 82.375 / 90.5 | −1.35 |

频率由生成的 IDF 分频参数计算。上板实测频率未取得。[PLL 参数](artifacts/pll.txt)

### 第 1 轮 Compile 诊断（历史记录）

| 范围 | 结果 | 用时（墙钟 / CPU） | 证据 |
|---|---|---|---|
| 整片 `board_gpu` | 源码分析 2.375 s、层次展开 1.581 s、编译准备 2.455 s，三步均通过。随后 `rtl-infer` 中 `pds_shell` 崩溃，报 `Flow-0189`。 | 10 分 51 秒 / 1 分 51 秒 | [整片 Compile 日志](artifacts/compile/board-compile-excerpts.log) |
| 独立 GPU 顶层 `edrv32_gpu` | 仅导入 `gpu.f` 的 RTL 和 GPU 存储 IP。层次展开通过，随后同样在 `InferWriteMode.cpp:2983` 崩溃。 | 6 分 45 秒 / 1 分 24 秒 | [GPU-only 日志](artifacts/compile/gpu-only-compile-excerpts.log) |
| 单独编译写 DMA、32×32 strobe RAM、简化纹理队列写入 | 三组均通过 | 5 秒、3 秒、3 秒 | [小工程日志](artifacts/compile/isolated-probes-excerpts.log) |

整片和 GPU-only 都在打印 `Found Ram strobe_r, depth=32, width=32` 后报内部错误。写 DMA 原模块和该数组单独编译均通过，导致崩溃的具体阵列或连接组合尚未定位。纹理队列含动态寻址、多处写入和按 lane 分段写入。PDS 对 `completed_r` 报反馈多路选择器警告，相关精简样例通过。对 `rtl/gpu` 的 36 个 Verilog 文件运行仓库风格检查，结果为 0 告警。此前的 `Verilog-4119` 是更新前的端口差异，已经过修复，当前运行通过层次展开。

[GPU-only 复现脚本](artifacts/compile/compile-gpu-only.tcl)使用两个环境变量。将 `EDRV32_REPO` 设为结果分支的源码根目录，将 `BOARD_GPU_IPCORE` 设为现有 board_gpu 工程的 ipcore 目录。另建空目录作为工作目录，以同版本 PDS 运行 `pds_shell.exe -file <脚本路径> -work_dir <工作目录> -project_name gpu_compile_probe`。

原始日志在 Windows 的 `G:/codex_project/EdRV32-FPGA/board_gpu/pds.log`、`compile/run.log` 和 `G:/codex_project/edrv32-card107/build/card107-pds-check/compile-crash/`。附件保留原始行号和崩溃调用栈。

卡 109 随后将 RAM 推断崩溃定位到 `edrv32_gpu_unpack` 的跨通道共享数组，并单独定位了 `edrv32_gpu_clip` 的多驱动问题。两处修复均已进入第 5 轮的代码基线。[卡 109 复现与日志](https://github.com/zc100116/EdRV32-Competition-2026/tree/win/20261124-109-gpu-compile-bisect/tasks/win/20261124-109-gpu-compile-bisect)
