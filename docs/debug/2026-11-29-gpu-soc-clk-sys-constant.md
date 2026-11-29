# GPU SoC：降频后 clk_sys 常量没有同步，串口波特率错误

状态：原因已确认，**RTL 未修复**；用户 2026-11-29 决定停止卡 107，优化版开发完成后再上板。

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
没有实施（用户决定停止卡 107）。新版 SoC 使用这三个模块前，必须先处理第 7 节列出的三处。

## 6. 防回归
待修复时增加：SoC 测试平台的 clk_sys 按 GPU 规格的 100 MHz 产生，UART 模型固定为 115200，并检查 SYSCTRL 读回 100000000。该测试在修复前的 RTL 上应失败。

## 7. 同类排查
比较了两份生成头文件，同名但数值不同的常量只有 `EDRV32_CLK_SYS_HZ`。GPU SoC 文件列表中使用该常量且包含视觉版头文件的模块有三个：
- `edrv32_periph_uart.v`：`BAUD_DIV` 复位值；
- `edrv32_periph_i2c.v`：分频复位值（时钟降低后 SCL 变慢）；
- `edrv32_periph_sysctrl_gpu.v`：`CLK_SYS_HZ` 读回值。软件凡是按它设置波特率或换算时间，都会受影响。

其他包含视觉版头文件的共用 RTL 只用到地址和容量常量，两份头文件中的值相同。
