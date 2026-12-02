# ip_ram_cpu2_cache_word_bank

| 项 | 设置 |
|---|---|
| IP Compiler | Memory → DRM → Simple Dual Port RAM |
| Module Name | `ip_ram_cpu2_cache_word_bank` |
| 包装 | `rtl/tech/edrv32_ram_cpu2_cache_word_bank.v` |
| 器件 | PG2L200H-6 |
| 用途 | 双发射 D$ 数据：每路按 addr[3:2] 分 4 个字 bank（cpu-v2-spec 3.7，M03） |
| 使用者/实例数 | 双发射 D$×8（2 路 × 4 bank）；单发射不用 |
| Write/Read Width | 32 / 32 |
| Write/Read Depth | 1024 / 1024（地址 10 位 = {set[8:0], addr[4]}） |
| 时钟 | 同一个 clk_sys，上升沿，同步写 |
| Byte Enable | 开启，4 位（每 8 位数据一位），端口 `wr_byte_en` |
| Read Address Register | 同步读，一拍延迟 |
| Read Clock Enable | 开启；为0时输出保持 |
| Output Register | 关闭 |
| Read During Write | DRM Simple Dual Port RAM 1.10 无此选项，库固定 WRITE_MODE=NORMAL_WRITE。写口与读口同沿同址时读出值未定义（UG040002 V1.2 4.5 禁止这种读写；卡 136 中厂商模型返回新值），使用方不得使用这次读出值；行为模型返回错误数据（cpu-v2-spec 3.10、cpu-v2-testplan 第 2 节） |
| Reset | wr_rst/rd_rst 高有效，包装接0；不复位存储 |
| 初始化 | 无初始化文件；内容与输出不复位。 |

端口名必须与包装中的命名连接相同：`wr_clk`、`wr_en`、`wr_addr[9:0]`、
`wr_data[31:0]`、`wr_byte_en[3:0]`、`rd_clk`、`rd_addr[9:0]`、`rd_data[31:0]`，
另有 `wr_rst`、`rd_rst`、`rd_clk_en`，时钟/使能/复位均1位。
在 PDS 工程内创建 IP，填写上述模块名，按表设置后 Generate；生成文件保留在工程内。
生成后回传端口声明、选项截图与资源报告；端口不同由协调者修订包装连接，不改生成文件。
