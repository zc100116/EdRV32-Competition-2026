# GPU SoC：降频后 clk_sys 常量没有同步，串口波特率错误

状态：RTL 已由 `9b06b8317` 修复；板级真实时钟下的启动及防回归验证见第 6 节。

## 1. 现象
卡 107 第 13 轮（clk_sys 100 MHz）上板后，115200 8N1 收到乱码，没有读出 BIOS 菜单，四个 ELF 都没有加载。

## 2. 复现
源码 `e3df88436`，结果分支 `win/20261124-107-gpu-board`（`417f64b96`），证据在 `artifacts/round13/uart-build-evidence.txt`。

## 3. 观察
- PDS 的 include 关系：UART 和 SYSCTRL 使用 `edrv32_soc_map.vh`，其中 `EDRV32_CLK_SYS_HZ=125000000`；`edrv32_gpu_soc_map.vh` 中为 100000000。
- 复位分频为 (125e6×16+57600)/115200 = 17361。按 clk_sys 100 MHz 计算，线速为 100e6×16/17361 ≈ 92160.6 baud，比 115200 低 20%。板上时钟和 TX 位宽没有直接测量。
- Boot ROM 在打印前读取 SYSCTRL 的 `CLK_SYS_HZ` 重设分频，读到的也是 125 MHz，因此没有纠正错误。

## 4. 根因
`7171e8fcc` 把 GPU SoC 的 clk_sys 从 125 MHz 改为 100 MHz 时，只更新了规格、约束、`gpu_soc_address_map.json` 及其生成的头文件，没有核对 RTL 实际包含哪个头文件。任务卡 6k 中"`CLK_SYS_HZ` 已改为 100000000，BIOS 按它设置串口波特率"一句没有经过核对，对这版 RTL 不成立。

`edrv32_gpu_soc_tb.sv` 的 clk_sys 仍为 125 MHz，与错误常量一致；UART、I2C 和 SYSCTRL 的单元测试与 RTL 使用同一个头文件作为期望值。两者都无法发现这类错误。

## 5. 修复
`9b06b8317` 新增 GPU 专用的 `edrv32_periph_uart_gpu`、
`edrv32_periph_i2c_gpu`，并让 GPU SYSCTRL 使用 `edrv32_gpu_soc_map.vh`。
GPU SoC 文件列表和实例改用这两个专用模块；视觉版原模块继续使用其原来的常量。
因此 GPU UART 的 `BAUD_DIV` 复位值为 13889，I2C 分频复位值为 62，
SYSCTRL 的 `CLK_SYS_HZ` 读回 100000000；BIOS 按该读回值设置 115200 波特率。

本次只修改验证环境，没有修改 RTL。共享 GPU SoC 测试平台以直接写出的周期产生
100 MHz SYS 和 GPU 时钟，GPU 相位延后 2 ns；MEM、PIX、AUD 时钟不变。
ETH RX/TX 在 PHY 复位输出释放前保持静止，释放后才产生 125 MHz 时钟。

## 6. 防回归
`verif/soc/gpu_boot` 逐行检查 `CLK_SYS_HZ: 100000000`、`MEM_READY: 1`，
保留启动横幅、CHIP_ID 和菜单检查，结束时要求 UART 模型的 `frame_errors` 为 0。
UART 模型保持固定 115200，`gpu_eth` 中原有的 UART 分频强制覆盖已删除。
BIOS 的 ETH 加载流程本身会调用 `eth_phy_reset(0u)` 释放 PHY，测试软件无需补调用。

横幅的 CR、LF 和第一行字符画直接写在测试中，从收到的首字节起逐字节比对；
首处不符立即打印序号、期望、实际值和时刻并结束仿真。
经协调者授权，`gpu_boot` 仅在收到完整 `Compiler version` 行后、菜单出现前，
沿用 `gpu_eth` 的 CLINT 读时推进方法缩短 BIOS 的 100 ms 按键窗口。
它不影响横幅和系统信息的打印阶段，也不改变任何外部时钟、UART 分频或 ROM 镜像。
当前 ROM 的加速检查记为 A2，板上版本 ROM 的加速检查记为 B2，
修复前 RTL 反例记为 C2。
用户随后缩减带软件的整机仿真范围：原 A、B 和 A2 已停止，均未跑完；
B2 仅验证开头 CR、LF 和第一行字符画共 52 字节一致后停止，不记为完整 ST-08 通过。
原 A、B 已实收 `CLK_SYS_HZ: 100000000` 和 `MEM_READY: 1` 两行，
其中 B 使用板上版本 ROM；这不等于完成整个启动检查。
菜单、完整按键窗口和 ETH 本轮没有验证，留待上板检查；场景中的检查继续保留。
本轮没有运行到 CLINT 按键窗口加速生效的位置。

启动 A2/C2 前核对了实际编译源，B2 复用 A2 的可执行文件：

| 项目 | 源码与直接写出的取值 |
|---|---|
| SYS | `verif/soc/gpu_common/edrv32_gpu_soc_tb.sv:13`：`forever #5 clk_sys_i = ~clk_sys_i;` |
| GPU | 同文件第 33、34 行：先 `#2;`，再 `forever #5 clk_gpu_i = ~clk_gpu_i;` |
| ETH | 同文件第 41、50 行：两路都先 `wait (eth_phy_rst_n_o);` |
| UART 模型 | `verif/models/uart_model.sv:11`：`real baud = 115200.0;` |
| C2 UART | `9b06b8317^:rtl/periph/edrv32_periph_uart.v:31` 包含 `edrv32_soc_map.vh`，第 33 行由其系统频率计算复位分频 |
| C2 SYSCTRL | `9b06b8317^:rtl/periph/edrv32_periph_sysctrl_gpu.v:31` 同样包含 `edrv32_soc_map.vh`，第 55 行读回该系统频率 |
| C2 旧常数 | `9b06b8317^:rtl/include/edrv32_soc_map.vh:6`：`EDRV32_CLK_SYS_HZ = 32'h07735940`，即 125000000，UART 复位分频为 17361 |

板上版本 ROM 的源码用 `git archive 92b38fd2 rtl sw tools` 导出到
`build/gpuclk/board`，构建命令为在该目录执行 `make -C sw PROGRAM=bootloader`，
不传 `SOC=gpu`，保留该版本默认的视觉配置。
导出副本没有 `.git`，Makefile 的 `git rev-parse --short HEAD` 不能取得提交号，
构建日志中的 `BUILD_COMMIT` 宏为空，原 B 已实际收到空值的 `Build commit:` 行；
B2 没有运行到该行，源码版本仍是 `92b38fd2`。

实测记录：Verilator 5.051 devel（`v5.050-99-gf8fb1d664 (mod)`），完整 GPU RTL，
不使用 `--gpu-placeholder`。各版停止前的全部串口文本、原始日志和源码证据位于
`build/gpuclk/logs/`，阶段汇总为 `phase-report.txt`。

| 测试 | 结果 | 宿主耗时 |
|---|---|---|
| 原 A，当前 ROM | 已停止，未跑完 | 仿真运行 1808 s 后停止 |
| 原 B，`92b38fd2` 默认 ROM | 已停止，未跑完 | 仿真运行 1623 s 后停止；ROM 构建 1.54 s |
| A2，当前 ROM | 已停止，未跑完 | 冷编译 732.032 s；仿真运行 329 s 后停止 |
| B2，`92b38fd2` 默认 ROM | CR LF 和首行 52 字节一致后停止；未完成整个启动 | 复用 A2 可执行文件；仿真运行 254 s 后停止 |
| C2，`9b06b8317^` RTL、当前 ROM | 测试自行报出预期 FAIL：第 0 字节期望 `0d`、实际 `09`，时刻 `528250000` | 含冷编译共 708.52 s；编译 663.818 s |

原 C 的首个实收字节同样为 `09`；C2 报错后已停止原 C，保留原始字节日志。
原 A/B/A2 和 B2 的停止时长来自停止前 `ps etimes`，不是完整启动耗时。

最初两次旧时钟运行已作废：从仓库子目录执行 `git apply` 时补丁被跳过，
隔离副本仍是旧的 125 MHz SYS、180 MHz GPU 和常开 ETH 时钟。
发现后停止了这两次运行，直接复制本任务文件，并在有效运行启动前逐行核对实际编译源；
上述源码表和 `source-preflight.txt` 对应的是修正后的平台。

单元测试的期望不取自 RTL 头文件：SYSCTRL 直接检查 100000000，
新增 UART、I2C 测试分别只检查复位分频 13889、62，不复制功能测试。
`soc_reset_ctrl_gpu` 及其子目录未使用 `EDRV32_CLK_SYS_HZ` 常量，无需改动。
单元回归使用 `python3 tools/regress.py full -j 1 --path verif/unit/<目录>`，
Verilator、Icarus 共 14 项通过：

| 目录 | 结果 | 宿主耗时 |
|---|---|---|
| `soc_reset_ctrl_gpu`（含全部子目录） | 8 PASS，0 FAIL | 81.114 s |
| `periph_sysctrl_gpu` | 2 PASS，0 FAIL | 23.896 s |
| `periph_uart_gpu` | 2 PASS，0 FAIL；复位 `BAUD_DIV=13889` | 20.677 s |
| `periph_i2c_gpu` | 2 PASS，0 FAIL；复位分频 `62` | 19.622 s |

首次单元回归及新增测试 lint 合计 145.866 s。
SYSCTRL 测试时钟的声明初始化和 `always` 驱动另触发 Verilator 5.051 的
`PROCASSINIT` 告警，已改为同一 `initial` 过程初始化并翻转，保持原波形。
该清理后 SYSCTRL 在两个仿真器下另复跑 2 PASS，0 FAIL，耗时 21.62 s。
SYSCTRL、UART、I2C 三个测试台的 `verilator --lint-only --timing -Wall` 均为 0 告警；
共享 SoC 测试平台、启动场景及新单元测试的风格检查同样为 0 告警。

`gpu_eth` 仅完成软件构建、完整 RTL 编译和 lint，没有运行。
沿用 `verif/soc/gpu_eth/run.py` 中最终仿真命令之前的步骤，
总耗时 358.386 s，其中 Verilator 编译 337.703 s，lint 为 0 告警。
没有运行 ST-13 或 ST-14 的 SoC 场景；ST-14 相关单元目录已包含在上述 8 项复位测试中。

## 7. 同类排查
比较了两份生成头文件，同名但数值不同的常量只有 `EDRV32_CLK_SYS_HZ`。修复前 GPU SoC 文件列表中使用该常量且包含视觉版头文件的模块有三个：
- `edrv32_periph_uart.v`：`BAUD_DIV` 复位值；
- `edrv32_periph_i2c.v`：分频复位值（时钟降低后 SCL 变慢）；
- `edrv32_periph_sysctrl_gpu.v`：`CLK_SYS_HZ` 读回值。软件凡是按它设置波特率或换算时间，都会受影响。

其他包含视觉版头文件的共用 RTL 只用到地址和容量常量，两份头文件中的值相同。
