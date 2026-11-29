# CPU2 LSU 第二前瞻项隔离原型测量

基线 `b66679576`；`build/r2l/a/rtl/cpu2` 与 sim-vm 的 R1 冻结 B 逐文件 diff 一致。只修改隔离 b；补丁 `build/r2l/l.patch`，a1 简化对照补丁 `build/r2l/a1.patch`。
`patch -p1 --dry-run` 在干净 B 副本和 HEAD `42d2d6a142bf0a8bdfef43b07569eae61a02f159` 导出副本均通过；HEAD 只有 hunk 偏移，无失败。共用 RTL、verif、tools 未改；本机 build/r2l 为 165 MB。
状态：批准的一轮改写已测完，未满足任务条件，原型封存；是否采用由协调者和用户决定。

逐拍推导和冲突核对见 `build/r2l/notes.md`：q1 有效时，q0 提升、q1 移动，该沿 ready=0；下一沿 q1 空，q0 可提升并接收新项。未增加响应到 ready/信用的组合路径。
普通 load 增加一处 q0 同字比较；不增加 q1/early 地址比较。active/q0/SQ 阻止普通接受及 early 关联，D$ pending/写缓冲承担后续清除和字节合并；完整 early 空窗覆盖尚未完成。
SQ 普通年龄判断按批准方案移除；六配置测试在冲突门控前持续核对旧年龄前提与新旧同字条件，未发现反例。early 的 SQ 年龄判断保留。
单 beat 推导上限：load 1 条/拍；store 固定路径预约占 4 个准入间隔，上限 1；异步恢复预约占 5 个间隔，4 项 SQ 上限 4/5，未改 SQ。

Verilator：单元 5.051 devel f8fb1d664；本机 lint 5.020。W1/W2 × NONE/F/FD 六配置均通过既有 LSU 定向检查、恢复检查及每配置 20,000 请求参考内存/程序序完成核对，编译 0 告警。
每配置 mock D$ 恢复检查：连续 253 拍接收 load；连续 store 最后 80 个请求间隔合计 100 拍，0.8 条/拍；异步连续拒绝后恢复。此处不是整核/D$ 实测。
每配置随机：51,327 拍；q1 占用 29,898 拍、移动 11,346 次、q0 提升且接收 8,632 次；同字等待 4,478、SQ 满 335、异步拒绝 15,414、D$ 请求不就绪 13,946 次。
六配置 LSU lint、六配置整核 lint，以及三个修改 RTL 文件的风格检查均为 0 告警。原有检查保留，容量检查由三项更新为四项。

Yosys `0.70+219` (`5053d0e26`)，与 R1 同版；`read_slang; synth_xilinx -noiopad -noclkbuf -nobram`，XC7 LUT6 代理。无物理器件/速度等级/时钟约束；PG2L200H-6 最终结论须 PDS，PDS 未运行。旧 0.67 数据不混入以下表。
a1 仅为 active/SQ 普通年龄条件的结构对照；b 为 q1 加批准的四路独热选择。资源单元格为 LUT/FF/MUXF/CARRY4。

|配置|a|a1|b|b−a LUT/FF|
|---|---|---|---|---|
|W1 NONE|1126/598/28/19|1091/598/0/18|1366/675/52/18|+240/+77|
|W2 NONE|1114/607/10/19|1085/607/3/18|1389/685/30/18|+275/+78|
|W1 FD|1282/750/0/27|1261/750/3/26|1710/863/21/26|+428/+113|
|W2 FD|1274/750/0/27|1255/750/3/26|1619/863/8/26|+345/+113|

下表每组为普通 LUT/CARRY4/MUXF 级数；地址、valid、最差寄存器路径分别列出，最差包括 FF 使能端。

|配置/路径|a|a1|b|
|---|---|---|---|
|W1 NONE 地址；valid；最差|3/0/0；8/0/0；10/1/0|3/0/0；9/0/0；11/0/0|4/0/0；10/0/0；12/1/0|
|W2 NONE 地址；valid；最差|3/0/0；9/0/0；10/2/0|3/0/0；9/0/0；10/2/0|5/0/0；9/0/0；12/1/0|
|W1 FD 地址；valid；最差|3/0/0；11/0/0；12/2/0|3/0/0；10/0/0；12/2/0|5/0/0；11/0/0；12/1/0|
|W2 FD 地址；valid；最差|3/0/0；11/0/0；11/2/0|4/0/0；12/0/0；12/0/0|5/0/0；11/0/0；14/0/0|

独立信用锥：NONE、FD 两宽共用相同表达式，a/b 分别使用 11/17 个输入 bit，均为 2 LUT 级、4 LUT、0 CARRY/MUXF；输入数及级数一致。
独立 ready 锥：NONE 使用 10 bit、2 级、3 LUT；FD 使用 16 bit、3 级、5 LUT；a/b 一致，0 CARRY/MUXF。完整 LSU 的 ready 中间网被优化消除；独立锥不变不能抵消其余超限。
响应/仲裁输入→FF 的普通 LUT 级数 a/a1/b：W1 NONE 8/8/9，W2 NONE 8/8/10，W1 FD 9/11/10，W2 FD 9/10/12；early busy/bank 分别为 3/3/3、3/3/4、3/3/3、3/4/4，逐级及进位/专用 mux 见原始路径。
面积：W2 NONE 增加 275 LUT，超过 +250 目标；W1 NONE 增加 240，未超过。地址最多允许增加 1 级：W2 NONE 和两种 FD 增加 2 级，超限；W1 NONE 增加 1 级，未超限。
valid 要求 ≤7 级，a 已超过时 b 不得变长：W1 NONE 8→10，超限；其余三种不变，W2 NONE 为 9，两种 FD 为 11。
最差寄存器路径不得比 a 长：普通 LUT 级数 W1 NONE 10→12、W2 NONE 10→12、W2 FD 11→14，超限；W1 FD 的 LUT/CARRY4 为 12/2→12/1，普通 LUT 级数不变。普通 LUT、进位、MUXF 不相加。
a1 对照的 LUT 差分别为 W1 NONE −35、W2 NONE −29、W1 FD −21、W2 FD −19；其最差 LUT/CARRY4 路径 W1 NONE 10/1→11/0、W2 FD 11/2→12/0。LUT 差值可能包含 ABC9 映射波动，不作为已确认的节省或采用结论。
q1 命名载荷实测 FF 为 W1 NONE 73、W2 NONE 74、FD 108；其余 FF 增量为 4/4/5/5。载荷选择、控制、冲突、释放、第四路 HPM 的独立 LUT 分摊未取得，未把共享 ABC9 单元归入猜测来源。
第四路 HPM 已接 LSU→top→issue，只进入既有 HPM 观察表达式；HPM 定向、独立成本和 issue/整核映射尚未运行。整核 RAM 地址/输出、信用→发射路径未取得。

R1 e/f/g 选定区间基线 RTL/model 周期直接引用 `build/coord/r1-lsu-burst/results.md`：W1 e=33/34、f=37/35、g=37/34；W2 e=25/28、f=36/30、g=36/25。b 未跑，最后 16 条间隔及逐停顿原因未取得。
W2 渲染基线为 R1 冻结 B 的 551,986 拍；b 未跑，总周期和渲染中的 q1 接收/占用拍数、提升且接收次数未取得。10,376 只是 R1 时序位置统计，本原型没有跑程序，性能收益未取得。
未跑：完整 early/各位置取消与 tag 重用新增覆盖、issue HPM 单元、D$ 单元、e/f/g、ISA W1/W2、W2 渲染、issue/整核综合、PDS；CoreMark 和视觉均未跑。

原始数据均在本机 `build/r2l/`：`unit/*/{compile,run}.log`、`synth-070/*/{counts,paths}.json`、`synth-070/*/synth.log`、`q1-payload-ff.log`；逐级失配见 `resource-question-070.md`。网表未保留；sim-vm 自有目录 `/tmp/edrv32-r2l-task541536` 已删除。
复现：将本机 `build/r2l/` 的 a/a1/b 和脚本复制到 sim-vm 独立目录，执行 `/usr/bin/python3 run_unit.py`、`/usr/bin/python3 synth_070.py`、`/usr/bin/python3 synth_ready_070.py`、`/usr/bin/python3 paths.py`。工具包解压于 `oss`，补上 `oss/lib/yosys-abc -> ../bin/yosys-abc` 链接；版本见 `yosys-version.txt`。
补丁复现（本机仓库）：`cd build/r2l && diff -ruN a b > l.patch`；`patch -p1 --dry-run -d a-check < l.patch`；`patch -p1 --dry-run -d head-check < l.patch`；a1 同样由 `diff -ruN a a1 > a1.patch` 生成。
