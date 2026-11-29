# ip_lutram_gpu2_geom_word16_64

PDS IP Compiler → Memory → Distributed Simple Dual Port RAM；Module Name为
`ip_lutram_gpu2_geom_word16_64`，固定64×16，读写地址各6位，上升沿整字写、异步读。
端口`wr_clk`/`rd_clk`接clk_gpu，`rst`接0；无初始化、byte enable或输出寄存器。
包装为`rtl/tech/edrv32_ram_gpu2_geom_word16_64.v`；物理读写同址沿后读新值，写沿前仍旧值。
与旧512×16、256×16、128×16几何不同，必须生成上述新名字的IP，不能复用旧`.idf`。

cache的8字段×8列共64份，每叶64×16/64=16个原生LUTRAM，容量与原8份512×16相同。
读slot地址每列一级区域根、每字段一份6位叶；根每位8负载、叶每位16个LUTRAM地址负载。
字段选择按byte复制，8路field mux后捕获16位输出；读使能同样根/叶两拍分发，
输出在请求后第2个沿捕获，持有至下次读返回。整包在第3个沿完成消费者握手。
当前为时序收敛中间实现，写地址及写使能区域分发尚待接入，不宣称全端口扇出已通过。
