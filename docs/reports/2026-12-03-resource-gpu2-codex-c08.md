# C08资源优化：阶段测量

日期2026-12-03；基线RTL `4f593b86161dbeeac3803fa5281bdb60923daa9b`，
工作输入 `c602046b649210160fd58f0fe311124a33dff558`。组合RTL为 `0a61e7fe4`，
只纳入A+C。本记录包含A/B/C功能、Yosys代理及C08固定PDS结果。
物理结果94fcabac已集成2879c9615；测量完成，165MHz未通过。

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

## C：限定四个tag bank使用SDP36

提交 `716b037a4042fed007d8fcd3003234393682caf3`，集成 `0a61e7fe4`。
严格tagram/tex/新bench lint及RTL风格通过；既有tex bench仍有13条MULTIDRIVEN
告警，测试和抑制选项未改。新RAM契约测试22cycles/16checks通过；既有tex seed1
4000requests/3963results/10164cycles/1326misses/2383beats，周期与C07相同。

| tex代理 | C07 | C08-C | 差值 |
|---|---:|---:|---:|
| 周边LUT6 | 6482 | 6328 | −154 |
| 周边FF所有类型 | 4293 | 4293 | 0 |
| 64x32 LUTRAM包装 | 35 | 19 | −16 |
| SDP36包装 | 16 | 20 | +4 |
| APM包装 | 18 | 18 | 0 |

全T预期DRM18→22。C07四个tag子模块原生644LUT/504FF/496分布RAM为被替换
范围，不是测得净收益，不能与周边代理相加。A/C属于互不包含的两个父模块；同轮
配对估算合计周边−859 LUT6、FF不变，存储内部变化由完整PDS测量。

```sh
python3 tools/regress.py full --path verif/unit/gpu2_tile_tex_tagram -j 1
python3 verif/unit/gpu2_tile_tex/run.py 1 4000
python3 build/codex173/c08/tag/estimate.py
```

原始报告、配对脚本和日志在本机
`/home/workspace/orca/workspaces/EdRV32-Competition-2026/task-gpu2-codex-c08-tag/build/codex173/c08/tag/`，
远端对应 `/tmp/gpu2-codex-c08-tag/build/codex173/c08/tag/`。

本轮采用的A/C估算脚本另保存到C08任务卡src，便于从仓库复现；在sim-vm的同提交
快照准备如下输入后运行（不要求Windows执行）：

```sh
mkdir -p build/codex173/c08/shade build/codex173/c08/tag
git show 4f593b861:rtl/gpu2/edrv32_gpu2_tile_shade.v > build/codex173/c08/shade/baseline-shade.v
git show 4f593b861:rtl/gpu2/edrv32_gpu2_tile_tex_tagram.v > build/codex173/c08/tag/baseline-tagram.v
python3 tasks/win/20261203-c08-gpu2-codex-area/src/estimate_shade.py
python3 tasks/win/20261203-c08-gpu2-codex-area/src/estimate_tag.py
```

远端无git元数据时在本地导出这两份基线再传送；保持上述相对目录。

## 组合验证与物理测量

组合0a61e7fe4完整T严格lint、两份改动RTL风格通过，sim-vm组合package回归完成。
在 `/tmp/gpu2-codex-c08` 从该提交导出rtl/tools/verif及ROM初始化数据，顺序执行：

```sh
python3 tools/regress.py full --path verif/block/gpu2_tile/package -j 1
python3 tools/regress.py full --path verif/block/gpu2_tile/rect_package -j 1
```

两项各1 PASS/0 FAIL，回归耗时31s/24s。三个三角形变体片元4975/4303/4303，
总周期24242/14295/14295，首片元268；dense1792对单unit3584拍/双unit7168拍。
矩形15jobs/62groups/8880pixels/9327cycles；warm143/142，最近邻1792对1792拍、
线性1792对3584拍。全部与C07相同，字段逐位比较通过，未修改测试或参考模型。
原始日志在远端 `build/regress/full/block/gpu2_tile/{package,rect_package}/verilator/run.log`，
本地保留 `build/codex173/c08/combined/{package,rect}.log`。
没有重复单元仿真或相同父模块配对综合。
当前物理基线仍为C07：探针map27660 LUT/24399 FF、PNR31414/24399、47APM/
18DRM，6.061ns约束Slow setup WNS+0.128ns/TNS0。

## 固定PDS实测

冻结HEAD b8a994c2a，PDS2022.2-SP6.1 build138931，PG2L200H-6 FBB676，6.061ns，
dc_duplication FALSE，与C07固定参数相同。一次流程，无重跑。完整命令与IP输入见
tasks/win/20261203-c08-gpu2-codex-area/task.md，原生报告在
`G:/orca/gpu2-codex-c08/EdRV32-FPGA/gpu2_tile`，精简报告见同任务result.md/artifacts。

| 指标 | C07 | C08 | 差值 |
|---|---:|---:|---:|
| map探针LUT/FF | 27660/24399 | 27271/23903 | −389/−496 |
| map T本体LUT/FF | 27516/22991 | 27127/22495 | −389/−496 |
| post-PNR LUT/FF | 31414/24399 | 31144/23903 | −270/−496 |
| 分布RAM/APM/DRM | 2882/47/18 | 2386/47/22 | −496/0/+4 |
| Slow setup WNS/TNS ns | +0.128/0 | −0.106/−0.106 | WNS−0.234 |
| Slow hold WHS/THS ns | +0.121/0 | +0.141/0 | WHS+0.020 |
| Fast setup WNS/TNS ns | +2.484/0 | +2.362/0 | WNS−0.122 |
| Fast hold WHS/THS ns | +0.099/0 | +0.100/0 | WHS+0.001 |
| Estimated Frequency MHz | 168.5488 | 162.1534 | −6.3954 |

C08有1/86730个setup负端点，hold均无负端点。CLMA8084/CLMS2423个单元，分别
23969/7175 LUT、16326/7577 FF。probe包装仍144LUT/1408FF。阶段18s/1m53s/30s/
8m39s/47s，总计12m07s。资源与时间均为原生报告值。

Slow top-2000：p1_ep最差−0.106；fixed插值r族+0.033，tag→forwarding CE+0.073，
setup n_mag+0.079，texture插值r族+0.213。返回窗口不代表完整路径空间。
DMR s_r[0/1]每位673→1027、q_row780→1009；plane_addr每位770不变，tex advance
1346→1347。最终41580/41580net布线完成；42个拥塞快照与C07的45个不能直接
解释成拥塞改善。原报告178/185组计数不一致已在a1430ee6（集成fa148b480）统一
为178组；没有PDS重跑，原生总资源和时序值不变。新增physical_comparison.txt包含
分族D/CE、tag及原生路径明细。

A worker按已提交层次只读复算：shade四个直接子树LOD/persp/raster/rect_walk合计
3758→3890 LUT、3380 FF不变；父级减四子树剩余4264→4208 LUT、4292 FF不变。
原生表中的剩余项包含插值、控制和RAM，不是单独加法器面积，也不是A单因子测量。

补充原生层次进一步扣除全部73个直接子实例（包括RAM）：子项合计4710→4842LUT/
5283FF不变，父级剩余3312→3256LUT/2389FF不变，差值仍−56/0；不含RAM/APM宏。
这和只扣四个业务子树的4264→4208是不同口径，不相加。窗口内fixed r数据族
+0.472→+0.033、CE+0.654→+0.097；texture r数据+0.311→+0.213、CE+0.360→+0.678，
端点不同，不能当作相同网的单因果变化。C07/C08均全部布线完成，最终拥塞图均
25050个0、6315个−1，原始代码不解释为单位；路由用时190.68→214.18s，现有证据
不支持新增DRM导致拥塞加重的因果结论。
