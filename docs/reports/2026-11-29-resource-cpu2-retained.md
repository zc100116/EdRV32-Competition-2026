# CPU v2 保留模块资源归因与候选实测（R2-A，2026-11-29）
快照 HEAD `e65a81306996b6078a3aee5d5ed17d75f3f18d5e`；工作树差异见 `build/r2a/base/rtl-status.txt`，源为 `build/r2a/base/rtl/`。
Yosys 0.67+94（7defa5186-dirty）XC7 LUT6 代理，NONE；`read_slang --keep-hierarchy`、`synth_xilinx -family xc7 -noiopad -noclkbuf -nobram`；不代表 PG2L200H/PDS，无速度等级或物理约束。
各模块独立顶层，暴露全部端口，因上下文裁剪不同，数字与整核层次报告有差异；TAGE 资源不含两个 update 实例，frontend 子 CPU 模块切为黑盒。
下表总数为含 LUTRAM 的 LUT/FF/LUTRAM/carry，前三项按 LUT+LUTRAM 排序；级数为最差 R→R / RAM 输出→FF 的普通 LUT 数。
归因为映射后最近命名输出锥的互斥划分（详见 `measure.py:attribute`）；跨结构等距锥单列“共享锥”，无锚点列“未归因”，不声称 ABC 源行精确归属。

| 模块 | 总数 L/F/R/C | 前三大 RTL 结构（含 RAM 的 LUT） | 级数 R/RAM |
|---|---|---|---|
| predictor W1 | 2400/354/296/24 | RAS数据/选择/恢复 888；gshare表/索引 707；BTB有效/写清译码 331 | 9/8 |
| predictor W2 | 3213/484/296/33 | RAS数据/选择/恢复 1415；gshare表/索引 748；BTB有效/写清译码 466 | 11/11 |
| tage W2 | 3885/1003/0/13 | 训练合并/写选择 1326；训练记录/选择/保持 1071；F1/F2查询/影子旁路 882 | 19/18 |
| tage_update W2 | 140/0/0/8 | 分配/标签选择 44；共享锥 37；provider计数/选择 28 | —/— |
| csr W1 | 971/550/0/74 | CSR读译码/输出选择 452；计数器/事件 297；陷阱/状态/写译码 171 | 5/— |
| csr W2 | 1716/971/0/170 | 计数器/事件 788；CSR读译码/输出选择 707；陷阱/状态/写译码 171 | 5/— |
| frontend W1 | 1239/1118/0/50 | 取指控制/重定向 848；F2组保持/快照上下文 321；指令预解码/槽选择 44 | 7/— |
| frontend W2 | 1775/2137/0/60 | 取指控制/重定向 1069；F2组保持/快照上下文 592；指令预解码/槽选择 90 | 9/— |
| dcache W1 | 4382/1505/6/90 | 命中/元数据/数据选择 1893；miss/AXI/回填写回 964；共享锥 541 | 11/11 |
| dcache W2 | 6096/2136/6/98 | 命中/元数据/数据选择 2532；miss/AXI/回填写回 1572；共享锥 863 | 11/11 |
| icache W1 | 627/204/24/19 | 命中/元数据/数据选择 363；输出字缓冲/响应选择 97；miss/AXI/回填控制 73 | 6/5 |
| icache W2 | 752/216/24/19 | 命中/元数据/数据选择 383；miss/AXI/回填控制 123；共享锥 121 | 6/5 |
| fetch W1 | 308/0/0/0 | 预测上下文选择 138；响应/组拼接 131；PC/对齐/跨行 32 | —/— |
| fetch W2 | 485/0/0/0 | LVT/WB候选/控制译码 181；预测上下文选择 138；响应/组拼接 133 | —/— |
| div W1 | 554/318/0/51 | 位长/幅值/对齐 218；迭代减法/商余数 135；符号修正/完成控制 124 | 5/— |
| div W2 | 770/388/0/78 | 位长/幅值/对齐 309；迭代减法/商余数 232；符号修正/完成控制 119 | 5/— |

W1 不实例化 TAGE/update，故无 W1 实物资源或路径；fetch/update 为组合模块，无 R→R/RAM→FF 路径；frontend 无直接 RAM（子 CPU 模块已切断）。
tage_update 为每实例资源，父 TAGE 内两份合计 283 LUT（上下文裁剪后），不与父行重复相加；TAGE 路径包含更新子模块组合逻辑。
全部分组的 LUT/FF/LUTRAM/carry 见 `build/r2a/attribution.tsv`，每个单元计入一次，分组和等于总数；逐单元归属见各结果的 `cells.tsv`。
每模块两类最差三条的起点/终点/普通 LUT/总级数及 carry、MUX、INV 分项见 `build/r2a/paths-top3.tsv`；完整路径链见 `base/results/*/paths.json`。

| 独立候选 | 类别 | ΔLUT/ΔFF/ΔLUTRAM | LUT 级数（基线→候选） | 现有单测 |
|---|---|---|---|---|
| btb-merge-w1 W1 | 等价 | -143/-64/+0 | R/RAM 9/8→9/8；validQ 7→7；clear输入 4→5 | PASS |
| btb-onehot W1 | 等价 | -143/+0/+0 | R/RAM 9/8→9/8；validQ 7→7；clear输入 4→4 | PASS |
| btb-onehot W2 | 等价 | -34/+0/+0 | R/RAM 11/11→12/11；validQ 10→10；clear输入 3→5 | PASS |
| ras-top-w2 W2 | 改变行为 | -44/+0/+0 | R/RAM 11/11→12/11；RAS Q 8→7；恢复输入 11→10 | 不跑性能/功能单测 |
| tage-record-onehot W2 | 等价 | -73/+0/+0 | R/RAM 19/18→19/18；记录Q 16→16 | PASS |

RAS top 候选只保留恢复栈顶项和指针/计数，深层数据保留当前投机栈，属于行为改变，需模型评估；未修改 snapshot/frontend，也不判断采用。
W2 快照 RAS 数据 256→32 bit/项，32 组共 8192→1024 bit，减少 7168 bit；指针 3/计数 4 bit 不变；数值推导见 `exp/ras-top-w2/bitcounts.txt`。
frontend↔predictor 三个私有数据端口各少 224 bit（合计 672）；frontend↔snapshot 写/恢复各少 224（合计 448）；frontend 对外端口减少 0 bit。
W1 原两份有效位各 64 bit，Q 网络交集为 0，未自动合并（`base/results/predictor-w1/valid-merge.txt`）；共享项不是在独热候选上叠加。
TAGE 仅选 1 项：EX/MEM 各共享四记录的优先独热选择，复用至 64-bit 行与 2-bit base，保留末记录优先及逐拍行为。
受影响锥的输入/FF 起点与 FF 终点、最差三条链见各 `affected-paths.json`；RAM 级数包含同步 DRM IP 输出和推断 LUTRAM 输出，均不含 RAM 本体。
其他观察：ABC 全模块重映射会改变相邻锥归属，候选总增量不能直接视为某个局部译码器的净增量；本报告不确定最终结构。
综合最高 RSS 246720 KiB，原文 `base/results/dcache-w2/synth.log`；所有运行均设置 2 GiB 虚拟内存上限。

复现与数据：`python3 build/r2a/measure.py base <模块> <1|2>`；候选先 `python3 build/r2a/candidates.py`，再把首参数换成 `exp/<候选>`。
综合在 sim-vm 串行运行，每次 `ulimit -v 2097152; /usr/bin/time -v yosys -Q -T -s <synth.ys>`；输入脚本、工具版本、峰值 RSS、stat、映射 JSON 和日志均在对应 `results/<模块>-wN/`。
仿真（Verilator 5.051）在 sim-vm 独立目录串行：`python3 build/r2a/test.py <候选> <predictor|tage> <宽度>`；脚本逐项重放原单测，`ras-top-w2` 不跑单测或性能。
最终候选 RTL 单独 `--lint-only -Wall` 为 0 告警，命令/原文见 `exp/*/tests/*/rtl-lint*`；TB 全量 Wall 的诊断另存 `lint.log`，未改 TB。
风格 `python3 tools/check/verilog_style.py build/r2a/exp/*/rtl/cpu2/edrv32_cpu2_predictor.v build/r2a/exp/tage-record-onehot/rtl/cpu2/edrv32_cpu2_tage.v`；测量之外的复制文件未改，正式 RTL、验证和规格未修改。
路径复算：`python3 build/r2a/affected.py`；归因复算：`python3 build/r2a/refresh.py && python3 build/r2a/summarize.py`；原始数据均在 `build/r2a/`。
