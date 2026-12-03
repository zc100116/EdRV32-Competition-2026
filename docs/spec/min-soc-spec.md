# EdRV32 最小 SoC 规格说明书（CPU v2 板级实测）

| 项 | 内容 |
|---|---|
| 版本 | v0.2 |
| 日期 | 2026-12-02 |
| 状态 | 草案（组成、六种配置、SRAM 128 KiB、clk_sys 150 MHz、统一测试程序初始化进 SRAM、沿用 BIOS v0.18、CoreMark 最佳编译选项均由用户 2026-12-02 决定） |
| 范围 | `edrv32_min_soc_top` 及其内部、板级顶层 `edrv32_fpga_board_min_top` 和六个配置顶层、板级统一测试程序 |
| 关联文档 | `cpu-v2-spec.md` v1.0、`fpu-spec.md` v1.0；GPU SoC 规格 `gpu-soc-spec.md` v0.5（下称“GPU 规格”）；视觉 SoC 规格 `edrv32-soc-spec.md` v0.23（下称“视觉规格”）；`docs/testplan/min-soc-testplan.md`；`docs/plan/min-soc-plan.md` |

本文没有写到的内容按 GPU 规格执行，GPU 规格没有写到的按视觉规格执行。GPU 项目和视觉项目的文件（规格、RTL、文件列表、地址映射）在本项目中不得修改；需要的改动在本项目自己的文件中实现。

---

## 1. 概述

用途：把冻结的 CPU v2（W1/W2 × NONE/F/FD）放进只含必要部件的 SoC，在 PG2L200H 板上测量真实性能，并检查浮点、中断、cache、异常、DDR 等功能。

组成：CPU v2（含 L1 I$/D$ 和 APB cache 维护口）、系统子系统（系统互连、Boot ROM、SRAM、UART0、GPIO0、I2C0、SYSCTRL、CLINT、PLIC、reset_ctrl）、存储子系统（DDR 网关、mem_xbar、DDR3 控制器）。不含 GPU、DISP、AUD、ETH、VIN、PIX、GEO、RND、NPU。

上电后 BIOS v0.18（`sw/boot`，不改协议）不进入菜单时直接跳到 SRAM，运行由 bitstream 初始化进 SRAM 的统一测试程序（第 7 节），结果从 UART0 输出。

## 2. 模块清单

| 模块 | 来源 | 本项目的改动 |
|---|---|---|
| CPU | `edrv32_cpu2_top`，`cpu-v2-spec.md` v1.0 | 无；`ISSUE_WIDTH`、`FPU_FORMAT` 由配置顶层设置 |
| 系统子系统 | GPU 项目 `edrv32_sys_subsys_gpu` | 复制为 `edrv32_sys_subsys_min`：SRAM 128 KiB（5.2）；CPU 主口和 cache 维护 APB 槽接 CPU v2；SYSCTRL 常数见 5.1 |
| SYSCTRL | `edrv32_periph_sysctrl_gpu` | 复制为 `edrv32_periph_sysctrl_min`：常数取自本项目地址映射头文件 |
| reset_ctrl | `edrv32_soc_reset_ctrl_gpu` | 复制为 `edrv32_soc_reset_ctrl_min`：只有 clk_sys、clk_mem 两个域（4.2） |
| PMA | `rtl/cache/edrv32_cache_pma.v`（CPU v2 的 I$/D$ 例化，include 视觉项目地址映射，SRAM 64 KiB） | 本项目文件列表改用 `rtl/soc/min/edrv32_cache_pma.v`：模块名和端口不变，只把 include 换成本项目地址映射头文件（SRAM 128 KiB）。CPU 的 PMA 依赖 SoC 地址映射头文件，作为 IP 的可移植性问题另行处理 |
| 存储子系统 | GPU 项目 `edrv32_mem_subsys_gpu` | 不改；mem_xbar 只用 P2（CPU），P0、P1、P3、P4 的主设备输入接无效 |
| 板级 DDR 适配、DDR3 IP | GPU 项目 `edrv32_fpga_ddr_adapter`、`ip_ddr3` | 不改 |

GPIO0、UART0、I2C0、CLINT、PLIC 按视觉规格不变。I2C0 不接器件，引脚不引出，输入接高电平。

## 3. 顶层端口契约

### 3.1 `edrv32_min_soc_top`

| 组 | 端口 | 方向 | 时钟域 | 说明 |
|---|---|---|---|---|
| 时钟复位 | `clk_sys_i`、`clk_mem_i`、`rst_board_n_i` | 入 | — | 4.1；`rst_board_n_i` 为板级复位与 PLL 锁定的与 |
| 内存就绪 | `mem_ready_i` | 入 | clk_mem | DDR 初始化完成，经 SYSCTRL `STATUS.MEM_READY` 供软件读取 |
| DDR 用户口 | 与 `edrv32_gpu_soc_top` 的 DDR 用户口相同 | — | clk_mem | 接 `edrv32_fpga_ddr_adapter` |
| UART0 | `uart0_rx_i`、`uart0_tx_o` | 入/出 | clk_sys | 视觉规格 3 |
| GPIO0 | `gpio0_i[15:0]`、`gpio0_o[15:0]`、`gpio0_oe_o[15:0]` | 入/出 | clk_sys | 位分配见 3.2 |

没有 `clk_pix_i`、`clk_gpu_i`、`clk_aud_i`，没有 TMDS、RGMII、音频、I2C 引脚。

### 3.2 板级顶层 `edrv32_fpga_board_min_top`

引脚与 `edrv32_fpga_board_gpu_top` 的同名引脚相同（引脚号、电平标准沿用 `edrv32_fpga_board_gpu_top.fdc`）：

| 引脚 | 用途 |
|---|---|
| `clk_i` | 27 MHz 板钟，送 `ip_pll_cpu150` |
| `rst_n_i` | 复位键，低有效 |
| `ddr_ref_clk_p_i`、`ddr_ref_clk_n_i` | DDR 125 MHz 参考时钟 |
| `uart_rx_i`、`uart_tx_o` | UART0 |
| `key_n_i[3:0]` | GPIO0 bit0–3 输入（bit0 = KEY1，BIOS 进入菜单用） |
| `led_o[4:0]` | GPIO0 bit4–8 输出，由测试程序驱动（7.3） |
| DDR3 物理总线 | 与 GPU 板级顶层相同 |

六个配置顶层 `edrv32_fpga_board_min_w<1|2>_<none|f|fd>_top` 只例化 `edrv32_fpga_board_min_top` 并给定 `ISSUE_WIDTH` 与 `FPU_FORMAT`，端口与之相同。`edrv32_fpga_board_min_top` 的这两个参数只用于向下传递，PDS 工程以配置顶层为顶层。

## 4. 时钟与复位

### 4.1 时钟域

| 时钟 | 频率 | 来源 | 包含的逻辑 |
|---|---|---|---|
| clk_sys | 150 MHz | `ip_pll_cpu150`（27 → 150 MHz） | CPU、系统子系统全部、DDR 网关的 64 位侧 |
| clk_mem | 125 MHz | DDR3 IP `core_clk` | mem_xbar、DDR 网关 256 位侧、媒体 APB（只有 MEM_XBAR 槽） |

PDS 约束：clk_sys 6.667 ns，clk_mem 8.000 ns；两域之间只有第 4.3 节列出的跨时钟域路径，按原语约束。

### 4.2 复位

`rst_board_n_i` = 复位键 ∧ PLL 锁定。reset_ctrl 在 clk_mem、clk_sys 各自同步释放；`rst_sys_n` 在 clk_mem 域复位副本释放后释放，次序同 GPU 规格 5.3，删去 clk_pix、clk_gpu、clk_aud 和 ETH 域。软复位（SYSCTRL `RESET_SOC`）按视觉规格。

### 4.3 跨时钟域

只保留视觉规格 5.2 中 CPU 访问 DDR、媒体 APB、mem_ready 和中断所需的条目（由 `edrv32_mem_subsys_gpu` 和系统子系统内的原语实现，不新增跨时钟域）。

## 5. 地址映射与常数

### 5.1 地址映射文件

本项目的地址映射为 `rtl/include/min_soc_address_map.json`，由 `tools/gen/soc_map.py` 生成 `rtl/include/edrv32_min_soc_map.vh` 和软件头文件 `sw/bsp/include/min_soc_map.h`。与 `gpu_soc_address_map.json` 的差别：

| 项 | 值 |
|---|---|
| `clk_sys_hz` | 150000000（SYSCTRL `CLK_SYS_HZ` 读出此值；BIOS 和测试程序据此设置波特率、计时） |
| SRAM | 基址 0x1000_0000，大小 0x0002_0000（128 KiB） |
| 媒体 APB 槽 | 只有 8 = MEM_XBAR 有设备；7 保留 ETH 的名称和地址只供 BIOS v0.18 的 ETH 代码编译，RTL 中该槽与其余槽一样回 SLVERR，BIOS 菜单 2（ETH load）在本 SoC 上不可用 |
| PLIC 源 | 1 UART0、2 GPIO0、5 I2C0、6 CACHE_CTRL、15 MEM_XBAR；其余预留接 0 |
| SYSCTRL `CHIP_ID` | 0xED32_0003 |

其他区间（ROM 16 KiB、CLINT、PLIC、SYS_APB、MEDIA_APB、DDR 0x8000_0000 起 1 GiB 及不缓存别名 0xC000_0000）与 GPU 规格相同。

### 5.2 SRAM

128 KiB，64 位宽，16384 深，字节写使能，读延迟 1 拍。包装模块 `rtl/tech/edrv32_ram_sram128.v`，IP `ip_ram_sram128`（创建说明 `fpga/ip/ip_ram_sram128.md`，在 `ip_ram_sram.md` 的基础上只改深度和初始化文件）。初始化文件由测试程序的 SRAM 镜像生成，每种 FPU 格式一份（7.4）。

### 5.3 CPU 连接

| CPU v2 端口 | 连接 |
|---|---|
| `ic_axi_*`（I$ 读） | 系统互连中原 CPU I$ 主口 |
| `dc_axi_*`（D$ 读写） | 系统互连中原 CPU D$ 主口 |
| `apb_*`、`cache_irq_o` | 系统 APB 槽 5（CACHE_CTRL）；PLIC 源 6 |
| `irq_meip_i`、`irq_msip_i`、`irq_mtip_i`、`mtime_i` | PLIC 外部中断、CLINT 软件和定时器中断、CLINT mtime |

## 6. 错误处理

沿用各模块规格。本项目不增加错误检测。

## 7. 统一测试程序

### 7.1 结构

程序在 `sw/tests/min_soc_board/`，链接到 SRAM，由 BIOS 的“Boot SRAM”进入。按 7.2 的顺序依次运行各项。每项开始前输出 `RUN` 行，运行中输出缩进两格的明细行（每个检查点的期望值和实际值、各阶段用时和每次访问的平均时间、陷入的 mcause/mepc/mtval、HPM 计数值、不匹配向量），结束时输出该项用时和 `TEST` 行，最后输出栈最高用量和汇总行。栈预留 4 KiB。程序只依赖本项目的地址映射头文件和 `sw/bsp`、`sw/drivers`。

输出格式（UART0，115200 8N1，行尾 CR LF）：

```text
MIN-SOC CPU2 W<宽度> <NONE|F|FD> CLK_SYS_HZ=<值> CHIP_ID=0x<8位>
RUN <编号> <名称>
  <明细>
  time_us=<数>
TEST <编号> <名称> PASS|FAIL [<说明>]
PERF <名称> cycles=<数> instret=<数> [<其他 键=值>]
SUMMARY pass=<数> fail=<数>
```

发射宽度无法从 `misa` 或 SYSCTRL 读出，由构建宏写入，必须与配置顶层一致。FPU 格式也由构建宏写入，并与 `misa` 的 F、D 位核对，不一致时输出 `TEST 0 config FAIL` 并继续运行。

### 7.2 测试项

| 编号 | 名称 | 内容 | 适用 |
|---|---|---|---|
| 1 | mem_sram | SRAM 未被程序占用的区域逐字写读，地址作数据和取反两遍 | 全部 |
| 2 | mem_ddr | DDR 起始 16 MiB 经不缓存别名做 March C-（字访问），再经可缓存地址做一遍并 clean 后经不缓存别名核对 | 全部 |
| 3 | int_ops | M（乘除边界：0、−1、最小负数、除零、溢出）、Zba、Zbb 每条指令的代表性用例，期望值由 Spike 离线生成嵌入 | 全部 |
| 4 | csr_counters | mcycle、minstret、HPM 3–6 计数递增和事件；只读 CSR 写入陷阱 | 全部 |
| 5 | exceptions | 非法指令、load/store 未对齐、ecall、ebreak、指令地址未对齐（目标未对齐的 JALR），核对 mcause、mepc、mtval | 全部 |
| 6 | irq_timer | CLINT mtimecmp 定时器中断、软件中断 msip、WFI 唤醒、MIE 屏蔽后不进入 | 全部 |
| 7 | irq_plic | UART0 接收中断经 PLIC：程序打印提示后在 5 s 内等待一个字符；超时输出 `TEST 7 irq_plic SKIP no input`，不计入 fail | 全部 |
| 8 | cache_stream | 256 KiB DDR 缓冲区顺序写、跨行读、反向读和步长为 16 KiB 的同组冲突访问，最后与不缓存别名核对 | 全部 |
| 9 | cache_maint | APB 范围 clean、invalidate、clean+invalidate、全 clean：写可缓存地址后分别检查不缓存别名的可见性 | 全部 |
| 10 | fence_i | 在 SRAM 中改写一段代码后 FENCE.I 再执行，检查执行的是新代码 | 全部 |
| 11 | fp_none | 执行 F 和 D 指令各若干条，必须陷入非法指令 | NONE |
| 12 | fp_ops | F（F、FD）和 D（FD）运算、转换、比较、FMA、舍入模式、fflags、subnormal、NaN-boxing、FLD/FSD 的两个 32 位 beat（行内偏移 0、8、16、24）及 4 字节对齐但非 8 字节对齐时的 cause 4/6 与 mtval（fpu-spec 5.5）；F 配置执行 D 指令必须陷入非法指令；期望值由 Spike 离线生成嵌入 | F、FD |
| 13 | coremark | CoreMark，`ITERATIONS=10000`，CRC 必须正确且运行时间不少于 10 s；输出官方结果行和 `PERF coremark` 行 | 全部 |
| 14 | fp_perf | 每个负载运行一次，规模与 FV17 基准相同（周期可与 docs/reports/2026-12-02-perf-cpu2-fp-baseline.md 直接比较）。FV17 的 FP 性能负载：`tools/cpu/run_cpu2_fp_perf.py` 所用的同一组负载（`tools/cpu/eval/workloads/fp` 的源码和编译方式），校验值与 Spike 离线结果比对，输出每个负载的 `PERF` 行 | F、FD |

### 7.3 LED

运行中 LED0 闪烁（每完成一项翻转一次）；结束后全部通过点亮 LED1，有失败点亮 LED2；LED3、LED4 不用。

### 7.4 编译

- CoreMark 源文件使用 `-O2 -funroll-all-loops -finline-limit=600 -falign-functions=8 -falign-jumps=8 -falign-loops=8 -mbranch-cost=1`（用户 2026-12-02 确认，两种宽度相同）。其余源文件使用 `sw/Makefile` 的默认选项。
- `-march`/`-mabi`：NONE 为 `rv32im_zicsr_zifencei_zba_zbb`/`ilp32`，F 为 `rv32imf_zicsr_zifencei_zba_zbb`/`ilp32f`，FD 为 `rv32imfd_zicsr_zifencei_zba_zbb`/`ilp32d`，同一镜像的全部源文件和库使用同一 ABI（与 FV17 负载的构建一致；CoreMark 不含浮点，ABI 不影响其代码）。
- 每种配置一份 SRAM 镜像，共六份；同一 FPU 格式的两份只差宽度宏。镜像加上数据、bss 和栈必须不超过 128 KiB。
- Boot ROM 镜像为 BIOS v0.18 按本项目地址映射重新编译的结果。

## 8. 性能与资源指标

时序：六种配置在 clk_sys 150 MHz、clk_mem 125 MHz 下 setup/hold 没有违例。资源以 PDS 实测为准，不设上限。性能结果为测量项，不设通过门限；CoreMark/MHz 与 CPU 规格 7 的周期基准（按 7.4 的选项重新测量）比较，差别写进测量报告。

## 9. 验证要点

见 `docs/testplan/min-soc-testplan.md`：上板前必须在仿真中按真实时钟常数从 Boot ROM 启动、进入 SRAM 测试程序并完成第 1–6、8–12 项；CoreMark 和 FP 性能项在仿真中以较少迭代运行。

## 10. 待定事项

无。

## 11. 变更记录

| 日期 | 版本 | 变更 |
|---|---|---|
| 2026-12-02 | v0.1 | 初稿，按用户 2026-12-02 的决定编写 |
| 2026-12-03 | v0.2 | 7.1：每项前输出 RUN 行和明细行、每项用时、栈最高用量；栈预留改为 4 KiB。原因：上板卡在 TEST 4 时无法看出执行到哪一步（用户 2026-12-03 要求能看到内部测试数据） |
