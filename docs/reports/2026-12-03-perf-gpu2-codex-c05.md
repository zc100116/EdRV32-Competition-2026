# C05 完整 T：集成功能、性能与资源代理

## 输入与环境

基线为 C03-B RTL `4faf85302`。C05 纹理提交 `8ed4ba730`，本分支集成为
`331acbfa8`；其余 RTL 为本报告同批提交的 front、rect_walk、raster 及 C04
扇出提示移除。保留 `67ef98174` 的 norm48 化简。完整冻结提交由 C05 Windows
任务卡记录。本报告是仿真和 Yosys 代理结果，不是 PDS 资源或时序结论。

本地 Verilator 5.020 严格 RTL lint、风格零告警。仿真和资源估算只在 sim-vm：
Verilator 5.051 devel、Yosys 0.67+94、Python 3.8.16，隔离目录
`/tmp/gpu2-codex-c05`，纹理 worker 使用 `/tmp/gpu2-codex-c05-tex`。

## 功能与性能

| 检查 | 结果 |
|---|---|
| axis 既有向量 | 6000 组 PASS |
| texture 既有随机场景 | 4000 requests、3963 results PASS；10164 cycles |
| rect_walk RC09 | 20 cases、100 requests、100 payloads PASS |
| rect_walk 新流水 flush | pair 等待发送、双单元首请求已发送，两种场景 PASS |
| 三角形 package | 三个变体全部 PASS，每次含四种 stop 时机 |
| 独立矩形 RC06–RC08 | 15 jobs、62 groups、8880 pixels PASS |
| 三角形稳态 | 1792 对：单纹理3584拍、双纹理7168拍，保持 |
| 矩形稳态 | 1792 对：NEAREST1792拍、LINEAR3584拍，保持 |

首片元和总周期分开报告，不能把稳态通过写成所有延迟不变：

| 场景 | C03/C04 基线 | C05 | 变化 |
|---|---:|---:|---:|
| 三角形非对齐总周期 | 24238 | 24242 | +4 |
| 三角形对齐总周期，两种布局相同 | 14293 | 14295 | +2 |
| 三角形首片元 | 268 | 268 | 0 |
| 矩形混合包总周期 | 9281 | 9327 | +46，约0.50% |
| RC08 NEAREST 首片元，job13 | 140 | 143 | +3 |
| RC08 LINEAR 首片元，job14 | 140 | 142 | +2 |

三角形非对齐/对齐的 listAR 仍为781/51，texAR仍为93/35；片元4975/4303不变。
周期数据是本测试 BFM/背压模式下的结果，不代表完整应用帧时间。内部纹理增加
一级、矩形增加一个 pair 槽，性能规格的稳态目标通过，物理时序收益尚待测量。

命令（sim-vm 工作目录 `/tmp/gpu2-codex-c05`）：

```sh
python3 tools/regress.py full --path verif/unit/gpu2_tile_rect_walk -j 1
python3 tools/regress.py full --path verif/block/gpu2_tile -j 1
```

纹理 worker 的命令为 `python3 verif/unit/gpu2_tile_tex_axis/run.py` 及
`python3 verif/unit/gpu2_tile_tex/run.py 1 4000`，顺序单线程构建。原 texture
bench 在远端新版 Verilator 有13条既有 MULTIDRIVEN 警告；严格 RTL lint 无告警，
本轮没有更改该 bench 或隐藏新告警。
完整包最终回归日志位于远端 `build/regress/full/block/gpu2_tile/`；本地摘要
`build/codex173/c05/packages-final.log`、`package-detail.log`、`rect-walk.log`。

## 配对 Yosys 资源代理

命令结构为 `read_verilog` 全部 T 业务源文件与固定 RAM/APM blackbox，随后
`synth -flatten -noabc; abc -lut 6; opt_clean; stat`。两侧使用相同源文件顺序、
同一工具；基线只替换六个改动模块为 `4faf85302`。完整源列表包含轴移位模块，
不与旧任务中较小阅读集合的单侧数字直接作差。

| 模块 | 基线 LUT / FF | C05 LUT / FF | 增量 LUT / FF |
|---|---:|---:|---:|
| front，含矩形前端 | 2139 / 820 | 2147 / 828 | +8 / +8 |
| shade，含下列 walker/raster | 10211 / 5365 | 10265 / 5712 | +54 / +347 |
| tex，含下列 addr | 6534 / 4098 | 6472 / 4292 | −62 / +194 |
| setup_attr，保留 norm48 化简 | 10844 / 5054 | 10892 / 5055 | +48 / +1 |
| 上述不重叠父模块合计 | 29728 / 15337 | 29776 / 15887 | **+48 / +550** |
| rect_walk（已计入 shade） | 1122 / 649 | 1201 / 927 | +79 / +278 |
| raster（已计入 shade） | 907 / 422 | 984 / 491 | +77 / +69 |
| tex_addr（已计入 tex） | 2935 / 1138 | 2894 / 1332 | −41 / +194 |

父模块变化不等于子块单独变化之和，扁平化会优化跨模块控制。FF 是所有 FF 类别
求和；front 初次口头统计只看一类FF的+13，最终核对为净+8。额外流水未增加
RAM/APM 实例；表中不含 blackbox 的内部存储/乘法寄存器，不是整个 T 的物理利用率。
未改模块的历史代理量级为 fetch586/667、VRAM387/768、geom1735/1335、
output398/567 LUT/FF；这些历史数不用于上述配对差值。

front 首版完整三组24选1的候选为2819 LUT/883 FF，已替换为共享 lane 选择再
分发 vertex 的实现；未对首版跑 PDS。首版估算/包测试只作迭代记录，以上表格和
最终包测试针对修订后的 front。

复现入口 `tasks/win/20261203-c05-gpu2-codex-pipeline/src/estimate.py`，在 sim-vm
检出 C05 后执行。原始 stat/log 位于远端 `build/codex/c05-estimate/`，本地副本
`build/codex173/c05/c05-estimate/`；本地执行日志 `estimate-all.log`、
`estimate-front-final.log`、`estimate-setup.log`。

## 审查与下一步

独立只读评审 `ctx_0e85a00210bf` 检查了矩形退休/补入/尾 pair/双单元/flush、
front 的 flat/provoking/swap 与 raster signed23 预加，未发现 RTL 问题；该结论
限于静态源代码审查。C05 以完整功能候选一起送 Windows PDS，保持 C03-B 的
器件、约束和固定布局参数，回收新旧路径族、扇出、资源和四角时序后决定是否采用。
