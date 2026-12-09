# G 包重写版 165 MHz 探针（卡 182）

| 项 | 内容 |
|---|---|
| 被测 RTL | `fe38cb8b6`（卡提交 `15f0a540e`），顶层 `edrv32_fpga_probe_gpu2_geom_top` |
| 工具 / 器件 | PDS 2022.2-SP6.1 build 138931；PG2L200H-6 FBB676 |
| 约束 | clk_i 6.061 ns（165 MHz），`fpga/constraints/edrv32_fpga_probe_gpu2_geom_top.fdc` |
| 结果 | 分支 `win/20261208-182-gpu2-geom-probe2`（`7f4754cb1`），`tasks/win/20261208-182-gpu2-geom-probe2/result.md` 与 `artifacts/` |
| 偏离 | SFU 表仍是旧的真双口 ROM（1 DRM，IDF 按安装目录定义自写）；之后 `fb6d72ce7` 已改为两个单读口分布式 ROM |

## 时序

| 角 | WNS | TNS | WHS | THS |
|---|---:|---:|---:|---:|
| Slow | +0.175 ns | 0 | +0.109 ns | 0 |
| Fast | +2.459 ns | 0 | +0.100 ns | 0 |

估算 169.9 MHz；布局后 WNS +0.938 ns；布通（第 55 轮未布通 0）。前 2000 条 setup 中裕量 < +0.3 ns 的只有 4 条：

| 起点 → 终点 | 裕量 | 级数 |
|---|---:|---:|
| `u_lookup/half_r[2]` → `u_lookup/idx_r[31]` | +0.175 | 6 |
| `u_fetch/q_stride_r[1]` → `u_fetch/q_acc_r[30]` | +0.214 | 4 |
| `u_fetch/q_stride_r[1]` → `u_fetch/q_acc_r[29]` | +0.242 | 4 |
| `u_lookup/half_r[2]` → `u_lookup/idx_r[27]` | +0.264 | 5 |

两处同一类：寄存器经选择逻辑（16 选 1 半字 / 4 选 1 部分积）再进 32 位进位链。

## 资源（Map）

| 部分 | PDS LUT | FF | APM | DRM | Yosys LUT |
|---|---:|---:|---:|---:|---:|
| 取数 front（lookup + fetch） | 2518 | 3305 | 0 | 0 | 4920 |
| 顶点引擎（含 4 FMA lane、4 短操作） | 4995 | 6642 | 9 | 10 | 6678 |
| SFU（含 FMA） | 2094 | 2004 | 3 | 1 | 3209 |
| post（含 FMA lane、q4、裁剪、emit） | 4519 | 4418 | 5 | 4 | 8437 |
| 记录写出 | 155 | 339 | 0 | 0 | 102 |
| draw 本层 + 4 个整数转换 | 353 | 807 | 0 | 0 | 728 |
| bin | 759 | 807 | 0 | 5 | 1121 |
| 命令/状态顶层 | 289 | 437 | 0 | 0 | 1281 |
| **G 合计** | **15682** | **18759** | **17** | **20** | **26476** |
| 探针总计 | 16146 | 19995 | 17 | 20 | — |

分布式 RAM 862；CLMA 17%、CLMS 18%；控制集 416。PDS/Yosys LUT 约 0.59。APM 比估算多 3：RTL 中三处小乘法被映射到 APM——引擎 `p5_lcr_step_r`（4 位 × 4 位，LOAD_CONST_REL 步长）、SFU `rsq_prod_w`（8 位 × 171）、emit `row_r`（tile 行号 × 列数）。

## 对比

| | LUT | FF | APM | DRM | 频率 |
|---|---:|---:|---:|---:|---:|
| 旧 G（卡 118 第 3 轮） | 27662 | 23530 | 14 | 27 | 162.3 MHz（WNS −0.100） |
| 新 G（卡 182） | 15682 | 18759 | 17 | 20 | 169.9 MHz（WNS +0.175） |
| 参考值（设计记录） | 14300 | 12600 | 8 | 14 | — |
