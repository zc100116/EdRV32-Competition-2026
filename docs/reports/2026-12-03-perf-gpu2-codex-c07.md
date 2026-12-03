# C07 指数与共享读地址：功能、周期和资源代理

## 输入与环境

采用基线为C05 RTL14081c66c。C07在C06之后保留tex末pass位、shade坐标后继5位，
撤回job/output后继10位，并修改setup指数结构及shade plane RAM预读；RTL为
本报告同批提交，精确冻结提交由C07任务卡记录。无新增流水级、端口、容量或IP。
设计见joint-optimization的C07节；验证依据CN02/03/04/08。

本地Verilator5.020整T严格lint、三个改动RTL风格零告警。仿真和估算在
sim-vm `/tmp/gpu2-codex-c07`，Verilator5.051 devel、Yosys0.67+94、Python3.8.16。

## 功能和周期

| 项目 | C07结果 |
|---|---|
| setup单元seed1 | 3000图元、13354属性PASS，原流水延迟保持 |
| 三角形非对齐 | 4975片元、24242拍、首片元268；PASS |
| 三角形对齐，两种布局 | 各4303片元、14295拍、首片元268；PASS |
| 三角形列表/纹理AR | 非对齐781/93，对齐51/35 |
| 独立矩形包 | 15 jobs、62 groups、8880像素、9327拍；PASS |
| 矩形稳态1792对 | NEAREST1792拍、LINEAR3584拍 |
| 矩形暖cache首片元 | job13为143拍，job14为142拍 |

全部整包周期、首片元和流量与C05/C06一致，三角形每个变体包含四种stop时机。
setup前24个图元首属性加入各subnormal前导位、邻值、最小normal及正负号边界，
保持原RNG取样顺序和独立source48模型，补足随机subnormal偏向高位的覆盖空隙；
未新增bench。tex RTL未改，沿用C06的4000请求/3963结果/10164拍单元证据。

本地：

```sh
. ~/.local/opt/edrv32/env.sh
verilator --lint-only -Wall -DSIM_MODE --top-module edrv32_gpu2_tile -F rtl/filelists/gpu2_tile.f
python3 tools/check/verilog_style.py rtl/gpu2/edrv32_gpu2_tile_setup_attr.v rtl/gpu2/edrv32_gpu2_tile_shade.v rtl/gpu2/edrv32_gpu2_tile_output.v
```

sim-vm顺序单线程构建：

```sh
python3 verif/unit/gpu2_tile_setup_attr/run.py 1 3000
python3 tools/regress.py full --path verif/block/gpu2_tile -j 1
```

原始日志在远端 `build/regress/full/block/gpu2_tile/{package,rect_package}/verilator/run.log`；
本地执行输出 `build/codex173/c07/regress.log`、`package-detail.log`。

## 配对 Yosys LUT6 代理

相同完整业务源、固定RAM/APM blackbox、工具及命令，两侧仅将shade/tex/setup_attr
替换成C05或C07；output已恢复为C05。`synth -flatten -noabc; abc -lut 6;
opt_clean; stat`，FF为所有FF类别之和，blackbox内部资源不计入。

| 一级模块 | C05本轮配对 LUT/FF | C07 LUT/FF | 增量 |
|---|---:|---:|---:|
| shade | 10266/5712 | 10305/5717 | +39/+5 |
| tex | 6460/4292 | 6482/4293 | +22/+1 |
| setup_attr | 10892/5055 | 10861/5055 | −31/0 |
| 上述不重叠合计 | 27618/15059 | 27648/15065 | **+30/+6** |

RAM/APM不增。相对C05代理只增加30 LUT/6 FF；这不是物理资源预测，不能以此
声称时序改善。未改一级模块：C05 front2147/828；C06配对基线output396/567；
历史fetch586/667、VRAM387/768、geom1735/1335。未改二级rect_walk1201/927、
raster984/491、tex_addr2894/1332沿用C05代理，已包含父模块，不重复求和。

复现（在候选检出，估算仅sim-vm）：

```sh
mkdir -p build/codex/c07-baseline
git archive 14081c66c rtl/gpu2/edrv32_gpu2_tile_shade.v rtl/gpu2/edrv32_gpu2_tile_tex.v rtl/gpu2/edrv32_gpu2_tile_setup_attr.v | tar -xf - -C build/codex/c07-baseline
python3 tasks/win/20261203-c07-gpu2-codex-exponents/src/estimate.py
```

本次sim-vm为源文件快照，基线由本地git archive经SSH导入。原始stat/log在远端
`build/codex/c07-estimate/`；完整本地执行输出 `build/codex173/c07/estimate.log`。

## 审查与物理测量

只读评审ctx_c0c54b369eb2无发现，检查了指数位宽/边界、signed13最大值和全零、
plane RAM旧数据消费、背压/双单元/末quad/flush和连续图元。该评审为源代码、
代数及事务时序检查，未运行测试或综合；保留worker供后续审查。
C07准备按C05固定PDS流程测量整个候选，C05仍为已测采用基线。
