# C02 结果

- 被测提交：`0f68a3a19409a263040d5128cd9309fd824e9789`；下发提交：`67f9d4072eb6607380076d67f2ff805dbc8d8c33`。
- 工具：PDS 2022.2-SP6.1 build 138931；PG2L200H-6 FBB676；约束时钟 165 MHz / 6.061 ns。
- 命令：`pds_shell.exe -file run_tile.tcl -work_dir G:/orca/gpu2-codex-c02/EdRV32-FPGA/gpu2_tile -project_name gpu2_tile`，固定脚本 `fpga/scripts/flow_probe_gpu2.tcl`。
- 五种 IP 均在独立工程成功重新生成；综合、器件映射、布局布线及 report_timing 均完成。日志开头曾有一次 IDF 格式提示，后续逐项生成成功，流程没有重试。

## 时序

- PNR 成功，38,853/38,853 nets route succeed。频率目标未达到：报告估算频率 163.4521 MHz，165 MHz 约束 slack −0.057 ns；Slow setup WNS −0.057 ns、TNS −0.103 ns（2 endpoints）。
- Slow/Fast hold、Fast corner setup、前 200 setup 路径明细及 setup/perspective 入站路径未从原生报告提取，标为未取得；原生 61,638,741 字节报告见 `artifacts/timing_summary.txt` 和工程路径 `G:/orca/gpu2-codex-c02/EdRV32-FPGA/gpu2_tile/report_timing/edrv32_fpga_probe_gpu2_tile_top.rtr`。
- `critical_path_diff_worst_slack: -233 ps (place 176 ps, route -57 ps)`；非指定关注路径，不替代 setup/perspective 路径数据。

## 资源

- Device map 层次摘要已保存 `artifacts/resource_hier.txt`；顶层：25,011 LUT、21,784 FF、2,834 distributed RAM、46 APM、17.5 DRM。T 本体：24,867 LUT、20,376 FF。
- setup 与 perspective 模块资源、CLMA/CLMS 数值未单独汇总；原生 map 报告路径：`G:/orca/gpu2-codex-c02/EdRV32-FPGA/gpu2_tile/device_map/edrv32_fpga_probe_gpu2_tile_top.dmr`。APM/DRM/LUTRAM 实例摘要：`artifacts/clm.txt`。
- 两修改模块 Yosys 估算（非 PDS）：perspective 1430 LUT / 1018 FF；setup_attr 10822 LUT / 5054 FF；与各自基线合计变化 +11 LUT / −9 FF。

## 阶段与结论

- PNR 用时 7m07s；report_timing 用时 38s；compile 到 report_timing 总实际用时 10m12s。精简日志见 `artifacts/stages.log`。
- 测量流程完成；候选未达到 165 MHz。是否采用需结合资源、时序和性能证据评估。
