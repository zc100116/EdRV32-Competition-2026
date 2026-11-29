# CPU2 正式周期模型按设计修正（M-CONF）
实现：`c550334d8`（IB/本地等待/R2-P/DIV）、`033288f8b`（异步口与CQ同沿）、`468a18d2b`（DIV RAW禁配）；定向补充 `c9a154592`。
依据：cpu-v2-spec v0.8 §5.1–5.4、backend-microarch §6.1–6.3/7.1、R2-P；修改前推导 `build/mconf/design.md`（36行）。
工具：sim-vm Python 3.12.12，本机 Python 3.12.3；复用 GCC15.2 ELF/Spike 输入，未重编软件、未跑RTL；PG2L200H-6目标的纯周期模型，无器件时序/频率约束。
配置：W1/W2 NONE、CQ8/16、SQ4、IB8、full/combo4-zba、RamTage(4,512)、IcacheProbe(1)、registered_margin；D$ single_tag/banked4。
镜像/窗口/其余参数沿用W1F/L-W2：视觉/渲染 `80000018→8000001c`，CoreMark `100049c0→10004a4c`；六次指令数分别均为1829215/525403/2456216。

|宽度|程序|旧参考（给定，未重跑）|新参考|差值|变化|
|---|---|---:|---:|---:|---:|
|W1|CoreMark|2607181|2622286|+15105|+0.57936%|
|W1|视觉|2131607|2147212|+15605|+0.73208%|
|W1|渲染|702642|734217|+31575|+4.49375%|
|W2|CoreMark|1618624|1648720|+30096|+1.85936%|
|W2|视觉|1322533|1394581|+72048|+5.44773%|
|W2|渲染|536276|567163|+30887|+5.75953%|

不直通：删除ib_bypass选项、no-early/no-early-single分支与两个专用扫描脚本；所有入IB路径固定采用原不直通路径，ID只看头寄存状态。
load：ID用普通2/合格early1的命中假设，bank失败不改资格信用；实际缺数据在EX或W2晚MEM保持，只捕获async/MEMWB0，下一拍执行；ID整组等待。
R2-P：保存执行管线归属，EX仅受本路源/本路MEM/DIV入口限制，另一管线独立排空；年轻重定向保留较老停留项，不采用M-LD G的年轻随组等待。
DIV：寄存状态给出入口投影信用，后台独立运行，L=3+ceil(k/2)、特殊L2；本地结果按年龄争用异步口，赢者同沿写前递寄存器和CQ done，次拍可退休；DIV无同组RAW例外。
异步仲裁、early唯一保留项及实际执行后才发普通请求均进入正式模型；预测算法、缓存传输常数、按序退休/取消/store授权和验收线0.2%不变。

分项仅跑W2视觉一次顺序叠加：旧1322533→仅取消直通1356911（+34378）→再加load本地等待/R2-P/early寿命1397552（+40641）→再加DIV1394581（−2971）；总差+72048。
上述是该顺序下含相互作用的实测差值，不是三项各自的独立代价；中间源码只在 `build/mconf/phase-{a,b}/`，未保留正式开关。
逐程序解释：CoreMark窗口DIV=0，变化全部来自IB及load路径；视觉DIV=4686，三项贡献见上；渲染DIV=10，变化包含IB/load与DIV的组合，未另跑分项、未按次数分摊。
三程序W1/W2的实际本地等待并集分别为CoreMark 5544/30162、视觉131921/172388、渲染19195/12602；这些是停留事件计数，不能当作相对旧模型新增周期。

单元全集各一次：171项首轮161通过、10项旧IB恢复周期预期失败；依据5.1显式加IB补给一沿后仅复测这10项，10/10通过；新增R2-P重定向1/1通过，当前172项全部有覆盖。
后续异步同沿与DIV RAW校验只复测受影响项，最终无失败；53个Python文件AST检查和git diff --check通过，纯模型改动不适用Verilator lint。
a/c短程序两宽各一次：W1均88拍、W2均79拍；逐拍检查每例36个停留拍，期间新ID发射均为0；LSU拍表在后续DIV修订中不变。
W2 a稳定段：老load ID153/请求154/响应162，晚消费者ID154/MEM执行164；同组独立年轻load请求155/响应163；EX0等待的164拍，EX1的PC8000008c独立执行，ID165恢复。
最短DIV实际窗口首例PC80001e44：操作数184/807f，正常k=0、L=3；ID983747、E0 983748、async=CQ983752、退休983753，ID→完成/退休=5/6；特殊L2定向为4/5，两宽通过。

ask：`msg_1fb927733607`批准推导，并指定DIV当前寄存状态投影信用；`msg_51f33a87bea9`确认异步前递寄存和CQ done同沿，纠正初稿多加一拍。
旧拍表作业废弃并依第二次ask重跑；上表为最终拍表每配置一次的结果。没有以RTL总周期拟合模型或修改RTL/规格。
原始数据：`build/mconf/results/`六份result.json及DIV retire.csv，`phase-{a,b}.json`、`input-counts.json`、`summary.json`、`short-results/`、`short-checks.json`和`unit*.log`。
输入保留源：sim-vm `/tmp/edrv32-w2gap-task17c636/inputs/{vision,render}`、`/tmp/edrv32-r1-resume-task7/build/cpu-v2/isa/zba/coremark`；a/c来自同一R1的`build/coord/r1-load-directed/{a,c}`。
复现：导出上述模型commit的tools及地址表至独立source目录，按保留输入准备inputs；在sim-vm设置GCC15.2 PATH，`python3.12 build/mconf/run.py <程序> <1|2>`（脚本放独立目录时直接run.py），即调用conformance.model(...,MemorySystem())。
分项复现：本机 `build/mconf/prepare_phases.py` 准备副本，复制到VM后运行 `phase_run.py`；离线汇总 `summarize.py`，DIV计数 `input_counts.py`；运行日志 `vision.log/render.log/coremark.log/phase-*.log`。
六点/分项结果和日志已取回 `build/mconf/`（约1.9MB）；只清理本任务VM独立目录，原有R1/W2-GAP输入与结果保留。
本机单元命令：`flock /tmp/edrv32-sim.lock bash -c 'ulimit -v 2097152; PYTHONDONTWRITEBYTECODE=1 timeout 120 python3 -m unittest discover -s tools/cpu/eval -p "test_*.py" -v'`；仅失败/变动项复测名单和结果在同目录日志。
