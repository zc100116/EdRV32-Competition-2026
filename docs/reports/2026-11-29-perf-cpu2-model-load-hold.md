# CPU2 隔离模型 load 等待测量（M-LD）
源码 HEAD：219d6a25de8acf7505a194114fb005a33a3d247a；NONE，W1/W2，PG2L200H-6目标的纯Python周期模型。
工具：本机Python3.12.3小单元；sim-vm `/usr/bin/python3` 3.9.25串行回放既有GCC15.2 ELF/Spike输入，不新增RTL仿真。
依据：规格v0.6 §3.7/5.2/5.3/5.5，后端微架构§6.1–6.3/7.1/9及接口冻结；修改前推导见 `build/mld/derivation.md`，协调者确认消息msg_65a79f528bfe。
ID使用普通load信用2、合格early信用1；bank失败不改变资格信用；离开固定流水后只看已寄存done。EX/MEM缺数据则停留并禁止ID发射。
普通命中消费者X+2执行；early命中X+1执行；early失败普通命中X+1返回、X+2本地捕获、X+3执行；缺失返回R后R+2执行，沿用已有ASYNC_LOAD_RESULT_EDGES=2。
G停留范围为协调者对歧义的解释：老就绪项可前进、年轻项等待、MEM反压EX；异步/CQ/退休继续。“年轻load等待”是G结果，不是独立条款。
RTL同时挡住更老就绪EX项，与G不同；此处不能判定RTL符合或违反设计，也不能据RTL修改G。
改动：`build/mld/b/tools/cpu/eval/pipe_model.py` 的资格信用、生产tag引用、EX/MEM推进/请求/完成及计数；`memory_system.py` 的唯一early保留项、失效与响应时刻；另含两个测试文件。
交付补丁 `build/mld/ab.patch`（仅a/b差异，无P、无__pycache__）；a/b共约1.4MB。单元明细、条件和命令见 `build/mld/results.md`。
单元：a原有157/157通过；b初测156/157，两个受影响旧用例依6.3/7.1修订并回归通过，新增8项通过；只重测失败及改动项，未重复全套。
旧用例变化：冷−热差由7改为推导式7+ASYNC_LOAD_RESULT_EDGES−1=8，并查冷热停留；R1缺失用例移除RTL周期容差，保留缺失数/资格检查并查真实停留，精确捕获沿由新定向验证。
G短程序共90次，各一次：a–g及38微基准×W1/W2。完整默认/G/RTL三列与逐项分类见 `build/mld/comparison.md`，默认/RTL仅引用R1保留结果。

|程序|宽度|默认模型|G模型|RTL|
|---|---:|---:|---:|---:|
|a|1|未取得|90|未取得|
|b|1|未取得|54|未取得|
|c|1|未取得|90|未取得|
|d|1|未取得|86|未取得|
|e|1|34|34|33|
|f|1|35|35|37|
|g|1|34|34|37|
|a|2|76|80|81|
|b|2|41|41|45|
|c|2|76|80|80|
|d|2|73|76|76|
|e|2|28|28|25|
|f|2|30|30|36|
|g|2|25|25|36|

38微基准两宽的G周期全部与默认相同；既有RTL−模型范围W1为−70..+1、W2为−32..+1，仍未解释，不能当作本次新增差别。
P仅W2 a/c各一次：两者均G80、P76；P允许独立年轻项推进，不进补丁、不跑其他程序。完整逐拍表见 `build/mld/p-comparison.md`。
a/c稳定迭代中，老load ID114/响应123、老分支ID115/执行125相同；年轻load的LSU普通入口G125/P116、响应G126/P124，后继分支执行G128/P126，说明停留范围可改变结果。
视觉只跑W2 G一次，原因是R1此类差别集中于视觉；复用同一ELF/log及model(directory,2,16,MemorySystem)，标记80000018→8000001c；full/combo4-zba、RamTage(4,512)、banked4、IB直通、SQ4、CQ16均与R1一致。

|视觉指标|默认模型|G模型|RTL|
|---|---:|---:|---:|
|总周期|1322172|1477574|1370560|
|条件分支误预测（方向或目标）|未取得|30504|未取得|
|JALR误预测|未取得|1123|未取得|
|停留拍：EX/MEM/并集|未取得|287373/8021/287587|未取得|
|early初次查询失败（含bank）|未取得|100283|未取得|

视觉G比默认增加155402拍，超过RTL107014拍；绝对总差未减少，反增58626拍（48388→107014）。剩余差别未归因，不继续修改模型，不外推到其他程序。
分类①提前知道缺失（有6.1/6.2条款）：a/c/d出现假设发射及本地等待机制；其净周期变化与②停留范围（设计歧义）无法分开，写未归因；视觉只给G总结果。
分类③LSU前瞻项/S_COMPLETE（设计未规定）：f/g既有直接证据单列，G没有新增该限制；其全部剩余净差并未归给前瞻项。分类④其余差别未解释；周期相等也不证明停留范围符合设计。
原始数据：`build/mld/results/{b,p}/w{1,2}/`、`short.log`、`p.log`、`vision.log`；基线为R1报告和 `build/coord/r1-load-directed/`、`r1-lsu-burst/`、`/tmp/edrv32-r1-resume-task7/build/cpu2-conformance/` 保留结果。
复现单元：`flock /tmp/edrv32-sim.lock bash -c 'ulimit -v 2097152; PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s build/mld/a/tools/cpu/eval -p "test_*.py" -v'`；b及定向命令见results.md。
复现回放：将b/p/run.py/summarize.py放入sim-vm独立目录，依次 `PYTHONDONTWRITEBYTECODE=1 /usr/bin/python3 run.py short`、`run.py p`、`run.py vision`、`summarize.py`；详细参数及既有输入来源见results.md。
复现补丁：`cd build/mld && diff -ruN a b > ab.patch`。未跑CoreMark、渲染、W1长程序，未补跑RTL；远端仅清理自己的目录。
未修改正式模型、RTL、规格和验收线；是否采用及停留范围结论由用户决定。
