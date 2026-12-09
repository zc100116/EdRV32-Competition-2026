# ip_rom_gpu2_sfu_step

| 项 | 固定设置 |
|---|---|
| 依据 / 器件 | gpu-v2-spec 2.4；设计记录 2026-12-08-gpu2-geom-rewrite 第 3 节；PG2L200H，工程速度等级 |
| IP / 包装 | `ip_rom_gpu2_sfu_step` / `rtl/tech/edrv32_rom_gpu2_sfu_step.v` |
| 类型 | Distributed ROM（PDS 安装目录 `ip/module_ip/ipm_flex_distributed_ram/ipm_flex_distributed_ram_eval/ipm_distributed_rom`，IP id 06100105，版本 1.4），LUT 实现、单读口 |
| 深度 / 宽度 | 256 / 32（`ADDR_WIDTH=8`、`DATA_WIDTH=32`） |
| 读出 | `OUT_REG=false`：IP 组合读；包装外部一级使能读寄存，总读延迟 1 拍，禁读保持 |
| 复位 | `RST_TYPE` 取默认 ASYNC；`rst` 包装接 0（不复位读数据） |
| 初始化 | `INIT_ENABLE=true`、`FILE_FORMAT=HEX`、`INIT_FILE=` 相对路径 `step.hex`（复制到 IP 目录） |
| 使用者 | G 的 SFU `edrv32_gpu2_geom_sfu`：发射段按微步骤读 LOG/INV/EXP 表 |

内容：地址 0–48 为 LOG49，49–97 为 INV49，98–161 为 EXP64，162–255 补 0。初始化文件由下面的脚本生成到 `build/gpu2_sfu/step.hex`，256 行，每行 8 位十六进制：

```sh
python3 -B tools/gpu2/gen_sfu_rom.py
```

端口：`addr[7:0]`、`clk`、`rst`（输入），`rd_data[31:0]`（输出）；没有时钟使能端口，读使能由包装的读寄存实现。
生成后核对端口与上面一致；综合后在网表里核对前 4 个字与 `step.hex` 前 4 行一致。
SFU 的两类表各用一个单读口 ROM，不使用真双口存储器，便于移植到其他 FPGA 或 ASIC。
