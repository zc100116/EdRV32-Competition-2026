# ip_ram_gpu2_tile_data

| 项 | 固定设置 |
|---|---|
| 依据 / 器件 | gpu-v2-spec 2.8；PG2L200H |
| 类型 | True Dual Port DRM RAM，1024×32，每实例一颗DRM |
| 模块 / 包装 | `ip_ram_gpu2_tile_data` / `rtl/tech/edrv32_ram_gpu2_tile_data.v` |
| 使用者 | T纹理cache默认16实例，128/192 KiB按set分段扩展；T顶点cache另用2实例 |
| 时钟 / 使能 | A、B同clk_gpu，独立clock enable，两口均整32位写 |
| 读延迟 | 阵列读1拍；关闭额外地址/输出寄存 |
| 初始化 / 复位 | 不初始化；rst接0，内容与输出不复位 |
| Byte write enable | 关闭；所有refill为整字写 |

沿用`ip_rom_gpu2_sfu`的TDP端口形式，但允许A/B运行写入且无初始化文件。
端口`a_clk/a_rst/a_clk_en/a_wr_en/a_addr[9:0]/a_wr_data[31:0]/a_rd_data[31:0]`及同名`b_*`。
cache refill每拍写两个不同字：A为偶地址，B为其相邻奇地址；lookup时两个口均可读任意地址。
行为模型按奇偶分数组，各数组仅一个整字写入点，读出选择仍保持同一1024×32逻辑图像。
写沿的读输出不消费；cache先排空已接受lookup再覆盖victim，不依赖跨口写读碰撞模式。
顶点cache把一个128B槽的全部word映射到同bank，bank=way低位xor set低位；每bank两读口。
顶点refill占用该bank的两写口，属性行调度只读其他bank；像素/属性读取均不消费写沿读输出。
Windows核对双口同时写不同地址、后续任意双读、1拍延迟与禁读保持；PDS核实16实例为16 DRM。
