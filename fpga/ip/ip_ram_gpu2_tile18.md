# GPU v2 tile 缓冲 2048×18 DRM 列

| 项 | 固定配置 |
|---|---|
| 使用者 | `edrv32_gpu2_pix_buffer`，clk_gpu；两个 x 奇偶逻辑 bank 共用 pair 地址 |
| 包装 | `rtl/tech/edrv32_ram_gpu2_tile18.v` |
| 生成模块名 | `ip_ram_gpu2_tile18` |
| IP 类型 | Simple Dual Port RAM，DRM |
| 写/读宽度 | 18 / 18 |
| 写/读深度、地址宽 | 2048 / 2048、11 位 |
| 时钟 | 公共时钟；wr_clk、rd_clk 均接 clk_i |
| 读延迟 | 1 拍，不勾选额外输出寄存器 |
| 读使能 | 启用，端口 rd_clk_en；关闭时保持 rd_data |
| 写使能 | 启用 wr_en，整 18 位写；关闭 byte enable |
| 读写冲突 | 同沿同址读旧数据（read first / old data） |
| 复位端口 | 高有效 wr_rst / rd_rst；包装均接 0，不复位数据 |
| 初始化 | 关闭，不选初始化文件；上电内容未定义 |
| 器件/资源 | PG2L200H-6/FBB676，每实例 1 DRM36K |

PDS IP Compiler 按上表生成同宽 SDP RAM，保持端口名与包装一致：
`wr_clk/wr_rst/wr_en/wr_addr[10:0]/wr_data[17:0]`，
`rd_clk/rd_rst/rd_clk_en/rd_addr[10:0]/rd_data[17:0]`。
生成文件留在 Windows FPGA 工程，不提交到仓库。

两个逻辑 bank 的地址都是 `{tile_y[5:0],tile_x[5:1]}`。
每个像素在 tile RAM 保存原生 C、原生 D 和 S8；两个像素对的位按 18 位物理列紧密拼接，
因而列可跨逻辑 bank 边界，更新时整对读改写并保留无效 lane 的旧值。
COLOR_BITS/DEPTH_BITS 为 16/16、16/24、32/16、32/24 时分别为 5、6、7、8 列；
RGBA8/D24 是宽目标的相应配置，不把 8 DRM 当作默认 16/16 的 5 DRM 实测。
SIM_MODE 分支同样一个读沿、关闭读使能保持、同沿同址读旧值；无初始化、数据复位。
