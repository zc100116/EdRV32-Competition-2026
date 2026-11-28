# CPU2 IB 直通项限制周期评估（M05）

保留 IB 直通、仅禁止直通项 early，周期增加 0.028%～1.427%；再禁止直通项配对，增加 0.028%～4.942%，最大均为 render W2。前者 render W2 超过 1%，后者 vision W2、render W2 超过 1%；W1 两种限制结果完全相同。六个 True 参考点均与 M04“选定读口+直通”列相等。

测量代码：本报告所在提交；开发基线 `664bbcb0e8c8419c7b66644a40b20e6b1dd512de`。Python 3.12.12，xPack GCC 15.2.0 / objdump 2.45，仿真主机六进程；目标 PG2L200H，本项为周期模型，无速度等级约束。
配置复用 `tools/cpu/run_model_conformance.py:model(directory,width,None)`，W1 使用 single、W2 使用 banked4，仅改变 `ib_bypass`；默认 True 不变。输入：`build/cpu-v2/isa/zba/{coremark,vision,render}`；原始数据与日志：`build/m05/{ib-bypass-limits.jsonl,run.log}`。

表：周期（相对同负载、同宽 True 的百分比），共 18 个测量点。

| 负载/宽度/读口 | True | no-early | no-early-single |
|---|---:|---:|---:|
| coremark W1 single | 2673925 (+0.000%) | 2674678 (+0.028%) | 2674678 (+0.028%) |
| coremark W2 banked4 | 1606602 (+0.000%) | 1607909 (+0.081%) | 1616997 (+0.647%) |
| vision W1 single | 2005575 (+0.000%) | 2014902 (+0.465%) | 2014902 (+0.465%) |
| vision W2 banked4 | 1174684 (+0.000%) | 1181233 (+0.558%) | 1194291 (+1.669%) |
| render W1 single | 606447 (+0.000%) | 611035 (+0.757%) | 611035 (+0.757%) |
| render W2 banked4 | 421208 (+0.000%) | 427220 (+1.427%) | 442026 (+4.942%) |

模型复用每项的 ID 可见拍识别当拍直通：no-early 将该项 load 改走普通访问，同组 load-use 配对也使用普通延迟；排队项保留 early。no-early-single 在此基础上禁止任一位置含当拍直通项的双发射组，年轻直通项等待下一拍后可正常配对。
复现（仓库根目录，PATH 使用上述 xPack 工具）：`python3.12 tools/cpu/eval/test_pipe_model.py`；`python3.12 tools/cpu/eval/run_ib_bypass_limits.py`。
验收：105 项测试通过，新增两项覆盖直通/排队项 early、load-use 配对延迟、直通项占任一配对位置及 W1 不受独发限制影响；18 行退休指令数与各自 True 相等，六个 True 周期等于 `build/m04/ib-bypass.jsonl` 中选定读口参考点；`python3.12 -m py_compile tools/cpu/eval/{pipe_model,run_ib_bypass_limits,test_pipe_model}.py`、`git diff --check` 通过。
限定：沿用 M04 的 I$ 探针与 D$ 命中模型，未加入 D$ miss/写排空，未测 PPA。
