# ip_lutram_gpu2_tile_256x20

| 项 | 固定设置 |
|---|---|
| 依据 / 器件 | gpu-v2-spec 2.8；PG2L200H |
| 类型 | Distributed Simple Dual Port RAM，256×20，地址8位 |
| 模块 / 包装 | `ip_lutram_gpu2_tile_256x20` / `rtl/tech/edrv32_ram_gpu2_tile_256x20.v` |
| 使用者 | T纹理cache，valid/layout/tag；每lookup口独立副本 |
| 时钟 | 两端clk_gpu；整字写，不启用字节掩码 |
| 读 | IP组合读、无输出寄存；包装一级读寄存，总1拍，禁读保持 |
| 复位 / 初始化 | 内容和输出不复位，不使用初值；cache清除状态机逐set写入无效控制字 |

端口`wr_clk/rd_clk/rst`接clk_gpu/clk_gpu/0；`wr_en/wr_addr[7:0]/wr_data[19:0]`，
`rd_addr[7:0]/rd_data[19:0]`；配置沿用`ip_lutram_gpu2_setup92`。
同址写/读由外部寄存器采到旧值，使用者按该时序安排状态机，不添加新值旁路。
Windows厂商模型核对1拍读、同址旧值、禁读保持，PDS记录真实LUTRAM用量。
