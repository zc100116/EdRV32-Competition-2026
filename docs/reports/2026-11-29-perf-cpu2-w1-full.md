# CPU2 W1 满配性能与资源（规格 v0.7）

实现 commit `283c9eb0cca50b68b1d4241a8d3d6421848af596`；改前 `675f1060ea902a129768ead85fc9468e26194b29`；NONE、W1 完成记录 N=8、SQ4，未修改规格或 W2 默认值。
输入沿 `1a26a7924` 的 `build/cpu-v2/isa/zba/{coremark,vision,render}`，GCC 15.2.0，CoreMark 10 次，退休 start_time→stop_time 同一窗口。
仿真主机未连接成功，按 common2 在本机逐条 flock 串行；Verilator 5.020、Python 3.12.3；Yosys 0.70+219 (5053d0e26)，XC7 代理，无具体器件/速度等级/时钟约束，非 PDS/STA。
命令默认在仓库根执行，先 `. ~/.local/opt/edrv32/env.sh`；本机仿真/模型命令加 `flock /tmp/edrv32-sim.lock`，一次一个，编译 `-j 1`。
正式 W1 复用 full 基点：TAGE4×512/gshare4096、BTB128/RAS8/IB8、radix-4、无晚执行/第二槽；MemorySystem、M-EA、single_tag、ib_bypass、IcacheProbe(1)、registered_margin 与正式 W2 同口径。
经协调者批准，模型增加仅 W1 启用的 `btb_word_index`：8B 对齐组内两字独立预测，选最老 taken；补手写方向/目标期望测试，W2/其他配置默认路径不变。

| 程序 | 新参考周期 | RTL 周期 | RTL−参考（拍 / %） | CM/MHz（参考 / RTL） |
|---|---:|---:|---:|---:|
| CoreMark | 2607181 | 2607715 | +534 / +0.02048% | 3.835560 / 3.834775 |
| 视觉 | 2131607 | 2130026 | -1581 / -0.07417% | — |
| 渲染 | 702642 | 702747 | +105 / +0.01494% | — |

参考与RTL的三个程序均各跑一次，全部满足 0.2% 验收线，最大绝对差 0.07417%；测量窗口退休指令数逐项相同：2456216 / 1829215 / 525403。
N=16−N=8 仅报告差值：CoreMark **0 拍**；视觉 **−79 拍（−0.00371%）**；各一次。仅在 `build/w1f/n16-model/pipe_model.py` 副本把 MemorySystem 强制容量覆盖改成16，未增加正式选项/测试。
模型：`python3 tools/cpu/eval/run_v2_single.py <程序>`；N16：`python3 build/w1f/n16-model/run_v2_single.py <coremark|vision> --completion-entries 16`。
短套件：`python3 tools/cpu/build_cpu2_tests.py --suite isa`；在 `verif/block/cpu2_core` 各用 `verilator --binary --timing -Wall -DSIM_MODE -j 1 --top-module tb -GISSUE_WIDTH=<1|2> -f files.f --Mdir <仓库绝对路径>/build/cpu2_core/w<1|2>` 编译，回仓库根执行 `python3 tools/cpu/run_cpu2_core.py --width <1|2> --no-build`。
RTL 长程序：`python3 tools/cpu/cpu2_perf.py --width 1 --no-build --elf build/cpu-v2/isa/zba/<程序>/coremark.elf`；未跑 W2 长程序。
验证：六配置 top `--lint-only --timing -Wall -DSIM_MODE` 零告警；`python3 tools/check/verilog_style.py <改动RTL>` 零告警；`python3 -m unittest discover -s tools/cpu/eval -p "test_*.py" -v` **162/162**。
单元 `python3 tools/regress.py full -j 1 --path verif/unit/cpu2_<模块>` 最终覆盖 **48 PASS**：predictor6/frontend6/tage8（含 update）/div6/csr1（内含6配置）/snapshot6/ib2/issue6/branch6/completion1（内含6配置）；CSR 六配置编译超旧180s后将原 test.yaml 上限改为600s，仿真通过。ISA W1/W2 各 **55/55**。

Yosys：`python3 build/w1f/run_synth.py`，独立导出改前/改后 RTL，固定技术模型，`read_slang --keep-hierarchy`、`synth_xilinx -family xc7 -noiopad -noclkbuf -nobram`；`PYTHONPATH=. python3 build/w1f/module_paths.py` 提取路径。
下表为全核层次综合的逐模块普通 LUT/FF/LUTRAM 映射单元；级数按寄存器终点所属模块统计，允许跨模块组合链；“—”为无该类路径。未改 RTL 的映射差别也如实保留。

| 模块（省略 edrv32_cpu2_） | LUT 前→后 | FF 前→后 | LUTRAM 前→后 | 全核 reg→reg LUT级 前→后 |
|---|---:|---:|---:|---:|
| alu | 971→971 | 184→184 | 0→0 | 24→25 |
| branch | 113→116 | 139→140 | 0→0 | 22→23 |
| cache_ctrl | 162→162 | 166→166 | 0→0 | 4→4 |
| commit | 187→187 | 79→79 | 0→0 | 9→9 |
| completion | 722→738 | 251→259 | 0→0 | 26→27 |
| csr | 863→1634 | 550→970 | 0→0 | 24→25 |
| dcache | 3816→3866 | 1505→1505 | 6→6 | 31→33 |
| decode | 239→241 | 0→0 | 0→0 | —→— |
| div | 536→744 | 318→386 | 0→0 | 11→11 |
| fetch | 283→283 | 0→0 | 0→0 | —→— |
| frontend | 930→1031 | 766→1333 | 0→0 | 16→17 |
| ib | 544→557 | 140→143 | 0→0 | 24→25 |
| icache | 530→530 | 204→204 | 24→24 | 9→9 |
| id_agu | 40→40 | 0→0 | 0→0 | —→— |
| issue | 928→929 | 251→252 | 0→0 | 24→25 |
| lsu | 1131→1101 | 598→598 | 0→0 | 25→27 |
| mul | 106→106 | 48→48 | 0→0 | 10→10 |
| predictor | 725→1284 | 209→403 | 0→0 | 15→15 |
| rf | 73→73 | 0→0 | 0→0 | —→— |
| snapshot | 44→142 | 13→16 | 0→0 | 13→14 |
| tage | 0→846 | 0→697 | 0→0 | —→10 |
| tage_update | 0→143 | 0→0 | 0→0 | —→— |
| top | 913→913 | 3→3 | 592→628 | —→— |

扁平化并合并冗余后的全核：普通 LUT **12989→15862**、FF **5240→7106**、LUTRAM 映射单元 **403→439**；与层次表之和的差别来自 flatten 后的合并。
独立模块 reg→reg：DIV **6→6**、CSR **7→7**、IB **3→3**、snapshot **3→3**、frontend **9→9**、issue **10→10**、branch **5→5**、completion **7→7**；top 无本地 reg→reg 路径。
predictor W1 **10→10**，不超过当前 W2 **11**；新 TAGE W1/W2 均 **10**（RAM→FF 均1）；TAGE FF 为697/792，差95正是Q的94位事件+valid，W1无Q。新增 frontend TAGE 元数据寄存器路径最多 **1** 级。
新增状态承载 RAS8/BTB128 有效位、两组 I$ 返回所需 TAGE 上下文/训练流水、HPM3–10、12项IB指针和32组gid；DIV复用双发射的预处理/初始化/独立修正寄存边界，没有加拍。
未切全核最长路径 **31→33**：I$返回→fetch/IB直通预译码→ID提前地址/LSU→D$，属于原有跨模块组合旁路；frontend 原有 oldest_pc 链9级、issue原有10级也仍在，不能将本次功能/周期通过称为全核时序收敛。
原始日志、导出源、脚本、逐级路径与JSON：`build/w1f/`，含 `model-*.json`、`rtl-*.log`、`unit-*.log`、`lint-final-*.log`、`results/{before,after}/<模块>-w1/{summary,hierarchy,xc7}.json`、`core-w1/module-paths.json`。
未做：PDS/上板、原有整核组合旁路的时序收敛；W2 长程序由 L-W2 任务承担；未重跑既有基线长程序，未修改完成记录规格。
