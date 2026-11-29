# Geometry signed18×signed18 APM

- 包装：`rtl/tech/edrv32_apm_gpu2_geom_s18xs18.v`，G 有向面积使用2实例，共2 APM。
- 依据：gpu-v2-spec v0.28 2.1/2.5；viewport 宽高≤4096，裁后差值 signed18。
- 使用 `GTP_APM_E2` 原语，不需要 IP Compiler 生成模块；PDS 工程导入包装即可。
- X 有效25位，signed18 符号扩展到25位；Y 为signed18；完整积低36位。
- X_REG=1、Y_REG=1、MULT_REG=1；P_REG=0、CPO_REG=0，USE_POSTADD=0、
  USE_PREADD=0、USE_SIMD=0、GRS_EN=FALSE、ASYNC_RST=0。
- MODEY=001、MODEZ=0000、MODEIN=00010，Z/CPI/CIN 全0，所有 CE 接 enable。
- 全部复位端口接0；输入寄存器和乘法寄存器两拍，与行为模型相同。
- 关闭 enable 时两级均保持；无初始化文件、无输出数据复位。
- PDS 探针应核对符号扩展、两使能沿延迟、CE 保持和每实例1 APM；真实时序待测。
