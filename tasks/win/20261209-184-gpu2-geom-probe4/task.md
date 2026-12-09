# 卡 184：G 包时序复测（SFU 结果接收侧寄存）

## 1. 目标

在卡 183 的基础上复测 G 包 165 MHz 探针，目标 WNS ≥ +0.3 ns。被测 RTL 为本卡提交的父提交（`d8642275e` 及之前）。相对卡 183 的唯一 RTL 变化（`125ee5ecd`）：post 先寄存 SFU 结果再把标签译码成选通，针对卡 183 低于 +0.3 ns 的 3 条路径（`u_sfu/res_tag_r[2]` → `u_post/u_clip/rcp_r`、`rcp_ok_r`）。卡 183：Slow WNS +0.269 ns，15903 LUT / 18835 FF / 17 APM / 19 DRM（报告 `docs/reports/2026-12-09-timing-gpu2-geom-probe3.md`）。

## 2. 输入、环境、IP

与卡 183（`tasks/win/20261209-183-gpu2-geom-probe3/task.md`，其中又引用卡 182）相同，路径和分支中的 183 换成 184、分支名 `win/20261209-184-gpu2-geom-probe4`：

- 本卡提交用 `git log -1 --format=%H origin/zc100116/gpu2-rw -- tasks/win/20261209-184-gpu2-geom-probe4` 查找；worktree `G:/orca/p184/EdRV32-Competition-2026`，工程 `G:\orca\p184\EdRV32-FPGA\gpu2_geom`。
- 8 种 IP 的 IDF 全部复制卡 183 工程 `G:\orca\p183\EdRV32-FPGA\gpu2_geom\ipcore`；两个 ROM 的 `INIT_FILE` 绝对路径改成 p184 下的位置，hex 用本卡 worktree 重新生成。生成后单独综合两个 ROM，确认 rd_data 不是常数 0、前 4 字与 hex 一致。

## 3. 资源估算

以卡 183 为基准：post 增加约 42 FF（32 位数据 + 10 个选通），LUT 基本不变。预计 G 约 15.9k LUT / 18.9k FF / 17 APM / 19 DRM。

## 4. 产物、判据、模板、收尾

同卡 183。result.md 的对比列改为与卡 183 并列，并写明卡 183 那 3 条路径在本轮的裕量（不在前 2000 条就写"不在前 2000 条"）。
