# C02：分组编码候选的资源与时序联合测量

## 1. 目标

固定 C01 同一探针、器件、约束和工具选项，测量 setup/perspective 分组编码候选的
资源和时序。不生成 bitstream、不上板。两个指标同时比较，不能只报频率改善。

## 2. 输入、改动与估算

- 被测 RTL 提交 `0f68a3a19`，在 `5337f66c4` 的 LOD/fetch 修复基础上，仅修改
  `edrv32_gpu2_tile_setup_attr.v` 和 `edrv32_gpu2_tile_persp.v`。
- perspective 的 62 位线性优先扫描改为 8 个并行字节编码后选择；setup 的正规
  FP32 指数直接计算 exp−173，非正规数计算 length−196，length 使用三组编码。
  无新增状态、流水级或接口。设计推导见
  `docs/design/2026-12-03-gpu2-codex-joint-optimization.md`。
- sim-vm：perspective 50000 组、setup 3000 图元/13354 属性逐位 PASS，package 三变体
  PASS。原有单/双纹理稳态指标不变。T 顶层 lint 与两个修改文件风格 0 告警。
- 同一 Yosys 0.67+94 `synth -flatten -noabc; abc -lut 6` 对照：

| 模块 | 基线 LUT/FF | C02 LUT/FF | APM / RAM 包装 |
|---|---|---|---|
| perspective | 1411 / 1018 | 1430 / 1018 | 4 APM、2 LUTRAM，未变 |
| setup_attr | 10830 / 5063 | 10822 / 5054 | 18 APM、5 LUTRAM，未变 |
| 合计变化 | | +11 LUT / −9 FF | |

Yosys 与 PDS 映射不同，不能用绝对数推算本卡 PDS 结果。其余模块沿用 C01 卡 §2
完整的卡 173 实测表作为估算基准，预计整 T 仍约 24.7k LUT；本轮只判断该局部结构
是否值得采用。用户已明确资源预算是预估，按性能、真实资源和时序共同优化，
不因超过预估停止测量。整 GPU 规格目标不变。
估算复现：两个源码版本分别在仓库根目录运行本卡 `src/estimate.sh`；基线检出
只复制本卡 `src/`，不覆盖 RTL。统计输出 `build/gpu2rw/yosys/*.flat2.txt`。

## 3. 环境

与 `tasks/win/20261203-c01-gpu2-codex-timing/task.md` §3 相同：Windows、
PDS 2022.2-SP6.1 build 138931、PG2L200H-6 FBB676、165 MHz / 6.061 ns。
自己的 Orca worktree；工程独立放在
`G:/orca/gpu2-codex-c02/EdRV32-FPGA/gpu2_tile`，源码 junction 为
`G:/orca/gpu2-codex-c02/EdRV32-Competition-2026`，指向自己的 worktree。
全 Windows 最多三个 PDS 工程；满额等待，不停别人的进程。

## 4. IP

与 C01 §4 相同五种 IP。原始 IDF 位于
`G:/orca/p173/EdRV32-FPGA/gpu2_tile/ipcore/<IP名>/<IP名>.idf`，注意是子目录，
不是 ipcore 顶层。逐项读取后复制 IDF，在本工程重新生成。ROM 初始化使用仓库
`fpga/ip/gpu_recip_p18.dat`，按 C01 设置相对路径；不得修改参数。

## 5. 操作（全部由 Windows Codex 命令行执行）

1. 完整读 CLAUDE.md、本卡和 C01 卡。记录被测 HEAD、工具版本、工程占用数。
2. 按 §3 创建自己的工程和源码 junction，准备 §4 IP。驱动与 C01 相同，只有两处
   根目录 `gpu2-codex-c01` 替换为 `gpu2-codex-c02`：

   ```tcl
   set edrv32_probe_top edrv32_fpga_probe_gpu2_tile_top
   set edrv32_project_dir {G:/orca/gpu2-codex-c02/EdRV32-FPGA/gpu2_tile}
   set edrv32_ips {ip_lutram_gpu2_tile_16x32 ip_lutram_gpu2_tile_32x32 ip_lutram_gpu2_tile_64x32 ip_ram_gpu2_sdp36 ip_rom_gpu2_tile_p18}
   source {G:/orca/gpu2-codex-c02/EdRV32-Competition-2026/fpga/scripts/flow_probe_gpu2.tcl}
   ```

3. cwd 为工程目录，用同一 `pds_shell.exe`：

   ```powershell
   & 'G:/Program/pango/PDS_2022.2-SP6.1/bin/pds_shell.exe' -file run_tile.tcl -work_dir G:/orca/gpu2-codex-c02/EdRV32-FPGA/gpu2_tile -project_name gpu2_tile
   ```

   输出保存 `run_tile.log`。任一步失败报告原文，不擅改 RTL、约束、脚本或重试。
4. 提取 C01 §6 同名产物，重点给出 setup 入站 p1_ep、perspective 位长编码的最差
   路径详情和模块资源。记录路径级数、logic/route 分量，避免只看全局 WNS。
   C01 报告若尚未完成，先与卡 173 比较；协调者会补 C01/C02 配对比较。
5. 只提交本卡 `result.md`、`artifacts/`；提交信息 `win: c02 gpu2 encode results`，
   推送 HEAD 到 `win/20261203-c02-gpu2-codex-encode`。不得写 main、Claude 或 C01 分支。

## 6. 产物与归属

仅本卡 result.md/artifacts 和 C02 本地工程。产物要求同 C01 §6（时序汇总、前 200
setup、前 20 setup 详情和 hold、层次资源、CLMA/CLMS、模块入站路径、精简阶段日志）。
完整报告保留 Windows 本地路径，不把中间文件加入 git。

## 7. 验收

固定流程完成并交付可核对的时序、资源报告；不把未达目标写为通过。测量本身成功
与候选是否采用分开，后者由协调者结合功能与性能证据比较。

## 8. result.md 模板

沿用 C01 §8 的字段，标题改为 C02；资源表额外并列两个修改模块的估算与实测，
时序额外给出 setup/perspective 的关注路径。没有字段就写“未取得”。
