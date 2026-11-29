# ip_rom_gpu2_tile_p18

| 项 | 固定设置 |
|---|---|
| 依据 / 器件 | gpu-v2-spec 2.6.9、7；PG2L200H |
| 入口 | IP Compiler → Memory → DRM → True Dual Port RAM，初始化只读 |
| 模块 / 包装 | `ip_rom_gpu2_tile_p18` / `rtl/tech/edrv32_rom_gpu2_tile_p18.v` |
| 数据宽度 / 深度 / 地址 | 两口均18 / 1024 / 10；物理一颗DRM |
| 时钟 / 使能 | 同clk_gpu；两口独立使能，禁读保持 |
| 输入 / 输出寄存 | 不加额外地址寄存；关闭额外输出寄存，读延迟1拍 |
| 运行写入 / 复位 | 两口wr_en、rst接0，wr_data接18位0 |
| 初始化 | HEX；`fpga/ip/gpu_recip_p18.dat`，1024行，每行5位HEX |
| 使用者 | `edrv32_gpu2_tile_inverse18_pair`，每拍两个独立索引 |

常量完全复用已入库P18表：索引i为`R(2^28/(2049+2*i))`，半值远离零。
无需新增生成脚本或复制数据文件；行为模型读取同一文件，两读口同拍独立更新。
IP端口为`a_clk/a_rst/a_wr_en/a_wr_data[17:0]/a_clk_en/a_addr[9:0]/a_rd_data[17:0]`，
以及相同位宽、语义的`b_*`；时钟同源，无运行写入。
沿用`ip_rom_gpu2_sfu`的双只读端口配置；PDS回传须核实两个读口实际共用一颗DRM，
厂商模型核对并发不同地址、1拍延迟及禁读保持；不得用两个单读ROM代替。
