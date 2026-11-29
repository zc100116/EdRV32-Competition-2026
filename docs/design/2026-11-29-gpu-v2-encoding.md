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

## 决策

- 用户 2026-11-29 确认：两条列表按提交顺序完成，DONE_COUNT 按列表计数（规格 v0.13）。
- 用户同日规定：没有重大性能/资源权衡的编码选择，由协调者按对性能、资源和时序更有利的选项直接决定；有权衡的汇总后一起确认。

## 状态

讨论中：像素包容量已核对，其余逐位布局编写中。
