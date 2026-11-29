# GPU v2 命令/像素包 RTL

- P包与真实三包纹理三角形冒烟完成；G/T均使用已提交RTL，未修改对方文件。
- 依据：gpu-v2-spec v0.33、冻结接口4.1–4.7；像素APM上限按协调者批准为32。
- 提交：算术`8e10e46ad`、env单写点`687149b0a`、blend寄存`2baca224c`、回归列表`68bc6fa70`。
- tile/RMW`d8210e462`、像素路径`9ae7acc4b`、探针`778724c47`、第三/四轮`63d8937e8`/`5b875edc6`。
- 控制/寄存器/仲裁`95b1d0686`、五读源`253c03a55`、目标DMA`a1e43c8e8`、后端`98adf56b7`。
- 整P包/模型比较`04f92067e`、GPU顶层/正式文件列表`89c763f29`；P探针`214bb27f5`、入口修复`12582c2f6`、env/capture`2f57b8de5`、命令余项`76f20942c`、通用keep`65859ebe5`；本提交集成冒烟。

## 单元结构、接口与Yosys参考

- `python3 verif/block/gpu2_cmdpix/resources.py`；SIM_MODE、默认16/16、Yosys 0.67+94，native APM/RAM黑盒、LUT6映射。
- 下表为LUT/FF/APM/DRM及最深裸级数L；父模块包含子模块，不可相加；LRAM另计，裸级数含进位链展开。

| 单元（省略edrv32_gpu2_） | 包内接口/结构 | LUT/FF/APM/DRM | L |
|---|---|---|---:|
| pix_compare | 24位无符号比较，8函数 | 31/0/0/0 | 5 |
| pix_stencil | 8位模板值/掩码，6操作 | 45/0/0/0 | 3 |
| pix_logic | native C逻辑，16函数 | 32/0/0/0 | 1 |
| pix_tests | alpha→S→D测试，S三路径 | 132/0/0/0 | 7 |
| pix_env_args | RGBA8→三参数/函数/scale | 344/0/0/0 | 4 |
| pix_env_config | 状态→selector/invert/function | 24/0/0/0 | 2 |
| pix_env_pick | 16位RGB/A候选→三参数 | 98/0/0/0 | 2 |
| pix_env_math | 三参数→RGBA8；bias移base0，10沿/II1 | 980/815/4/0 | 10 |
| pix_env | 单lane env封装，4 APM | 1340/799/4/0 | 10 |
| pix_fog | Q12雾/coverage→RGBA8，5沿 | 124/149/4/0 | 4 |
| pix_blend | 两积完整相加后一次量化，9沿 | 939/630/8/0 | 7 |
| pix_buffer | 2048对native C/D/S，x奇偶bank | 0/0/0/5 | 0 |
| pix_rmw | 2项输入FIFO/11项同字冒险，12沿 | 1566/1448/12/0 | 7 |
| pix_color | 共享env0→env1→雾，32 metadata信用 | 3468/2447/16/0 | 10 |
| pix_path | 片元/state→buffer；quiet维护口 | 4982/3895/28/5 | 10 |
| pix_address | base/pitch/xy→地址，三路并行移位加 | 144/62/0/0 | 12 |
| pix_row | 32对一行native C/D/S缓存 | 0/0/0/0 | 0 |
| pix_dma | start/store/desc/xy→维护口/AXI256 | 1591/812/0/0 | 12 |
| pix_stream | 2项head/tail；clear_begin/end+RGBA32/Z24复用head | 325/624/0/0 | 2 |
| pix_backend | token→行优先tile job/状态/clear/load/store | 7181/5954/28/5 | 13 |
| cmd_regs | APB setup预译码CTRL→寄存器/IRQ/PERF | 1258/786/0/0 | 8 |
| cmd_control | 两列表/两槽/4token；16×16局部包捕获/FENCE像素quiet寄存 | 394/598/0/0 | 6 |
| bus_arb | 5读源/2读ID RR；单写burst至B后RR | 1106/1395/0/0 | 4 |
| cmdpix | P包连接，3个区域复位副本 | 9788/8716/28/5 | 14 |

- 顶层只连接冻结G/T/P接口；G/T各1个区域复位FF；P同步SOFT_RST只清控制/公开寄存器，不复位数据RAM。
- 默认P总分配9850 LUT/9950 FF/32 APM/5 DRM；代理总量见cmdpix行，3×16×32+13×32×32 LRAM共14848位（232 LUT64等效）。
- 分配对照：command 650/700、regs 1000/1000、pixel 4400/4600、target 500/650、DMA 2800/2100、unpack 500/900。
- 代理regs LUT比子额多256，首轮PDS为840/770在子额内；pixel/target代理不能替代PDS映射。DMA扣3份address后加arb约2265 LUT/2021 FF；真实分项按PDS。
- 全P RAM→捕获最深2级；APM输入≤4裸级（env自身0），跨lane选择路径0；RMW metadata写端仍有5–6级可选优化。
- 卡117R2的mem_doreg/DOLQ输出网名为captured_tex1_r，是已有capture FF被打包进LUTRAM；原异步RAM→capture仅接线，通用keep保留该边界。
- [卡117第二轮](2026-11-30-timing-gpu2-cmdpix-probe.md#第二轮片元流-fifo-固定-headclear-入口dma-地址步进)：12582c2f6，202.1MHz（首轮185.8）、P本体7658 LUT/8693 FF，430 LUT差额基本收回。
- 28 APM=env8+雾/coverage8+RGB565 blend12；完整RGBA8为32；tile DRM随C/D=16/16、16/24、32/16、32/24为5/6/7/8。
- 总线按事务轮转；同源读保持顺序，读AR/R和写AW/W/B独立；R/W各2拍缓冲，错误集中上报ERR2并排空已接收事务。
- FIFO去read_r读mux；clear后继留tail、空head装clear值，恢复沿取回后继；ROI提前1对，状态/clear操作在已有quiet边界寄存。
- DMA行步进寄存后在已有ROW周期更新origin；ADD_SIGNED的−128移入既有base0对齐级，不增拍；env仍10沿、II1。
- 资源：未改单元沿用resources_final/round2.log，本轮八单元见`build/grp/resources_margin.log`；均在build/grp/，真实新PPA待整GPU测。
- APB→head是实际SOFT_RST控制路径；CTRL位已在原setup沿预译码，保持access沿复位。通用keep保留16个本地使能各驱16位，解决response_head/R-valid→256位packet CE路径。
- `python3 verif/block/gpu2_cmdpix/check_probe.py`：4.545ns探针、本体同为28 APM/5 tile18/3 queue16×32/13 pixel32×32；FENCE像素quiet先寄存，其他条件仍实时检查。
- 探针代理10056 LUT6/10909 FF，较P本体+268 LUT/+2193 FF；探针keep保留全部观察；日志`build/grp/check_probe_margin.log`与`build/grp/cmdpix_probe/`。

## 验证与实测吞吐

- 仿真在独立目录，Verilator 5.051，`--binary --timing -j 1`；模型只读，LIST_READY采用模型修复b207d5d52。
- `python3 verif/block/gpu2_cmdpix/run.py`六组均通过；本轮重跑control/regs/package/env及check，日志`build/grp/*_margin.log`，未改DMA沿用round2。
- `run_package.py`：1039完成检查点、8977片元项、23414寄存器/17040 PERF/1064 IRQ比较，目标C/D/S含padding逐字节PASS。
- 独立仲裁用例120读/760拍、36写：双ID交错、背压保持、WSTRB、响应归属与非OKAY均PASS。
- 覆盖全部opcode、双列表按序/忽略第三门铃、双槽并行/同槽停译码、4项队列反压、FENCE/失效、ERR1、三种非OKAY R/B、ABORT/SOFT_RST。
- G替身逐字比较命令并延迟发布READY；T替身按冻结流输出模型片元；APB期望来自Gpu模型，PERF来自独立总线/事件适配器。
- 总线故障适配器只向无AXI时序接口的功能模型注入ERR2状态；未改Python/C模型；模型修复由协调者提交。
- `run_backend.py`：1028帧+4失效、1616状态/1036clear，四格式目标字节PASS；`run_dma.py`：四物理/九运行时、612例/46422对PASS。
- 覆盖COMBINE RGB8/alpha6/source4/operand4、72合法BlendFunc/SATURATE、16 logic、8比较、模板三路径、全部clear色mask×分段loadmask。
- DMA覆盖奇宽/边缘tile、所有load/store mask、64B基址/32B pitch、4KiB分段、AR/AW/B挂起ABORT及最终B前不得完成。
- `python3 verif/unit/gpu2_pix_env/run.py {env,fog,blend,ops}`分别10432/3584/9728/24576项PASS。
- `python3 verif/unit/gpu2_pix_rmw/run.py`：13824对PASS；`python3 verif/unit/gpu2_pix_path/run.py`：98595记录/30528对PASS。
- 实测512对不同地址：RMW写回跨度512拍、首次12拍；完整单纹理跨度512拍、首次29拍，均2pixel/拍。
- 双env共享池跨度1018拍，1024/1018=1.005894pixel/拍，首次40拍；整P四格式输入/输出均2pixel/拍，非DDR/G/T端到端帧率。
- `python3 verif/block/gpu2_cmdpix/check.py`：本轮P默认/全格式及顶层lint -Wall 0告警、SCC=0；25文件风格0告警；`check_margin.log`。
- 通用keep检查：`resources.py pix_color cmd_control`及`check_lanes.py`确认141位/lane无合并、跨lane路径0；本轮见resources_keep/check_keep.log。

## 真实三包冒烟与未做项

- `python3 verif/block/gpu2_cmdpix/run_smoke.py`：已提交RTL 5d85a5f32，32×32/单三角形/2×2 RGBA纹理，120像素/3色，5120B目标+256B几何/bin、88寄存器/64PERF/4IRQ均PASS；帧8926拍、列表8929拍、最后目标B8921拍。
- MAX_TEXTURE_SIZE/TEXTURE_CACHE_KIB逐层连通已核对，真实顶层-Wall 0警告；静态排程LOAD color首context等待12；CAPS按16/16为0x20；日志build/grp/gpu_smoke{,_run}.log。新PPA与整帧系统验证待协调者/独立worker，不另发卡。
