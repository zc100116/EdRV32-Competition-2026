# GPU v2 两 lane 像素算术 PDS 探针（卡 116）

- 被测：命令/像素包像素算术，RTL 687149b0a（算术 8e10e46ad），探针顶层 `edrv32_fpga_probe_gpu2_pixel_top`，卡提交 c3a9b56f7。
- 工具：PDS 2022.2-SP6.1 build 138931，PG2L200H-6 FBB676，clk_i 4.545 ns（220 MHz），`fpga/scripts/flow_probe_gpu2.tcl` 后台运行。
- 结果分支 `win/20261129-116-gpu2-pixel-probe` 7d5472d34（`tasks/win/20261129-116-gpu2-pixel-probe/result.md` 及 artifacts）；原生报告在 Windows `G:/orca/EdRV32-FPGA/gpu2_pixel/`。

## 时序

| 项 | 值 |
|---|---|
| 布通 | 是（22 轮，未布通 0） |
| Slow WNS/TNS | −0.707 / −23.822 ns |
| WHS/THS | 0.195 / 0 ns |
| 估算频率 | 190.4 MHz |
| 最差路径 | lane0 激励寄存器 → u_blend 源/目的乘积 APM 输入，3 级 LUT |

## 资源

| 范围 | LUT | FF | APM | DRM |
|---|---:|---:|---:|---:|
| 总计（含激励/观察） | 4329 | 3559 | 32 | 0 |
| 每 lane u_env | 1124 / 1158 | 675 | 4 | 0 |
| 每 lane u_fog（含 coverage） | 83 | 149 | 4 | 0 |
| 每 lane u_blend | 709 | 500 | 8 | 0 |
| 每 lane u_tests | 108 | 0 | 0 | 0 |

CLMA 1242、CLMS 381，控制集 38。u_logic 与顶层激励/观察未单列（未取得）。

## 与 Yosys 代理对比

Yosys 裸 LUT4 代理两 lane 合计 7162 LUT4；PDS 实测总计 4329 LUT（含激励/观察），代理约高 1.65 倍。按实测，两 lane 像素算术在 pixel 分配额 4400 LUT 以内，但尚未包含 tile 缓冲和 RMW 排程。

## 备注

- 启动时 Flow-0057/Flow-0163 两行错误出现在第一个阶段之前，与卡 115 同类；随后全部阶段正常完成，日志确认 9 个源文件、顶层正确、APM 32/DRM 0。
- 原生警告 "Loop was found during constant probe."，需在 RTL 中核实不存在组合环。

## 第二轮：完整像素通路（片元输入 → 像素算术 → tile 缓冲读改写）

- 被测 RTL 3679ca1bb（核心 9ae7acc4b、探针 778724c47）；任务卡 79c5be7e4；Windows 测试 HEAD 6ad235190，结果分支 `win/20261129-116-gpu2-pixel-probe` 42bb222a3（第一轮产物在 `round1/`）。PDS 2022.2-SP6.1 build 138931，PG2L200H-6 FBB676，clk_i 4.545 ns，默认 16/16 目标格式。
- IP：`ip_ram_gpu2_queue`、`ip_ram_gpu2_tile18`、`ip_lutram_gpu2_pixel32` 无界面 `.idf` + `ip_generate.exe -i` 生成，0 错误 0 告警，端口/宽深/读延迟核对一致；tile18 生成器固定 NORMAL_WRITE（与 README 通用约定一致，跨端口同址读旧值）。
- 时序：第 39 轮布通。Slow WNS −1.053 ns、TNS −212.858、WHS 0.138、THS 0；Fast WNS 1.240。估算 178.6 MHz（第一轮只测算术时为 190.4）。最差路径都从 `u_color/fog_valid_r` 出发，到两 lane `u_env` 的乘法 APM X 输入或 `base0_r`，6–9 级。
- 资源：LUT 4247、FF 4246、APM 28、DRM 5、分布式 RAM 181；CLMA 1258、CLMS 440；控制集 33。

| 范围 | LUT | FF | 分布式 RAM | APM | DRM |
|---|---:|---:|---:|---:|---:|
| u_path.u_color | 2779 | 1854 | 85 | 16 | 0 |
| ├ lane0 / lane1 u_env | 1333 / 924 | 674 / 616 | 0 | 4 / 4 | 0 |
| ├ lane0 / lane1 u_fog（含 coverage） | 82 / 81 | 149 / 72 | 0 | 4 / 4 | 0 |
| u_path.u_rmw | 1229 | 1448 | 96 | 12 | 0 |
| ├ 每 lane u_blend | 390 / 384 | 310 | 0 | 6 | 0 |
| ├ 每 lane u_tests | 69 / 72 | 0 | 0 | 0 | 0 |
| u_path.u_buffer | 0 | 0 | 0 | 0 | 5 |
| 顶层激励/观察（综合网表直接计数，P&R 独占数未取得） | 166 | 945 | — | — | — |

- 对分配额（pixel 4400/4600/27/0 + target 500/650/0/5 = 4900/5250/27/5）：扣除激励后约 4081 LUT / 3301 FF / 28 APM / 5 DRM，LUT、FF、DRM 在额度内；APM 按已批准的完整 RGBA8 上限 32（env 8 + fog/coverage 8 + blend 16）在额度内，默认 565 剪去每 lane blend alpha 两积后为 28。
- 各阶段用时（秒）：ip_generate 19.0、compile 4.2、synthesize 22.1、dev_map 11.7、pnr 113.2、report_timing 20.2。

## 第三轮：fog_valid_r 锥修正后复测

- 被测 RTL 63d8937e8；任务卡 8146f8065；Windows 测试 HEAD d8a5d0324，结果分支 9be488809（第二轮产物在 `round2/`）。条件同第二轮。
- 时序：第 48 轮布通。Slow WNS −1.782 ns，估算 158.1 MHz，比第二轮（−1.053 ns / 178.6 MHz）差。
- 最差路径：前 200 条里，136 条从探针顶层的 `env1_mode_r`、42 条从 `env0_enable_r` 出发，到两 lane `u_env` 的 APM X 输入或 `base0/1_r`。最差一条 8 级，依次经过：env 模式选择 → `u_first_arguments` 选择信号（扇出 64）→ 另一 lane 的 `selected_arguments` → 减法进位链 → x 操作数选择 → APM X。布线占 67.5%。
- 资源：LUT 4605（+358）、FF 4382（+136）、APM 28、DRM 5、分布式 RAM 181；u_color 3104/1990（+325/+136），lane0/lane1 u_env 725/688、717/650（不对称已消除）。

## 第四轮：env 选择预译码、减法后寄存

- 被测 RTL 5b875edc6；任务卡 47ccc70a0；Windows 测试 HEAD 2f7d1742a，结果分支 d13da9f31（第三轮产物在 `round3/`）。条件同前。
- 时序：第 41 轮布通。Slow WNS −0.063 ns、TNS −0.124 ns、WHS 0.102，估算 217.0 MHz（第三轮 158.1，第二轮 178.6）。违例只有两条，都从探针激励的 SRL 移位寄存器 `g_stimulus[*].word_r` 到 `u_env` 的 `base_input_r`，5–6 级；被测通路内部的路径都满足 220 MHz。前 200 条按起点归类：`u_rmw` 的 `source1_r`/`depth1_r` 到 metadata RAM（5–6 级）34 条，状态寄存器到 `profile_r`（2–3 级）24 条，其余为 `profile_r`/env metadata RAM 到 `base_input_r`。
- 资源：LUT 4416、FF 4887、APM 28、DRM 5、分布式 RAM 181；u_color 2898/2495，lane0/lane1 u_env 789/815、784/797，u_rmw 1279/1448。相对第二轮 LUT +169、FF +641（逐 lane/通道复制选择寄存器、减法后寄存）。扣除激励约 166 LUT / 945 FF 后约 4250 / 3942，在 P 的 pixel+target 额度 4900/5250 以内，APM 在已批准的 32 以内。
