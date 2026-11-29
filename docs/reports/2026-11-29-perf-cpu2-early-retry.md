# CPU2 W2 early retry 隔离原型测量

- 导出 HEAD：`c56765b1c2b39d779c72f2913310bf4661f51770`；规格依据 v0.6。
- `build/r2e/a` 是 git archive 正式基线，`b` 是原型；未叠加 c2.patch/ab.patch，正式 RTL、规格和模型未修改。
- 补丁 `build/r2e/e.patch` 基于 c56765b1c，干净 a 上 dry-run 成功；当前 HEAD `2b49c8b06f803db31b75fb81b50d24057844e910` 干净导出上 `patch -p1 --dry-run --forward --batch` 失败（exit1）：`verif/block/cpu2_core/perf/probe_tb.sv` 已应用/反向检测，3 个 hunk 跳过，其余文件匹配；补丁未改，日志 `build/r2e/{patch-dry-run,current-patch-dry-run}.log`。
- 逐拍表及规格/模型逐条对照：`build/r2e/notes.md`；覆盖未授权、双路 miss、同组回填、重查/返回/消费、取消、同字 store 排空、bank 冲突后再试、返回当拍放行。
- early 失败转普通访问符合 3.7/5.2；另一 EX 管线能否在停留期间前进，设计有歧义，待用户决定，不能据额外 2 拍判定符合设计或为 RTL 缺陷；模型按实际就绪时间挡 ID 与微架构 6.1/6.3 不符，行号见 notes。
- 结构：仅寄存 EX hold/valid/nonlate/held-ready 允许重查，复用原单项 word/hit；同组写清 grant/held 并保留 W2 地址；W1 清除规则保持原状。
- hold 排斥 ID early 的静态证明：ALU 161、215/226、279/290、376–377、929–930 → top 1220/968 → issue 1008–1033 → LSU 534 → top 1883/1977；详见 notes。
- 工具：单元/lint Verilator 5.020；整核 Verilator 5.051 devel f8fb1d664；Yosys 0.70+219 / 5053d0e26，与 R1 相同。
- D$ W2 NONE 定向及 20000 次随机场景通过，记分板核对 40630 个响应、load 数据逐字比对参考内存；种子 `0x93e21a57`，8 类场景各覆盖 2472–2541 次。
- 同字 store 修改后新值、两路 miss、取消后 tag 重用、同组回填后命中均通过；日志 `build/r2e/b/build/regress/full/unit/cpu2_dcache/none/verilator/run.log`。
- ALU W2 NONE、LSU W2 NONE 各一次通过；六配置 `--lint-only -Wall` 和 3 个改动 RTL 的风格检查均 0 告警。
- W2 ISA 55 个短程序一次通过；a–d 每种一次，均通过既有 Spike PC/指令/寄存器值对照；本机未跑整核。

|情形|R1 RTL|模型|原型 RTL|原型−R1|稳定迭代 1/2 的依赖退休间隔差：R1→原型|重查/授权/命中|
|---|---:|---:|---:|---:|---|---|
|a 同冷行|81|76|77|−4|+2/+2 → 0/0|14/2/2|
|b 同热行|45|41|45|0|0/0 → 0/0|0/0/0|
|c 老冷、年轻异热行同 bank|80|76|76|−4|+2/+2 → 0/0|14/2/2|
|d 老热、年轻异冷行|76|73|76|0|0/0 → 0/0|0/0/0|

- 四次迭代全数据：`build/r2e/directed-summary.json`；日志 `build/r2e/results/b/build/coord/r1-load-directed/{a,b,c,d}/rtl.log`；间隔差不是总周期归因。
- 计数口径：每沿 `early_retry_w` 为重查候选，候选且 `early_read_w` 为阵列授权，授权后一拍 `dc_early_hit_o!=0` 为命中返回；均只在 testbench 计数。
- W2 视觉只运行一次，沿用 R1 相同 RTL 基线、testbench/脚本及输入；逐文件字节对照通过，使用既有 R1 输入和测量参数，未重跑基线或模型。
- 视觉 PERF_ONLY 窗口：R1 **1370560**、原型 **1347102**、参考 **1322172** 拍；原型比 R1 少 **23458** 拍（1.71156%），比参考多 **24930** 拍。
- 复位至视觉窗口结束的重查/授权/命中：**92897/11724/11723**；仅 testbench 计数；窗口结束 PASS。
- 视觉完整日志和命令：`build/r2e/results/b/build/vision/{rtl.log,command.json}`；ISA 日志 `build/r2e/results/b/build/isa-run.log`。
- W1 D$ 98 个端口×13207 拍、ALU 132 个端口×84 拍，a/b 同输入逐拍一致；日志 `build/r2e/w1-trace/`。W1 flat LUT/FF 为 12310/6047→11839/6047（LUT −471），满足“网表或逐拍结果”中的逐拍一致，不满足网表一致。
- W2 NONE 资源（LUT 含 LUTRAM；模块 hierarchy、整核 flat），JSON 在 `build/r2e/results/ppa/{a,b}/`；鉴于 W1 映射波动，整核 −113 及模块 +12/+23/−122 LUT 只作参考，不能据此称节省面积；FF 均不变：

|对象|a LUT/FF|b LUT/FF|Δ LUT/FF|
|---|---:|---:|---:|
|D$|5576/2136|5588/2136|+12/0|
|LSU|1093/607|1116/607|+23/0|
|ALU|3498/568|3376/568|−122/0|
|整核|26211/10515|26098/10515|−113/0|

- 路径为普通 LUT/CARRY4 级数：指定端点来自展开的 hierarchy 网表，hold 按 FF 过程源、early 控制位按输出依赖标定；全局最差来自 flat。R1 的 17 级属于其 hierarchy 指定范围，不能与这里 flat 的 31 级直接比较或据此判基线变差；数据 `build/r2e/results/{hier-paths.json,ppa/*/w2/flatten/paths-by-lut.json}`。

|路径|a LUT/carry|b LUT/carry|
|---|---:|---:|
|ID AGU 输出→D$ RAM 地址|8/0|9/0|
|AGU RF/WB/ID 输入→D$ RAM 地址|18/0|19/0|
|early_addr_r→D$ RAM 地址|13/0|13/0|
|EX hold/held-ready FF→D$ RAM 地址|23/0|24/0|
|EX hold/held-ready FF→grant/valid/held FF 最差|35/1|36/1|
|RAM 输出→early hit|10/2|11/2|
|RAM 输出→early 保留 data/hit FF|5/0|5/0|
|全局最差寄存器起点（flat）|31/0|31/2|
|全局最差非 I$ RAM 输出（flat）|25/1|25/2|

- 时序未满足任务要求：基线 AGU 地址路径已为 8 级、超过 ≤7；本原型再增 1 级至 9。hold→RAM 23→24、hold→控制 35→36、RAM→early hit 10→11 各新增 1 级；flat 最差 LUT 31/25 不变，carry 0/1→2/2；未改结构。AGU 端点 `u_agu1.id_addr_o[2]`→`D$.g_way[0].g_word_banks.g_bank[3].u_data.rd_addr_i[9]`。
- XC7-family 参考映射无具体器件/速度等级或时钟约束校准；PG2L200H 最终以 PDS 为准，PDS 未运行。
- 未运行：CoreMark、渲染、W1 整核软件、FPU 软件仿真；曾误启动 W1 F 单元编译后终止，未运行其仿真。
- 复现单元：`flock /tmp/edrv32-sim.lock bash -c 'ulimit -v 2097152; python3 build/r2e/run_units.py'`；只选择 D$ none、ALU 根 test.yaml、LSU none，各 `-j 1`。
- 复现 lint：`flock /tmp/edrv32-sim.lock python3 build/r2e/lint.py`；隔离副本的整核编译固定 `-j 1`。
- 整核仅在 sim-vm 独立目录运行：`python3 run_short.py`（含 `build_cpu2_tests.py --suite isa`、`run_cpu2_core.py --width 2`）；视觉 `python3 run_vision.py`。
- 参考综合：同 R1 `measure_backend.py`，独立目录用同版本 Yosys 执行 `python3.12 run_ppa.py`、`python3.12 hier_paths.py`；W1 对照 `flock /tmp/edrv32-sim.lock python3 build/r2e/w1_trace.py`，本机编译均限 2 GB、`-j 1`。
