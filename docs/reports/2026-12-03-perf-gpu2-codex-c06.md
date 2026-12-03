# C06 控制与读地址：功能、周期和资源代理

## 输入与环境

基线为C05 RTL `14081c66c`；候选为本报告同批提交的tex/shade/output三处修改，
精确冻结提交由C06 Windows任务卡记录。接口、FIFO容量、流水延迟、RAM/APM未变。
设计见 `docs/design/2026-12-03-gpu2-codex-joint-optimization.md` C06节，
验证依据为时序testplan CN07，未增加或修改测试。

本地Verilator5.020整T严格lint和三个RTL风格检查零告警；仿真/综合估算在
sim-vm `/tmp/gpu2-codex-c06`，Verilator5.051 devel、Yosys0.67+94、Python3.8.16。

## 既有测试结果

| 检查 | C06结果 | C05对比 |
|---|---|---|
| texture，seed1 | 4000请求、3963结果、10164拍；PASS | 完全一致 |
| 三角形非对齐 | 4975片元、24242拍、首片元268拍；PASS | 完全一致 |
| 三角形对齐，两种布局 | 各4303片元、14295拍、首片元268拍；PASS | 完全一致 |
| 矩形RC06–RC08 | 15 jobs、62 groups、8880像素、9327拍；PASS | 完全一致 |
| 矩形稳态1792对 | NEAREST1792拍、LINEAR3584拍 | 完全一致 |
| 矩形暖cache首片元 | job13为143拍，job14为142拍 | 完全一致 |

三角形每个变体都包含四种stop时机；listAR/texAR分别781/93和51/35，与C05一致。
texture既有bench在新版Verilator产生13条MULTIDRIVEN告警，来源与C05相同，
未修改bench或抑制新增告警；RTL严格lint零告警。

本地命令：

```sh
. ~/.local/opt/edrv32/env.sh
verilator --lint-only -Wall -DSIM_MODE --top-module edrv32_gpu2_tile -F rtl/filelists/gpu2_tile.f
python3 tools/check/verilog_style.py rtl/gpu2/edrv32_gpu2_tile_tex.v rtl/gpu2/edrv32_gpu2_tile_shade.v rtl/gpu2/edrv32_gpu2_tile_output.v
```

sim-vm依次执行，每次单线程构建：

```sh
python3 verif/unit/gpu2_tile_tex/run.py 1 4000
python3 tools/regress.py full --path verif/block/gpu2_tile -j 1
```

原始日志：远端 `build/regress/full/block/gpu2_tile/{package,rect_package}/verilator/run.log`；
本地 `build/codex173/c06/regress.log`、`package-detail.log`。

## 配对 Yosys LUT6 代理

两侧使用同一完整业务源列表、固定RAM/APM blackbox和工具，仅基线侧将这三处
RTL替换成C05。`synth -flatten -noabc; abc -lut 6; opt_clean; stat`；
FF数字为所有FF类别求和，blackbox内部寄存/存储资源不计入。

| 模块 | C05本轮配对 LUT/FF | C06 LUT/FF | 增量 LUT/FF |
|---|---:|---:|---:|
| shade | 10266/5712 | 10323/5721 | +57/+9 |
| tex | 6460/4292 | 6482/4293 | +22/+1 |
| output | 396/567 | 408/573 | +12/+6 |
| 不重叠模块合计 | 17122/10571 | 17213/10587 | **+91/+16** |

这是本轮配对代理，不能用C05报告的其他单侧估算替代本表基线求差；物理资源收益
尚未取得。增加16个寄存位与声明结构一致，LUT代价约百个，未增加RAM/APM。
未改一级模块沿用C05代理：front2147/828、setup10892/5055；历史未改模块量级
fetch586/667、VRAM387/768、geom1735/1335。shade/tex内部大子块未改，C05子块
资源和完整map层次已见C05报告及其artifacts，不重复求和。

复现时先在仓库导出三个C05文件，再在sim-vm候选检出执行估算：

```sh
mkdir -p build/codex/c06-baseline
git archive 14081c66c rtl/gpu2/edrv32_gpu2_tile_shade.v rtl/gpu2/edrv32_gpu2_tile_tex.v rtl/gpu2/edrv32_gpu2_tile_output.v | tar -xf - -C build/codex/c06-baseline
python3 tasks/win/20261203-c06-gpu2-codex-readaddr/src/estimate.py
```

本次隔离目录为源文件快照，基线由本地同一git archive通过SSH导入。原始stat/log
在远端 `build/codex/c06-estimate/`，本地执行输出 `build/codex173/c06/estimate.log`。

## 独立审查与物理验证

只读评审 `ctx_d20fff7fa672` 未发现问题：1/2/4 pass末标志序列分别为1、0-1、
0-0-0-1；stall/refill优先级正确；三个后继指针在回绕和reset/flush后保持模加一；
同步读沿对齐、可见性和并发收发不变。评审未跑测试或综合，worker保留供后续审查。

下一步C06按C05固定PDS流程测量完整T，结合本表成本与读地址/共享控制等路径族
评估采用与否。此报告不宣称165MHz通过。
