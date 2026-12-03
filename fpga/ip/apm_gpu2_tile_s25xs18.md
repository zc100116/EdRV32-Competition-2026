# Tile signed25×signed18 APM

- 包装：`rtl/tech/edrv32_apm_gpu2_tile_s25xs18.v`，T 透视（倒数两次乘法、s·w、t·w）使用。
- 依据：gpu-v2-spec 2.6 第 9 条；操作数为 18 位幅值（≤2^18−1）与 17 位种子或幅值差。
- 使用 `GTP_APM_E2` 原语，不需要 IP Compiler 生成模块；PDS 工程导入包装即可。
- X 为 signed25（高 5 位补 0 接入 30 位 X 口）；Y 为 signed18；完整积低 43 位。
- 配置与 `apm_gpu2_geom_s18xs18.md` 相同：X_REG=1、Y_REG=1、MULT_REG=1、P_REG=0、CPO_REG=0，
  USE_POSTADD=0、USE_PREADD=0、USE_SIMD=0、GRS_EN=FALSE、ASYNC_RST=0；MODEY=001、MODEZ=0000、
  MODEIN=00010，Z/CPI/CIN 全 0，所有 CE 接 enable，全部复位端口接 0。
- 两拍延迟（输入寄存、乘法寄存），与行为模型相同。PDS 探针核对 25 位 X 符号处理与每实例 1 APM。
