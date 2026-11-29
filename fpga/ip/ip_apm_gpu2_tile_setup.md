# GPU v2 tile setup APM pool（G2-08 A）

固定目标 PG2L200H；速度等级沿用工程。包装为
`rtl/tech/edrv32_apm_gpu2_tile_s49xs33.v`，使用者为
`edrv32_gpu2_tile_multiply`。每池6个APM，三条两级短链，完整 signed49×signed33→signed82。

本包装组合已有 `edrv32_apm_gpu2_setup_head`、`edrv32_apm_gpu2_setup_shift16`；
APM选项、原语端口和每个低16残数捕获与
[ip_apm_gpu2_setup.md](ip_apm_gpu2_setup.md) 完全一致。
APM直接例化 `GTP_APM_E2`，不用IP Compiler生成额外乘法模块或增加输出寄存器。
不改变既有探针包装 `edrv32_apm_gpu2_setup_s49xs33`。

时钟 `clk_i`；输入 `a_i[48:0]`、`b_i[32:0]`；输出 `write_product_o[81:0]`。
输入是补码有符号整数；全积不截断。APM无数据复位，所有使能固定1，II=1。
链内 X/Y、MULT、P/CPO 的寄存选项和端口保持原创建说明中的固定值。

差别只有末级寄存位置：三个链在第4沿齐备，第5沿捕获两项合并和第三项；
`write_product_o` 为这两个第5沿寄存器的组合完整82位和。
scratch必须在第6沿直接捕获该和，禁止在和与scratch之间再加82位结果寄存器。
业务模块在第5沿后提供对应 `write_valid_o` 和指数，供第6沿scratch写入。
只以该直接RAM写接口使用本包装，不能把它当成第5沿已注册的乘法结果。

Newton用`write_q31_o[32:0]`：两个输入必须都是零扩展的unsigned32，此时符号项为0，
第5沿`sum01_r`已是完整unsigned64乘积，直接取高33位并以bit30最近舍入。
该端口同在第6沿由scratch采样；不经过末级82位加法器，不加APM或寄存器。
普通signed49×signed33操作只使用`write_product_o`，不使用Newton端口。

SIM_MODE 行为由既有两个原语包装提供，与原探针相同；新包装只搬移最终82位寄存器
到scratch写入沿，不改变完整积、六拍写入边界和原语流水对齐。
