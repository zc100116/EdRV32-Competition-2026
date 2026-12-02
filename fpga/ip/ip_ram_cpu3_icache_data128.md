# ip_ram_cpu3_icache_data128

| 项 | 设置 |
|---|---|
| IP Compiler | Memory → DRM → Simple Dual Port RAM |
| Module Name | `ip_ram_cpu3_icache_data128` |
| 包装 | `rtl/tech/edrv32_ram_cpu3_icache_data128.v` |
| 器件 | PG2L200H-6 |
| 使用者/实例数 | W3 I$ 数据，每路 1 个，共 2；每项一个 16 字节取指组 |
| Write/Read Width | 128 / 128 |
| Write/Read Depth | 1024 / 1024（地址 10 位） |
| 时钟 | 同一个 clk_sys，上升沿，同步整字写 |
| Byte Enable | 关闭 |
| Read Address Register | 同步读，一拍延迟 |
| Read Clock Enable | 开启；为0时输出保持 |
| Output Register | 关闭 |
| Read During Write | 无此选项；同沿同址读写的读数据不确定（UG040002 4.5），设计不依赖 |
| Reset | wr_rst/rd_rst 高有效，包装接0；不复位存储 |
| 初始化 | 无初始化文件；内容与输出不复位。 |

端口名必须与包装中的命名连接相同：`wr_clk`、`wr_en`、`wr_addr[9:0]`、
`wr_data[127:0]`、`rd_clk`、`rd_addr[9:0]`、`rd_data[127:0]`，
另有 `wr_rst`、`rd_rst`、`rd_clk_en`，时钟/使能/复位均1位。
在 PDS 工程内创建 IP，填写上述模块名，按表设置后 Generate；生成文件保留在工程内。
预计占用 8 个 DRM18K（1024×18 模式，与原 2048×64 相同）。
生成后回传端口声明、选项截图与资源报告；端口不同由协调者修订包装连接，不改生成文件。
