# 最小 SoC 实施方案

| 项 | 内容 |
|---|---|
| 版本/日期 | v0.2 / 2026-12-02 |
| 目标 | 按 `min-soc-spec.md` v0.1 完成六种配置的 RTL、测试程序和 SoC 仿真，在 PG2L200H 板上实测 |
| 完成标准 | MS01、MS07 通过；Windows 六个工程 150 MHz 无 setup/hold 违例并生成 bitstream；上板 UART 日志六份 `SUMMARY fail=0` |

## 1. 前置条件

- CPU v2 冻结版 RTL（c226bc0c，工作树提交 5c5696e9）。
- 地址映射 `rtl/include/min_soc_address_map.json` 和生成的头文件（协调者，已完成）。

## 2. 待办清单

| 编号 | 内容 | 执行者 | 依赖 | 验收 | 状态 |
|---|---|---|---|---|---|
| MS-A | 地址映射、生成器 `min`、规格、验证方案 | 协调者 | — | 文件就位 | [x] |
| MS-R | RTL：`edrv32_min_soc_top`、`edrv32_sys_subsys_min`、`edrv32_periph_sysctrl_min`、`edrv32_soc_reset_ctrl_min`、`edrv32_ram_sram128`；板级 `edrv32_fpga_board_min_top` 和六个配置顶层；`rtl/filelists/min_soc.f`；IP 说明 `ip_ram_sram128.md`、`ip_pll_cpu150.md`；约束 `edrv32_fpga_board_min_top.fdc`；六个导入脚本 | Codex（gpt-6.1-sol） | MS-A | lint、风格 0 告警；MS07 | [x] |
| MS-S | 统一测试程序 `sw/tests/min_soc_board/`、Spike 期望值生成脚本、`SOC=min` 构建、六份 SRAM 初始化文件和 ROM 初始化文件 | Codex（gpt-6.1-sol） | MS-A | `-Wall -Wextra -Werror` 0 告警；镜像大小；期望值脚本可复现 | [x] |
| MS-V | `verif/soc/min_soc/`：MS01 启动冒烟，只跑 W2/FD 一个配置（用户 2026-12-02：完整系统上板验证） | Codex，仿真机 | MS-R、MS-S | MS01 通过 | [x] W2/FD 205.4 ms 仿真时间，墙钟 343 s，至 TEST 2 mem_ddr PASS |
| MS-W | Windows 任务卡：生成 IP、六个工程综合/布局布线/bitstream，汇报位置和测试方法 | Windows worker | MS-V | 150 MHz 无违例；bitstream 路径 | [~] 卡 155 |
| MS-B | 上板：六份 UART 日志、CoreMark 成绩、测量报告 | 用户 + Windows worker | MS-W | `SUMMARY fail=0` | [ ] |

## 3. 规格定稿项

无待定项。

## 4. 风险

- clk_sys 150 MHz 下系统互连、SRAM、外设路径此前未验证（GPU SoC 100 MHz、比赛整片 125 MHz）；时序不过时按 PDS 报告修改 RTL，不降频。
- `ip_ram_sram128`、`ip_pll_cpu150` 为新 IP，需要在 Windows 上生成。

## 5. 变更记录

| 日期 | 版本 | 变更 |
|---|---|---|
| 2026-12-02 | v0.1 | 初稿 |
| 2026-12-02 | v0.2 | 仿真只保留 MS01（W2/FD），其余由上板覆盖（用户决定） |
