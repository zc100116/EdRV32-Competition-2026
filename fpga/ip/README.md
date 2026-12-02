# FPGA IP 清单

所有 IP 由用户在 Windows 端用 PDS IP Compiler 按各自的创建说明手动生成，生成文件留在本地 FPGA 工程中，不入库（CLAUDE.md 第 8 节）。

CPU v2 W1/W2 NONE 整核探针：共同需要下表 CPU2 的 RF、BTB、fast、tag、dtag、LRU、
TAGE、TAGE train、base、base train 共10种；W1另需data64（共11种），
W2另需data和word bank（共12种，不需data64）。两种配置均为TAGE/BTB128/RAS8；
completion包装复用RF IP，RAS用寄存器，整数乘法由综合推断，无需额外IP。
几何与端口以各创建说明为准；异步读0拍，DRM读1拍、关闭读使能时保持输出。
首次需用户在GUI中按说明创建实例；已有`.idf`可由`ip_generate.exe -i <idf>`无界面重新生成
（Windows PDS 2022.2-SP6.1 build 138931实际help已确认）。
整核flow：`fpga/scripts/flow_probe_cpu2_core.tcl`，IP目录格式为`<目录>/<模块名>/<模块名>.idf`；
初始化`.dat`路径应在首次创建IDF时选好，文件留在Windows工程内，按说明生成完整深度。

| IP 模块名 | 类型 | 规格 | 包装模块 | 使用者 | 创建说明 | 状态 |
|---|---|---|---|---|---|---|
| `ip_lutram_gpu2_geom_word16_128` | 分布式 RAM，组合读 | 128×16 | `edrv32_ram_gpu2_geom_word16_128` | G常量，两读副本 | [ip_lutram_gpu2_geom_word16_128.md](ip_lutram_gpu2_geom_word16_128.md) | 待生成 |
| `ip_lutram_gpu2_geom_word16_256` | 分布式 RAM，组合读 | 256×16 | `edrv32_ram_gpu2_geom_word16_256` | G裁剪工作集、bin元数据 | [ip_lutram_gpu2_geom_word16_256.md](ip_lutram_gpu2_geom_word16_256.md) | 待生成 |
| —（`GTP_APM_E2`） | APM 完整乘法 | signed18×18，两拍 | `edrv32_apm_gpu2_geom_s18xs18` | G面积，2实例 | [apm_gpu2_geom_s18xs18.md](apm_gpu2_geom_s18xs18.md) | 原语，待探针 |
| `ip_lutram_gpu2_geom_word16` | 分布式 RAM，组合读 | 512×16 | `edrv32_ram_gpu2_geom_word16` | G包字段存储 | [ip_lutram_gpu2_geom_word16.md](ip_lutram_gpu2_geom_word16.md) | 待生成 |
| `ip_lutram_cpu2_rf` | 分布式 RAM，组合读 | 32×32 | `edrv32_ram_cpu2_rf` | W1 RF×2/W2 RF×8；AGU及完成队列数据/元数据共用；W3 共 58（寄存器堆 24、取指 12、LSU 10、重命名 8、Align 4） | [ip_lutram_cpu2_rf.md](ip_lutram_cpu2_rf.md) | 整核待生成 |
| `ip_lutram_cpu2_btb` | 分布式 RAM，组合读 | 64×59 | `edrv32_ram_cpu2_btb` | 奇偶BTB×2 | [ip_lutram_cpu2_btb.md](ip_lutram_cpu2_btb.md) | 整数探针待生成 |
| `ip_lutram_cpu2_fast` | 分布式 RAM，组合读 | 1024×2 | `edrv32_ram_cpu2_fast` | 每包装4 bank×3读副本；预测器2包装，未用副本由综合优化 | [ip_lutram_cpu2_fast.md](ip_lutram_cpu2_fast.md) | 整核待生成 |
| `ip_ram_cpu2_icache_data54` | DRM，同步读，指令与静态预译码合存 | 2048×54 | `edrv32_ram_cpu2_icache_data54` | W2 I$×4；W1/D$不用 | [ip_ram_cpu2_icache_data54.md](ip_ram_cpu2_icache_data54.md) | 整核待生成 |
| `ip_ram_cpu2_icache_data108` | DRM，同步读，指令与静态预译码合存 | 2048×108 | `edrv32_ram_cpu2_icache_data108` | W1 I$×2；W2/D$不用 | [ip_ram_cpu2_icache_data108.md](ip_ram_cpu2_icache_data108.md) | 整核待生成 |
| `ip_ram_cpu2_cache_tag` | DRM，同步读 | 512×19 | `edrv32_ram_cpu2_cache_tag` | W1 I$×2、W2 I$×4；D$用dtag | [ip_ram_cpu2_cache_tag.md](ip_ram_cpu2_cache_tag.md) | 整核待生成 |
| `ip_ram_cpu2_tage` | DRM，同步读 | 512×16（只用低 256） | `edrv32_ram_cpu2_tage` | 四表奇偶预测bank，共8 | [ip_ram_cpu2_tage.md](ip_ram_cpu2_tage.md) | 整数探针待生成 |
| `ip_ram_cpu2_tage_train` | DRM，同步读 | 512×16 | `edrv32_ram_cpu2_tage_train` | 四表训练副本，共4 | [ip_ram_cpu2_tage_train.md](ip_ram_cpu2_tage_train.md) | 整数探针待生成 |
| `ip_ram_cpu2_base` | DRM，同步读 | 2048×2 | `edrv32_ram_cpu2_base` | 基表奇偶预测bank，共2 | [ip_ram_cpu2_base.md](ip_ram_cpu2_base.md) | 整数探针待生成 |
| `ip_ram_cpu2_base_train` | DRM，同步读 | 4096×2 | `edrv32_ram_cpu2_base_train` | 基表训练副本×1 | [ip_ram_cpu2_base_train.md](ip_ram_cpu2_base_train.md) | 整数探针待生成 |
| `ip_ram_cpu2_cache_data64` | DRM，同步读，8位字节写使能 | 2048×64 | `edrv32_ram_cpu2_cache_data64` | W1 D$×2；I$/W2不用 | [ip_ram_cpu2_cache_data64.md](ip_ram_cpu2_cache_data64.md) | 整核待生成 |
| `ip_ram_cpu2_cache_word_bank` | DRM，同步读，4位字节写使能 | 1024×32 | `edrv32_ram_cpu2_cache_word_bank` | 双发射 D$×8 | [ip_ram_cpu2_cache_word_bank.md](ip_ram_cpu2_cache_word_bank.md) | 整核待生成 |
| `ip_ram_cpu2_cache_dtag` | DRM，同步读 | 512×20 | `edrv32_ram_cpu2_cache_dtag` | W1 D$×2、W2 D$×4（含store查询tag副本） | [ip_ram_cpu2_cache_dtag.md](ip_ram_cpu2_cache_dtag.md) | 整核待生成 |
| `ip_ram_cpu2_cache_lru` | DRM，同步读 | 512×1 | `edrv32_ram_cpu2_cache_lru` | 双发射I$奇偶组×2、单发射I$×1、D$×1 | [ip_ram_cpu2_cache_lru.md](ip_ram_cpu2_cache_lru.md) | 整核待生成 |
| `ip_ram_cpu3_btb` | DRM，同步读 | 512×47（用低 256 项） | `edrv32_ram_cpu3_btb` | W3 BTB 每路 1 个，共 2 | [ip_ram_cpu3_btb.md](ip_ram_cpu3_btb.md) | 待生成 |
| `ip_ram_cpu3_itab` | DRM，同步读 | 1024×32 | `edrv32_ram_cpu3_itab` | W3 间接跳转表 ×1 | [ip_ram_cpu3_itab.md](ip_ram_cpu3_itab.md) | 待生成 |
| `ip_ram_cpu3_icache_data128` | DRM，同步读 | 1024×128 | `edrv32_ram_cpu3_icache_data128` | W3 I$ 数据每路 1 个，共 2 | [ip_ram_cpu3_icache_data128.md](ip_ram_cpu3_icache_data128.md) | 待生成 |
| `ip_lutram_cpu3_word6` | 分布式 RAM，组合读 | 32×6 | `edrv32_ram_cpu3_word6` | W3 发射队列、空闲队列、ROB，共 80 | [ip_lutram_cpu3_word6.md](ip_lutram_cpu3_word6.md) | 待生成 |
| `ip_lutram_cpu3_flag` | 分布式 RAM，组合读 | 32×1 | `edrv32_ram_cpu3_flag` | W3 忙表、ROB 完成位，共 100 | [ip_lutram_cpu3_flag.md](ip_lutram_cpu3_flag.md) | 待生成 |
| `ip_ram_icache_tag` | DRM 简单双口 RAM | 512 × 18 | `edrv32_ram_icache_tag` | I$ ×2 | [ip_ram_icache_tag.md](ip_ram_icache_tag.md) | 32 KiB（用户 2026-10-31 采用），卡 21 重新生成（模块名不变） |
| `ip_ram_icache_data` | DRM 简单双口 RAM | 2048 × 64 | `edrv32_ram_icache_data` | I$ ×2 | [ip_ram_icache_data.md](ip_ram_icache_data.md) | 32 KiB（用户 2026-10-31 采用），卡 21 重新生成（模块名不变） |
| `ip_ram_dcache_tag` | DRM 简单双口 RAM | 512 × 20 | `edrv32_ram_dcache_tag` | D$ ×4（2 路 + 2 份提前查询副本，cache-spec v0.10） | [ip_ram_dcache_tag.md](ip_ram_dcache_tag.md) | 需重新生成（cache-spec v0.9：{valid, dirty, tag}） |
| `ip_ram_dcache_data` | DRM 简单双口 RAM，字节写使能 | 2048 × 64 | `edrv32_ram_dcache_data` | D$ ×4（2 路 + 2 份提前查询副本） | [ip_ram_dcache_data.md](ip_ram_dcache_data.md) | 需重新生成（D$ 32 KiB） |
| `ip_mul_s33x33` | APM 乘法器 | 33 × 33 有符号，2 级 | `edrv32_mul_s33x33` | CPU | [ip_mul_s33x33.md](ip_mul_s33x33.md) | 已生成（20261025-01） |
| `ip_rom_gpu_recip_q30` | DRM ROM | 1024 × 18，高位种子 | `edrv32_rom_gpu_recip_q30` | GPU project、setup 各 1 份 | [ip_rom_gpu_recip_q30.md](ip_rom_gpu_recip_q30.md) | 待生成 |
| —（原语 `GTP_APM_E2`） | APM 原语级联 | 25×18 + 48 位后加，移位级联；12 种固定宽乘法 | `edrv32_apm_gpu_*` | GPU geometry、setup | [apm_gpu_cascade.md](apm_gpu_cascade.md) | 原语，不需要生成 |
| —（原语 `GTP_APM_E2`） | CPU v2 FP32 完整 24×24 乘法，两级移位级联 | fpu-spec 5.2，2 APM / 4 拍 | `edrv32_apm_cpu2_*` | CPU v2 FMA | [apm_cpu2_fpu.md](apm_cpu2_fpu.md) | 原语，不需要生成 |
| `ip_lutram_gpu2_tile_256x2` | 分布式SDP RAM | 256×2，包装一级读寄存 | `edrv32_ram_gpu2_tile_256x2` | T cache FIFO指针 | [ip_lutram_gpu2_tile_256x2.md](ip_lutram_gpu2_tile_256x2.md) | 待生成 |
| `ip_lutram_gpu2_tile_256x20` | 分布式SDP RAM | 256×20，包装一级读寄存 | `edrv32_ram_gpu2_tile_256x20` | T cache tag双读副本 | [ip_lutram_gpu2_tile_256x20.md](ip_lutram_gpu2_tile_256x20.md) | 待生成 |
| `ip_ram_gpu2_tile_data` | True Dual Port DRM | 1024×32，1拍双读/相邻双写 | `edrv32_ram_gpu2_tile_data` | T纹理cache默认16、顶点cache另2实例 | [ip_ram_gpu2_tile_data.md](ip_ram_gpu2_tile_data.md) | 待生成 |
| `ip_lutram_gpu2_tile_16x32` | 分布式SDP RAM，组合读 | 16×32，包装一级读寄存 | `edrv32_ram_gpu2_tile_16x32` | T透视/队列 | [ip_lutram_gpu2_tile_16x32.md](ip_lutram_gpu2_tile_16x32.md) | 待生成 |
| `ip_lutram_gpu2_tile_32x32` | 分布式SDP RAM，组合读 | 32×32，包装一级读寄存 | `edrv32_ram_gpu2_tile_32x32` | T透视/队列 | [ip_lutram_gpu2_tile_32x32.md](ip_lutram_gpu2_tile_32x32.md) | 待生成 |
| `ip_lutram_gpu2_tile_64x32` | 分布式SDP RAM，组合读 | 64×32，包装一级读寄存 | `edrv32_ram_gpu2_tile_64x32` | T透视/队列 | [ip_lutram_gpu2_tile_64x32.md](ip_lutram_gpu2_tile_64x32.md) | 待生成 |
| `ip_rom_gpu2_tile_p18` | True Dual Port DRM ROM | 1024×18，两个独立读口 | `edrv32_rom_gpu2_tile_p18` | GPU v2 tile双lane倒数，共1份 | [ip_rom_gpu2_tile_p18.md](ip_rom_gpu2_tile_p18.md) | 待生成 |
| `ip_rom_gpu_recip_p18` | DRM ROM | 1024 × 18，P18 完整种子 | `edrv32_rom_gpu_recip_p18` | GPU perspective ×4 | [ip_rom_gpu_recip_p18.md](ip_rom_gpu_recip_p18.md) | 待生成 |
| `ip_rom_boot` | DRM ROM，带初始化 | 2048 × 64 | `edrv32_rom_boot` | Boot ROM | [ip_rom_boot.md](ip_rom_boot.md) | 已生成（20261025-01） |
| `ip_ram_sram` | DRM 单口 RAM，字节写使能，可初始化 | 8192 × 64 | `edrv32_ram_sram` | SRAM | [ip_ram_sram.md](ip_ram_sram.md) | 已生成（8192 深，20261027-02） |
| `ip_ram_npu_line` | DRM 简单双口 RAM，输出寄存 | 1024 × 256 | `edrv32_ram_npu_line` | NPU 行缓存 ×2 | [ip_ram_npu_line.md](ip_ram_npu_line.md) | 已生成（20261027-02） |
| `ip_ram_npu_weight` | DRM 简单双口 RAM，输出寄存 | 512 × 256 | `edrv32_ram_npu_weight` | NPU 常驻权重 ×24 | [ip_ram_npu_weight.md](ip_ram_npu_weight.md) | 已生成（20261027-02） |
| `ip_lutram_npu_quant` | 分布式 RAM，组合读 | 32 × 64 | `edrv32_ram_npu_quant` | NPU 量化参数 ×8 | [ip_lutram_npu_quant.md](ip_lutram_npu_quant.md) | 已生成（卡 21） |
| `ip_ram_npu_lut` | DRM 简单双口 RAM，输出寄存 | 2048 × 8 | `edrv32_ram_npu_lut` | NPU 激活表 ×16 | [ip_ram_npu_lut.md](ip_ram_npu_lut.md) | 已采用（用户 2026-10-31），待卡 21 生成 |
| `ip_lutram_npu_residual` | 分布式 RAM，组合读 | 32 × 256 | `edrv32_ram_npu_residual` | NPU 残差缓冲 ×1 | [ip_lutram_npu_residual.md](ip_lutram_npu_residual.md) | 已生成（卡 21） |
| `ip_lutram_npu_result` | 分布式 RAM，组合读 | 32 × 256（512 位拆 2 个） | `edrv32_ram_npu_result` | NPU 结果环 ×1 | [ip_lutram_npu_result.md](ip_lutram_npu_result.md) | 已生成（卡 21） |
| `ip_ram_npu_scratch` | DRM 简单双口 RAM | 512 × 256 | `edrv32_ram_npu_scratch` | NPU 非卷积暂存 ×2 | [ip_ram_npu_scratch.md](ip_ram_npu_scratch.md) | 已生成（20261027-02） |
| （原语 `GTP_APM_E2`） | APM SIMD 两路 INT8 级联乘加，不经 IP Compiler | 2 × INT8 乘法 + 独立 24 位后加，单元 3 沿、八级链 10 沿 | `edrv32_mac_npu_int8_head` / `edrv32_mac_npu_int8_chain` | NPU MAC 阵列 head ×32 / chain ×224 | [ip_mac_npu_int8_chain.md](ip_mac_npu_int8_chain.md) | 无需生成；EQ-01 厂商模型对比 PASS |
| `ip_mul_npu_quant_low` | APM 乘法器 | 18 × 16 有符号，2 级 | `edrv32_mul_npu_quant_low` | NPU 量化 ×16 | [ip_mul_npu_quant_low.md](ip_mul_npu_quant_low.md) | 已生成（20261027-02） |
| `ip_mul_npu_quant_high` | APM 乘法器 | 16 × 16 有符号，2 级 | `edrv32_mul_npu_quant_high` | NPU 量化 ×16 | [ip_mul_npu_quant_high.md](ip_mul_npu_quant_high.md) | 已生成（20261027-02） |
| `ip_ram_mem_xbar_r` | DRM 简单双口 RAM | 512 × 259（用 128 项） | `edrv32_ram_mem_xbar_r` | mem_xbar 共享读缓冲 | [ip_ram_mem_xbar_r.md](ip_ram_mem_xbar_r.md) | B2 待生成 |
| `ip_lutram_mem_xbar_w` | 分布式 RAM，组合读 | 16 × 144（288 位拆 2 个） | `edrv32_ram_mem_xbar_w` | mem_xbar 写缓冲 ×6 | [ip_lutram_mem_xbar_w.md](ip_lutram_mem_xbar_w.md) | 已生成（卡 21） |
| `ip_lutram_cpu_btb` | 分布式 RAM，组合读 | 128 × 58 | `edrv32_ram_cpu_btb` | CPU BTB ×1 | [ip_lutram_cpu_btb.md](ip_lutram_cpu_btb.md) | 待生成（CPU v0.15） |
| `ip_lutram_cpu_direction` | 分布式 RAM，组合读，初始化 | 1024 × 4 | `edrv32_ram_cpu_direction` | CPU gshare ×4 份（2 份 × 2 bank，合成 2048 × 4） | [ip_lutram_cpu_direction.md](ip_lutram_cpu_direction.md) | 待生成（CPU v0.15） |
| `ip_lutram_cpu_local_history` | 分布式 RAM，组合读，初始化 | 256 × 10 | `edrv32_ram_cpu_local_history` | CPU 局部历史 ×3 | [ip_lutram_cpu_local_history.md](ip_lutram_cpu_local_history.md) | 待生成（CPU v0.18） |
| `ip_lutram_cpu_tournament` | 分布式 RAM，组合读，初始化 | 1024 × 2 | `edrv32_ram_cpu_local_direction` / `edrv32_ram_cpu_chooser` | CPU 局部方向 ×3、选择器 ×8 | [ip_lutram_cpu_tournament.md](ip_lutram_cpu_tournament.md) | 待生成（CPU v0.18） |
| `ip_ram_vin_wfifo` | DRM 简单双口 RAM | 512 × 288 | `edrv32_ram_vin_wfifo` | VIN 写 FIFO ×2、内存源输入缓冲 ×1 | [ip_ram_vin_wfifo.md](ip_ram_vin_wfifo.md) | 已生成（20261028-04） |
| `ip_ram_disp_scan` | DRM 简单双口 RAM，读写独立时钟 | 512 × 256 | `edrv32_ram_disp_scan` | DISP 扫描 FIFO ×1（B3 起 ×2：L0、L1，disp-spec v0.3） | [ip_ram_disp_scan.md](ip_ram_disp_scan.md) | 已生成（20261028-04） |
| `ip_ram_pix_line` | DRM 简单双口 RAM | 1024 × 48 | `edrv32_ram_pix_line` | PIX 3×3 行缓存 ×4 | [ip_ram_pix_line.md](ip_ram_pix_line.md) | 已生成（20261028-04） |
| `ip_ram_geo_src` | DRM 简单双口 RAM，读写位宽不同 | 写 256 × 128 / 读 2048 × 16 | `edrv32_ram_geo_src` | GEO 源缓冲 ×8 | [ip_ram_geo_src.md](ip_ram_geo_src.md) | 已生成（20261028-04） |
| `ip_ram_eth_buf` | DRM 简单双口 RAM | 1024 × 32 | `edrv32_ram_eth_buf` | ETH 接收、发送缓冲 ×2 | [ip_ram_eth_buf.md](ip_ram_eth_buf.md) | 已生成（20261028-04） |
| `ip_ram_eth_fifo` | DRM 简单双口 RAM，独立时钟 | 512 × 10 | `edrv32_ram_eth_fifo` | ETH 接收、发送异步 FIFO ×2 | [ip_ram_eth_fifo.md](ip_ram_eth_fifo.md) | 已生成（20261028-04） |
| `ip_ram_aud_fifo` | DRM 简单双口 RAM，独立时钟 | 512 × 32 | `edrv32_ram_aud_fifo` | AUD 样本异步 FIFO（GPU 项目） | [ip_ram_aud_fifo.md](ip_ram_aud_fifo.md) | 未生成 |
| `ip_ram_rnd_line` | DRM 简单双口 RAM，字节写使能 | 512 × 256 | `edrv32_ram_rnd_line` | RND 行缓冲 ×5 | [ip_ram_rnd_line.md](ip_ram_rnd_line.md) | 待生成（B3） |
| `ip_ram_rnd_palette` | DRM 简单双口 RAM | 512 × 32（用 256 项） | `edrv32_ram_rnd_palette` | RND 调色板 ×2 | [ip_ram_rnd_palette.md](ip_ram_rnd_palette.md) | 待生成（B3） |
| `ip_ram_rnd_window` | DRM 简单双口 RAM | 512 × 64（用256项） | `edrv32_ram_rnd_window` | AFFINE源窗口 ×4 | [ip_ram_rnd_window.md](ip_ram_rnd_window.md) | RND v2单独上板生成，不进卡21 |
| `ip_ram_gpu_target_segment` | DRM 简单双口，输出寄存 | 2048 × 18 | `edrv32_ram_gpu_target_segment` | GPU target | [ip_ram_gpu_target_segment.md](ip_ram_gpu_target_segment.md) | 待生成 |
| `ip_ram_gpu_target_tail` | DRM 简单双口，输出寄存 | 512 × 72 | `edrv32_ram_gpu_target_tail` | GPU target | [ip_ram_gpu_target_tail.md](ip_ram_gpu_target_tail.md) | 待生成 |
| `ip_lutram_gpu_table` | 分布式 RAM 简单双口 | 64 × 72，组合读 | `edrv32_ram_gpu_table` | GPU 深度 ≤ 64 的延迟线、队列、小表 | [ip_lutram_gpu_table.md](ip_lutram_gpu_table.md) | 待生成 |
| `ip_ram_gpu_texture_segment` | True Dual Port DRM | 2048 × 16 | `edrv32_ram_gpu_texture_segment` | GPU texture/palette ×48 | [ip_ram_gpu_texture_segment.md](ip_ram_gpu_texture_segment.md) | 待生成 |
| `ip_ram_gpu_palette_segment` | True Dual Port DRM | 1024 × 20 | `edrv32_ram_gpu_palette_segment` | GPU texture/palette ×8 | [ip_ram_gpu_palette_segment.md](ip_ram_gpu_palette_segment.md) | 待生成 |
| `ip_lutram_gpu_palette_current` | Simple Dual Port Distributed RAM | 16 × 20 | `edrv32_ram_gpu_palette_current` | GPU texture/palette ×128 | [ip_lutram_gpu_palette_current.md](ip_lutram_gpu_palette_current.md) | 待生成 |
| `ip_pll_sys` | PLL（板级） | 27 MHz → clk_sys 100 MHz | 无（板级顶层直接例化，仿真用 `verif/models/ip_pll_sys.sv`） | B1/B2 板级顶层 | [ip_pll_sys.md](ip_pll_sys.md) | B1 已生成 |
| `ip_ddr3` | DDR3 Controller + PHY | x32、1000 Mbps，core_clk 125 MHz、用户口 256 位 | 无（板级直接例化） | B2 DDR 及 clk_mem | [ip_ddr3.md](ip_ddr3.md) | B2 待生成 |
| `ip_pll_gpu` | PLL（板级） | 27 → 180 MHz（目标，PDS 计算分频） | 无（板级直接例化） | GPU SoC | [ip_pll_gpu.md](ip_pll_gpu.md) | 待 Windows 生成及回传 |
| `ip_pll_aud` | PLL（板级） | 27 → 12.288 MHz（目标，误差 ≤ 1000 ppm） | 无（板级直接例化） | AUD / PMOD-D MCLK | [ip_pll_aud.md](ip_pll_aud.md) | 待 Windows 生成及回传 |
| `ip_pll_npu` | PLL | 27 → 180 MHz | 无（板级直接例化） | B2 NPU | [ip_pll_npu.md](ip_pll_npu.md) | B2 待生成 |
| `ip_pll_video` | PLL | 27 → 74.25 / 371.25 MHz，同相 | 无（板级直接例化） | B2 DISP / TMDS | [ip_pll_video.md](ip_pll_video.md) | B2 待生成 |
| `ip_pll_eth` | PLL | 125 → 125 MHz，0°，外部反馈 | 无（板级直接例化） | B2 RGMII RX/TX | [ip_pll_eth.md](ip_pll_eth.md) | B2 待生成 |
| `ila_cpu` | 调试核（Inserter 插入，非 IP Compiler） | 400 位 × 1024，clk_sys | 无（探针：CSR 计数器） | B3F CPU 计数器核对与流水线效率 | [ila_cpu.md](ila_cpu.md) | 卡 33 首次插入 |

B2 保留 `ip_pll_sys` 的 B1 配置，新增上表四个 IP；不要把视频输出合入系统 PLL，
74.25/371.25 MHz 必须同 PLL 同相。摄像头模块自带时钟，板级不产生 XCLK。
TMDS 及 RGMII 使用器件原语，无需另生成 GUI IP：
`GTP_OSERDES_E2`、`GTP_OUTBUFDS`、`GTP_IDDR_E1`、`GTP_ODDR_E1`、
`GTP_IODELAY_E2`、`GTP_INBUF`、`GTP_OUTBUF`、`GTP_CLKBUFG`、`GTP_INBUFDS`。
原语配置固定在 `fpga/rtl/edrv32_fpga_tmds.v` 和 `edrv32_fpga_rgmii.v`；
SERDES 数据寄存器不使用本地复位，持续发送 SoC 的 TMDS 符号（CLAUDE 5.2）。

浅存储改用分布式 RAM（设计记录 `docs/design/2026-10-31-drm-lutram.md` 方案 B，用户 2026-10-31 采用）：
四种浅存储改用分布式 RAM，激活表 DRM 改为 2048 深，由卡 21 生成。原 DRM 版 `ip_ram_npu_result`、
`ip_ram_npu_quant`、`ip_ram_npu_residual`、`ip_ram_mem_xbar_w` 不再使用，工程中应移除。
分布式 RAM 的读使能、保持和 1/2 拍延迟由包装模块寄存器实现，IP 本身为组合读。

### B2 Windows 用户 IP 生成顺序

1. 新建独立 B2 工程（PG2L200H-6/FBB676），保留 B1 工程供对照。
2. 按 `ip_pll_sys.md` 复用或生成 100 MHz PLL；按新说明生成 NPU、video、ETH PLL。
3. 按 `ip_ddr3.md` 导入 `ip_ddr3.idf` 生成 DDR3（导入失败时用 GUI 步骤），确认 `ref_clk`、`core_clk` 及全部用户口/物理端口。
4. 在 B2 工程加入 soc.f 所用存储/乘法 IP（见下表），ROM/SRAM 用 B2 BIOS/监控
   程序重新生成的初始化文件。尤其 `ip_ram_mem_xbar_r`/`ip_lutram_mem_xbar_w`
   是 B2 DDR fabric 所需，不能只复制 B1 的七种 IP。
5. 执行 `fpga/scripts/import_board_b2_top.tcl`，随后综合、实现和上板；
   在 PDS 确认时钟约束命中真实 IP 层级，回传实际 IP 版本/端口、频率及参数截图。
   本次没有板级仿真或 Windows PDS 运行结果。

B2 soc.f 的 24 种生成 IP（不含上面 5 种板级 IP，APM 原语另计）：

- CPU/SYS：`ip_ram_icache_tag`、`ip_ram_icache_data`、`ip_ram_dcache_tag`、
  `ip_ram_dcache_data`、`ip_mul_s33x33`、`ip_rom_boot`、`ip_ram_sram`。
- MEM：`ip_ram_mem_xbar_r`、`ip_lutram_mem_xbar_w`。
- VIN/PIX/GEO/DISP：`ip_ram_vin_wfifo`、`ip_ram_pix_line`、`ip_ram_geo_src`、
  `ip_ram_disp_scan`。
- NPU：`ip_ram_npu_line`、`ip_ram_npu_weight`、`ip_lutram_npu_quant`、`ip_ram_npu_lut`、
  `ip_lutram_npu_residual`、`ip_lutram_npu_result`、`ip_ram_npu_scratch`、
  `ip_mul_npu_quant_low`、`ip_mul_npu_quant_high`。
- ETH：`ip_ram_eth_buf`、`ip_ram_eth_fifo`。

RND 的两种 RAM 不在 B2 soc.f 依赖内。

## 通用约定

- DRM 读延迟默认 1 个周期（不勾选输出寄存器），读使能为 0 时读数据保持。例外：NPU 数据通路的 RAM（`ip_ram_npu_*`，scratch 除外）勾选输出寄存器，读延迟 2 个周期（NPU 规格 5.4 时序设计）。PDS 生成的读使能端口名为 `clk_en` / `rd_clk_en`。
- 现有 PDS DRM 和乘法 IP 都强制带高有效复位端口，只作用于读出或流水通路，不清存储阵列；包装模块一律接 `1'b0`（CLAUDE.md 5.2：数据通路不复位）。
- 18K DRM 的地址最少 9 位（512 深），更浅的存储按 512 深生成，包装模块高位补 0。
- DRM 简单双口 RAM 的写端口和读端口同一时钟；同一时钟沿对同一地址读写时，读端口得到旧数据（CPU 侧 IP 的定向检查结果）。NPU 的 `ip_ram_npu_*` 没有冲突模式选项，同址读写的读出值不确定，使用方不得依赖（见各创建说明）。
- 分布式 RAM 只有同步写时钟，组合读；包装模块沿前采样读值，同址读写返回旧值。NPU 两级读寄存器第一级受读使能控制、第二级一直使能；mem_xbar 写缓冲一级受读使能控制。
- 端口名以 PDS 实际生成的为准；每个说明末尾列出了包装模块期望的端口名，生成后请回传实际端口列表，不一致由协调者修改包装模块。
- 第一次生成时建议先只生成 `ip_ram_icache_tag` 和 `ip_rom_boot` 两个，确认端口和选项后再生成其余的。

## 初始化文件

`make -C sw PROGRAM=bootloader` 与 `PROGRAM=monitor` 输出的
`build/sw/<程序>/rom.hex`、`sram.hex` 实际是**字节镜像**：每个 token 一个字节，
`@` 后为区内字节地址（见 `tools/elf2mem.py`），不能直接选进 64 位 DRM IP。

```sh
make -C sw PROGRAM=bootloader
make -C sw PROGRAM=monitor
python3 tools/fpga/mem_init.py build/sw/bootloader/rom.hex build/sw/monitor/sram.hex
```

转换器按小端把连续 8 字节打包为 64 位字（低地址字节位于最低 8 位），从地址 0
逐行递增写出纯 HEX，无 `@` 地址、注释、前缀或分隔符，每行 16 个十六进制字符。
稀疏镜像中的空洞和末尾均补零，ROM 固定 2048 行，SRAM 固定 8192 行。
同一文件可直接用于存储包装模块的 `$readmemh`，板级仿真共用此打包函数。

在 IP Compiler 中使能初始化（`INIT_EN=true`），选择 HEX（`INIT_FORMAT=HEX`）：

| IP | 初始化文件（相对于仓库） |
|---|---|
| `ip_rom_boot` | `build/fpga/ip_rom_boot.dat` |
| `ip_ram_sram` | `build/fpga/ip_ram_sram.dat` |

格式依据为厂商只读 demo 根目录
`SOC系统设计/doc/fpga/pago_200/2_Demo/2_6_ram_rom_fifo/2_6_ram_rom_fifo/3_6_ram_rom_fifo/`：

- `rom_test/rom_test/ipcore/rom_test/init_param_hex_exmp.dat` 注释明示 64 bit 数据、
  10 bit 地址，“横向表示数据，纵向表示地址”，正文 1024 行、每行 16 个 HEX 字符；
  同目录 `init_param_bin_exmp.dat` 每行 64 个二进制字符，也是 1024 行。
- `rom_test/rom_test/ipcore/rom_test/rom_test.idf` 实际选择 `INIT_EN=true`、
  `INIT_FORMAT=HEX`、`DATA_WIDTH=64`、`ADDR_WIDTH=10`，其 `INIT_FILE` 指向
  `rom_test/rom_test/ipcore/init_param_hex_exmp.dat`。此已选文件去掉注释，前 3 行为
  `ffffffffffffffff`、`ffffffffffffff22`、`ffffffffffffff33`。
- `ram_test/ram_test/ipcore/ram_test/ram_test.idf` 有相同的 `INIT_FILE`、
  `INIT_FORMAT` 和 `INIT_EN` 选项（demo RAM 未使能初始化）。

示例总是填满深度，未证明短文件尾部的处理方式；本工具因此输出完整深度，避免依赖
未定义的尾部内容。HEX 的行顺序按地址 0 起递增使用；Windows B1 任务卡需确认 IP
Compiler 接受这两份文件、ROM 最初几条指令和 SRAM 首字正确，并通过真实启动 logo
与监控菜单验证。Linux 没有执行 PDS 初始化导入。

后处理（npu-spec v0.10）：

| IP | 创建说明 | 包装实例 |
|---|---|---|
| ip_ram_npu_post_best | [创建说明](ip_ram_npu_post_best.md) | classify ×2 |
| ip_ram_npu_post_queue | [创建说明](ip_ram_npu_post_queue.md) | post ×2 |
| ip_ram_npu_post_table | [创建说明](ip_ram_npu_post_table.md) | post exp/probability 各1 |
| ip_lutram_gpu_read_pool | [创建说明](ip_lutram_gpu_read_pool.md) | GPU 读 DMA 64×256，1 实例 |
| ip_lutram_gpu_write_pool | [创建说明](ip_lutram_gpu_write_pool.md) | GPU 写 DMA、命令 FIFO 各 32×256，合计 2 实例 |
| ip_ram_gpu_resolve_line | [创建说明](ip_ram_gpu_resolve_line.md) | GPU RESOLVE 512×72，3 实例 |

GPU v2 setup/存储探针（G-P03/G-P04，220 MHz；APM 直接例化 GTP_APM_E2）：

| IP | 创建说明 | 使用者 |
|---|---|---|
| GPU v2 setup APM 原语 | [结构说明](ip_apm_gpu2_setup.md) | setup 49×33，一池6 APM |
| GPU v2 pixel APM/完整路径 | [配置说明](ip_apm_gpu2_pixel.md) | P 两lane 32 APM；默认5 DRM，含共享env与tile RMW |
| ip_ram_gpu2_tile18 | [创建说明](ip_ram_gpu2_tile18.md) | P tile 2048×18 SDP 列，默认5列，宽目标6/7/8列 |
| ip_lutram_gpu2_pixel32 | [创建说明](ip_lutram_gpu2_pixel32.md) | P 32信用 metadata/result，共10份32×32 LUTRAM |
| ip_ram_gpu2_sdp72 | [创建说明](ip_ram_gpu2_sdp72.md) | C12 RF/常量、DRM scratch，同几何复用 |
| ip_ram_gpu2_sdp36 | [创建说明](ip_ram_gpu2_sdp36.md) | C12 program，1024×160有效位 |
| ip_lutram_gpu2_setup92 | [创建说明](ip_lutram_gpu2_setup92.md) | 72×16×92 scratch 的 LUTRAM 对照 |

| ip_ram_gpu2_queue | [创建说明](ip_ram_gpu2_queue.md) | GPU v2 FP32 返回队列16×32，5实例，异步读 LUTRAM |

| ip_rom_gpu2_sfu | [创建说明](ip_rom_gpu2_sfu.md) | SFU/setup共享1024×32 TDP种子ROM，1DRM |
| ip_ram_gpu2_sfu_scratch | [创建说明](ip_ram_gpu2_sfu_scratch.md) | GP-A2原14DRM对照；当前SFU改用下面的LUTRAM复合包装 |
| ip_lutram_gpu2_sfu_word16 | [创建说明](ip_lutram_gpu2_sfu_word16.md) | SFU flags/caller-tag/返回队列10份32×16，scratch另28份 |
| ip_lutram_gpu2_sfu_word5 | [创建说明](ip_lutram_gpu2_sfu_word5.md) | 旧32×5区域；当前G/SFU不再例化，IP几何未改 |
| Geometry RF32 composite | [创建说明](ip_ram_gpu2_geom_rf32.md) | 12个既有1024×36 SDP，RF/常量同端口，保持原读边沿 |
| Geometry SFU32 composite | [创建说明](ip_lutram_gpu2_geom_sfu32.md) | 14×32×32 scratch，28个既有LUTRAM及同步读，替代14DRM |
| ip_lutram_gpu2_geom_word16_64 | [创建说明](ip_lutram_gpu2_geom_word16_64.md) | G clip 4页×8列共32个64×16叶，读写根/叶FF分发 |
| Geometry tail64 composite | [组织说明](ip_ram_gpu2_geom_tail64.md) | G2-05 B：4个既有SDP72，480行，CHECK/INSERT读改写 |
| Geometry bin metadata composite | [组织说明](ip_ram_gpu2_geom_bin_metadata.md) | 1个既有SDP72，55位有效metadata，交接沿预取 |
| Geometry output cache composite | [组织说明](ip_ram_gpu2_geom_fields.md) | 2个既有SDP72组成512×128，同沿消费旧回应答并接受新请求 |

| GPU v2 tile setup APM pool | [结构说明](ip_apm_gpu2_tile_setup.md) | G2-08 A：每池6 APM，末级结果寄存并入scratch第6沿写入 |

| Geometry stage128 composite | [创建说明](ip_ram_gpu2_geom_stage128.md) | 两个既有512×72 SDP，双份属性、三批描述符/图元与14投影context |
