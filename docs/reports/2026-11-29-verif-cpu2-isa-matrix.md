# CPU2 V02/V03 ISA 与六配置验证矩阵

RTL 固定导出：`d6c55e3492f8f4aece7c465b6e7d13085f9b263c`；未读取实现、不修改 RTL，不含随后 TC1 改动。
交付提交：依赖补入 `51957cbc5`，V01 `54a9ad0dd`，V02 `87b64fb3b`/`63b191e34`，V03 `ff032e7e6`/`f88dd5109`。
环境：sim-vm；GCC 15.2.0、Spike 520a5f1、Verilator 5.051 devel、Python 3.12；纯功能/周期仿真，无器件/速度等级约束。
上游：riscv-arch-test 3.10.0 `fc32e41d49480fd99ba0a192dfff9c3319b44873`，源码未改，补入 F342/D679/Zba3 个文件。
架构测试采用 Spike 架构签名比对；随机、Zicsr、非法扩展采用 Spike + V01 全字段退休/陷阱比对。
同一程序 ELF/数据输入；DUT 额外执行 ROM 的 `auipc x5; addi x5,x5; jalr x0,0(x5)`，只改 x5，程序先初始化再读 x5。
经 ask 批准：Spike debug ROM 占 0..fff，Spike 从程序入口开始，DUT 比较窗口从入口首次退休开始；启动留给 SoC。

| 集合 | W1 NONE | W2 NONE | 说明 |
|---|---:|---:|---|
| I | 39/39 PASS | 39/39 PASS | 含 misalign1-jalr |
| M | 8/8 PASS | 8/8 PASS | 四 MUL、四 DIV/REM |
| Zba | 3/3 PASS | 3/3 PASS | SH1ADD/SH2ADD/SH3ADD |
| Zifencei | 1/1 PASS | 1/1 PASS | 上游 Fencei |
| Zicsr 定向 | 1/1 PASS | 1/1 PASS | 上游无独立目录；全部六种 CSR 操作 |
| NONE 非法扩展 | PASS | PASS | S/D 全 opcode 族、访存/转换、FP CSR，C/A/Zbb/RV64 代表编码 |
| F / D | 待 F07 | 待 F07 | 软件不依赖发射宽度：F342、FD(F342+D679) 共1363个 ELF 全部构建 PASS，未运行 |

随机 seed=0..9、160 blocks、AXI delay=3：两宽全部 PASS，逐 seed 退休数均为 2872/2944/2928/2913/2922/2910/2892/2927/2917/2877（含三条引导）。
程序含 9×9 整数类型相邻矩阵×RAW/WAW/WAR/x0（区分 store 数据/地址），双顺序含不可配对类型；另含晚操作、地址距离0..6、load/early 失败、分支/JALR 错路、MUL/DIV 和可继续异常。
新增 smoke 经统一入口执行：20 PASS/0 FAIL（含 RF、commit/IRQ、APB 维护），单项实测 ≤20 秒（含构建）；扩充类型矩阵后两宽 random-smoke 再各 PASS 一次；四种 NONE 构建独立 `-Wall --lint-only` 零告警。
V01 六配置 synthetic 正/负测试：244 次仿真通过、零 lint 告警；这不是 F/FD 整核运行。

下表穷尽 `verif/block/cpu2_matrix/w{1,2}-{none,f,fd}/**/test.yaml` 的档位/状态；已有单元注册与全部 CV/FV 族映射见该目录 README。
| 每个 test.yaml 的路径族 | 档位 | NONE 状态 | F/FD 状态 |
|---|---|---|---|
| arch-{I,M,B,Zifencei,F,D}-*/test.yaml | 各扩展排序首项 smoke，其余 full | 51 项/宽全集 PASS | pending-F07，保留 planned_tier |
| zicsr/test.yaml；illegal-fp/test.yaml | smoke（自动进入 full） | 两宽 PASS；illegal-fp 仅 NONE | zicsr 待 F07 |
| illegal-d/test.yaml | smoke/full，仅 F | 不适用 | FS 已启用的 D 非法程序待 F07 |
| random-smoke/test.yaml | smoke/full：seed0，160 blocks/delay3 | 两宽 PASS | 待 F07 |
| random-full-{0..9}/test.yaml | full：1024 blocks/delay7，≥10000 退休/seed | 预算登记；本次仅跑上述短规模 | 待 F07 |
| build/test.yaml；lint/test.yaml | full | 两种比较模式构建/lint PASS | 待 F07 |
| perf-{coremark,vision,render}/test.yaml | perf | 输入/窗口登记，本次不跑 | 待 F07 |
| unit-*/test.yaml | RF/commit/cache_ctrl 为 smoke/full，其余 full；162 个真实既有单元注册，含 FP 短/长数值套件 | 六项 smoke PASS，其余登记 | 待 F07；按单元族 group 串行复用构建 |
| 六配置条目数 | W1/W2 NONE 各90、F各440、FD各1120；共3300 | active 180 | pending 3120 |

perf 沿用 L-W2/W1F 的 `build/coord/r1-b-observe/{coremark,vision,render}/mem.hex`（输入谱系 1a26a7924），不重编替代输入。
窗口：CoreMark 100049c0→10004a4c，vision/render 80000018→8000001c，均退休 start_time→stop_time；未设新阈值。
复现命令（先把固定 RTL 导出、verif/tools/third_party 与所需输入复制到 sim-vm 独立目录，python3 指向 Python3.12）：
```sh
python3 tools/cpu/generate_regress.py --cpu2
for w in 1 2; do for c in verif/block/cpu2_matrix/w$w-none/arch-*/case.json; do python3 tools/cpu/run_cpu2_matrix.py "$c" || exit; done; done
python3 tools/regress.py smoke --path verif/block/cpu2_matrix -j 1
python3 random_validate.py 1; python3 random_validate.py 2 # evidence 内脚本：seed0..9 的160-block短规模
python3 build_fp_all.py # evidence 内脚本：F/FD 全架构集仅构建，4个软件编译进程，无 Spike/DUT 运行
python3 verif/unit/cpu2_trace_check/smoke.py
# full/perf 档：同一个 tools/regress.py 入口改为 full/perf；本次未执行。
```
原始证据：本机 `build/cpu2_matrix/evidence.tar.gz`（约5MB，含程序/期望流/Spike日志/签名/逐项日志/上述脚本），摘要同目录；不提交生成物。
发现并处理：V01 误要求 cached store 产生 mem_effect（seed0架构全对、EOF缺13 beat）；按规格3.11及 ask 批准修为退休访存比对，设备 beat 对独立 BFM。
测试修正：tohost 后年轻槽移出比较窗口；converter 传无换行记录；Python3.8 改3.12；load-to-x0 按 V01 限制留给签名/单元检查，随机保留 x0 源。一次 W1 seed1 构建冲突串行重跑 PASS，初始 rc=1 与最终 PASS 均保留。
未发现架构 RTL 不一致；随机架构一致不等于所有微架构交叉覆盖闭合，时序/owner/预测状态由既有独立单元环境检查。
未做：F/FD 整核运行、F08 混合 FP/IRQ/部分写闭合、full 的10000条×10seed预算实跑、perf/PDS/SoC启动；F07 后须连接第五个 F source trace 并完成混合程序。
