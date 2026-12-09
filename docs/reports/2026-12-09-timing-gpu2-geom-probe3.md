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
