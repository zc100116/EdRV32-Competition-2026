# Card 115 round 2 results
- HEAD: b7895cf3669365bfbfd068022803bb804da01bf4; CPU RTL 0856e2902.
- PDS 2022.2-SP6.1 build 138931; PG2L200H-6 FBB676; 6.061 ns; no bitstream.
- IP: 12 types per project generated using ip_generate.exe -i. Old IDFs/init files copied from round 1; new 108/54-bit IDFs created from installed library index.xml and wrapper template. All module names, ports, widths, depths and read latency checked against fpga/ip/*.md. LUTRAM asynchronous read; DRM synchronous one-cycle read, RD_CLK_EN=1, OUTPUT_REG=0; byte enable per specification.
- Reproduce: powershell -NoProfile -ExecutionPolicy Bypass -File run_coreN.ps1 in each project. Drivers source the unmodified repository flow.
## W1
- Routed successfully; final unrouted nets: 0.
- Slow: WNS/TNS/WHS/THS (ns): -2.947 / -6877.782 / 0.143 / 0.000
- Fast: WNS/TNS/WHS/THS (ns): 0.756 / 0.000 / 0.101 / 0.000
- LUT: 12862 (9%)
- FF: 7933 (3%)
- DRM: 30.5 (8%)
- APM: 4 (1%)
- Distributed RAM: 825 (3%)
- IO: 4 (1%)
- Estimated frequency: 111.0124 MHz; CLMA/CLMS: 3540/1162; Number of unique control sets : 212
- Top 200 by startpoint module: u_frontend=163, u_alu=37

| Startpoint | Endpoint | Slack(ns) | Levels |
|---|---|---:|---:|
| `u_core/u_frontend/g_tage.u_tage/g_table[3].g_bank[1].u_predict/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_tage/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB` | `u_core/u_frontend/oldest_pc_r[19]/opit_0_inv_L6Q_perm/I1` | -2.947 | 14 |
| `u_core/u_frontend/g_tage.u_tage/g_table[3].g_bank[1].u_predict/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_tage/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB` | `u_core/u_frontend/oldest_pc_r[17]/opit_0_inv_L6Q_perm/I2` | -2.939 | 14 |
| `u_core/u_frontend/g_tage.u_tage/g_table[3].g_bank[1].u_predict/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_tage/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB` | `u_core/u_frontend/oldest_pc_r[27]/opit_0_inv_L6Q_perm/I2` | -2.931 | 14 |
| `u_core/u_frontend/g_tage.u_tage/g_table[3].g_bank[1].u_predict/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_tage/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB` | `u_core/u_frontend/oldest_pc_r[20]/opit_0_inv_L6Q_perm/I3` | -2.887 | 14 |
| `u_core/u_frontend/g_tage.u_tage/g_table[3].g_bank[1].u_predict/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_tage/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CLKB` | `u_core/u_frontend/oldest_pc_r[14]/opit_0_inv_L6Q_perm/I0` | -2.870 | 14 |

- Stage elapsed seconds: project=0.003, ip_generate=68.838, compile=16.751, synthesize=107.751, dev_map=15.820, pnr=253.172, report_timing=24.754

### Yosys comparison
Yosys LUT includes LUTRAM; PDS LUT and Distributed RAM shown separately. Hierarchy includes children.
| Module | Yosys LUT | PDS LUT | PDS DistRAM | PDS FF | PDS DRM | PDS APM |
|---|---:|---:|---:|---:|---:|---:|
| core | 15218 | 12560 | 825 | 7087 | 30.5 | 4 |
| alu | 791 | 823 | 0 | 197 | 0 | 0 |
| branch | 147 | 72 | 0 | 103 | 0 | 0 |
| completion | 743 | 433 | 174 | 259 | 0 | 0 |
| csr | 1769 | 1593 | 0 | 961 | 0 | 0 |
| dcache | 4239 | 2528 | 0 | 1284 | 9.5 | 0 |
| div | 767 | 629 | 0 | 386 | 0 | 0 |
| frontend | 3567 | 4241 | 619 | 2096 | 7.5 | 0 |
| icache | 819 | 561 | 0 | 592 | 13.5 | 0 |
| issue | 890 | 592 | 16 | 280 | 0 | 0 |
| lsu | 770 | 774 | 0 | 599 | 0 | 0 |
| mul | 106 | 92 | 0 | 82 | 0 | 4 |
| rf | 85 | 18 | 16 | 0 | 0 | 0 |
- Yosys core FF/DRM instances/APM: 7522/25/4; estimated physical DRM 30.5. Instance counts differ from physical block units.
## W2
- Routed successfully; final unrouted nets: 0.
- Slow: WNS/TNS/WHS/THS (ns): -3.837 / -27063.214 / 0.142 / 0.000
- Fast: WNS/TNS/WHS/THS (ns): 0.163 / 0.000 / 0.100 / 0.000
- LUT: 19597 (13%)
- FF: 10245 (4%)
- DRM: 33.5 (9%)
- APM: 4 (1%)
- Distributed RAM: 1430 (4%)
- IO: 4 (1%)
- Estimated frequency: 101.0305 MHz; CLMA/CLMS: 5474/1807; Number of unique control sets : 268
- Top 200 by startpoint module: u_issue=148, u_branch=32, u_alu=13, u_icache=7

| Startpoint | Endpoint | Slack(ns) | Levels |
|---|---|---:|---:|
| `u_core/u_issue/g_pipe0.g_operand1.select_r[3]/opit_0_L6Q_perm/CLK` | `u_core/u_dcache/g_way[0].g_word_banks.g_bank[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_word_bank/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/ADB[4]` | -3.837 | 19 |
| `u_core/u_issue/g_pipe0.g_operand1.select_r[3]/opit_0_L6Q_perm/CLK` | `u_core/u_dcache/g_way[1].g_word_banks.g_bank[2].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_word_bank/ADDR_LOOP[0].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k/CEB` | -3.827 | 19 |
| `u_core/u_issue/g_pipe0.g_operand1.select_r[3]/opit_0_L6Q_perm/CLK` | `u_core/u_dcache/g_way[0].g_word_banks.g_bank[1].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_word_bank/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CEB` | -3.824 | 19 |
| `u_core/u_issue/g_pipe0.g_operand1.select_r[3]/opit_0_L6Q_perm/CLK` | `u_core/u_dcache/g_way[0].g_word_banks.g_bank[2].u_data/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_cache_word_bank/ADDR_LOOP[0].DATA_LOOP[0].U_GTP_DRM18K_E1/gopdrm_18k/CEB` | -3.773 | 19 |
| `u_core/u_branch/redirect_valid_r/opit_0_inv_AQ_perm/CLK` | `u_core/u_frontend/u_predictor/g_ras_data[3].g_half[0].data_r[11]/opit_0_L6Q_perm/I0` | -3.760 | 17 |

- Stage elapsed seconds: project=0.002, ip_generate=67.646, compile=22.847, synthesize=177.573, dev_map=20.628, pnr=466.786, report_timing=28.364

### Yosys comparison
Yosys LUT includes LUTRAM; PDS LUT and Distributed RAM shown separately. Hierarchy includes children.
| Module | Yosys LUT | PDS LUT | PDS DistRAM | PDS FF | PDS DRM | PDS APM |
|---|---:|---:|---:|---:|---:|---:|
| core | 23589 | 19256 | 1430 | 9399 | 33.5 | 4 |
| alu | 3489 | 2606 | 0 | 634 | 0 | 0 |
| branch | 540 | 509 | 0 | 217 | 0 | 0 |
| completion | 1857 | 1200 | 446 | 439 | 0 | 0 |
| csr | 1813 | 1477 | 0 | 967 | 0 | 0 |
| dcache | 5544 | 2824 | 0 | 1602 | 11 | 0 |
| div | 758 | 630 | 0 | 388 | 0 | 0 |
| frontend | 4752 | 6067 | 856 | 3032 | 7.5 | 0 |
| icache | 910 | 893 | 0 | 635 | 15 | 0 |
| issue | 1868 | 1734 | 64 | 457 | 0 | 0 |
| lsu | 806 | 783 | 0 | 607 | 0 | 0 |
| mul | 111 | 105 | 0 | 85 | 0 | 4 |
| rf | 543 | 114 | 64 | 31 | 0 | 0 |
- Yosys core FF/DRM instances/APM: 9709/39/4; estimated physical DRM 33.5. Instance counts differ from physical block units.
## 与第 1 轮对比
Source: f787e5e4 result.md; map totals include probe.

| Run | WNS | MHz | LUT | FF | DRM | APM | CLMA | CLMS |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| W1 round 1 | -5.115 | 89.4775 | 11996 | 7672 | 26.5 | 4 | 3358 | 1069 |
| W1 round 2 | -2.947 | 111.0124 | 12862 | 7933 | 30.5 | 4 | 3540 | 1162 |
| W2 round 1 | -8.223 | 70.0084 | 18747 | 9885 | 29 | 4 | 5225 | 1775 |
| W2 round 2 | -3.837 | 101.0305 | 19597 | 10245 | 33.5 | 4 | 5474 | 1807 |
## 问题与偏离
- Both exceed the 6.061ns requirement; timing failure does not fail this measurement task.
- Known Flow-0048/0163 before first EDRV32_STAGE preserved in run.log. No stage errors. Unconstrained stim_i/rst_n_i/obs_o warnings retained.
- W1 placement -2.525ns; W2 placement -3.336ns reported via ask; coordinator authorized continued routing.
- Setup worst 200 selected from Slow/Fast 200 each; setup details and hold worst 20 preserve native text.
- No RTL, constraint, IP specification or repository flow changed. No recursive directory deletion attempted; original untracked video untouched.
- W1: G:/orca/p115/EdRV32-FPGA/cpu2_core1; run_core1.tcl/.ps1/.log; report_timing/edrv32_fpga_probe_cpu2_core1_top.rtr; device_map/edrv32_fpga_probe_cpu2_core1_top.dmr; place_route/edrv32_fpga_probe_cpu2_core1_top.prr; synthesize/edrv32_fpga_probe_cpu2_core1_top_controlsets.txt.
- W2: G:/orca/p115/EdRV32-FPGA/cpu2_core2; run_core2.tcl/.ps1/.log; report_timing/edrv32_fpga_probe_cpu2_core2_top.rtr; device_map/edrv32_fpga_probe_cpu2_core2_top.dmr; place_route/edrv32_fpga_probe_cpu2_core2_top.prr; synthesize/edrv32_fpga_probe_cpu2_core2_top_controlsets.txt.

### compile 阶段 IPSpecCheck
- 两工程 IP 生成本身均为 0 error、0 warning；以下为 compile 阶段 W 级消息。256 深度、8 位地址映射18K DRM与库检查范围冲突，协调者确认照录结果，由协调者修正说明；本轮不修改、不重跑。

W1 日志实际输出 1 条，消息点名1个实例；相同配置的展开预测RAM共 8 个（原生资源层次报告）。

```text
2026-11-30T14:18:54.0924143+08:00 W: [G:/orca/p115/EdRV32-FPGA/cpu2_core1/ipcore/ip_ram_cpu2_tage/rtl/ipm2l_sdpram_v1_10_ip_ram_cpu2_tage.v(line number: 295)] IPSpecCheck: 04030101 ipm2l_flex_sdpram parameter setting error !!!: c_WR_ADDR_WIDTH must between 9-20 when DRM Resource is 18K (module instance : edrv32_fpga_probe_cpu2_core1_top/u_core/u_frontend/g_tage.u_tage/g_table[0].g_bank[0].u_predict/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_tage)
```

相同配置实例名：

- `edrv32_fpga_probe_cpu2_core1_top/u_core/u_frontend/g_tage.u_tage/g_table[0].g_bank[0].u_predict/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_tage`
- `edrv32_fpga_probe_cpu2_core1_top/u_core/u_frontend/g_tage.u_tage/g_table[0].g_bank[1].u_predict/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_tage`
- `edrv32_fpga_probe_cpu2_core1_top/u_core/u_frontend/g_tage.u_tage/g_table[1].g_bank[0].u_predict/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_tage`
- `edrv32_fpga_probe_cpu2_core1_top/u_core/u_frontend/g_tage.u_tage/g_table[1].g_bank[1].u_predict/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_tage`
- `edrv32_fpga_probe_cpu2_core1_top/u_core/u_frontend/g_tage.u_tage/g_table[2].g_bank[0].u_predict/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_tage`
- `edrv32_fpga_probe_cpu2_core1_top/u_core/u_frontend/g_tage.u_tage/g_table[2].g_bank[1].u_predict/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_tage`
- `edrv32_fpga_probe_cpu2_core1_top/u_core/u_frontend/g_tage.u_tage/g_table[3].g_bank[0].u_predict/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_tage`
- `edrv32_fpga_probe_cpu2_core1_top/u_core/u_frontend/g_tage.u_tage/g_table[3].g_bank[1].u_predict/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_tage`

W2 日志实际输出 1 条，消息点名1个实例；相同配置的展开预测RAM共 8 个（原生资源层次报告）。

```text
2026-11-30T14:19:56.0839493+08:00 W: [G:/orca/p115/EdRV32-FPGA/cpu2_core2/ipcore/ip_ram_cpu2_tage/rtl/ipm2l_sdpram_v1_10_ip_ram_cpu2_tage.v(line number: 295)] IPSpecCheck: 04030101 ipm2l_flex_sdpram parameter setting error !!!: c_WR_ADDR_WIDTH must between 9-20 when DRM Resource is 18K (module instance : edrv32_fpga_probe_cpu2_core2_top/u_core/u_frontend/g_tage.u_tage/g_table[0].g_bank[0].u_predict/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_tage)
```

相同配置实例名：

- `edrv32_fpga_probe_cpu2_core2_top/u_core/u_frontend/g_tage.u_tage/g_table[0].g_bank[0].u_predict/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_tage`
- `edrv32_fpga_probe_cpu2_core2_top/u_core/u_frontend/g_tage.u_tage/g_table[0].g_bank[1].u_predict/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_tage`
- `edrv32_fpga_probe_cpu2_core2_top/u_core/u_frontend/g_tage.u_tage/g_table[1].g_bank[0].u_predict/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_tage`
- `edrv32_fpga_probe_cpu2_core2_top/u_core/u_frontend/g_tage.u_tage/g_table[1].g_bank[1].u_predict/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_tage`
- `edrv32_fpga_probe_cpu2_core2_top/u_core/u_frontend/g_tage.u_tage/g_table[2].g_bank[0].u_predict/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_tage`
- `edrv32_fpga_probe_cpu2_core2_top/u_core/u_frontend/g_tage.u_tage/g_table[2].g_bank[1].u_predict/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_tage`
- `edrv32_fpga_probe_cpu2_core2_top/u_core/u_frontend/g_tage.u_tage/g_table[3].g_bank[0].u_predict/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_tage`
- `edrv32_fpga_probe_cpu2_core2_top/u_core/u_frontend/g_tage.u_tage/g_table[3].g_bank[1].u_predict/u_ip/U_ipm2l_sdpram_ip_ram_cpu2_tage`

## 清理
- 工程、ipcore、原生报告及驱动保留；未尝试递归删除目录。临时提取/整理脚本归档到 artifacts/tools，临时副本已删除。
