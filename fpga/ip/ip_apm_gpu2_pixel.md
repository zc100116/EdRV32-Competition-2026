# GPU v2 两 lane 像素算术 APM 探针

基础算术提交：`8e10e46ad`。顶层 `edrv32_fpga_probe_gpu2_pixel_top`，
源列表 `rtl/filelists/gpu2_probe_pixel.f`，220 MHz 约束为 4.545 ns。
每 lane 独立例化 env、fog/coverage、blend、tests 和 logic；它们是并列被测路径，
不包含 tile RAM、RMW 调度或两个纹理阶段之间的反馈调度。

## IP 与固定配置

仅复用 `rtl/tech/edrv32_apm_gpu2_setup_head.v`，不需要 IP Compiler 生成任何 IP。
PDS 工程选 PG2L200H-6/FBB676，保留器件库 `GTP_APM_E2`；导入脚本定义 `FPGA_MODE`。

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

## 观察边界和报告

每 lane 七个独立 32 位 LFSR 产生本地输入，合法枚举转换也先寄存；各 DUT 输出端口
逐口、完整位宽寄存，再以两级寄存 XOR 折叠为单管脚 fold_o。观察 FF 带 keep/syn_preserve，
防止折叠逻辑越过 DUT 输出边界。不要给算术路径设 false path 或 multicycle。
报告应分别列顶层总量与各 lane 的 u_env/u_fog/u_blend/u_tests/u_logic 层次量；
顶层另含激励和观察 FF，不能把总量直接当作像素核心资源。
本探针预期 32 APM、0 DRM；实际 LUT/FF/APM/DRM、最差普通 LUT 与进位级数、
220 MHz WNS/路径原文均由 PDS 回传。裸 Yosys LUT4 仅是代理，不代替 PDS 结果。
