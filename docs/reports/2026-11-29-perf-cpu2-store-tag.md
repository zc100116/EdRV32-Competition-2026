# CPU2 W1 store tag 查询周期评估（M06）

测量版本：基于 `832bce288f8ba12b818eaa92cdd006ef41325f23`，加本报告同提交的 M06 工具改动。
工具：Python 3.12.12、xPack GCC 15.2.0/objdump 2.45；目标 PG2L200H，纯周期模型，无器件速度等级/时序测量。
配置：`model(directory,1,None)`，`ib_bypass=True`；仅切换 `dcache_read_port`，输入 `build/cpu-v2/isa/zba/{coremark,vision,render}`。
`single_tag` 在既有普通 load/重放占用之外，将老 store 的 D$ 准备拍计为共享 tag 读口占用；年轻 early 失败后走普通访问。

| W1 负载 | single 周期 | single_tag 周期 | 增加拍数 | 增幅 |
|---|---:|---:|---:|---:|
| coremark | 2673925 | 2676361 | 2436 | 0.0911% |
| vision | 2005575 | 2006211 | 636 | 0.0317% |
| render | 606447 | 611173 | 4726 | 0.7793% |

增幅为 `(single_tag−single)/single×100%`；三个 single 周期逐一等于 M03 `build/m03/dcache-port.jsonl` 的 W1 single 点。
复现（仿真主机，xPack 工具在 PATH）：`python3.12 tools/cpu/eval/run_dcache_store_tag.py`。
原始数据：`build/m06/store-tag.jsonl`（6 行）；日志：`build/m06/run.log`。
验证：`python3.12 tools/cpu/eval/test_pipe_model.py`，106 项通过，新增用例覆盖老 store 与年轻 early load 同拍冲突（含 split decode）。
`python3 -m py_compile tools/cpu/eval/{pipe_model,run_dcache_store_tag,test_pipe_model}.py tools/cpu/run_model_conformance.py`、`git diff --check` 通过；仅改 Python/报告，RTL lint 不适用。
