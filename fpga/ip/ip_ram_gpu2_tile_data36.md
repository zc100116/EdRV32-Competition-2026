# ip_ram_gpu2_tile_data36

| 项 | 内容 |
|---|---|
| IP 类型 | IP Compiler → Memory → DRM（块 RAM）简单双口 RAM（Simple Dual Port） |
| 模块名 | `ip_ram_gpu2_tile_data36` |
| 包装模块 | `rtl/tech/edrv32_ram_gpu2_tile_data36.v` |
| 用途 | T 纹理 cache 数据 bank 的一个 lane（1024 × 32 位有效） |
| 使用者 | `edrv32_gpu2_tile_tex_data`（16 实例：4 bank × 4 lane） |
| 依据 | gpu-v2-spec 2.8；设计记录 `docs/design/2026-12-07-gpu2-tile-timing-margin.md` |
| 器件 | PG2L200H，速度等级以工程为准 |

## 选项

| 选项 | 取值 |
|---|---|
| 数据位宽 | 写端口和读端口都为 36 |
| 深度 | 1024（地址 10 位） |
| Memory Resource | DRM；不要选 Distributed RAM |
| 字节写使能 | 不勾选（整字写） |
| 读时钟使能（读使能） | 勾选（与 `ip_ram_gpu2_sdp36` 相同，生成 `rd_clk_en`）；包装接 `1'b1`，每拍都读 |
| 输出寄存器 | **勾选**；同步读延迟 2 个周期（阵列读 1 拍 + 输出寄存器 1 拍）。若生成了输出寄存器的时钟使能端口（如 `rd_oce`），在包装中接 1 |
| 读写同址冲突 | IP 无冲突模式选项；同拍同址读写的读出值不确定（UG040002 4.5）。tex_data 在最后一次填充写落地的那一拍不发起有效读，不依赖该读出值 |
| 写端口和读端口时钟 | 同一时钟 clk_gpu |
| 复位 | 不复位内容或输出；`wr_rst`、`rd_rst` 包装接 `1'b0` |
| 初始化 | 无初始化文件 |

## 期望端口

| 端口 | 方向 | 位宽 |
|---|---|---|
| `wr_clk`、`rd_clk` | in | 1 |
| `wr_en`、`rd_clk_en` | in | 1 |
| `wr_rst`、`rd_rst` | in | 1（包装接 `1'b0`） |
| `wr_addr`、`rd_addr` | in | 10 |
| `wr_data` | in | 36 |
| `rd_data` | out | 36 |

## 生成后需要回传的信息

在任务卡 `result.md` 记录模块名、实际端口列表、每实例 DRM 块数和输出寄存器选项的最终取值。实际端口与期望端口不一致时，由协调者修改包装模块 FPGA 分支，不修改生成文件。可从 `ip_ram_gpu2_sdp36` 的 IDF 复制后只改模块名和输出寄存器一项（按厂商 GUI 的写法，逐项核对）。
