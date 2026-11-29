# ip_lutram_gpu2_geom_word16_64

PDS IP Compiler → Memory → Distributed Simple Dual Port RAM；Module Name为
`ip_lutram_gpu2_geom_word16_64`，固定64×16，读写地址各6位，上升沿整字写、异步读。
端口`wr_clk`/`rd_clk`接clk_gpu，`rst`接0；无初始化、byte enable或输出寄存器。
包装为`rtl/tech/edrv32_ram_gpu2_geom_word16_64.v`；物理读写同址沿后读新值，写沿前仍旧值。
与旧512×16、256×16、128×16几何不同，必须生成上述新名字的IP，不能复用旧`.idf`。

当前clip使用4页×8列共32份，每叶16个原生LUTRAM；容量与原8份256×16相同，共512个LUTRAM。
每列8位读/写根寄存、每页6位叶寄存；根每位4个叶FF负载，叶每位16个物理LUTRAM地址负载。
读页选择在第二沿捕获，页mux与平面XYZ分量mux之后在第三沿捕获原a_r/b_r；host返回b_r并保持至ready。
写使能也经8个根和32个叶分发，数据由调用者持有至第三沿的实际写入，不额外增加128位数据队列。
原A cache的64叶实验已被两个SDP72的同步cache取代，当前不再有cache对该IP的例化。
