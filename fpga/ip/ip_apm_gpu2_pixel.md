# GPU v2 两 lane 完整像素通路探针

基础算术提交：`8e10e46ad`；blend APM 输入寄存为 `2baca224c`。
顶层 `edrv32_fpga_probe_gpu2_pixel_top`，
源列表 `rtl/filelists/gpu2_probe_pixel.f`，220 MHz 约束为 4.545 ns。
当前为 `片元对→共享 env0/env1→fog/coverage→tile RAM 读改写` 完整路径，
包含 32 信用 metadata、双纹理反馈、11 项 RMW 地址冒险比较和 native C/D/S tile 缓冲。
不包含命令/APB/AXI、DDR load/store 或几何/纹理采样器；输入已经是过滤后的 RGBA8。
默认 COLOR_BITS/DEPTH_BITS=16/16，另外支持 16/24、32/16、32/24 构建。

## IP 与固定配置

乘法复用 `rtl/tech/edrv32_apm_gpu2_setup_head.v`，无需生成乘法 IP。
PDS 工程选 PG2L200H-6/FBB676，保留器件库 `GTP_APM_E2`；导入脚本定义 `FPGA_MODE`。

另需在工程中生成或复用以下三种 RAM IP，创建选项和端口见各自说明：

| IP | 默认实例数 | 用途与说明 |
|---|---:|---|
| ip_ram_gpu2_queue | 3 | RMW metadata 16×32，[说明](ip_ram_gpu2_queue.md)；其他 C/D 构建为4/4/5份 |
| ip_ram_gpu2_tile18 | 5 | tile 2048×18，[说明](ip_ram_gpu2_tile18.md)；其他 C/D 构建为6/7/8份 |
| ip_lutram_gpu2_pixel32 | 10 | 前端 metadata/result 32×32，[说明](ip_lutram_gpu2_pixel32.md) |

| 配置 | 值 |
|---|---|
| GRS_EN / ASYNC_RST | FALSE / 0 |
| USE_POSTADD / USE_PREADD / USE_SIMD | 1 / 0 / 0 |
| X_REG / Y_REG / MULT_REG / P_REG / CPO_REG | 均为 1 |
| MODEY / MODEIN / MODEZ | 001 / 00010 / 0 |
| X / Y | `{5'b0,x_i[24:0]}` / `y_i[17:0]`，原生 signed25×signed18 |
| Z / CPI / CXI / CXBI / XB / CIN | 0；不使用级联输入 |
| 全部 CE / RST | enable_i（探针为 1）/ 0 |
| 观察输出 | P；CPO 不使用，其他输出不连接 |
| 延迟、初始化 | X/Y→MULT→P 三个采样沿，II1；无初始化、数据无复位 |

SIM_MODE 行为模型同样为三沿有符号完整积；不把 APM 内部寄存器算作 CLM FF。
输入补符号/补零后用同一原生包装，不引入 LUT 乘法替代路径。

| 算术 | 每 lane APM | 两 lane APM | 单元延迟 |
|---|---:|---:|---:|
| env/COMBINE | 4 | 8 | 9 沿 |
| fog RGB | 3 | 6 | 与 coverage 合计 5 沿 |
| coverage alpha | 1 | 2 | 同上 |
| BlendFunc | 8 | 16 | 9 沿（卡 116 后因子选择提前寄存） |
| tests、stencil、logic | 0 | 0 | 组合 |
| 合计 | 16 | 32 | 各路径 II1 |

上表为完整 RGBA8 路径的逻辑例化数。默认 RGB565 构建不存目标 alpha，综合可剪去
blend alpha 的两乘积（每 lane 2 APM）；实际 APM 数按 PDS 报告。协调者确认完整功能分配上限32；
默认格式卡116第二轮实测28，在额度内。

env 的参数选择与九沿算术拆为 `pix_env_args` / `pix_env_math`，原 `pix_env` 是单 lane 包装。
双阶段反馈在原 metadata 捕获沿提前形成三个 UNORM8 参数，捕获192位参数替代128位
PRIMARY/TEX1（增加64个数据FF）；每个通道三个选择FF（共24个）控制参数字节的末级选择。
每个选择FF驱动8个数据位，arg0另驱动8个预译码运算选择位；三路decode叶各驱动8个选择FF。
两级保留的三输入分组保证 metadata RAM 数据→捕获不穿过格式/模式译码。
不加采样沿、不改变II；原有metadata存储容量、APM数和tile DRM数不变。

## 观察边界和报告

14 个独立 32 位 LFSR 产生输入；每个 epoch 先逐对初始化完整 tile，再捕获一份合法像素状态，
保持状态不变，接受 64 对片元，等待整条路径 quiet 后逐对读回整个 tile，再开始下个 epoch。
纹理 base format 展开、Q12 雾因子和非零 coverage 先寄存，再送入像素路径。
源只在 ready 边沿发出 valid，不保留未接收的负载；不会改变被反压期间的有效负载。
全部 C/D/S 读回和 ready/quiet/passed 端口逐口完整寄存，再两级寄存 XOR 折叠至 fold_o；
观察 FF 带 keep/syn_preserve。不要给算术路径设 false path 或 multicycle。
报告分别列 u_path.u_color、u_path.u_rmw、u_path.u_buffer，以及内部各 lane 的
u_env/u_fog/u_blend/u_tests/u_logic；顶层另含激励、状态 epoch 控制和观察逻辑。
默认 5 DRM，逻辑例化最多 32 APM（窄目标可剪枝）；实际 LUT/FF/APM/DRM、最差普通 LUT 与进位级数、
220 MHz WNS/路径原文均由 PDS 回传。裸 Yosys LUT4 仅是代理，不代替 PDS 结果。

验证入口 `python3 verif/unit/gpu2_pix_path/run.py`：四种物理布局、九种运行时格式组合，
对 Python env/pixel 模型逐值检查 C/D/S，包括状态 drain、同字冒险、单 lane、掩码和 ABORT。
512 对不同地址的实测：单纹理/无纹理 2 pixel/拍、首次接收到写回 28 拍；
双纹理共享 env 池，512 对写回跨度 1022 拍、首次 38 拍。
`python3 verif/unit/gpu2_pix_env/check_loops.py` 对完整探针及实际 SIM_MODE RAM/APM 行为
展开后检查组合 SCC；厂商 constant-probe 告警是否仍出现，由本轮原生 PDS 报告确认。
