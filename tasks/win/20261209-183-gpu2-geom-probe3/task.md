# 卡 183：G 包时序复测（单读口 SFU ROM + 4 条路径整改）

## 1. 目标

在卡 182 的基础上复测 G 包 165 MHz 探针。被测 RTL 为本卡提交的父提交（`ec16e6084` 及之前）。相对卡 182 的变化：

- SFU 表从一颗真双口 DRM ROM 改为两个单读口分布式 ROM：`ip_rom_gpu2_sfu_seed`（128×32）、`ip_rom_gpu2_sfu_step`（256×32）（`fb6d72ce7`，用户要求 IP 不依赖真双口存储器）；
- 卡 182 低于 +0.3 ns 的 4 条路径（lookup `half_r`→`idx_r`、fetch `q_stride_r`→`q_acc_r`）改为选择量提前寄存（`6a56833d4`）。

目标：165 MHz 下 WNS ≥ +0.3 ns。卡 182：15682 LUT / 18759 FF / 17 APM / 20 DRM，WNS +0.175 ns（报告 `docs/reports/2026-12-09-timing-gpu2-geom-probe2.md`）。

## 2. 输入与环境

除下面几点外，与卡 182（`tasks/win/20261208-182-gpu2-geom-probe2/task.md` 第 2、3、6、7 节）相同，所有路径中的 182 换成 183、分支名换成 `win/20261209-183-gpu2-geom-probe3`：

- 本卡提交用 `git log -1 --format=%H origin/zc100116/gpu2-rw -- tasks/win/20261209-183-gpu2-geom-probe3` 查找。
- 工程 `G:\orca\p183\EdRV32-FPGA\gpu2_geom`，worktree `G:/orca/p183/EdRV32-Competition-2026`。
- 提取脚本同卡 182（`origin/win/20261129-115-cpu2-core-probes` 的 `tasks/win/20261129-115-cpu2-core-probes/artifacts/tools/extract.py`、`report.py`）。

## 3. IP

8 种，选项以本卡提交里的 `fpga/ip/<名>.md` 为准：

| IP | 实例数 | IDF 来源 |
|---|---:|---|
| `ip_ram_gpu2_sdp72` | 7 | 复制 `G:\orca\p182\EdRV32-FPGA\gpu2_geom\ipcore` |
| `ip_ram_gpu2_sdp36` | 6 | 同上 |
| `ip_ram_gpu2_geom_rf512` | 12 | 同上 |
| `ip_lutram_gpu2_tile_16x32` | 34 | 同上 |
| `ip_lutram_gpu2_tile_32x32` | 3 | 同上 |
| `ip_lutram_gpu2_tile_64x32` | 8 | 同上 |
| `ip_rom_gpu2_sfu_seed`（新） | 1 | 按 PDS 安装目录 Distributed ROM 定义（`ip/module_ip/ipm_flex_distributed_ram/ipm_flex_distributed_ram_eval/ipm_distributed_rom/index.xml`，id 06100105，版本 1.4）自己写，格式参照 p182 的 LUTRAM IDF |
| `ip_rom_gpu2_sfu_step`（新） | 1 | 同上 |

`ip_rom_gpu2_sfu`（真双口）不再使用，不要复制。两个 ROM 的初始化文件由 worktree 里 `python -B tools/gpu2/gen_sfu_rom.py` 生成 `build/gpu2_sfu/seed.hex`、`step.hex`，复制到各自 IP 目录，相对路径。生成后核对端口 `addr`、`clk`、`rst`、`rd_data[31:0]`，地址位宽 7 / 8，`OUT_REG=false`；综合后核对两个 ROM 的前 4 个字与 hex 前 4 行一致（分布式 ROM 的初始化在 LUT 的 INIT 里，能核对就核对，核对不了写明原因）。APM 原语不变。

`run_geom.tcl` 的 `edrv32_ips` 改为上表 8 个。

## 4. 派卡前的资源估算

以卡 182 实测为基准：SFU 少 1 DRM，多两个分布式 ROM 约 +150～250 LUT（估算：384×32 位 ROM，LUT6 每个 64 位）；时序整改 +约 70 FF（lookup 32 位计数器替换 first_r，fetch 32 位加数寄存）。预计 G 约 15.9k LUT / 18.8k FF / 17 APM / 19 DRM。

## 5. 产物、判据、模板

同卡 182 第 7～9 节，模板中的"卡 182""卡 118 第 3 轮"对比列改为与卡 182 并列。另外：

- result.md 写明 4 条旧路径（lookup `idx_r`、fetch `q_acc_r`）在本轮的裕量；
- SFU 两个 ROM 的实际资源（LUT 数）。

## 6. 收尾

按卡 182 第 6 节第 9 步。删除被拒绝时照录，不换方式。
