# T signed18×signed18 APM（只有乘法寄存器）

- 包装：`rtl/tech/edrv32_apm_gpu2_tile_s18xs18_m.v`，纹理地址线性布局行乘积使用2实例（`u_row_a`、`u_row_b`），共2 APM。
- 依据：gpu-v2-spec 2.11 线性存储纹理；操作数由 A2 级触发器直接驱动（卡 175：输入寄存器在 APM 内、前面接 9 级坐标换算，−0.164 ns）。
- 使用 `GTP_APM_E2` 原语，不需要 IP Compiler 生成模块；PDS 工程导入包装即可。
- X 有效25位，signed18 符号扩展到25位；Y 为signed18；完整积低36位。
- X_REG=0、Y_REG=0、MULT_REG=1；P_REG=0、CPO_REG=0，USE_POSTADD=0、USE_PREADD=0、USE_SIMD=0、GRS_EN=FALSE、ASYNC_RST=0。
- MODEY=001、MODEZ=0000、MODEIN=00010，Z/CPI/CIN 全0，所有 CE 接 enable。
- 全部复位端口接0；一拍（乘法寄存器），与行为模型相同；关闭 enable 时保持。
- PDS 探针应核对 X/Y 引脚到乘法寄存器的路径裕量和每实例1 APM。
