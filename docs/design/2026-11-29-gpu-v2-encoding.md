# GPU v2 逐位编码

## 背景和问题

G2-03 的结构选择已在规格 v0.7–v0.12 中全部确认：一条命令列表、读完上一条列表即可提交下一条、中途读回分段、几何/像素状态包分开、mip 连续存放、整个纹理 cache 失效、cache 只以 DDR 地址为身份。本记录编写命令头、各命令负载、两个状态包、CLEAR 记录和私有寄存器的逐位布局。第一步核对规格 2.2 规定的固定 128 B 像素状态包能否装下全部像素字段。

## 约束

- ES 1.1.12 的全部像素侧状态必须能表示，不得删除 API 功能（规格 2.2）。
- 规格 2.1 的限制：2 个纹理单元、MAX_TEXTURE_SIZE 最大 256、viewport 最大 1280×720、点大小和线宽 [1,1]、单面模板（ES 1.1 无双面模板）、无 MSAA。
- 地址字段一律按 32 位计算，留出余量；最终是否按对齐压缩，在逐位布局中确定。

## 像素状态包容量核对（估算）

| 字段组 | 字段与位数 | 位数 |
|---|---|---:|
| raster | scissor enable 1、x0/y0 各 11、宽/高各 12 | 49 |
| raster | point smooth 1、line smooth 1、point sprite 1、COORD_REPLACE 每单元 1 | 5 |
| raster | POLYGON_OFFSET_FILL 1、factor FP32、units FP32 | 65 |
| raster | flat 1、双面 1、正面方向 1 | 3 |
| texture（每单元） | enable 1、第 0 级地址 32、内部格式 3（UB RGBA/RGB/LA/L/A、565、4444、5551）、base format 3、log2 宽/高各 4、级数 4、MIN 3、MAG 1、wrap S/T 各 1、env 模式 3、env 常量色 RGBA8 32 | 92 |
| texture（每单元） | COMBINE：RGB 函数 3、alpha 函数 3、RGB 三个 source 各 2、alpha 三个 source 各 2、RGB 三个 operand 各 2、alpha 三个 operand 各 1、RGB_SCALE 2、ALPHA_SCALE 2 | 31 |
| texture ×2 | (92+31)×2 | 246 |
| fog | enable 1、fog RGB8 24（雾不改变 alpha，因子来自顶点） | 25 |
| pixel | alpha test enable 1、函数 3、ref 8 | 12 |
| pixel | depth test enable 1、函数 3、depth mask 1 | 5 |
| pixel | stencil enable 1、函数 3、ref 8、value mask 8、write mask 8、三种操作各 3 | 37 |
| pixel | blend enable 1、src 因子 4（9 种）、dst 因子 3（8 种） | 8 |
| pixel | logic op enable 1、opcode 4、RGBA mask 4、dither 1 | 10 |
| **合计** | | **465 位，约 58 B** |

结论：全部像素字段约占 128 B（1024 位）的 45%，余 559 位。地址即使不压缩也放得下，固定 128 B 的决定不需要重新提出。目标格式（决定 PolygonOffset 的 r 和 alpha ref 的量化）由 FRAME_BEGIN 的目标描述符给出，不占像素包。

## 按规则直接决定的编码选择

以下选择没有重大性能/资源权衡，按用户 2026-11-29 的规则取对性能、资源和时序更有利的一项，已写入规格 v0.14：

| 选择 | 理由 |
|---|---|
| BIN_SEAL、TILE_RENDER 并入 FRAME_END | 每个帧槽一次占用只有一条渲染（v0.9），三条命令总是连续出现；合并后少两个 opcode 和像素队列项类型，行为不变 |
| slot 只在 FRAME_BEGIN 中给出 | 此后的命令都属于当前槽，省去重复字段和不一致的可能 |
| 几何包固定 128 B，含输入描述 | 一次 4 拍突发读取；DRAW 命令只剩图元和范围，不再需要 state ID |
| 程序和常量仍由 PROGRAM、CONSTANTS 装入，几何包只给程序入口 | CONSTANTS 可只更新变化的几项（如 4 个 vec4 的矩阵 64 B），比每个 draw 读整块常量（最多 2 KiB）省带宽 |
| 未启用数组用 stride 0 指向 16 B 当前值缓冲；分量缺失由硬件补 (0,0,0,1) | 不需要当前值寄存器或选择器；补常数只是固定多路选择 |
| scissor 同时放进几何包 | bin 可以裁掉与 scissor 不相交的 tile，减少列表项；只多 49 位 |
| clear 颜色存 RGBA8，由像素侧按目标格式和 dither 转换 | ES 规定 Clear 受 dither 影响；复用片元的输出转换，不另设转换 |
| blend src/dst 用同一张因子编码表 | 一个译码器 |
| 私有寄存器从 0x100 连续排列，0x108 为 FENCE_SEQ | FENCE 需要发布序列号的位置；空出的 MATERIALIZED_SEQ 不再保留 |
| FRAME_END 完成时置 IRQ_STAT.FRAME | 沿用公共位，软件等帧不用轮询 |
| 像素侧队列满时译码等待，深度初值 4 | 最多两条 FRAME_END，另留 TEX_INVALIDATE 的位置 |

像素包仍为 128 B：按 465 位计算，64 B 只余 47 位，point sprite 范围（G2-02）等后续字段没有余量；改为 64 B 只能把 600/3000 次状态切换的读取时间再省约 0.026/0.128 ms。

## strip、fan、loop 改由硬件装配（估算）

v0.13 的 F02 规定 strip、fan、loop 由驱动展开成独立图元的索引。以 10k 个三角形的 TRIANGLE_STRIP 为例：

| 项 | 驱动展开 | 硬件装配 |
|---|---|---|
| GPU 读索引 | 每三角形 3 个 uint16，60 KB，约 0.04 ms（1.5 GB/s） | DrawArrays 为 0；DrawElements 约每顶点 2 B，约 20 KB |
| CPU | 生成 30k 个索引并做 cache 清理，按每三角形约 8 条指令、150 MHz 估算约 0.4–0.5 ms | 无 |
| GPU 逻辑 | 无 | 保存前两个顶点、fan/loop 的首顶点和奇偶位，约 100–200 LUT（估算，未综合），每顶点约 30 拍才处理一次，不在关键路径 |

结论：硬件装配约占 GPU 估算 LUT 的 0.3%，换来每 10k 个 strip 三角形省约 0.5 ms CPU 时间和大部分索引流量，没有重大权衡，按规则采用（规格 v0.14）。图元编码直接使用 GL 枚举值 0–6。

## 决策

- 用户 2026-11-29 确认：两条列表按提交顺序完成，DONE_COUNT 按列表计数（规格 v0.13）。
- 用户同日规定：没有重大性能/资源权衡的编码选择，由协调者按对性能、资源和时序更有利的选项直接决定；有权衡的汇总后一起确认。

## 状态

已决定：用户 2026-11-29 确认 v0.14 的逐位布局，规格 v0.15 定稿 G2-03。
