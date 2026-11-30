# 卡 121 结果
- HEAD（输入）：ebb6c18cd8cccf7dc03b58bb1ae8d95a178679a1；RTL 输入 7c5aba6fb；卡 118 结果 9817955b9。
- 环境由综合网表/日志确认：PDS 2022.2-SP6.1 build 138931；未运行综合、映射、布局布线或 pds_shell，没有写入工程。
- 数据来源：`G:/orca/p118/EdRV32-FPGA/gpu2_geom/synthesize/edrv32_fpga_probe_gpu2_geom_top_syn.vm`，同目录 run.log；`G:/orca/p118/EdRV32-FPGA/gpu2_geom/compile/run.log`；`G:/orca/p118/EdRV32-FPGA/gpu2_geom/device_map/run.log` 和 `edrv32_fpga_probe_gpu2_geom_top.dmr`；`G:/orca/p118/EdRV32-FPGA/gpu2_geom/place_route/edrv32_fpga_probe_gpu2_geom_top_pnr.netlist`。
- 名称/映射 fanout 来自 `git show 9817955b9:tasks/win/20261130-118-gpu2-geom-probe/artifacts/fanout.txt`。本卡基点没有该结果文件，用已指定结果提交读取。
- 命令：`rg --files <工程/synthesize> <工程/device_map>`、`rg -n <net/关键词> <文件>`；Python 标准库 re 解析现有 Verilog 的 module/实例/命名引脚，列直接本层负载与向下标量端口展开负载；`pdftotext -layout <手册.pdf> build/p121/<文件>.txt`，按换页符提取正文页及 PDF 页码。一次性解析脚本在本 worktree 的 build/p121，没有提交工程中间物。

## net 明细摘要（每个 net 一行）
数字区分综合本层连接数与原报告映射 fanout，不将两者混同；驱动实例、输入、INIT 和前40个负载及层次汇总见 artifacts/netinfo.txt。
- `N0_0`：GTP_INV / 综合本层 526，映射 988 / 顶层 / 未取得（综合自动 net 名）
- `u_geom/u_clear_bbox/N2`：GTP_LUT2 / 综合本层 6，映射 938 / u_geom/u_clear_bbox / 未取得（综合自动 net 名）
- `u_geom/u_draw/N630`：GTP_LUT3 / 综合本层 17，映射 296 / u_geom/u_draw / 未取得（综合自动 net 名）
- `u_geom/u_draw/u_write/N240`：GTP_LUT4 / 综合本层 288，映射 288 / u_geom/u_draw/u_write / 未取得（综合自动 net 名）
- `u_geom/u_draw/u_post/N12264`：GTP_LUT4 / 综合本层 258，映射 258 / u_geom/u_draw/u_post / 未取得（综合自动 net 名）
- `N145`：GTP_LUT2 / 综合本层 258，映射 258 / 顶层 / 未取得（综合自动 net 名）
- `u_geom/u_draw/_N39722`：GTP_LUT3 / 综合本层 256，映射 256 / u_geom/u_draw / 未取得（综合自动 net 名）
- `u_geom/u_draw/_N39742`：GTP_LUT3 / 综合本层 256，映射 256 / u_geom/u_draw / 未取得（综合自动 net 名）
- `u_geom/u_draw/u_write/N252`：GTP_LUT4 / 综合本层 256，映射 256 / u_geom/u_draw/u_write / 未取得（综合自动 net 名）
- `u_geom/u_draw/u_write/N248`：GTP_LUT4 / 综合本层 256，映射 256 / u_geom/u_draw/u_write / 未取得（综合自动 net 名）
- `u_geom/u_draw/u_math/N285`：GTP_LUT4 / 综合本层 79，映射 245 / u_geom/u_draw/u_math / 未取得（综合自动 net 名）
- `u_geom/u_draw/u_math/N339`：GTP_LUT5 / 综合本层 5，映射 223 / u_geom/u_draw/u_math / 未取得（综合自动 net 名）
- `u_geom/u_draw/u_math/_N52738`：GTP_LUT4 / 综合本层 72，映射 204 / u_geom/u_draw/u_math / 未取得（综合自动 net 名）
- `u_geom/u_draw/u_math/_N52721`：GTP_LUT6 / 综合本层 76，映射 201 / u_geom/u_draw/u_math / 未取得（综合自动 net 名）
- `u_geom/u_draw/N5286`：GTP_LUT4 / 综合本层 198，映射 198 / u_geom/u_draw / 未取得（综合自动 net 名）
- `u_geom/u_draw/N5223`：GTP_LUT4 / 综合本层 195，映射 195 / u_geom/u_draw / 未取得（综合自动 net 名）
- `u_geom/u_draw/u_vertex/N392`：GTP_LUT6 / 综合本层 175，映射 175 / u_geom/u_draw/u_vertex / 未取得（综合自动 net 名）
- `u_geom/u_draw/N1766`：GTP_LUT6 / 综合本层 157，映射 157 / u_geom/u_draw / 未取得（综合自动 net 名）
- `u_geom/N292`：GTP_LUT6 / 综合本层 1，映射 151 / u_geom / 未取得（综合自动 net 名）
- `u_geom/u_draw/u_clip/u_intersection/state_r_reg[12]`：综合 GTP_DFF_CE / 1 个本层 D 负载；映射报告 fanout 260 / u_geom/u_draw/u_clip/u_intersection / RTL state_r 的 onehot 编码位，非 RTL 二进制 state_r[12]。

## SRL 由来
综合网表中 state_r_reg[12] 是 GTP_DFF_CE，D=state_r_reg[11]，输出连接 state_r_reg[13]/D；[13] 再到 [14]/D。各级有共同的 CLK=clk_i、CE=N440、C=N57，INIT=0，源位置 edrv32_gpu2_geom_intersect.v:95；完整状态寄存器链已摘录。
布局布线已有文本列出 `u_geom/u_draw/u_clip/u_intersection/state_r_reg[12]/opit_0_srl;gopSRL2`，引脚 D/CLK/CE/RS 和 Q0/CR0；因此确认最终采用 SRL2。共同控制的串联状态寄存器具备移位链形态，符合移位寄存器抽取条件，这是根据综合连接的解释。
**该 SRL 究竟合并哪两个 RTL 编码寄存器：未取得可靠映射记录。** [12]→[13] 是可能的配对，但仅凭实例名和相邻链不能作为已确认结论。已有 pnr.netlist 只有实例/引脚方向和 net 名，没有连接或转换记录；综合日志没有 SRL 抽取消息。本卡没有重新运行流程求取缺失信息。

## 合并/SRL 消息统计
synthesize/run.log、compile/run.log、device_map/run.log 各自的 merge、equivalent、duplicate、shift register、SRL 关键词消息数均为 0。原文匹配及计数见 artifacts/merge_log.txt；`s3_c_shift_r` 等信号名不计作抽取消息。零消息不代表未进行优化。

## ADS 设置原文（页码）
完整相关正文页摘录在 artifacts/ads_attributes.txt：
- syn_keep：印刷页83，PDF第84页；0/1，非全局，Verilog net/port；保留 net，插入 keepbuf。
- syn_preserve：印刷页91，PDF第92页；0/1，非全局，module/port/register；保留综合中被优化的寄存器。
- syn_srlstyle：印刷页103，PDF第104页；block_ram/lut_ram/registers（select_ram 与 lut_ram 等价）；全局或 module/instance/register；FDC `define_global_attribute { syn_srlstyle } {registers}`、`define_attribute {object} { syn_srlstyle } {registers}`，Verilog `object /* synthesis syn_srlstyle ="registers" */;`。registers 指定用寄存器实现，可按实例指定。
- 专门“关闭 SRL 抽取”的布尔命令及专门“禁止等价寄存器合并”的命令：未找到。手册没有明确写 syn_preserve 逐项禁止等价寄存器合并，不能把保留寄存器的宽泛说明等同于已验证该效果。
- 查过完整文件：`G:/Program/pango/PDS_2022.2-SP6.1/doc/ADS_Synthesis_User_Guide.pdf`、`G:/Program/pango/PDS_2022.2-SP6.1/syn/doc/fpga_command_reference.pdf`、`G:/Program/pango/PDS_2022.2-SP6.1/syn/lib/syntclhelp.xml`。后两者未检索到上述 ADS 专用开关。

## 问题
现有综合网表保留层次，映射优化后连接会有变化；本卡负载列出的综合引脚仅作为驱动逻辑整改依据。跨层向上端口、拼接与总线切片的叶引脚未取得，不能将向下标量展开列表称为全部映射负载；映射文本报告没有完整负载引脚表。综合自动名与 RTL 信号不能可靠对应的逐项标未取得。SRL 精确配对未取得，已给出证据和限制。
验收：19 个 net 均列驱动/INIT/输入及可读负载，额外状态项列驱动与负载；三个设置均有手册原文/语法/范围/页码或未找到说明。本卡为只读资料任务，无 RTL 更改，未运行 lint/仿真。
