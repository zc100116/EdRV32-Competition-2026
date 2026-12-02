# ip_ram_cpu2_cache_dirty

| 项 | 设置 |
|---|---|
| IP Compiler | Memory → DRM → Simple Dual Port RAM |
| Module Name | `ip_ram_cpu2_cache_dirty` |
| 包装 | `rtl/tech/edrv32_ram_cpu2_cache_dirty.v` |
| 器件 | PG2L200H-6 |
| 用途 | D$ 每组两路的脏位：路 0 在 bit 0，路 1 在 bit 8，其余位写 0、不使用 |
| 使用者/实例数 | W1、W2 D$×1 |
| Write/Read Width | 16 / 16 |
| Write/Read Depth | 512 / 512（地址 9 位） |
| 时钟 | 同一个 clk_sys，上升沿，同步写 |
| Byte Enable | 开启，2 位（每 8 位数据一位），端口 `wr_byte_en` |
| Read Address Register | 同步读，一拍延迟 |
| Read Clock Enable | 开启；为0时输出保持 |
| Output Register | 关闭 |
| Read During Write | DRM Simple Dual Port RAM 1.10 无此选项，库固定 WRITE_MODE=NORMAL_WRITE。写口与读口同沿同址时读出值未定义（UG040002 V1.2 4.5 禁止这种读写；卡 136 中厂商模型返回新值），使用方不得使用这次读出值；行为模型返回错误数据（cpu-v2-spec 3.10、cpu-v2-testplan 第 2 节） |
| Reset | wr_rst/rd_rst 高有效，包装接0；不复位存储 |
| 初始化 | 无初始化文件；内容与输出不复位。D$ 填充时清该路脏位 |

端口名必须与包装中的命名连接相同：`wr_clk`、`wr_en`、`wr_addr[8:0]`、
`wr_data[15:0]`、`wr_byte_en[1:0]`、`rd_clk`、`rd_addr[8:0]`、`rd_data[15:0]`，
另有 `wr_rst`、`rd_rst`、`rd_clk_en`，时钟/使能/复位均1位。
在 PDS 工程内创建 IP，填写上述模块名，按表设置后 Generate；生成文件保留在工程内。
用流程脚本生成时，可以复制 `ip_ram_cpu2_cache_tag` 的 `.idf`，只改模块名、宽度（16）和字节写使能（2 位）；生成后核对端口名、位宽、深度和读延迟。
生成后回传端口声明、选项截图与资源报告；端口不同由协调者修订包装连接，不改生成文件。
