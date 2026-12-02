# 最小 SoC 验证方案

| 项 | 内容 |
|---|---|
| 版本/日期/状态 | v0.2 / 2026-12-02 / 草案 |
| 对应规格 | `min-soc-spec.md` v0.1；CPU 本身按 `cpu-v2-testplan.md` v0.14、`fpu-testplan.md` v0.8（已完成，不在本方案重复） |
| 关联文档 | `docs/plan/min-soc-plan.md` |

## 1. 验证对象和范围

本方案验证 SoC 层的连接、时钟常数、复位、启动路径和统一测试程序本身。CPU 指令语义已在核级与 Spike 逐条比对，这里只做板级代表性检查。上板结果（规格 7.2 全部项目、CoreMark 10 s 以上）在 Windows 任务卡中记录。

## 2. 验证环境

| 层级 | 目录 | 内容 |
|---|---|---|
| SoC | `verif/soc/min_soc/` | `edrv32_min_soc_top` + `verif/models/ddr3_axi256_model.sv`（或 GPU 项目所用的 DDR 模型）+ `uart_model.sv`；参照 `verif/soc/gpu_boot` |
| 板级连接 | 同上，lint 目标为六个配置顶层 | Verilator `--lint-only -Wall`，PLL/DDR IP 用 `verif/models` 中的行为模型 |

ROM 和 SRAM 用后门预加载（`+ROM_HEX=`、`+SRAM_HEX=`），镜像为本项目编译的 BIOS 和测试程序，与写进 bitstream 的初始化文件同源。时钟周期按规格 4.1：clk_sys 6.667 ns、clk_mem 8 ns；SYSCTRL 读出的 `CLK_SYS_HZ` 必须是 150000000，UART 模型按 115200 波特解码。

测试程序有一个仿真构建宏，只缩小以下规模，其他代码与上板镜像相同：mem_ddr 64 KiB、cache_stream 64 KiB（仍大于 32 KiB D$）、CoreMark `ITERATIONS=1` 且不检查 10 s、fp_perf 每个负载一遍、irq_plic 的等待由 UART 模型在提示后发送一个字符。

## 3. 测试项

| 编号 | 规格条款 | 内容 | 方法 | 判据 | 档位 |
|---|---|---|---|---|---|
| MS01 | 1、5.1、7.1 | 从 Boot ROM 启动：BIOS 打印 logo、系统信息（CLK_SYS_HZ 150000000、SRAM 131072 字节）、`Boot SRAM`，测试程序打印首行 | SoC 仿真，六种配置 | UART 文本逐行比对 | smoke |
| MS02 | 7.2 第 1–12 项 | 测试程序各项在仿真规模下全部 PASS（NONE 跑 11，F/FD 跑 12） | SoC 仿真，六种配置 | `SUMMARY fail=0` | full |
| MS03 | 7.2 第 13、14 项 | CoreMark 1 次迭代 CRC 正确；fp_perf 输出 PERF 行 | SoC 仿真，六种配置 | 有 PERF 行，CRC 无错误 | full |
| MS04 | 5.3 | 中断连接：CLINT 定时器、msip、PLIC UART0 接收 | 由 MS02 第 6、7 项覆盖 | 同 MS02 | full |
| MS05 | 3.2、7.3 | LED：结束后 GPIO0 bit5（LED1）为 1、bit6（LED2）为 0 | SoC 仿真检查 GPIO 输出 | 期望值比对 | full |
| MS06 | 4.2 | 复位：复位键释放、PLL 锁定、DDR 初始化完成的先后不同顺序都能启动 | SoC 仿真，W2/FD，三种顺序 | MS01 判据 | full |
| MS07 | 3、7.4 | 六个配置顶层 lint、风格检查 0 告警；六份 SRAM 镜像加栈不超过 128 KiB | Verilator lint、`tools/check`、链接 map | 0 告警，大小满足 | smoke |

## 4. 参考模型

- 测试程序中 int_ops、fp_ops 的期望值由 Spike 离线运行同一组输入生成（生成脚本入库，生成的数据表入库，不在运行时计算）。
- UART 输出与期望行比对；PASS/FAIL 由程序自检。

## 5. 覆盖目标

规格第 3 节的每个端口、5.3 的每条 CPU 连接、7.2 的每一项都至少被一个测试项覆盖；六种配置都运行 MS01–MS03、MS05、MS07。

## 6. 通过判据和档位

上板前只要求 MS01（W2/FD 一个配置，运行到 TEST 2 mem_ddr PASS）和 MS07 通过。MS02–MS06 不在仿真中运行，由六个配置的上板日志覆盖（用户 2026-12-02 决定）。

## 7. 待定事项与变更记录

无。

| 日期 | 版本 | 变更 |
|---|---|---|
| 2026-12-02 | v0.1 | 初稿 |
| 2026-12-02 | v0.2 | 仿真只保留 MS01（W2/FD）和 MS07，其余上板覆盖 |
