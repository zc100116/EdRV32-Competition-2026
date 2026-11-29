# GPU v2 几何包（G）整包 PDS 探针（卡 118）

| 项 | 内容 |
|---|---|
| 被测 | `edrv32_gpu2_geom` 250d7952a + a9ca1e228（端口宽度修正）；探针 3c1bc8726 |
| 任务卡 / 结果 | `tasks/win/20261130-118-gpu2-geom-probe`（64522362c）；测试 HEAD 7aeb85789；结果分支 `win/20261130-118-gpu2-geom-probe` ea7751963 |
| 工具 / 器件 | PDS 2022.2-SP6.1 build 138931，`pds_shell` 后台；PG2L200H-6 FBB676；clk_i 4.545 ns（220 MHz），不生成比特流 |
| IP | 8 种无界面生成，核对一致；SFU ROM 用 `INIT_FORMAT=HEX`、相对路径 `INIT_FILE=rom.hex`（首次用绝对路径时 IPCompiler 0055 读不进初始化文件） |

## 时序

- 第 150 轮布通。Slow WNS −9.825 ns，估算 69.6 MHz。
- 前 200 条全部从 `u_draw/g_batch[0].descriptor_r[12]` 出发，16–18 级，终点集中在 `u_post` 的 context 寄存器（`user_good_r`、`positive_w_r`、`operand_a/b_r`）、`triangle_x/y_r` 和 `u_clip/count_r`。
- 最差一条 17 级，依次经过：batch 描述字 → slot 距离减法 → ready context 选择 → `u_post` 的选择与 ready 判断（多级）→ `post_raw_field` → `cache_read_addr_w`（扇出 1026）→ 输出 cache LUTRAM 异步读 → copy 选择 → `triangle_x_r`。布线约占一半，单个扇出 1026 的网约 1.9 ns。
- 结论：F/V/B 之间的批次/ready/选择控制全是组合串联，并直接驱动 LUTRAM 读地址，远超每级 ≤7 的硬上限。前 200 条只露出了这一个锥。

## 资源

- 总计（含探针激励/观察）LUT 29251、FF 24988、APM 14、DRM 28、分布式 RAM 3357；CLMA 8501、CLMS 2964；控制集 417。激励的独占数未取得。

| 模块 | LUT | FF |
|---|---:|---:|
| bin | 1011 | 824 |
| clear_bbox | 183 | 205 |
| draw | 27418 | 22282 |
| ├ front（index 2281/765、assemble 375/170、references 403/472） | 4096 | 2237 |
| ├ 输出 cache | 1034 | 0 |
| ├ vertex 控制 | 750 | 690 |
| ├ math（SFU 5151/5674，vector 8139/6963；lane0–3 约 1700/1460 各） | 14105 | 13278 |
| ├ clip（intersection 39/432） | 1147 | 808 |
| ├ post（screen_x 235/103、screen_y 234/99） | 1935 | 1940 |
| ├ area / bbox / write | 113 / 644 / 273 | 45 / 628 / 811 |

- G 本体约 28.6k LUT（bin + clear_bbox + draw）。对比：Yosys XC7 代理 34371 LUT，PDS/代理约 0.83；math 代理 17143 → PDS 14105（0.82）。原分配 geometry 8500 + bin 1800 已由用户决定按本次实测重定。
- 各阶段用时（秒）：ip_generate 48、compile 15、synthesize 120、dev_map 25、pnr 2228、report_timing 36。
