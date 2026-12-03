# C08资源优化：阶段测量

日期2026-12-03；基线RTL `4f593b86161dbeeac3803fa5281bdb60923daa9b`，
工作输入 `c602046b649210160fd58f0fe311124a33dff558`。本记录当前只包含A/B的
功能和Yosys代理结果，未运行C08 PDS，不声明物理165MHz或整T资源收益。

## 工具和口径

仿真与Yosys仅在sim-vm隔离目录串行运行，编译-j1。Verilator5.051 devel、
Python3.8.16、Yosys0.67+94；本地Verilator5.020用于严格lint，另做风格和diff检查。
代理流程为相同源文件/黑盒的 `synth -top <parent> -flatten -noabc; abc -lut 6;
opt_clean; stat`，两侧只替换被测RTL，FF统计所有类型。代理没有Pango器件映射或
时序约束，RAM/APM内部资源未计入LUT/FF，须与原生PDS分开。

## A：插值加法器共享

提交 `76637423fe12c89e0385b029c747ea8f5ea3268a`，协调者集成 `f4df6bf8f`，
只修改shade，测试/模型/文件列表不变。严格顶层lint、风格、diff零告警。

| shade代理 | C07 | A | 差值 |
|---|---:|---:|---:|
| LUT6 | 10305 | 9600 | −705 |
| 所有FF类型 | 5717 | 5717 | 0 |
| 16x32 RAM包装 | 69 | 69 | 0 |
| 32x32 RAM包装 | 2 | 2 | 0 |
| p18 ROM / APM包装 | 1 / 4 | 1 / 4 | 0 |

旧三角形package三变体和rect_package各1 PASS/0 FAIL，全字段比较通过。
三角形总周期24242/14295/14295，首片元268；矩形15jobs/62groups/8880pixels/
9327cycles，暖cache首片元143/142，1792对最近邻1792拍、线性3584拍，均与C07一致。

复现命令：

```sh
python3 tools/regress.py full --path verif/block/gpu2_tile/package -j 1
python3 tools/regress.py full --path verif/block/gpu2_tile/rect_package -j 1
python3 build/codex173/c08/shade/estimate.py
```

完整命令、展开Yosys脚本、配对日志及报告保留在本机工作区
`/home/workspace/orca/workspaces/EdRV32-Competition-2026/task-gpu2-codex-c08-shade/build/codex173/c08/shade/`，
远端对应 `/tmp/gpu2-codex-c08-shade/build/codex173/c08/shade/`。
原始仿真日志位于远端 `build/regress/full/block/gpu2_tile/{package,rect_package}/verilator/run.log`。

## B：尾零计数舍入判定

提交 `e48b2300bbbe4853147e5df4952ec3f22e245a30`，保留worker分支，本轮不集成。

| 代理范围 | C07 LUT6/FF | B LUT6/FF | 差值 |
|---|---:|---:|---:|
| isolated fixed_conv完整signed62输入 | 996/181 | 981/188 | −15/+7 |
| 实际setup_attr父模块 | 10861/5055 | 10853/5069 | −8/+14 |

父模块18APM、5个32x32 RAM包装不变；不能用独立模块收益乘2替代父模块结果。
B08直接整数参考41292向量通过，延迟3拍/II1保持；B09原setup3000图元/13354属性通过。
改动RTL和新bench严格lint/风格通过；原setup bench严格检查有46条既存告警，未修改
bench或新增抑制。没有实测物理时序结论；候选选择理由见C08设计记录。

```sh
python3 verif/unit/gpu2_tile_fixed_conv/run.py
python3 verif/unit/gpu2_tile_setup_attr/run.py 1 3000
python3 build/codex173/c08/fixed/estimate.py
```

完整命令、脚本、四组配对日志及报告保留在本机工作区
`/home/workspace/orca/workspaces/EdRV32-Competition-2026/task-gpu2-codex-c08-fixed/build/codex173/c08/fixed/`，
远端对应 `/tmp/gpu2-codex-c08-fixed/build/codex173/c08/fixed/`。

## 未完成

C tag存储结果待回收；组合候选验证及全T物理资源、时序、拥塞比较待完成。
当前物理基线仍为C07：探针map27660 LUT/24399 FF、PNR31414/24399、47APM/
18DRM，6.061ns约束Slow setup WNS+0.128ns/TNS0。
