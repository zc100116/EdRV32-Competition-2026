# 卡 155：最小 SoC 六种配置的工程、布局布线和比特流（上板准备）

## 1. 目标
为最小 SoC（`docs/spec/min-soc-spec.md`）的六种 CPU 配置（W1/W2 × NONE/F/FD）各建一个 PDS 工程，由 Windows Codex 用 `pds_shell` 后台跑完 IP 生成、综合、布局布线、时序报告和比特流生成。交出六个比特流的位置、时序和资源结果。本卡不下载、不上板，上板由用户按第 10 节进行。

## 2. 输入
| 项 | 内容 |
|---|---|
| 本卡提交 | 在共享检出 `G:\orca\EdRV32-Competition-2026` 里 `git fetch origin`，用 `git log -1 --format=%H origin/zc100116/gpu-dev -- tasks/win/20261202-155-min-soc-board` 找到。共享检出里只允许 fetch/show/log/worktree add |
| worktree | `git worktree add -B win/20261202-155-min-soc-board G:/orca/p155/EdRV32-Competition-2026 <本卡提交>`，记录 HEAD。结果也在这个 worktree 提交 |
| 流程脚本 | `fpga/scripts/flow_board_min.tcl`（内部调用 `import_board_min_<配置>_top.tcl`），不设置布局种子 |
| 约束 | `fpga/constraints/edrv32_fpga_board_min_top.fdc`（clk_sys 6.667 ns，clk_mem 8.000 ns） |
| 存储初始化文件 | 本卡 `src/ip_rom_boot.dat`（BIOS，六个工程相同）；`src/<配置>/ip_ram_sram128.dat`（统一测试程序，每个配置一份） |

| 工程名（`G:\orca\p155\EdRV32-FPGA\<工程名>`） | `edrv32_min_cfg` | 顶层 | SRAM 初始化文件 | 批次 |
|---|---|---|---|---|
| `w1n` | `w1_none` | `edrv32_fpga_board_min_w1_none_top` | `src/w1_none/ip_ram_sram128.dat` | 1 |
| `w1f` | `w1_f` | `edrv32_fpga_board_min_w1_f_top` | `src/w1_f/ip_ram_sram128.dat` | 1 |
| `w1d` | `w1_fd` | `edrv32_fpga_board_min_w1_fd_top` | `src/w1_fd/ip_ram_sram128.dat` | 1 |
| `w2n` | `w2_none` | `edrv32_fpga_board_min_w2_none_top` | `src/w2_none/ip_ram_sram128.dat` | 2 |
| `w2f` | `w2_f` | `edrv32_fpga_board_min_w2_f_top` | `src/w2_f/ip_ram_sram128.dat` | 2 |
| `w2d` | `w2_fd` | `edrv32_fpga_board_min_w2_fd_top` | `src/w2_fd/ip_ram_sram128.dat` | 2 |

同一时刻最多跑三个工程：第 1 批三个同时跑，全部结束后再跑第 2 批。

## 3. 环境
PDS 2022.2-SP6.1（`G:\Program\pango\PDS_2022.2-SP6.1\bin`），PG2L200H-6 FBB676。已有的 `G:\orca\p*` 目录和 `G:\codex_project` 下的工程都不动（卡 140～150 属于另一项工作，同样不动），只读取其中的 `.idf`。

## 4. 需要的 IP（共 16 个，六个工程相同，只有 `ip_ram_sram128` 的初始化文件不同）
每个工程的 IP 放在 `<工程目录>\ipcore\<IP名>\<IP名>.idf`，由流程脚本 `ip_generate` 重新生成。生成后逐个核对模块名、端口名、位宽、深度、读延迟与 `fpga/ip/<IP名>.md` 一致；不一致就停下用 ask 报告，不改包装模块。

| IP | 来源 |
|---|---|
| `ip_lutram_cpu2_rf`、`ip_lutram_cpu2_btb`、`ip_ram_cpu2_base`、`ip_ram_cpu2_base_train`、`ip_ram_cpu2_tage`、`ip_ram_cpu2_tage_train`、`ip_ram_cpu2_cache_tag`、`ip_ram_cpu2_cache_dirty`、`ip_ram_cpu2_cache_lru`、`ip_ram_cpu2_cache_data64` | 复制卡 144（或卡 139）工程 `ipcore` 中的 `.idf` 和初始化文件，与卡 144 完全相同 |
| `ip_ddr3`、`ip_rom_boot`、`ip_ram_mem_xbar_r`、`ip_lutram_mem_xbar_w` | 复制 GPU 板级工程（卡 107 的 `board_gpu`）`ipcore` 中的 `.idf`；`ip_rom_boot` 的初始化文件改选本卡 `src/ip_rom_boot.dat`（绝对路径） |
| `ip_ram_sram128`（新） | 按 `fpga/ip/ip_ram_sram128.md`：64 位 × 16384，字节写，读延迟 1。可以复制 GPU 工程的 `ip_ram_sram`（64 位 × 8192）的 `.idf`，只改深度/地址位宽、模块名和初始化文件（本工程对应配置的 `src/<配置>/ip_ram_sram128.dat` 绝对路径） |
| `ip_pll_cpu150`（新） | 按 `fpga/ip/ip_pll_cpu150.md`：27 MHz 输入，CLKOUT0 150.000 MHz，相位 0°，占空比 50%，只有 clkin1/clkout0/lock 三个端口。分频值必须由 PDS 计算（不要手写分频参数）；先用 IP Compiler 生成一次，得到的 `.idf` 复制到六个工程 |

以上任何一项无法用命令行或复制 `.idf` 完成（例如 PLL 必须在 GUI 中计算分频），停下用 ask 说明需要用户在 GUI 中做哪一步，用户做完后继续。找不到来源 `.idf` 时同样用 ask，不要猜测参数。

## 5. 操作步骤（除第 4 节需要 GUI 的一步外，全部由 Windows Codex 完成）
| 步骤 | 内容 |
|---|---|
| 1 | 按第 2 节建 worktree，记录 HEAD；按第 4 节为六个工程准备 `ipcore` |
| 2 | 每个工程写一个本地驱动（设置 `edrv32_min_cfg`、`edrv32_project_dir`、`edrv32_ip_dir`，再 `source` 本卡 worktree 的 `flow_board_min.tcl`），用 `pds_shell.exe -file <驱动> -work_dir <工程目录> -project_name <工程名>` 后台运行，每行输出加时间戳写入 `run_full.log`（做法同卡 144）。按第 2 节分两批 |
| 3 | 每 1～2 分钟看一次日志，各打印一行进度（工程、阶段、布线轮次、未布通数、已用时间、WNS）。布局后的 WNS 低于 -3 ns，或者日志超过 30 分钟没有新行，用 ask 报告，不自行停止 |
| 4 | 任一阶段报错：该工程停下，把错误原文和所在阶段用 ask 发给协调者，不改 RTL、约束或脚本，不自行重跑，其他工程继续。`Flow-0048 ... ip_lutram_cpu2_rf.idf is not supported` 和 `Flow-0163` 两行已知，不用 ask |
| 5 | 时序有违例时照常生成比特流，在 result.md 中如实写明 |
| 6 | 把六个比特流（`.sbit`）复制到 `G:\orca\p155\bitstreams\min_soc_<配置>.sbit`，原文件保留在工程目录 |
| 7 | 从原生报告整理第 6 节产物；找不到的字段写"未取得"，不推算 |
| 8 | 提交 `result.md` 和 `artifacts/`，提交信息 `win: 155 results`，只推送 `win/20261202-155-min-soc-board`，随后立刻发 worker_done。worktree、工程目录和 `bitstreams` 目录都保留到上板结束，共享检出不切分支 |

## 6. 产物（`tasks/win/20261202-155-min-soc-board/artifacts/<工程名>/`）
- `timing_summary.txt`：clk_sys、clk_mem 及 DDR IP 内部时钟的 WNS/TNS/WHS/THS、违例端点数和估算频率（原文）；
- `setup_top200_clk_sys.txt`：clk_sys 最差 200 条 setup 路径，一行一条（起点、终点、裕量、逻辑级数）；
- `setup_top20_detail.txt`：最差 20 条 setup 路径的逐级明细；`hold_top20.txt`：最差 20 条 hold 路径；
- `resource_summary.txt`：LUT、FF、DRM、APM、分布式 RAM、IO、PLL 的使用数和百分比，CLMA/CLMS 占用和控制集数；
- `resource_hier.txt`：按模块层次的资源（至少到 `u_soc/u_cpu`、`u_soc/u_sys`、`u_soc/u_mem`、DDR IP）；
- 每个工程一份 `ip.txt`：16 个 IP 的来源、生成结果和端口核对结论；`w1n` 另附 `pll.txt`：`ip_pll_cpu150` 的实际输出频率、VCO 和全部分频值。

## 7. 派卡前的资源估算（CLAUDE.md 10.3）
- CPU（`u_core`）取卡 144 的 PDS 实测（165 MHz 探针）：

| 配置 | u_core LUT/FF | DRM/APM |
|---|---|---|
| W1/NONE | 6824 / 4646 | 24 / 4 |
| W1/F | 8610 / 5685 | 24 / 6 |
| W1/FD | 11953 / 7577 | 24 / 9 |
| W2/NONE | 8715 / 5207 | 25 / 4 |
| W2/F | 10700 / 6252 | 25 / 6 |
| W2/FD | 13774 / 8144 | 25 / 9 |

- SoC 其余部分（估算，按 GPU SoC 去掉 GPU/DISP/AUD/ETH 后的模块）：系统子系统和外设约 6～8 千 LUT；mem 子系统（mem_xbar 只用 CPU 口）和 DDR IP 约 8～10 千 LUT；SRAM 128 KiB = 32 块 DRM（36 Kb 计），Boot ROM 2～4 块，mem_xbar 若干块。
- 全片估计：LUT 约 2.1 万～3.2 万（器件约 13%～20%），DRM 约 65～75 块，APM ≤ 9，PLL 2（`ip_pll_cpu150` 和 DDR IP 内部）。资源充裕，风险在 clk_sys 150 MHz 下的系统互连和 SRAM 路径（此前整片最高 125 MHz）。

## 8. 通过判据
六个工程都生成比特流，并给出第 6 节产物。clk_sys、clk_mem 是否无违例如实报告，不影响本卡完成；协调者据此决定是否上板。

## 9. result.md 模板（正文不超过约 90 行，明细放在 artifacts）
```
# 卡 155 结果
- HEAD；16 个 IP 的来源和核对结论；ip_pll_cpu150 实际频率
## 比特流位置（6 行）
配置 | .sbit 路径 | 工程目录
## 汇总表（6 行）
工程 | clk_sys WNS/TNS | clk_mem WNS/TNS | WHS（最差） | 违例端点 | clk_sys 估算频率 | 总 LUT/FF | DRM/APM | u_core LUT/FF | CLMA/CLMS
## 每个工程 clk_sys 最差 5 条 setup（起点→终点，裕量，级数）
## 各阶段用时（compile/synth/map/pnr/timing/bitgen）
## 问题与偏离
## 本地路径
```

## 10. 上板测试方法（用户执行，本卡不做；写在这里供 result.md 引用）
1. 板子上电，USB 串口接电脑，串口终端设为 115200 波特、8N1、无流控。
2. 用 PDS Fabric Configuration 经 JTAG 下载 `G:\orca\p155\bitstreams\min_soc_<配置>.sbit`。启动时不要按 KEY1（BIOS 启动后 100 ms 内检测到 KEY1 会进入菜单）。
3. 期望输出依次为：BIOS logo 和系统信息（时钟 150000000、`SRAM bytes` 131072），`Boot SRAM`，然后测试程序首行 `MIN-SOC CPU2 W<1|2> <NONE|F|FD> CLK_SYS_HZ=150000000 CHIP_ID=0xed320003`，之后每项一行 `TEST <n> <名称> PASS|FAIL`。
4. 出现 `INPUT irq_plic: send one character within 5 s` 时，在串口终端敲任意一个字符；不敲则该项输出 SKIP，不计失败。
5. CoreMark 运行 10000 次迭代：W2 约 11 秒，W1 约 17 秒，期间没有输出属正常。结束后输出官方结果行和 `PERF coremark cycles= instret=`；F/FD 配置还有 fp_perf 的 `PERF` 行。
6. 最后一行 `SUMMARY pass=<n> fail=<m>`：全部通过时 NONE 为 pass=12、F/FD 为 pass=13（irq_plic SKIP 时少 1），fail=0。
7. LED：运行中 LED0（led_o[0]）每完成一项翻转一次；结束后全部通过 LED1 亮，有失败 LED2 亮。
8. 每个配置保存完整串口日志为 `uart/<配置>.log`。

## 11. 第 3 轮（2026-12-03）：修复 CPU 后重建六个比特流

### 11.1 背景
第 2 轮的 W1/NONE 比特流上板后停在 TEST 4。仿真定位到两个 CPU 缺陷，已在 RTL 中修复：
- FENCE.I 请求在 D$ 忙时丢失，见 `docs/debug/2026-12-03-cpu2-fencei-dropped-req.md`；
- 设备 store 之后的 load 越过 cache 维护，造成 TEST 9 失败，见 `docs/debug/2026-12-03-cpu2-dev-load-maint-order.md`。

测试程序同时改为逐项打印明细（`RUN`、期望值/实际值、耗时、栈用量）。所以六个工程的 RTL 和 SRAM 初始化文件都要换新。

### 11.2 步骤
全部由 Windows Codex 完成。

| 步骤 | 内容 |
|---|---|
| 1 | 在共享检出 `git fetch origin`，按第 2 节的方法找到本卡最新提交（它在 CPU 修复提交之后，提交信息为 `tasks: card 155 round 3 start`）。在 `G:/orca/p155/EdRV32-Competition-2026` 中执行 `git rebase <本卡最新提交>`，记录 HEAD。这个分支只有本卡的结果提交 |
| 2 | 六个工程的 IDF 以 `G:/orca/p155/EdRV32-FPGA/w1n/ipcore` 中第 2 轮的 IDF 为准：它们按厂商格式编写（格式参考 `src/vendor_idf/`），第 2 轮上板已经能够启动。把它们复制到另外五个工程。`artifacts/idf/` 是第 1 轮的备份，不要使用。`ip_ram_sram128` 的初始化文件指向本工程配置的新 `src/<配置>/ip_ram_sram128.dat`，`ip_rom_boot` 指向 `src/ip_rom_boot.dat`，都用绝对路径。其余 IP 同第 4 节 |
| 3 | 每个工程重新生成 IP，从头跑完整流程（第 5 节步骤 2～5）。批次同第 2 节，但开始每一批之前先数这台机器上正在运行的 PDS 进程，包括其他工作的进程，保证总数不超过 3 个，不够就等 |
| 4 | 每个工程在综合后网表或报告中核对初始化内容：<br>- ROM：地址 0 起前 4 个字；<br>- SRAM：地址 0 起前 4 个字，以及 `.dat` 中间任取一行。<br>与对应 `.dat` 不一致时，该工程停下，用 ask 报告 |
| 5 | 比特流复制为 `G:/orca/p155/bitstreams/min_soc_<配置>_r3.sbit`，旧文件保留 |
| 6 | 改正 `G:/orca/p155/上板测试说明.md`：比特流文件名改为 `_r3`；CoreMark 等待时间改为 W2 约 11 秒、W1 约 17 秒；补充新的输出格式，每项先打印 `RUN <n> <名称>`，再打印明细行和 `time_us=`，最后打印 `TEST <n> ... PASS/FAIL` |
| 7 | `result.md` 增加"第 3 轮"一节：每个工程一行，写比特流路径、clk_sys/clk_mem 的 WNS、估算频率、LUT/FF/DRM、初始化核对结论。产物放在 `artifacts/r3/<工程名>/`，内容同第 6 节；另把六个工程实际使用的 IDF 备份到 `artifacts/r3/idf/<工程名>/`。提交信息 `win: 155 round 3 results`，只推送本卡分支，然后立即发 worker_done |

### 11.3 通过判据
- 六个比特流全部生成；
- ROM 和 SRAM 初始化核对一致；
- 时序有违例时照常出比特流，在 result.md 中如实写明。
