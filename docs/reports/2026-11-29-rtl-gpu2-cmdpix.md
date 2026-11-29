# GPU v2 命令/像素包 RTL（开发中）

- 状态：像素逐值回归、命令/寄存器/AXI仲裁边界测试完成；DDR 调度和整 GPU 集成尚未完成。
- 依据：gpu-v2-spec 的像素/目标格式条款、冻结包接口 4.1–4.7、gpu2_common。
- 算术：`8e10e46ad`；env 单写点 `687149b0a`；blend 输入寄存 `2baca224c`。
- 回归文件列表修正 `68bc6fa70`；tile/RMW `d8210e462`；完整像素路径 `9ae7acc4b`。
- 命令/寄存器/仲裁`95b1d0686`（五读源`253c03a55`）；第四轮像素时序修复`5b875edc6`；目标DMA`a1e43c8e8`；调度/clear为本提交。
- 完整 PDS 探针 `778724c47`；`63d8937e8` 为第三轮输入；本次按协调者允许将env加1拍、注册状态选择。

## 已实现结构与包内接口

| 单元 | 数据与控制 | 结构 |
|---|---|---|
| pix_env | 单 lane RGBA8、enable/base/mode/constant/combine、valid | 4 APM、10 沿、II1 |
| pix_fog | RGBA8、Q12 f、fog RGB、coverage、valid | 3 fog+1 coverage APM、5 沿、II1 |
| pix_blend | RGBA8 source、native destination、两个因子、格式、valid | 完整两积和；因子/操作数先寄存；9 沿、II1 |
| pix_tests/logic | alpha/depth/stencil 状态与旧值、native C | 8 比较函数、6 模板操作、16 logic、mask |
| pix_color | 两槽原始片元→两槽 post-color valid/ready | 共享 env0/env1 反馈，保留 PRIMARY；32 metadata 信用 |
| pix_rmw | post-color、depth、pair address、lane valid→RAM 读写 | read+capture；11 项同字冒险比较；16 深 metadata RAM |
| pix_buffer | 11 位 pair 地址、两槽原生 C/D/S | x 奇偶逻辑 bank 共址；2048×18 物理列紧密拼接 |
| cmd_regs | APB setup 捕获、事件、60位PERF增量→寄存器/IRQ | 同步 SOFT_RST；事件优先W1C |
| cmd_control | 命令读口、G命令流、工作token→两列表/两槽状态 | 4项token；按提交顺序退休；ABORT排空 |
| bus_arb | G/T/P读写口→单个AXI256主口 | 两读ID、五读源RR；单写事务RR；R/W各2拍缓冲 |
| pix_dma/address/row | 稳定目标描述符/坐标、启动方向→tile维护口/AXI读写 | 三路并行移位加地址；一行native缓存；4KiB拆分 |
| pix_backend/stream | 4项工作token→tile任务；2项片元包→状态/clear DMA/像素路径 | 行优先调度，状态beat1预译码，clear按scissor逐对RMW |
| pix_path | 片元/状态输入、load/store maintenance 端口、quiet/passed | 状态和 maintenance 只在 quiet 边界切换 |

- pair 地址为 `{y[5:0],x[5:1]}`；无效 lane 的 C/D/S 保留，重复同字等待最后 RAM 写沿。
- 前端 env/header/result 分组独立读 RAM，共10份32×32，无完整 metadata 读副本。
- env_config/pick/math 分离：每lane/通道注册状态profile；恢复原始PRIMARY/TEX1捕获及单份参数选择。
- x/y/base先寄存再进APM，env9→10沿，II1不变；state_update后首片元最多反压1拍，探针PREPARE吸收。
- env/fog 的 ABORT flush 清 valid；数据、RAM 和算术寄存器不复位。
- C/D=16/16、16/24、32/16、32/24 分别使用5/6/7/8个 tile DRM 列。
- 32信用为片元在途存储；4项像素命令token独立保存列表/槽/类型，帧payload在槽内保持不变。
- PERF6/7分别计读/写等待：AR阻塞或有读ID等待R且R口可接收；AW/W阻塞或等待B；不反馈功能状态。
- 仲裁：读请求分配两ID，逐源保持顺序、按事务轮转；写单burst持有至B被对应源接收后轮转。

## 验证与吞吐

- `python3 verif/block/gpu2_cmdpix/run.py`：控制/寄存器/仲裁/目标DMA/后端五组边界测试PASS（G/目标服务替身）。
- 覆盖双列表顺序/门铃忽略/槽复用/FENCE/失效顺序/ERR1/2/ABORT/SOFT_RST、全寄存器/IRQ/PERF。
- 仲裁120读/760拍、36写，双ID交错/背压保持/WSTRB/非OKAY/返回归属PASS；日志`build/grp/{bus5,cmd_reset}.log`。
- `python3 verif/block/gpu2_cmdpix/run_dma.py`：四物理/九运行时，612案例、46422像素对，Target.read/write逐字节PASS。
- DMA覆盖全部load/store mask、奇数宽/边缘tile、4KiB拆分、挂起AR/AW/B时ABORT，最终B前不报完成；日志`build/grp/dma_*.log`。
- `python3 verif/block/gpu2_cmdpix/run_backend.py`：1028帧+4失效、1616状态/1036clear，完整目标字节PASS。
- 后端覆盖8/6 COMBINE函数、全部source/operand、72 BlendFunc、16 logic、8比较和模板三路径；四格式输入/输出均2pixel/拍。
- 仿真：独立目录，Verilator 5.051，`--binary --timing -j 1`；RTL lint `-Wall`、风格0告警。
- `python3 verif/unit/gpu2_pix_env/run.py env`：10432项 env/COMBINE PASS。
- 同一 runner 的 `fog`/`blend`/`ops`：3584/9728/24576项 PASS，覆盖全部合法因子/函数。
- `python3 verif/unit/gpu2_pix_rmw/run.py`：四种物理构建、九种运行时组合，检查13824对 C/D/S。
- `python3 verif/unit/gpu2_pix_path/run.py`：第四轮输入四构建/九运行时组合，98595条记录、30528对 C/D/S PASS。
- 完整路径覆盖双 env PRIMARY/PREVIOUS、单 lane、同字连写、mask、ABORT 后重启及地址2047。
- 512对不同地址且双槽有效：RMW 写回跨度512拍，2 pixel/拍，首次输入到写回12拍。
- 完整路径单纹理/无纹理：跨度512拍，2 pixel/拍，首次29拍。
- 双纹理共享池：跨度1018拍，1024/1018=1.005894 pixel/拍，首次40拍（有限窗口）。
- 吞吐来自 RTL 事件计数；目标 DDR load/store 和 G/T 采样服务时间尚未包含。
- 原始日志：`build/grp/rmw_regression.log`、`env_round4.log`、`path_round4.log`。
- `python3 verif/unit/gpu2_pix_env/check_loops.py`：完整探针含 RAM/APM 行为，check 0问题、SCC=0。

## 资源、时序与分配额

- 当前 LUT6 全单元代理：`python3 verif/block/gpu2_cmdpix/resources.py`，原始`build/grp/resources_dma.log`。
- control/regs/bus 的逐单元参考值见上述脚本；PDS分配额650/1000/2800 LUT，实际结果尚未取得。
- 第四轮输入path默认：5020 LUT6/3895 FF/28 APM/5 DRM；APM输入裸≤4级，env自身0级；跨lane选择路径0。
- 裸LUT代理包含进位链映射，不等同PDS普通LUT级数。
- 分配额：pixel 4400 LUT/4600 FF/32 APM（批准值）；target 500 LUT/650 FF/默认5 DRM。
- 卡116第二轮：3679ca1bb，4247 LUT/4246 FF/28 APM/5 DRM，WNS−1.053ns@220，估算178.6MHz。
- 扣激励约4081 LUT/3301 FF；28=env8+fog/coverage8+565 blend12，已批准32上限内，不以LUT替代。
- lane0/1 env 的1333/924 LUT包含跨lane合并的公共状态/常量；最差路径原文直接跨两lane节点。
- 第三轮4605 LUT(+358)/4382 FF、158.1MHz：color+325、未改RTL的RMW映射+32、其余+1；双路参数选择692 LUT，本次回单路。
- [卡116第四轮](2026-11-29-timing-gpu2-pixel-probe.md#第四轮env-选择预译码减法后寄存)：4416 LUT/4887 FF/28 APM/5 DRM，217MHz；内部满足220MHz，协调者接受。
- 扣激励约4250 LUT/3942 FF；比第二轮+169 LUT/+641 FF换+38.4MHz，pixel+target额度内；像素探针收尾。
- 窄目标可剪去未存储的 blend alpha 乘积；32 APM 为完整 RGBA8 功能上限，实际按 PDS。

## 尚未完成

- P包APB/命令/总线与后端的完整模型寄存器/IRQ比较、整GPU顶层接线尚未完成。
- gpu2_cmdpix/gpu2_top、两份正式 GPU 文件列表、G/T 行为替身包级比较、整 GPU 纹理三角形冒烟。
- 全P包最终资源与级数、三包实际连线冒烟尚未完成；RMW source1/depth1→metadata RAM的5–6级路径可后续压缩。
