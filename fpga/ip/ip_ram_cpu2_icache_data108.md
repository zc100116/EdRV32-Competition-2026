# ip_ram_cpu2_icache_data108

| 项 | 设置 |
|---|---|
| IP Compiler | Memory → DRM → Simple Dual Port RAM |
| Module Name | `ip_ram_cpu2_icache_data108` |
| 包装 | `rtl/tech/edrv32_ram_cpu2_icache_data108.v` |
| 器件 | PG2L200H-6 |
| 使用者/实例数 | W1 I$×2（每路一个双字端口）；W2/D$ 不用 |
| Write/Read Width | 108 / 108 |
| Write/Read Depth | 2048 / 2048（地址 11 位） |
| 时钟 | 同一个 clk_sys，上升沿，同步整字写 |
| Byte Enable | 关闭 |
| Read Address Register | 同步读，一拍延迟 |
| Read Clock Enable | 开启；为0时输出保持 |
| Output Register | 关闭 |
| Read During Write | DRM Simple Dual Port RAM 1.10 无此选项，库固定 WRITE_MODE=NORMAL_WRITE。写口与读口同沿同址时读出值未定义（UG040002 V1.2 4.5 禁止这种读写；卡 136 中厂商模型返回新值），使用方不得使用这次读出值；行为模型返回错误数据（cpu-v2-spec 3.10、cpu-v2-testplan 第 2 节） |
| Reset | wr_rst/rd_rst 高有效，包装接0；不复位存储 |
| 初始化 | 无初始化文件；内容与输出不复位。 |

端口名必须与包装中的命名连接相同：`wr_clk`、`wr_en`、`wr_addr[10:0]`、
`wr_data[107:0]`、`rd_clk`、`rd_addr[10:0]`、`rd_data[107:0]`，
另有 `wr_rst`、`rd_rst`、`rd_clk_en`，时钟/使能/复位均1位。
在 PDS 工程内创建 IP，填写上述模块名，按表设置后 Generate；生成文件保留在工程内。
生成后回传端口声明、选项截图与资源报告；端口不同由协调者修订包装连接，不改生成文件。

数据打包：`{word1[53:0], word0[53:0]}`，每个 word 为 `{control[21:0], instr[31:0]}`；word0 对应 AXI beat 低 32 位。
填充写入时预译码；不增加读延迟，数据和预译码同沿写、同沿读。
