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
| MS-W | Windows 任务卡：生成 IP、六个工程综合/布局布线/bitstream，汇报位置和测试方法 | Windows worker | MS-V | 150 MHz 无违例；bitstream 路径 | [x] 卡 155：六个比特流已生成（G:/orca/p155/bitstreams），clk_sys 均有小违例 WNS −0.097～−0.371 ns（142～148 MHz），clk_mem 无违例；违例主因为 SRAM128 读出经多块 DRM 选择进 CPU cache |
| MS-V2 | 全程序仿真 W1/NONE，定位上板停在 TEST 4 的原因 | Codex，仿真机 | MS-W | 给出卡住的指令和证据 | [x] FENCE.I 请求在 D$ 忙时丢失（docs/debug/2026-12-03-cpu2-fencei-dropped-req.md） |
| MS-V3 | 验证 FENCE.I 修复：W1/NONE、W2/FD 全程序，ISA，CoreMark | Codex，仿真机 | MS-V2 | 不再卡住；ISA 全过；CoreMark 周期不变 | [x] ISA 82/82（W1、W2），CoreMark 周期不变；暴露 TEST 9 失败 |
| MS-V4/V5 | TEST 9 cache_maint：定位维护顺序问题，验证修复 | Codex，仿真机 | MS-V3 | W1/NONE、W2/FD `SUMMARY fail=0`；ISA 全过 | [x] 根因：设备 store 后的 load 提前命中（docs/debug/2026-12-03-cpu2-dev-load-maint-order.md）；MS-V5：W1/NONE pass=12、W2/FD pass=13，fail=0；ISA 82/82×2；CoreMark 周期不变 |
| MS-W2 | 卡 155 第 3 轮：用修复后的 RTL、厂商格式 IDF 和新程序重建六个比特流，核对 ROM/SRAM 初始化 | Windows worker | MS-V4/V5 | 六个比特流；初始化与 .dat 一致 | [x] 卡 155 第 3 轮（2f259a6cc）：G:/orca/p155/bitstreams/min_soc_<配置>_r3.sbit，六个初始化核对均一致；clk_sys WNS W1 NONE/F +0.010/+0.063，W2 NONE/F +0.018/+0.007，FD 两个有违例 W1 −0.073、W2 −0.173（148.4/146.2 MHz）；clk_mem 无违例 |
| MS-B | 上板：六份 UART 日志、CoreMark 成绩、测量报告 | 用户 + Windows worker | MS-W2 | `SUMMARY fail=0` | [ ] |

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
