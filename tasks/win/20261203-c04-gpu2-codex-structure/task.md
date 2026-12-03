# C04：整 T 控制扇出与共用归一化联合候选

## 1. 目标

在已接通矩形的完整 T 上，一起测量高扇出控制/地址复制和共用归一化化简，
比较时序路径族、资源与复制结果，不逐条追最差路径。无吞吐/延迟取舍。

## 2. 输入、依据和估算

- 被测 RTL `67ef98174`，从包含本卡的独立 Codex 分支下发提交检出，记录HEAD。
- 规格GPU v2 v0.44，设计`docs/design/2026-12-03-gpu2-codex-joint-optimization.md`
  的C03/C04节，验证`docs/testplan/gpu2-codex-timing-testplan.md`。
- C02全路径族摘要确认 q_row780、plane_addr770、phase556、upd544、VRAM地址384、
  grad_slot318、output emit279、纹理fill读使能260等高扇出。C04只对这些相关
  控制/地址网络使用正式inline `syn_maxfan=128`，不复制所有数据、不新增接口拍。
  128是综合指导值，不宣称结果一定不超过128。依据C02 `artifacts/fanout_controls.txt`
  和安装ADS手册§5.13印刷p87；不要改成未证实的FDC属性或keep/保名字属性。
- norm48用并行字节位长编码；舍入重归一化由保留47位与round位的AND并行判定，
  不再等待尾数加法carry再选择指数。作用于多个setup实例，两边沿延迟不变。
- sim-vm已通过CN01的522组边界向量、CN02的3000图元/13354属性、CN03三角形
  package三变体、CN04矩形8880像素。三角形中间1792对单/双纹理3584/7168拍，
  矩形NEAREST/LINEAR 1792/3584拍；首片元及总周期不变。顶层lint和风格零告警。
- 同一阅读环境Yosys0.67+94 `synth -flatten -noabc; abc -lut 6` 对照setup：
  C03 10846 LUT/5054 FF → C04 10920 LUT/5055 FF，+74/+1；18 APM、5个32x32 RAM
  包装不变。此前C02阅读环境的10822不能和本轮直接相减。复现本卡`src/estimate.sh`，
  基线只替换norm48为`4faf85302`的版本，其他阅读环境完全相同。
- 其他一级模块沿用C03代理fetch586/667、front2130/820、shade10215/5365、output398/567；
  未改一级vram387/768、geom1735/1335、tex5221/4325为C02实测估算；大二级rect_walk
  1122/649、perspective1166/1078、LOD1189/884已计入所属一级。综合属性无仿真/Yosys
  逻辑语义，代理不计PDS实际复制开销，必须回收map和PNR实测。资源数字均是预估，
  用户已明确允许按性能/时序/资源整体评价，不能以超过预估中止测量。

## 3. 环境、IP与隔离

复用完成C02报告的worker工作区，独立新项目
`G:/orca/gpu2-codex-c04/EdRV32-FPGA/gpu2_tile`，同根`EdRV32-Competition-2026`
junction指向worker检出。保持C02和其他会话工程不变。PDS2022.2-SP6.1 build138931，
PG2L200H-6 FBB676、6.061ns；五种IP、IDF来源和ROM初值同C03卡§4。
全Windows最多3个PDS，满额等待，不停别人的进程。

## 4. 命令与流程（Windows Codex执行）

1. 完整读CLAUDE、本卡和C03卡；fetch并记录输入HEAD、工具和工程占用。
2. 建新项目/junction，复制原始IDF并重新生成，保持所有IP参数。
3. driver按C03设置相同探针/五IP与本工程绝对路径，source
   `tasks/win/20261203-c03-gpu2-codex-rect/src/flow_dup.tcl`。
   **固定使用布局复制TRUE**，与C03-D完全相同工具选项，不能再调其他设置。
4. 项目cwd执行同一pds_shell：
   `G:/Program/pango/PDS_2022.2-SP6.1/bin/pds_shell.exe -file run_tile.tcl -work_dir G:/orca/gpu2-codex-c04/EdRV32-FPGA/gpu2_tile -project_name gpu2_tile`。
   不生成bitstream，失败直接报告，不改RTL/约束/选项或自动重试。
5. 收集与C03-D完全同口径的全部精简产物。额外提取ADS对syn_maxfan的接受/忽略
   警告、可辨认的复制驱动数量/名称和map/post-PNR资源；若数据缺失明确写未取得，
   不能用属性存在推断复制已生效。按精确网/位而不是同名字家族合并扇出数，另给家族汇总。
6. 只提交本卡result.md/artifacts，推送`win/20261203-c04-gpu2-codex-structure`。
   不修改源文件、全局脚本、IP、main、Claude或C03/C02分支。完整原生报告留本项目。

## 5. 产物、验收与模板

遵守C03卡§5.4–5.6全部产物：slow/fast setup/hold、前200setup/前20setup详情与hold、
map层次资源、PNR资源/CLMA/CLMS、耗时、全部T路径族及非时钟扇出排序。分开关注
setup各norm48与乘积合成、shade平面算术与存储读写、VRAM分发、纹理FIFO和输出。
包含正裕量家族，报告top-2000范围限制；不将未返回确切路径写成“正裕量”。
result.md沿用C03格式，与C03-D配对；若其尚在运行先报本卡独立数据，协调者补比较。
固定测量成功与165MHz达成分开，最终是否采用由整体测量决定。
