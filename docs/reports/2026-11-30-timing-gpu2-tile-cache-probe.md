# GPU v2 纹理 cache 子块 PDS 探针（卡 119）

| 项 | 内容 |
|---|---|
| 被测 | `edrv32_gpu2_tile_cache` 86c4e13f5（64 KiB 默认），探针 `edrv32_fpga_probe_gpu2_tile_cache_top` |
| 任务卡 / 结果 | `tasks/win/20261130-119-gpu2-tile-cache-probe`（3cb3dc197）；结果分支 `win/20261130-119-gpu2-tile-cache-probe` 45c9ee1cf |
| 工具 / 器件 | PDS 2022.2-SP6.1 build 138931，`pds_shell` 后台；PG2L200H-6 FBB676；clk_i 4.545 ns（220 MHz），不生成比特流 |
| IP | `ip_ram_gpu2_tile_data`×16、`ip_lutram_gpu2_tile_16x32`×25、`ip_lutram_gpu2_tile_256x20`×8、`ip_lutram_gpu2_tile_256x2`×1，无界面生成，核对一致 |

## 时序

- 第 44 轮布通。Slow WNS −2.026 ns、TNS −2777.090 ns，估算 152.2 MHz。
- 前 200 条：`g_slot[*].g_tap[*].tap_state_r` → `u_queue` 各 tap 的 `u_data_address` LUTRAM 读地址，7–8 级，142 条；`u_lookup/g_port.metadata_r` → `u_queue` 各 tap 的 `u_tag_address` 读地址，6 级，57 条。两类都是寄存状态经多级组合后才驱动 LUTRAM 读地址。

## 资源

- 总计（含探针）LUT 6778、FF 3347、APM 0、DRM 16、分布式 RAM 1014。

| 模块 | LUT | FF |
|---|---:|---:|
| u_cache（含下列子模块；状态/FSM/仲裁/掩码为内联，未单独取得） | 6670 | 2533 |
| ├ lookup（tags 823/162） | 1135 | 292 |
| ├ queue | 431 | 760 |
| ├ reads | 564 | 0 |
| ├ data / data_select | 144 / 58 | 40 / 0 |
| ├ miss_select / tag_select | 41 / 38 | 0 / 0 |

- Yosys generic 代理 8009 → PDS 6670（约 0.83）。对接口记录第 3 节：texture 7500/6200/76/1 + texture_ram 600/450/0/16，cache 一块已用 6670 LUT，寻址与过滤尚未计入，远超 texture 一项的余量。
- 各阶段用时（秒）：ip_generate 21、compile 6、synthesize 25、dev_map 11、pnr 145、report_timing 18。
