# C03：完整矩形 T 包及整体布局复制对照

## 1. 目标

在同一完整 T RTL 上对照 PDS Design Cells Duplication 关闭/开启，联合评价
资源、时序分布和高扇出控制网络；不按单一最差端点判定。用户明确允许用逻辑
复制处理扇出，资源预估不是硬门限。不得改探针、约束或 RTL。

## 2. 输入与测前证据

- 被测 RTL `4faf85302`；从含本卡的 Codex 独立分支下发提交检出，之后无 RTL 改动。
- 新增矩形路径绕过 setup/透视，与三角形共享纹理、载荷和输出；无新增 IP 类型。
- sim-vm：RC01–RC05 520例/346作业；RC09 20组/100请求/100载荷；独立RC06–RC08
  15 jobs/62 groups/8880像素全 PASS，NEAREST/LINEAR 中间1792对为1792/3584拍、
  首片元140拍。原三角形 package 三变体及3584/7168拍指标不变。顶层lint/风格零告警。
- 同一 Yosys 0.67+94、flatten/abc LUT6、同一 blackbox 和源文件阅读口径：

| 改动一级模块 | C02 LUT/FF | C03 LUT/FF | 变化 |
|---|---:|---:|---:|
| fetch | 588/666 | 586/667 | −2/+1 |
| front（包含 rect） | 807/248 | 2130/820 | +1323/+572 |
| shade（包含 rect_walk） | 9104/4695 | 10215/5365 | +1111/+670 |
| output | 360/567 | 398/567 | +38/0 |
| 合计 | 10859/6176 | 13329/7419 | +2470/+1243 |

rect_walk 单独1122 LUT/649 FF，已包含在 shade，不重复相加。其无 APM/RAM；
front 新增一个组合 log8，物理映射可能增加 ROM 容量，必须如实报告。
未改模块沿用 C02 PDS 估算基准：vram387/768、geom1735/1335、setup8221/5087、
tex5221/4325；shade 内超过5k的插值整体已估算，LOD1189/884、perspective1166/1078
沿用C02实测。整 T 预期约27k LUT，仅为量级估算，不用它推断布线效果。
估算命令本卡 `src/estimate.sh`；对照 C02 时读取其四个原模块并保持同一阅读环境。
本地统计日志 `build/codex173/rect/rect-estimate`，sim-vm 原统计另有 `build/codex/rect-base`。

## 3. 环境和隔离

PDS2022.2-SP6.1 build138931、PG2L200H-6 FBB676、6.061ns；与C01/C02相同。
复用已完成 C01 的 worker 工作区，检出本卡下发提交的新结果分支；不修改C01/C02
工程、结果或Claude工作区。两个独立根目录：

- B：`G:/orca/gpu2-codex-c03/EdRV32-FPGA/gpu2_tile`
- D：`G:/orca/gpu2-codex-c03-dup/EdRV32-FPGA/gpu2_tile`

每个根目录的 `EdRV32-Competition-2026` junction 指向本 worker 检出。
同一 worker 顺序执行B、D。全Windows同时最多3个PDS，满额等待，不停别人进程。

## 4. IP

与C01相同五种：16x32、32x32、64x32 LUTRAM、SDP36、p18 ROM；依据对应
`fpga/ip/` 说明。原始IDF位于`G:/orca/p173/EdRV32-FPGA/gpu2_tile/ipcore/<IP>/<IP>.idf`，
逐项读取后复制并在各独立工程生成；ROM初值用仓库`fpga/ip/gpu_recip_p18.dat`。
不改参数、不伪造缺失IP。命令步骤同C01，授权全部由Windows Codex执行。

## 5. 执行

1. 完整读CLAUDE、本卡、C01卡；记录HEAD、工具版本和正在运行的PDS工程数。
2. 按§3、§4准备B和D。各自工程目录内 driver 设置同一探针、自己的绝对工程路径、
   同一五种IP名单。B source `fpga/scripts/flow_probe_gpu2.tcl`，D source本卡
   `src/flow_dup.tcl`。D脚本唯一执行差别是 `pnr -dc_duplication TRUE`；其余compile、
   synthesize、map、PNR、报告及器件选项相同。依据`docs/guides/pds-floorplan.md`
   §2.3/§3.1：这是布局阶段Design Cells Duplication，不是重定时，不改变周期契约。
3. 各工程cwd用同一命令执行：
   `G:/Program/pango/PDS_2022.2-SP6.1/bin/pds_shell.exe -file run_tile.tcl -work_dir <本工程> -project_name gpu2_tile`。
   保留各自run_tile.log；不生成bitstream。失败直接报告，不改参数或自动重试。
4. 每组提取C01必需产物：slow/fast setup/hold汇总、setup前200/前20详情、hold前20、
   map层次和资源、PNR资源/CLMA/CLMS、阶段耗时。参考卡115提取脚本和C02已回收格式。
5. 额外各出一份不超过约300行的完整T路径族/扇出摘要，参考C02
   `artifacts/whole_structure_paths.txt`。列矩形front/walk、三角形setup/插值、tex/output，
   包含正裕量路径；关注q_row、plane_addr、phase/upd、VRAM地址、纹理FIFO控制等
   高扇出家族。严格以确切起终点分类，报告范围外写“未进入top-2000”。
6. 对照表同时列 **map 与 post-PNR** 资源；复制发生在PNR，不能只用同一map数字
   声称复制零成本。提取日志中实际复制数量/名称（若未提供写未取得），比较最高扇出、
   各路径族最差值、负端点数及逻辑/布线分量。不能只给全局WNS。
7. 仅提交本卡result.md、artifacts/B和D与对照摘要，推送
   `win/20261203-c03-gpu2-codex-rect`。不提交工程/IP/完整大报告，不改main或其他任务。

## 6. 验收与结果模板

两个固定流程测量完成、必需精简证据可核对；不要求为完成任务宣称165MHz通过。
结果模板沿用C01，增加B/D同表比较：实测源commit、工具/器件/约束、功能证据链接、
map和PNR资源、WNS/TNS/WHS/THS、频率、CLMA/CLMS、路径族与扇出、复制证据、
阶段用时和原生报告路径。测量成功与最终选用分开。任何未取得项说明来源范围。
