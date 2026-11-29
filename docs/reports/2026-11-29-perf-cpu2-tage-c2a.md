# CPU2 TAGE C2a（R2-T，2026-11-29）

- 补丁基线 HEAD：`53738269af547a3e6929c4ba517cfe0960b3b2b1`。
- 补丁：`build/r2t/c2.patch`；`a/` 为 HEAD 导出，`b/` 为修改副本，共用 RTL/verif/tools 未改；共 11 个补丁文件。
- 准备时复制的 measure_backend.py、probe_tb.sv、run_model_conformance.py 工作树差异另存 `build/r2t/*.diff`，两边相同，不入补丁。
- 六个 RTL：cpu2 的 tage、tage_update、frontend、ib、issue、top；五个测试：tage、tage/update、frontend、ib、issue 的 tb.sv。
- 保留 frontend 训练寄存器及使能；模块 T0 读、T1 捕获、T2 更新，解析后 t+3 查询可见；一个 update、一个 Q，取消不参与读选择。
- 只删除 IB 的 token/4×index/base_index；fetch 这些输出仍用于快照写入，全部保留；EX/MEM 仍按 sid 读取快照。
- 按协调者缩小范围的要求：没有跑长程序，整核周期待合入后统一测；未跑 W1 整核，未统计整核 Q/丢弃。

工具：sim-vm 独立目录 `/tmp/edrv32-r2t`；16 核，开始 available 10446 MiB，仿真/编译均 -j1。
VM 仿真为 Verilator 5.051-devel（v5.050-99-gf8fb1d664）、Icarus 14.0-devel（s20260301-328-geda9fdcd1）；本机 lint 为 Verilator 5.020。
Yosys 0.67+94（7defa5186-dirty），NONE，与 R2-P 相同 read_slang/synth_xilinx XC7 LUT6 代理及固定 IP 几何。
无器件速度等级、物理约束；PG2L200H/PDS 未测。LUT 含 LUTRAM；frontend 子模块按 R2-P 方法黑盒化。

| 模块 | W | HEAD LUT/FF | C2a LUT/FF | 普通 LUT 级数 R/RAM：HEAD→C2a |
|---|---:|---:|---:|---|
| TAGE（含 update） | 2 | 4168/1003 | 1507/792 | 19/18→7/1 |
| IB | 1 | 741/140 | 739/140 | 3/2→3/2 |
| IB | 2 | 2009/558 | 1649/460 | 6/2→6/2 |
| issue | 1 | 1046/251 | 1031/251 | 7/—→7/— |
| issue | 2 | 2597/399 | 2568/399 | 16/11→15/11 |
| frontend | 1 | 1239/1118 | 1239/1118 | 7/—→7/— |
| frontend | 2 | 1775/2137 | 1775/2137 | 9/—→9/— |

TAGE 相对 C2 原型参考 1531/792 少 24 LUT，FF 相同；训练 RAM→行捕获 1 级（≤2）。
事件寄存器（含 frontend 已寄存 valid/token/index 输入及 Q）→训练 RAM 地址 2 级；行寄存器→写端口 5 级；F1 PC/折叠寄存器→F2 比较寄存器 4 级。
F2 预测 RAM→预测输出仍为 4 级，本任务未改；issue W2 与 frontend W2 的既有超 7 级路径列在表中，未增加。

验证：六配置 Verilator lint、六个修改 RTL 的风格检查均 0 告警；TAGE NONE/F/FD、ALL_ROWS、update，IB/issue/frontend 各六配置、issue 六配置 Icarus 全通过；W2 NONE 单项 smoke 通过（557 拍、12 条退休）。
TAGE seed=329145、5000 随机批次：110412 个训练事件、98891 次写、11521 次 EX 表写丢弃；ALL_ROWS 为 112410/100919/11491，逐写核对训练/镜像副本，逐查询核对 provider/prediction/alternate。
Q 空时 EX/MEM/双到达命中 13653/18677/23684；Q 有效时为 11409/11265/11521；仅 EX 取消/双取消各 5000。
行捕获标签表当拍/上拍旁路 63293/41663；base 为 55778/17461；冷 token 2、provider 方向 4、次长 alternate 1、可见时序 2 项定向检查全通过。
frontend 快照字段与解析到 TAGE 的一拍边界检查通过，W2 NONE 的 EX/MEM 命中 6/1；IB 参考译码同步使用被测 FPU_FORMAT。
issue TB 为 Icarus 14 将 cancel_tag、两条 slot 线的声明移到引用之前，没有减少检查。
原始证据：`build/r2t/{logs,results,lint-six.log,style.log,patch-dryrun.log,tage-paths.log}`；本地副本约 102 MB，VM 目录运行后清理。

复现：将保留的 `build/r2t/a`、`b`、`run_vm.py`、`measure.py`、`paths.py` 复制到 sim-vm 独立 `/tmp/edrv32-r2t` 后运行：
1. `python3 tools/regress.py full -j 1 --path verif/unit/cpu2_<tage|ib|issue|frontend>`。
2. `/usr/bin/python3 /tmp/edrv32-r2t/run_vm.py units`（含 issue 六配置 Icarus）；`tage-final` 跑最终随机 PC/tag 激励；`ib-formats` 补齐 IB F/FD；`smoke` 只跑 W2 的 smoke 程序。
3. `/usr/bin/python3 /tmp/edrv32-r2t/run_vm.py synth`；`/usr/bin/python3 /tmp/edrv32-r2t/paths.py /tmp/edrv32-r2t/results/b/tage-w2`。
4. 六配置 lint：在 `b/rtl/filelists` 对 W=1/2、FPU=NONE/F/FD 运行 `verilator --lint-only -Wall -DSIM_MODE --top-module edrv32_cpu2_top -GISSUE_WIDTH=W -GFPU_FORMAT='"FPU"' -f cpu2.f`。
5. `python3 b/tools/check/verilog_style.py b/rtl/cpu2/edrv32_cpu2_{tage,tage_update,ib,issue,frontend,top}.v`。
6. 在 `build/r2t` 执行 `diff -ruN a b > c2.patch`；在所记 HEAD 的新导出目录执行 `patch -p1 --dry-run -i ../c2.patch`，11 文件全部通过；未使用 git apply。
