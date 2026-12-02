# ip_ram_cpu2_tage

| 项 | 设置 |
|---|---|
| IP Compiler | Memory → DRM → Simple Dual Port RAM |
| Module Name | `ip_ram_cpu2_tage` |
| 包装 | `rtl/tech/edrv32_ram_cpu2_tage.v` |
| 器件 | PG2L200H-6 |
| 使用者/实例数 | 四表奇偶预测bank，共8 |
| Write/Read Width | 16 / 16 |
| Write/Read Depth | 512 / 512（地址 9 位；包装只用低 256 项，最高地址位接 0。18K DRM 的 SDP 要求地址宽度 9–20 位，卡 115 第 2 轮 IPSpecCheck 04030101） |
| 时钟 | 同一个 clk_sys，上升沿，同步整字写 |
| Byte Enable | 关闭 |
| Read Address Register | 同步读，一拍延迟 |
| Read Clock Enable | 开启；为0时输出保持 |
| Output Register | 关闭 |
| Read During Write | DRM Simple Dual Port RAM 1.10 无此选项，库固定 WRITE_MODE=NORMAL_WRITE。写口与读口同沿同址时读出值未定义（UG040002 V1.2 4.5 禁止这种读写；卡 136 中厂商模型返回新值），使用方不得使用这次读出值；行为模型返回错误数据（cpu-v2-spec 3.10、cpu-v2-testplan 第 2 节） |
| Reset | wr_rst/rd_rst 高有效，包装接0；不复位存储 |
| 初始化 | HEX 初始化文件 `ip_ram_cpu2_tage.dat`，512 行，每行 `0000`。 |

端口名必须与包装中的命名连接相同：`wr_clk`、`wr_en`、`wr_addr[8:0]`、
`wr_data[15:0]`、`rd_clk`、`rd_addr[8:0]`、`rd_data[15:0]`，
另有 `wr_rst`、`rd_rst`、`rd_clk_en`，时钟/使能/复位均1位。
在 PDS 工程内创建 IP，填写上述模块名，按表设置后 Generate；生成文件保留在工程内。
生成后回传端口声明、选项截图与资源报告；端口不同由协调者修订包装连接，不改生成文件。

生成初始化文件：`python -c "open('ip_ram_cpu2_tage.dat','w').write('0000\n' * 512)"`。
