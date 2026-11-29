# ip_lutram_gpu2_sfu_word16

PDS IP Compiler → Memory → Distributed Simple Dual Port RAM；Module Name为
`ip_lutram_gpu2_sfu_word16`，固定32×16，地址5位，上升沿整字写，异步读。
无初始化、数据/内容复位、byte enable或读输出寄存器；端口 `wr_clk`/`rd_clk`接clk_gpu，
`rst`接0，`wr_en`为注册使能，`wr_addr[4:0]`、`rd_addr[4:0]`、
`wr_data[15:0]`、`rd_data[15:0]`。
包装 `edrv32_ram_gpu2_sfu_word16`，metadata 2份、caller-tag 2份、返回队列6份，
共10份；scratch另用28份，见Geometry SFU32说明。物理IP仍是原32×16，名称/端口/几何不变。
逻辑metadata由21位减到16位；caller-tag RAM保存15位回显tag及一个零padding，
由寄存complete_id提前读，原scale_tag边沿捕获。返回队列由37位变47位，
用16+16+15（第三个word16最高位写零且不用）。这些都是逻辑组合包装，不是独立vendor IP。
每个队列region有独立的5位读写地址和写使能寄存副本，地址驱动最多8个LUTRAM负载，
每叶最多16个写使能负载。下一项预取/队首寄存保持56/79/102/91拍、II4和背压语义。
生成物留本地PDS工程；Windows验证异步读、端口及实际LUTRAM/CLMS占用后回传。
