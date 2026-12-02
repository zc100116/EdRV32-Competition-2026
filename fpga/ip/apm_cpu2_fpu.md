# CPU v2 FPU APM 原语包装

| 项 | 固定配置 |
|---|---|
| 依据 | fpu-spec 5.2、5.3 |
| 使用者 | `edrv32_cpu2_fpu_arith32`，clk_sys，II=1；D 见“D：3 颗 APM” |
| 原语 | PDS 器件库 `GTP_APM_E2`，不需要 IP Compiler 生成 |
| 原生包装 | `rtl/tech/edrv32_apm_cpu2_head.v`、`edrv32_apm_cpu2_shift16.v` |
| 固定宽包装 | `rtl/tech/edrv32_apm_cpu2_u24xu24.v`，完整无符号 48 位积 |
| APM 数 | 2；低 16 位乘项在链头，高 8 位乘项在链尾 |
| 延迟 | 原生单元 3 个采样沿；两级乘法链 4 个采样沿：M→W 装入操作数，第 5 段使用乘积 |

CPU 包装独立于 GPU 包装。
`SIM_MODE` 分支逐级使用与原语相同的 X/Y、MULT、P/CPO 寄存边界；数据不复位。

## 原生单元配置与连接

- `GRS_EN="FALSE"`，`USE_POSTADD=1`，`USE_PREADD=0`，`USE_SIMD=0`，`ASYNC_RST=0`。
- `X_REG=Y_REG=MULT_REG=P_REG=CPO_REG=1`，head 的 X 和 Y 的 CE 分别
  连接 `load_x_i` 和 `load_y_i`（u24xu24 都接 `load_i`），其余 CE 连接 `enable_i`（u24xu24 中为常 1，D 链中两者相同）；全部 RST 接 0。
- `MODEY=3'b001`、`MODEIN=5'b00010`；head `MODEZ=0`，shift16 `MODEZ=6`。
- X 接 `{5'b0,x_i[24:0]}`，Y 接 `y_i[17:0]`；CPU significand 通过补零保持正数。
- head：`x={1'b0,a[23:0]}`，`y={2'b0,b[15:0]}`，CPI 接 0。
- tail：`x={1'b0,a_delayed[23:0]}`，`y={10'b0,b_delayed[23:16]}`，CPI 接 head CPO。
- tail 的后加项是 `CPI >>> 16`；两输入错后 1 拍，使 tail MULT 与 head CPO 同事务。
- 输出是 `{tail.P[31:0],head.P_delayed[15:0]}`，完整保留 48 位，不在乘法链内舍入。
- `Z/CXI/CXBI/XB/CIN` 接 0，`COUT/CXO/CXBO` 不连接；每级 P/CPO 均启用寄存。

FMA 有效数不做预规格化，由 M 级直接装入 head 的 X/Y。W 级停顿时 `load_i` 为 0，X/Y 和
tail 的输入寄存器保持不变；后面的寄存级每拍都更新，提交后的乘积不受停顿影响。

## 验证与复现

`python3 verif/unit/cpu2_fpu/run.py smoke F` 和 `full F` 逐位比较 MUL/FMA 的结果和 flags，
包括次正规操作数和 M、W 级停顿。

## D：3 颗 APM，分 4 拍

`edrv32_cpu2_fpu_arith64` 使用 `rtl/tech/edrv32_apm_cpu2_u53xu14.v`。它包含三颗
互不级联的 head，分别计算 `a[23:0]`、`a[47:24]`、`a[52:48]` 乘以 14 位乘数，输出
`p0_o[37:0]`、`p1_o[37:0]`、`p2_o[18:0]`；CPI 接 0，CPO 不使用。`load_a_i` 连接三颗的
X CE，`load_b_i` 连接 Y CE，其余 CE 为常 1。

- 乘数从低到高分 4 段，每段 14 位。M→W 时装入 X 和第一段 Y；提交后每拍换一段 Y，
  X 保持。W 级停顿时 X 和第一段 Y 都不变。
- 每段 3 个采样沿（X/Y、MULT、P）。三个积合成 67 位的一行，再把上一行右移 14 位后
  累加；移出的 42 位低位全部保留，第 9 段得到完整的 106 位积。
- 两条 D 的 MUL/FMA 至少相隔 4 拍，由 E 级等待保证。

单元测试：`python3 verif/unit/cpu2_fpu/run.py smoke FD`。
