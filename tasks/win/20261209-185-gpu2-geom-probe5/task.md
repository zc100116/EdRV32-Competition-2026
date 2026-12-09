# 卡 185：G 包时序复测（STATE 写使能寄存）

## 1. 目标

在卡 184 的基础上复测 G 包 165 MHz 探针，目标 WNS ≥ +0.3 ns。被测 RTL 为本卡提交的父提交（`ca733b10a` 及之前）。相对卡 184 的唯一 RTL 变化（`11680f405`）：draw 入口先寄存 STATE 节拍和每拍写选通，针对卡 184 低于 +0.3 ns 的 3 条路径（`u_geom/command_r[1]` → `u_draw/state_r` 的 CE）。卡 184：Slow WNS +0.215 ns，15688 LUT / 18845 FF / 17 APM / 19 DRM（报告 `docs/reports/2026-12-09-timing-gpu2-geom-probe3.md` 末节）。

## 2. 输入、环境、IP

与卡 184（`tasks/win/20261209-184-gpu2-geom-probe4/task.md`，其中又引用卡 183、182）相同，路径和分支中的 184 换成 185、分支名 `win/20261209-185-gpu2-geom-probe5`：

- 本卡提交用 `git log -1 --format=%H origin/zc100116/gpu2-rw -- tasks/win/20261209-185-gpu2-geom-probe5` 查找；worktree `G:/orca/p185/EdRV32-Competition-2026`，工程 `G:\orca\p185\EdRV32-FPGA\gpu2_geom`。
- 8 种 IP 的 IDF 全部复制卡 184 工程 `G:\orca\p184\EdRV32-FPGA\gpu2_geom\ipcore`；两个 ROM 的 `INIT_FILE` 绝对路径改成 p185 下的位置，hex 用本卡 worktree 重新生成。生成后单独综合两个 ROM，确认 rd_data 不是常数 0、前 4 字与 hex 一致。

## 3. 资源估算

以卡 184 为基准：draw 增加约 292 FF（256 位数据、32 位像素、4 个选通），LUT 基本不变。预计 G 约 15.7k LUT / 19.1k FF / 17 APM / 19 DRM。

## 4. 产物、判据、模板、收尾

同卡 184。result.md 的对比列改为与卡 184 并列，并写明卡 184 那 3 条路径在本轮的裕量（不在前 2000 条就写"不在前 2000 条"）。
