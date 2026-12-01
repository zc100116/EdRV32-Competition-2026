# 卡 136：CPU v2 的 RAM、FPU 乘法器包装与厂商模型的逐拍对比（ModelSim，Windows worker 命令行运行）

## 1. 目标
用 ModelSim 逐拍比较 CPU v2 的 10 种 RAM 包装和 2 种 FPU 乘法器包装：一边是 PDS 生成的 IP 或 `GTP_APM_E2` 原语（`FPGA_MODE`），另一边是仿真用的行为模型（`SIM_MODE`）。依据 fpu-testplan FV16 和 cpu-v2-testplan 第 2 节。不综合、不布局布线、不上板。

## 2. 输入
| 项 | 内容 |
|---|---|
| 本卡提交 | 在共享检出 `G:\orca\EdRV32-Competition-2026` 里 `git fetch origin`，用 `git log -1 --format=%H origin/zc100116/gpu-dev -- tasks/win/20261201-136-cpu2-ip-equivalence` 找到。共享检出里只允许 fetch/show/log/worktree add |
| 检出 | `git worktree add -B win/20261201-136-cpu2-ip-equivalence G:/orca/p136/EdRV32-Competition-2026 <本卡提交>`，记录 HEAD。结果也在这个 worktree 提交 |
| 测试平台 | 本卡 `src/equiv_check.sv` |
| 脚本 | 本卡 `src/run_equiv.do`：从 `rtl/tech` 复制包装并把模块名前缀改成 `ref_`，用 `SIM_MODE` 编译成行为模型；再用 `FPGA_MODE` 编译原包装、IP 和厂商原语 |

## 3. 环境
ModelSim（本机已安装的版本，记录版本号），PDS 2022.2-SP6.1 的厂商仿真库 `G:/Program/pango/PDS_2022.2-SP6.1/arch/vendor/pango/verilog/simulation`。器件 PG2L200H-6 FBB676。编译输出放在 `G:/orca/p136/equiv`。卡 135 及更早的目录只读，不修改、不删除。

## 4. 需要的 IP
不生成新 IP。使用卡 135 工程已经生成的 10 个 IP，目录为 `G:/orca/p135/EdRV32-FPGA/w1d/ipcore`，说明见 `fpga/ip/` 中对应的文件：
`ip_lutram_cpu2_rf`、`ip_lutram_cpu2_btb`、`ip_ram_cpu2_base`、`ip_ram_cpu2_base_train`、`ip_ram_cpu2_tage`、`ip_ram_cpu2_tage_train`、`ip_ram_cpu2_cache_tag`、`ip_ram_cpu2_cache_dtag`、`ip_ram_cpu2_cache_lru`、`ip_ram_cpu2_cache_data64`。
FPU 乘法器直接使用 `GTP_APM_E2`，说明见 `fpga/ip/apm_cpu2_fpu.md`。缺少任何一个 IP 的仿真文件，就用 ask 报告，不要重新生成，也不要换成别的 IP。

## 5. 操作步骤（全部由 Windows Codex 完成）
| 步骤 | 内容 |
|---|---|
| 1 | 按第 2 节建 worktree，记录 HEAD 和 ModelSim 版本 |
| 2 | 检查 `run_equiv.do` 开头的四个路径和第 4 节的 IP 目录。只有本机路径或 IP 文件的目录结构不同时，才能改脚本里的路径和文件列表；IP 模型用到其他厂商原语时，只能从同一仿真库补编对应的文件。所有改动写进 result.md，不要提交改过的脚本 |
| 3 | 执行 `vsim -c -do "do G:/orca/p136/EdRV32-Competition-2026/tasks/win/20261201-136-cpu2-ip-equivalence/src/run_equiv.do"`，完整输出保存到 `G:/orca/p136/equiv/run_full.log` |
| 4 | 成功运行一次就结束。编译或加载失败时，除第 2 步允许的改动外，把报错原文用 ask 报告，不改 RTL、包装、测试平台或 IP。有 `RESULT FAIL` 时也不要改任何文件，如实记录 |
| 5 | 填写 `result.md`，提交 `result.md` 和 `artifacts/`，提交信息 `win: 136 results`，只推送 `win/20261201-136-cpu2-ip-equivalence`，随后立刻发 worker_done。worktree 和编译目录都保留 |

## 6. 产物（`tasks/win/20261201-136-cpu2-ip-equivalence/artifacts/`）
- `equiv.log`：从 `vsim` 加载顶层开始到结束的输出，包括全部 `FAIL`、`COLLISIONS`、`RESULT` 和 `DONE` 行，以及加载和运行时的告警；
- `compile_warnings.txt`：`vlog` 的告警和错误原文，没有就写"没有"；
- `init_check.txt`：`base`、`base_train`、`tage`、`tage_train` 四个 IP 的初始化设置（IP 生成文件中的相关参数和所用初始化文件名，原文）。

## 7. 通过判据
- 12 行 `RESULT` 都是 `PASS`，最后有 `DONE`，`COLLISIONS` 大于 0。
- 任何一行 `RESULT FAIL` 都表示行为模型和厂商模型不同，要原样报告。

说明：
- RAM 测试先逐个读取四个预测器 RAM 的初始内容，再写满所有地址，然后运行 20 万拍随机读写。重点是同一拍读写同一地址、`cache_data64` 的字节写掩码，以及读使能关闭时保持输出。行为模型规定同步读 RAM 在同址冲突时返回旧数据。
- 乘法器测试从一开始就运行：操作数包含 0、全 1、最高位和最低位等边界值，装入信号随机停顿；`u53xu14` 的两个装入信号各自随机。
- 每拍在时钟沿前后各比较一次。

## 8. result.md 模板（正文不超过约 50 行）
```
# 卡 136 结果
- HEAD；ModelSim 版本；IP 来源
## 结论
包装 | RESULT | checks | errors（12 行）
COLLISIONS、DONE
## 第一次不一致（每个 FAIL 包装的 FAIL 行和后面两行输入，原文；没有写"没有"）
## 初始化设置（四个预测器 IP）
## 脚本改动和补编的原语（没有写"没有"）
## 编译和运行告警（原文摘录；没有写"没有"）
## 问题与偏离
## 本地路径和复现命令
```
