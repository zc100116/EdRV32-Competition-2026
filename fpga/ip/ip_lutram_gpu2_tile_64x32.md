# ip_lutram_gpu2_tile_64x32

| 项 | 固定设置 |
|---|---|
| 依据 / 器件 | gpu-v2-spec 2.6、2.8；PG2L200H，工程速度等级 |
| IP / 包装 | `ip_lutram_gpu2_tile_64x32` / `rtl/tech/edrv32_ram_gpu2_tile_64x32.v` |
| 类型 / 深度 / 宽度 | Distributed Simple Dual Port RAM / 64 / 32 |
| 地址 | 写、读均6位，独立地址，同clk_gpu |
| 写入 | 每沿一个整32位字，无字节掩码 |
| 读出 | IP组合读，无额外输出寄存；包装外部一级使能寄存，总1拍 |
| 初始化 / 复位 | 不初始化，不复位存储或读数据；有效性由使用者控制 |
| 使用者 | GPU v2 tile透视延迟、坐标和元数据队列 |

端口：`wr_clk/rd_clk`接clk_gpu，`rst`接0；`wr_en/wr_addr[5:0]/wr_data[31:0]`，
`rd_addr[5:0]/rd_data[31:0]`。沿用`ip_lutram_gpu2_setup92`的组合读配置。
包装的read enable只控制外部读寄存：禁读保持；同址写/读在同沿采到旧数据。
读寄存用于切断RAM组合读到使用者选择逻辑，使用者不另加统一捕获层。
Windows厂商仿真核对同时不同地址写读、同址旧数据和禁读保持，PDS回传真实LUTRAM用量。
