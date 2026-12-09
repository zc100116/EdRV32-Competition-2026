# G 包 165 MHz 探针第 2 次（卡 183）

| 项 | 内容 |
|---|---|
| 被测 RTL | `9ed579107` 及之前（单读口 SFU ROM `fb6d72ce7`，lookup/fetch 路径整改 `6a56833d4`），卡提交 `020de7836` |
| 工具 / 器件 / 约束 | PDS 2022.2-SP6.1；PG2L200H-6 FBB676；clk_i 6.061 ns |
| 结果 | 分支 `win/20261209-183-gpu2-geom-probe3`（`4b85a8076`），`result.md` 与 `artifacts/` |
| 偏离 | 第一轮两个分布式 ROM 的 `INIT_FILE` 用相对路径，综合成全 0 且无报错，该轮作废；改绝对路径后重跑，ROM 前 4 字核对一致 |

## 时序

Slow WNS/TNS/WHS/THS = +0.269 / 0 / +0.142 / 0 ns；Fast +2.533 / 0 / +0.100 / 0 ns；估算 172.7 MHz；布局后 +1.003 ns；布通。

卡 182 的 4 条路径（lookup `idx_r`、fetch `q_acc_r`）不在前 2000 条中；lookup `half_r`→`idx_r[13]` 最差 +0.356 ns。低于 +0.3 ns 的只剩 3 条，同一起点：

| 起点 → 终点 | 裕量 | 级数 |
|---|---:|---:|
| `u_sfu/res_tag_r[2]` → `u_post/u_clip/rcp_r[4]`（CE） | +0.269 | 2 |
| `u_sfu/res_tag_r[2]` → `u_post/u_clip/rcp_r[5]`（CE） | +0.269 | 2 |
| `u_sfu/res_tag_r[2]` → `u_post/u_clip/rcp_ok_r` | +0.284 | 2 |

SFU 结果标签跨单元直接译码成 clip 的 32 位使能。之后的提交改为 post 先寄存 SFU 结果并译码成选通（VA 0–7、clip、VB 任务），包级测试 PASS，D1 55.93 拍/顶点、裁剪 644 拍/图元（+0.7）。其余路径最差 +0.325 ns（bin DRM 读出）。

## 资源（Map，G 本体）

15903 LUT / 18835 FF / 17 APM / 19 DRM / 862 分布式 RAM（卡 182：15682 / 18759 / 17 / 20）。SFU 两个分布式 ROM：seed 46 LUT、step 128 LUT（各含包装读寄存），SFU 少 1 DRM。CLMA 17%、CLMS 18%。

## 卡 184（`125ee5ecd`：SFU 结果在 post 接收侧寄存）

分支 `win/20261209-184-gpu2-geom-probe4`（`5e0f51cdb`）。Slow WNS/TNS/WHS/THS = +0.215 / 0 / +0.108 / 0 ns，Fast +2.566 / 0 / +0.100 / 0 ns，估算 171.1 MHz，布局后 +1.009 ns。G 本体 15688 LUT / 18845 FF / 17 APM / 19 DRM。卡 183 的 3 条 SFU 标签路径不在前 2000 条中。

低于 +0.45 ns 的只剩一类（3 条）：`u_geom/command_r[1]` → `u_draw/state_r[538..542]`（CE，2 级，+0.215 ns），即操作码与读数据有效组合后经 beat 译码直接驱动 1024 位 STATE 寄存器的写使能。其后依次为 SFU `so_exp_r`→`res_data_r` +0.335、lookup `half_r`→`idx_r` +0.391、引擎 FMA APM→`t1_value_r` +0.401。之后的提交在 draw 入口寄存 STATE 节拍和每拍写选通。

## 卡 185（`11680f405`：STATE 节拍和写选通在 draw 入口寄存）——达标

分支 `win/20261209-185-gpu2-geom-probe5`（`3ae1876ba`）。Slow WNS/TNS/WHS/THS = **+0.383** / 0 / +0.125 / 0 ns，Fast +2.609 / 0 / +0.100 / 0 ns，估算 **176.1 MHz**，布局后 +0.994 ns，布通。卡 184 的 `command_r`→`state_r` 3 条不在前 2000 条中。

G 本体 15693 LUT / 19046 FF / 17 APM / 19 DRM / 862 分布式 RAM（探针总 16156 / 20282）。SFU ROM seed 46、step 128 LUT，前 4 字核对一致。

最差 5 条：引擎 lane 2 FMA APM 尾段→`t1_value_r` +0.383 / +0.395（16 级，运算本体）；fetch `q_left_r`→`q_acc_r[31]` +0.417；fetch `x_col_d_r`→`x_row_r` +0.490；fetch `slot_next_r`→lookup `dir_valid_r` +0.491。

| 卡 | 改动 | WNS | 频率 | G LUT / FF |
|---|---|---:|---:|---:|
| 182 | 重写版首测 | +0.175 | 169.9 | 15682 / 18759 |
| 183 | 单读口 SFU ROM；lookup/fetch 加法前选择量寄存 | +0.269 | 172.7 | 15903 / 18835 |
| 184 | SFU 结果接收侧寄存 | +0.215 | 171.1 | 15688 / 18845 |
| 185 | STATE 写选通寄存 | +0.383 | 176.1 | 15693 / 19046 |
