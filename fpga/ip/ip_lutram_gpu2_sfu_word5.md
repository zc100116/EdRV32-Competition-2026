# ip_lutram_gpu2_sfu_word5

PDS IP Compiler → Memory → Distributed Simple Dual Port RAM；Module Name为
`ip_lutram_gpu2_sfu_word5`，固定32×5，地址5位，上升沿整字写，异步读。
无初始化、数据/内容复位、byte enable或读输出寄存器；端口 `wr_clk`/`rd_clk`接clk_gpu，
`rst`接0，`wr_en`为注册使能，`wr_addr[4:0]`、`rd_addr[4:0]`、
`wr_data[4:0]`、`rd_data[4:0]`。
包装 `edrv32_ram_gpu2_sfu_word5`，旧SFU metadata/返回队列曾共用4份；
2026-11-30 caller-tag改为15位回显之后，当前G/SFU不再例化本IP，几何保持原32×5。
现用逻辑metadata16位、caller-tag15位及返回队列47位均组合现有32×16 IP，
见 [word16说明](ip_lutram_gpu2_sfu_word16.md)。旧PDS工程可保留本IP，但当前探针不使用。
生成物留本地PDS工程；Windows验证异步读、端口及实际LUTRAM/CLMS占用后回传。
