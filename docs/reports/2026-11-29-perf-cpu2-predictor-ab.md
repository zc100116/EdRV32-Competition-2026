# CPU2 predictor A+B（v0.6）

- 基线 HEAD：`53738269af547a3e6929c4ba517cfe0960b3b2b1`（`build/r2t/HEAD`）；先 `build/r2t/c2.patch`，再 `build/r2b/ab.patch`。
- 从该提交导出 R2-T 同名文件并打 c2；`diff -r build/r2b/a/rtl/cpu2 build/r2t/b/rtl/cpu2` 一致。正式 RTL、verif、tools 未修改。
- 补丁仅含 `rtl/cpu2/edrv32_cpu2_{predictor,snapshot,frontend}.v` 和 `verif/unit/cpu2_{predictor,snapshot,frontend}/tb.sv`，均在隔离副本 b 开发。
- A1 仅删查询当拍训练旁路；MEM→EX 训练旁路、GHR/TAGE 历史/BTB 更新沿不变。A2/A3 按原型落地；B 只恢复入口栈顶/ptr/count，删除 slot0 动作重放并复用两份已有栈顶上下文。
- R2-T frontend 前提行号（a）：fast1 RAS 397–399 声明、851–853 连接、1643 仅 unused；清除 PC 739/753、同沿捕获 748/762；context0/1 PC 1314/1350 相差 4；W1 查询 629 清低 3 位、1006 保存，故两清除同组，W2 两清除异 bank。
- 原“完整 RAS 恢复”检查改为只恢复栈顶并逐项核对较深项保持；第二字 RAS 快照检查改为唯一组入口快照；删除已取消字段 slot0_action 检查。其余训练、取消、BTB、信用、owner/WB 和 F2 检查保留。

Yosys `0.67+94 (7defa5186-dirty)`，XC7 族代理（无具体器件/速度等级/时钟约束）、`-noiopad -noclkbuf -nobram`、固定 IP 模型；同 R2-P/R2-T 设置，frontend 子模块切黑盒；非 PDS/STA 结果。NONE 配置，数字为 a→b：

| 模块 | W | 普通 LUT | FF | LUTRAM | 寄存器→寄存器 LUT 级 | RAM→寄存器 LUT 级 |
|---|---:|---:|---:|---:|---:|---:|
| predictor | 1 | 2104→1438 | 354→290 | 296→296 | 9→8 | 8→7 |
| predictor | 2 | 2917→2119 | 484→484 | 296→296 | 11→9 | 11→8 |
| snapshot | 1 | 43→43 | 13→13 | 30→11 | 3→3 | — |
| snapshot | 2 | 246→246 | 16→16 | 128→86 | 3→3 | — |
| frontend | 1 | 1239→985 | 1118→766 | 0→0 | 7→7 | — |
| frontend | 2 | 1775→1213 | 2137→1401 | 0→0 | 9→8 | — |

- predictor 按原型 LUT+LUTRAM 口径为 1734/2415，FF 290/484，级数 8/7、9/8，与参考一致；frontend FF 少 352/736（含复用栈顶再少 64）。已知超过 7/2 级的路径仅报告，不加拍。
- snapshot 按声明的 32×32 RF 包装统计：W1 6144→3072 bit（6→3 份），W2 23552→16384 bit（23→16 份）；RAS top 单独各为 1024 bit。逻辑 NONE 组入口 RAS 字段合计 W1 2160→592、W2 8480→1248 bit；控制 RAM 仍占一个 RF。
- predictor 分段最差普通 LUT 级数（a→b）：

| W | F1 PC→RAS FF | 恢复→RAS FF | 恢复→taken | 恢复→下一跳目标 fast*_target_o | 全训练输入→FF |
|---|---:|---:|---:|---:|---:|
| 1 | 9→8 | 7→7 | 无路径 | 7→5 | 8→7 |
| 2 | 11→9 | 11→11 | 无路径 | 12→8 | 11→7 |

- 起终点和逐级单元见 `build/r2b/results/{a,b}/predictor-w{1,2}/requested-paths.json`；恢复到 W2 RAS 的 11 级与 a 相同，未增加拍或保护逻辑。
- Verilator 单元 18 配置全部通过：predictor/frontend 各 6 配置（本机 5.020，flock、2 GB、-j 1），snapshot 6 配置（仿真环境 5.051）；直接核对 F2 暴露 slot1 call 恢复输入的补充检查亦通过，日志见 `build/r2b/{units-final-local.log,frontend-prefix-final.log,snapshot-vm.log,unit-results}`。
- 整核 Verilator 5.051、GCC 15.2.0：W1/W2 各成功编译一次，ISA 短套件各 55 程序全部通过，未在 a 重跑；日志见 `build/r2b/{core-run-vm.log,core-results}`。
- W2 同一遍套件的观察总计：TAGE 基表写事件 650、四张标签表项写使能合计 4（镜像不重复计）；slot0/slot1 branch 重定向 468/285；RAS 恢复 992，其中 pop 标志 61、push 标志 2；各项均非零，见 `build/r2b/obs-summary.txt` 和 `core-results/w2/*.log`。
- 本机 Icarus 12.0：三个现有 tb 的 W1/W2 共 6 项通过；恢复交叉 48 类均非零（W1 每类至少 2，W2 每类至少 2）；每配置另有 20000 拍逐拍 gshare 模型（模块输入 T 拍查询旧值、T+1 新值，整核解析拍 t+2 可见）和 20000 轮混合查询。
- W2 gshare 命中：同址 MEM/EX 5001、待写项查询 7500、满待写项下双到达 9998、BTB 清除同拍写入 20000；W1 无 MEM/待写项生成，BTB 同拍清除写入 20000。
- 三个 RTL 的风格及整核 W1/W2×NONE/F/FD 六配置 Verilator `5.020 --lint-only -Wall` 均为 0 告警；`patch -p1 --dry-run` 通过，实际打补丁后整个副本与 b 的 `diff -r` 一致，见 `patch-final.log`。
- 数据/脚本：`build/r2b/{HEAD,ab.patch,measure.py,measure_backend.py,paths.py,core_observe.sv,run_core.py,run_icarus.py}`；本机 lint/Icarus、`results` 下的综合与逐级路径日志均在 `build/r2b`。

复现：在干净导出目录中执行 `patch -p1 < c2.patch`，然后 `patch -p1 --dry-run < ab.patch`、`patch -p1 < ab.patch`；补丁用 `cd build/r2b && diff -ruN a b > ab.patch` 生成，不使用 git apply。
单元：在 b 中对三个目录分别执行 `python3 tools/regress.py full -j 1 --path verif/unit/cpu2_<模块>`；本机补充四态执行 `flock /tmp/edrv32-sim.lock python3 ../run_icarus.py`（2 GB 上限）。
综合：在独立仿真目录对 a/b、三个模块、W1/W2 执行 `/usr/bin/python3 measure.py <副本绝对路径> <模块> <宽度>`，再执行 `/usr/bin/python3 paths.py results/<a|b>/<模块>-w<宽度>`。
整核：先从 HEAD 导出 `third_party/riscv-tests/{env,isa/{macros,rv32ui,rv32um,rv64ui,rv64um}}` 至仿真副本 b；执行 `/usr/bin/python3 run_core.py build`、`/usr/bin/python3 run_core.py run`，分别完成 `tools/cpu/build_cpu2_tests.py --suite isa`、W1/W2 各编译一次（`verilator --binary --timing -Wall -j 1`），以及各一次 `tools/cpu/run_cpu2_core.py --width <1|2> --no-build`；临时观察只放 build/r2b，不进补丁。
没有跑长程序，整核周期待合入后统一测；未跑 CoreMark、视觉、渲染、递归程序、PDS 或上板。
