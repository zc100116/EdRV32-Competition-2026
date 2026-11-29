# 卡 114：GPU v2 FP32/SFU 共用标量模块修正后的探针复测（2 个工程）

## 1. 目标

在 220 MHz（4.545 ns）约束下重跑 FP32 和 SFU 两个探针，测量 `0abdc0aff` 的时序和资源，与卡 113 对比。只做时序和资源分析，不生成比特流，不上板。setup 和 banks 探针没有使用这个模块，不重跑。

## 2. 输入

| 项 | 内容 |
|---|---|
| 代码 | 用 `git log -1 --format=%H origin/zc100116/gpu-dev -- tasks/win/20261129-114-gpu2-align-probes` 找到本卡提交，从它拉出 `win/20261129-114-gpu2-align-probes`，记录 HEAD |
| 改动范围 | 相对卡 113 的 `3a2d347ec`，探针输入只有 `rtl/gpu2/edrv32_gpu2_fp32_scalar.v` 变化。端口、文件列表、IP、SFU ROM、约束、导入脚本和 `rtl/include` 都没有变化（下发前已用 `git diff` 核对） |

| 工程 | 顶层 | 复用的工程 |
|---|---|---|
| A · fp32 | `edrv32_fpga_probe_gpu2_fp32_top` | 卡 113 的 fp32 工程 |
| B · sfu | `edrv32_fpga_probe_gpu2_sfu_top` | 卡 113 的 sfu 工程 |

改动内容见 `docs/design/2026-11-28-gpu-v2-probes.md` 末尾的"GP-C3"一节。Linux 端已验证：FP32 和 SFU 的 smoke、full 测试逐位通过，延迟和 II 不变。

## 3. 环境

PDS 2022.2-SP6.1 build 138931，ADS 综合，PG2L200H-6 FBB676，默认 P&R 策略，与卡 113 相同。

## 4. 需要的 IP

无需新生成或重新生成，沿用卡 113 工程中的 IP。

## 5. 操作步骤（U = 用户 GUI，C = Windows Codex 命令行）

| 步骤 | 执行者 | 内容 |
|---|---|---|
| 0 | C | 按第 2 节拉分支，记录 HEAD。确认两个工程实际读取的 `edrv32_gpu2_fp32_scalar.v` 与 HEAD 内容一致：文件中应有 `s5_sticky_mask_r` 和 `s6_sticky_groups_r`。如果工程读取的是别处的副本，先更新这份文件，并在 result.md 中写明路径 |
| 1 | C | 确认两个工程能找到 `edrv32_build_mode.vh`，且内容与 HEAD 的 `rtl/include/edrv32_build_mode.vh` 一致（卡 113 的 Compile 命令中 include 参数为空，是从工程目录读取的），并确认宏为 `FPGA_MODE`。不满足就停下来告诉用户 |
| 2 | U | 打开两个工程，重新加载源文件，用默认参数从 Compile 跑到 Report Timing；不运行 Generate Bitstream。卡 113 中这两个工程的布局布线分别用了 2 分 23 秒和 1 分 51 秒 |
| 3 | C | 按第 6 节导出报告，填写 result.md，提交并推送 |

两个工程互不依赖，可以同时跑。如果报错，把原文写进 result.md 后停下，不改 RTL 和约束。

## 6. 产物

放在 `artifacts/<fp32|sfu>/`，格式与卡 113 相同：`timing_summary.txt`、`setup_top200.txt`、`setup_top20_detail.txt`、`hold_top20.txt`、`resource_summary.txt`（含 CLMA、CLMS 和 control set 数）、`resource_hier.txt`、`high_fanout.txt`、`settings.txt`。

`segments.txt` 对以下每一段各列最差 3 条（终点寄存器 ← 起点寄存器、裕量、逻辑级、逻辑/布线延迟），不在最差 200 条里的也要单独导出：

| 段 | 终点寄存器 |
|---|---|
| E2 | `s2_c_exp_m1_r` |
| E3 移位量 | `s3_c_shift_r`、`product_shift_r[3]`、`base_exp_r[3]` |
| E5 掩码 | `s5_sticky_mask_r` |
| E6 粘滞位 | `s6_sticky_groups_r`（起点为 APM 输出）；另列同级的 `s6_product_partial_r` |
| E7 加减法 | `s7_forward_r`、`s7_reverse_r`，按起点分别列出 `s6_sticky_groups_r` 和移位网络（`s6_product_high_r`、`s6_product_partial_r`） |
| E8 | `s8_shift_r` |
| E10 | `result_o` |

布线后如果寄存器被合并或改名，按网表中的实际名称列出，并写明对应关系；找不到就写"未取得"。

## 7. 通过判据

两个工程完成布局布线并交齐第 6 节产物。时序不满足也要完整回传，不算任务失败。所有数字取自报告原文。

## 8. result.md 模板

```markdown
# 卡 114 结果

| 项 | 内容 |
|---|---|
| 分支 HEAD | |
| PDS 版本 | |
| 工程路径 | |
| 实际读取的 fp32_scalar.v 和 build_mode.vh 路径 | |

## 汇总（括号内为卡 113 的值）
| 工程 | WNS | TNS | WHS | 估算 Fmax | LUT | FF | DRM | APM | 分布式 RAM | CLMA | CLMS | control set |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| fp32 | (-0.284) | (-1.529) | (0.116) | (207.1) | (8291) | (6968) | (0) | (8) | (160) | (2043) | (770) | (84) |
| sfu | (-0.339) | (-7.678) | (0.144) | (204.8) | (4939) | (5113) | (15) | (4) | (60) | (1417) | (438) | (53) |

## 第 6 节各段最差裕量

## 负裕量路径按起终点寄存器分类的条数

## 问题与偏离
```
