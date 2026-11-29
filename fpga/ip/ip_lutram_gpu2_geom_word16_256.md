# ip_lutram_gpu2_geom_word16_256

| 项 | 固定取值 |
|---|---|
| 依据 | gpu-v2-spec 2.3/2.4，G-RG |
| 器件 | PG2L200H-6 |
| 创建入口 | PDS IP Compiler → Memory → Distributed RAM → Simple Dual Port RAM |
| Module Name | `ip_lutram_gpu2_geom_word16_256` |
| 包装 | `rtl/tech/edrv32_ram_gpu2_geom_word16_256.v` |
| Write/Read Width | 16/16 |
| Write/Read Depth | 256/256，地址8位 |
| 时钟 | Common clock，clk_gpu，上升沿同步整字写 |
| Byte Enable | 关闭 |
| Read Address Register / Read Clock Enable / Output Register | 全部关闭，异步读0拍 |
| Read During Write | 沿前旧字，沿后新字 |
| Reset | rst 接0，不复位内容或输出 |
| Initialization | None，无初始化文件 |
| 使用者 | G包字段存储，多个读口用相同写入的独立副本 |

端口：`wr_clk`、`rd_clk`、`rst`、`wr_en` 为1位输入，
`wr_addr[7:0]`、`rd_addr[7:0]`、`wr_data[15:0]` 为输入，`rd_data[15:0]` 为输出。
按表逐项设置后 Generate，生成文件留在 Windows 工程内，不入库。
没有额外输出寄存器，关闭写使能时内容保持；读地址变化后输出对应字。
