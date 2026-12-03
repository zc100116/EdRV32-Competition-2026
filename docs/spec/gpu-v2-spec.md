# GPU v2 规格

| 项 | 内容 |
|---|---|
| 版本 | v0.44 |
| 日期 | 2026-12-03 |
| 状态 | 草案（重写版，用户 2026-12-02 授权按推荐项定稿后开工）；不替代已上板的 gpu-spec v0.6 |
| 范围 | GPU v2 IP、原生命令、ES 1.1 驱动及桌面 GL 1.x 兼容层的边界 |
| 关联文档 | docs/testplan/gpu-v2-testplan.md、docs/plan/gpu-v2-plan.md；docs/design/2026-11-27-gpu-v2-architecture.md（M-9 为架构准则）；docs/design/2026-12-02-gpu2-rewrite-microarch.md（重写版微架构与资源预算）；gpu-soc-spec.md；edrv32-soc-spec.md §4、§7 |

## 1. 概述

GPU 必须实现面向 OpenGL ES 1.1 Common profile 的固定功能渲染路径。CPU 驱动必须把 API 状态和数组转换为原生命令；桌面 GL 1.x 兼容层必须在驱动内转换为同一路径。GPU 必须连接媒体 APB 槽 6、mem_xbar P3 和 PLIC 源 13。

GPU 必须采用 64×64 tile、256 位外部流和两个独立帧槽。变换后顶点必须写 DDR，不得存储 DDR 平面表；每个 tile 引用必须重建相同源锚点的 setup，再整数重定位；片上 tile 目标不得复制为整帧目标。运算单元的数量、宽度、上下文数和排程不是本规格的强制条款：结果必须与本规格的逐位定义一致，吞吐以第 7 节为准，结构见微架构设计记录。

clk_gpu 必须按 150 MHz 设计，与 CPU 同频；独立探针约束为 165 MHz（6.061 ns），给整片拥塞留余量 **[待定 G2-01]**。APB/AXI 与 mem 域的跨域必须沿用 X10/X9，irq 必须沿用 X3。复位必须来自 reset_ctrl 并在本域同步释放。

## 2. 功能描述

### 2.1 API 功能映射与最小限制

下表每行必须由所列层实现完整语义；“硬件”包括驱动加载的顶点微码。规范依据为 [OpenGL ES 1.1.12](https://registry.khronos.org/OpenGL/specs/es/1.1/es_full_spec_1.1.pdf) §2–6、附录 C；本文的内部初值不得改变公开 API 语义。

| 编号 | 功能 | 硬件 | 驱动 | 桌面兼容层 |
|---|---|---|---|---|
| F01 | float/fixed、合法 BYTE/SHORT 等数组类型、当前属性、VBO | FP32 输入/运算 | 转换、stride、enable、offset、对象生命周期 | immediate mode 收集为数组 |
| F02 | DrawArrays/Elements、7 种基本图元 | 7 种图元装配（含 strip/fan/loop 的绕向和 provoking vertex）、三角形、点/线覆盖 | 索引类型转换、分批时保持 strip/fan/loop 连续 | QUADS 转三角形，display list 展开 |
| F03 | MV/P/两套纹理矩阵、法线逆转置 | vec4 微码 | 矩阵乘法、栈、逆转置、调用时状态捕获 | glOrtho 等桌面调用转换 |
| F04 | 8 灯、材质、双面、NORMALIZE/RESCALE_NORMAL | 眼空间微码、RCP/RSQ/幂 | 灯/材质常量、COLOR_MATERIAL | 桌面状态映射 |
| F05 | 六视锥面、一个用户面 | 固定裁剪、扇分、投影 | 用户方程按调用时 MV 变换 | 桌面裁剪接口转换 |
| F06 | viewport、DepthRange、cull、scissor、smooth/flat | 覆盖/深度/颜色插值 | GL 左下坐标转换、flat 原图元末顶点颜色 | 同一语义 |
| F07 | aliased/smooth 点线、点大小数组/衰减/fade、point sprite | 专用线覆盖、覆盖 alpha | 点中心裁剪后展开、每单元 COORD_REPLACE | 桌面点状态转换 |
| F08 | 2 逻辑纹理单元、独立矩阵/坐标/env | 一采样器两遍 | texture 对象与描述符 | TexGen 转输入坐标 |
| F09 | POT 2D、全部 mip、REPEAT/CLAMP_TO_EDGE、6 MIN/2 MAG | 地址、过滤、LOD、cache | 上传、分配、完整性与空图像语义 | 桌面允许的调用转换 |
| F10 | A/L/LA/RGB/RGBA；UB/565/4444/5551 | 内部格式解码 | 上传布局与格式转换 | 同一纹理对象 |
| F11 | Tex(Sub)Image、CopyTex(Sub)Image、GENERATE_MIPMAP | 分段写回目标 | 拷贝、box mip 生成、更新同步 | 桌面调用转换 |
| F12 | OES_compressed_paletted_texture 的 10 种上传格式 | 解压后纹理采样 | palette4/8 × RGB8/RGBA8/565/4444/5551 解压 | 同驱动 |
| F13 | 六种纹理环境和完整 COMBINE | env0→env1 | 参数保存/查询 | 同驱动 |
| F14 | LINEAR/EXP/EXP2 雾 | 顶点因子、像素 RGB 混合 | 雾状态 | 显式 FogCoord/secondary color 不列为 ES 核心 |
| F15 | alpha/depth/stencil 全部比较、mask、清除 | 像素流水 | 默认状态、API 检查 | 同驱动 |
| F16 | 全部合法 BlendFunc、16 logic op、RGBA mask、dither | 像素流水 | 保存查询 | 同驱动 |
| F17 | PolygonOffset | setup 斜率与 Z 偏移 | factor/units | 同驱动 |
| F18 | ReadPixels、OES_read_format、pack alignment | 分段写回目标 | RGBA/UB、native565 打包读回 | 桌面读回转换 |
| F19 | SAMPLE_* state/query、Flush/Finish、Get/Is/Gen/Delete/Bind、hint、错误/字符串 | 提交、退休状态 | 全部 API 状态和错误、matrix-as-int-bits 核心查询 | 桌面状态和错误 |
| F20 | 对象运动/碰撞 | 无（本轮不做后处理 AA，DRAW_QUAD 由 DRAW_RECT 取代） | 驱动或应用执行 | 按桌面调用语义提交 |
| F21 | OES_draw_texture、aliased 点大小 1–64 与 point sprite | 屏幕矩形图元 DRAW_RECT 及矩形光栅（2.11）；大于 1 的 aliased 点由几何侧展开为矩形 | glDrawTex 转矩形记录；点大小与 COORD_REPLACE | 桌面 2D 贴图调用转矩形 |
| F22 | OES_texture_mirrored_repeat、OES_blend_subtract（含 REVERSE_SUBTRACT）、MIN/MAX 混合方程、OES_stencil_wrap、OES_texture_env_crossbar | 寻址、像素流水、COMBINE 源选择（2.11） | 状态与查询 | 同驱动 |
| F23 | 2D GUI 加速：填充、混合拷贝、缩放/旋转拷贝、A8 字形混合、局部刷新 | DRAW_RECT、线性存储纹理、tile 范围渲染（2.11） | LVGL/SDL2/Qt linuxfb 绘制后端 | — |
| F24 | DDR 矩形拷贝（源和目的可重叠） | COPY_RECT（2.11） | 窗口滚动、缓冲拷贝 | — |
| F25 | BGRA8888/BGRX8888 字节序的纹理和颜色目标（Linux XRGB8888/ARGB8888） | R/B 交换位（2.11） | 格式选择 | — |

所有配置必须保留 8 灯、2 逻辑纹理单元、1 用户裁剪面；小配置不得删除必需功能。

| 公开限制 | 必须提供的值 |
|---|---|
| MAX_LIGHTS / MAX_TEXTURE_UNITS / MAX_CLIP_PLANES | 8 / 2 / 1 |
| MODELVIEW/PROJECTION/TEXTURE 栈深度 | 16 / 2 / 每单元 2 |
| MAX_TEXTURE_SIZE | 1024（分块 POT 纹理与线性存储纹理相同） |
| SUBPIXEL_BITS | 4 |
| 点大小、线宽 | aliased 点 [1,64]（按 ES 规则取整）；smooth 点 [1,1]；aliased/smooth 线宽 [1,1]，宽线由驱动展开为三角形 |
| SAMPLE_BUFFERS / SAMPLES | 0 / 0；后处理 AA 不改变这两个值 |
| 目标位数 | 默认 R5/G6/B5/A0/D16/S8；可配 RGBA8/D24S8 |
| 浮点范围 | 位置/法线/其他值至少覆盖幅值 2^32；颜色/纹理至少 2^10 |
| 最大 viewport/目标尺寸 | **[待定 G2-02]**，公开初值 1280×720，必须覆盖 640×360 展示目标；硬件上限为 viewport 宽、高各 ≤4096（剔除与 setup 的精确整数面积按裁后坐标差 signed18 实现，驱动不得设置更大的 viewport） |

FBO、各向异性、matrix palette、stipple 和 ES 2.0 着色器不在本轮目标。NPOT 只以线性存储纹理提供（2.11：CLAMP_TO_EDGE、无 mip），不公布 OES_texture_npot。桌面兼容层的函数集合 **[待定 G2-02]**：初值为 GLQuake 与 Quake II GL 渲染器实际调用的全部函数，包括 immediate mode、QUADS/QUAD_STRIP/POLYGON、display list、TexGen（由顶点微码实现）、glOrtho/glFrustum、GL_CLAMP（按 CLAMP_TO_EDGE）；不得把该集合表述为完整桌面 GL 一致性。

### 2.2 原生命令与状态包

几何命令和像素命令必须放在同一条命令列表中，由 DESC_BASE、DESC_COUNT 和 DOORBELL 启动，并按列表顺序译码；两侧怎样并行、上一条列表未完成时怎样提交下一条，见第 5 节。命令必须以小端存于 DDR，列表基址 32 B 对齐，DESC_COUNT 为命令条数；每条命令 32 B，负载由地址引用。编码不与 v0.6 二进制兼容。

以下逐位布局已定稿（G2-03）。所有字为小端 uint32；表中没有列出的位和字必须写 0，硬件不检查保留位。

**命令头**：每条命令 32 B，按 32 B 对齐。word0[7:0] 为 opcode，word0[8] 为 slot（只用于 FRAME_BEGIN，其余命令写 0）；word1 为序号（FRAME_BEGIN、FRAME_END 为 frame_id，FENCE 为序列号，其余写 0）；word2 为负载或数据地址；word3–7 为命令参数。所有地址都是 32 位 DDR 物理地址。

| opcode | 命令 | 字段 | 行为 |
|---|---|---|---|
| 0x01 | STATE | word2 几何状态包地址、word3 像素状态包地址，均按 128 B 对齐 | 两个包都固定 128 B。几何侧每条 STATE 读取一次几何包；像素包由 tile 列表的状态项引用。只影响后续 draw；只改一份时，驱动沿用另一份原地址 |
| 0x02 | PROGRAM | word2 程序地址（32 B 对齐）；word3[9:0] 首行、[20:10] 行数 1–1024 | 每行在 DDR 中占 32 B：字节 0–7 为 64 位指令体，8–31 写 0，硬件不读。只影响后续 draw |
| 0x03 | CONSTANTS | word2 常量地址（16 B 对齐）；word3[6:0] 首索引、[14:7] 数量 1–128 | 每项为 16 B 的 vec4 FP32。只影响后续 draw；硬件必须等此前已接收的顶点全部完成后再写入 |
| 0x10 | FRAME_BEGIN | word0[8] slot；word1 frame_id；word2 目标描述符地址（32 B 对齐）；word3 裁剪记录区基址（128 B 对齐） | 槽为 FREE 后建立本槽所有权；此后的 draw、CLEAR、FRAME_END 都属于本槽 |
| 0x11 | CLEAR | word2 clear 记录地址（32 B 对齐） | 按命令顺序向相交的 tile 追加 clear 项；记录必须保持到本槽退休 |
| 0x20 | DRAW_ARRAYS | word3[2:0] 图元；word4 first；word5 count | 使用当前 STATE |
| 0x21 | DRAW_ELEMENTS | word2 索引地址（uint16，2 B 对齐）；word3[2:0] 图元；word5 count | 使用当前 STATE |
| 0x22 | DRAW_RECT | word2 矩形记录数组地址（128 B 对齐）；word5 count | 屏幕矩形图元，记录格式见 2.11；像素侧使用当前像素包，几何侧只用几何包的 scissor |
| 0x41 | FRAME_END | word1 frame_id；word3[4:0] tile x0、[9:5] y0、[14:10] x1、[19:15] y1（含两端） | 几何侧写出本槽全部列表尾块，此前几何和 bin 写响应完成后槽为 READY；同时按列表顺序交给像素侧，不阻塞译码。像素侧等槽 READY 后处理指定范围的 tile，最后一个目标 B 响应返回后更新 RETIRED_FRAME、置 IRQ_STAT.FRAME，槽恢复 FREE |
| 0x42 | FENCE | word1 序列号 | 此前所有命令及其写响应完成后写 FENCE_SEQ，再继续译码 |
| 0x43 | TEX_INVALIDATE | 无 | 按列表顺序交给像素侧，不阻塞译码；像素侧执行到它时清除整个纹理 cache 的有效位 |
| 0x44 | COPY_RECT | word2 源地址；word3 目的地址；word4[15:0] 源 pitch、[31:16] 目的 pitch；word5[15:0] 每行字节数、[31:16] 行数（均 ≥1） | 按列表顺序交给像素侧，不阻塞译码；像素侧等此前全部目标写响应返回后执行，语义同 memmove；见 2.11 |

图元编码与 GL 枚举值相同：0 POINTS、1 LINES、2 LINE_LOOP、3 LINE_STRIP、4 TRIANGLES、5 TRIANGLE_STRIP、6 TRIANGLE_FAN，7 保留。硬件必须按 ES 规则装配全部 7 种图元，包括 strip 奇数三角形的绕向和每个图元的 provoking vertex（F02）。内部索引只有 uint16，驱动把 UNSIGNED_BYTE 转为 uint16 并分批保持顺序。

状态必须分为几何状态包和像素状态包，两者都必须捕获不可变的 draw 版本，并在引用它们的 draw 执行期间保持不变：几何侧每个 draw 使用当前几何包；像素侧通过 tile 列表的状态项读取像素包。目标状态由 FRAME_BEGIN 的目标描述符给出，不放进状态包。顶点程序和常量由 PROGRAM、CONSTANTS 装入片上存储，几何包只给程序入口。正反面剔除和退化三角形剔除必须在写 tile 列表前完成；PolygonOffset 使用 setup 得到的深度斜率，在像素侧应用。GPU 不得在回放时读取已经被 N+1 覆盖的 N 全局状态。

**几何状态包**（128 B，按 128 B 对齐）：

| 字 | 字段 |
|---|---|
| w0–w11 | 6 个输入属性，依次为 position、normal、color、tex0、tex1、point size；属性 k 占 w(2k)、w(2k+1)：w(2k) 为地址（4 B 对齐）；w(2k+1)[7:0] 为 stride 字节数，[9:8] 为分量数−1 |
| w12 | [9:0] 程序入口行；[10] 使用双面扩展记录；[11] flat；[12] 用户裁剪面启用；[13] 剔除启用；[15:14] 剔除面：1 正面、2 背面、3 两面；[16] 正面方向：0 CCW、1 CW；[17] POINT_SMOOTH 副本（只用于 bin 的点 bbox，驱动必须与像素包 w0[1] 一致） |
| w13–w14 | viewport：w13[15:0] x、[31:16] y（signed16），w14[15:0] 宽、[31:16] 高；内部左上坐标 |
| w15–w16 | DepthRange near、far，FP32 |
| w17–w18 | scissor：w17[11:0] x、[23:12] y、[24] 启用；w18[11:0] 宽、[23:12] 高；bin 用它裁去不相交的 tile |

输入数组必须是 FP32。硬件按分量数读取，缺失分量按 (0,0,0,1) 补足。没有启用的数组，驱动必须把当前值写进一个 16 B 缓冲，地址指向它，stride 写 0；顶点程序不读取的属性不会被取数。DrawElements 的公开索引类型必须支持 UNSIGNED_BYTE/UNSIGNED_SHORT。64 B 原始顶点仅用于适合其字段的 D1 基准，不得把通用双 vec4 纹理输入强制截成 64 B。

**像素状态包**（128 B，按 128 B 对齐）：

| 字 | 字段 |
|---|---|
| w0 | [0] scissor 启用；[1] point smooth；[2] line smooth；[3] point sprite；[4]、[5] 纹理单元 0、1 的 COORD_REPLACE；[6] POLYGON_OFFSET_FILL；[7] flat；[8] 双面；[9] 正面方向 CW；[10] 雾；[11] alpha test；[12] depth test；[13] depth mask；[14] stencil test；[15] blend；[16] logic op；[17] dither；[21:18] RGBA 写 mask（R 在 [18]）；[24:22] alpha 函数；[27:25] depth 函数；[31:28] logic opcode |
| w1–w2 | scissor：w1[11:0] x、[23:12] y；w2[11:0] 宽、[23:12] 高 |
| w3–w4 | PolygonOffset factor、units，FP32 |
| w5 | [7:0] alpha ref（UNORM8）；[15:8]、[23:16]、[31:24] 雾颜色 R、G、B（UNORM8） |
| w6 | stencil：[2:0] 函数、[10:3] ref、[18:11] value mask、[26:19] write mask、[29:27] sfail 操作 |
| w7 | [2:0] zfail 操作、[5:3] zpass 操作；[9:6] blend src 因子、[13:10] blend dst 因子 |
| w8–w11 | 纹理单元 0，布局见下 |
| w12–w15 | 纹理单元 1，布局同上 |
| w16–w22 | 扩展字段（线性纹理、R/B 交换、镜像重复、COMBINE 交叉源、混合方程），见 2.11 |
| w23–w31 | 写 0 |

纹理单元 4 个字：t0[0] 启用、[3:1] 内部格式、[6:4] base format、[10:7] log2 宽、[14:11] log2 高、[18:15] mip 级数−1、[21:19] MIN、[22] MAG、[23] wrap S、[24] wrap T（0 REPEAT、1 CLAMP_TO_EDGE）、[27:25] env 模式；t1 第 0 级地址（64 B 对齐）；t2 env 常量色 RGBA8（R 在 [7:0]）；t3 COMBINE：[2:0] RGB 函数、[5:3] alpha 函数、[7:6]/[9:8]/[11:10] RGB source0–2、[13:12]/[15:14]/[17:16] alpha source0–2、[19:18]/[21:20]/[23:22] RGB operand0–2、[24]/[25]/[26] alpha operand0–2、[28:27] RGB_SCALE、[30:29] ALPHA_SCALE（0 为 1、1 为 2、2 为 4）。

| 字段 | 编码 |
|---|---|
| 比较函数（alpha/depth/stencil） | 0–7：NEVER、LESS、EQUAL、LEQUAL、GREATER、NOTEQUAL、GEQUAL、ALWAYS |
| stencil 操作 | 0–7：KEEP、ZERO、REPLACE、INCR、DECR、INVERT、INCR_WRAP、DECR_WRAP |
| blend 因子（src、dst 共用） | 0–10：ZERO、ONE、SRC_COLOR、ONE_MINUS_SRC_COLOR、DST_COLOR、ONE_MINUS_DST_COLOR、SRC_ALPHA、ONE_MINUS_SRC_ALPHA、DST_ALPHA、ONE_MINUS_DST_ALPHA、SRC_ALPHA_SATURATE；只能使用 ES 对 src、dst 各自允许的值 |
| logic opcode | 0–15：按 GL 的 CLEAR…SET 顺序 |
| 内部格式 | 0–7：RGBA8888、RGB888、LA88、L8、A8、RGB565、RGBA4444、RGBA5551 |
| base format | 0–4：A、L、LA、RGB、RGBA |
| MIN | 0–5：NEAREST、LINEAR、NEAREST_MIPMAP_NEAREST、LINEAR_MIPMAP_NEAREST、NEAREST_MIPMAP_LINEAR、LINEAR_MIPMAP_LINEAR；MAG 0 NEAREST、1 LINEAR |
| env 模式 | 0–5：MODULATE、DECAL、BLEND、REPLACE、ADD、COMBINE |
| COMBINE 函数 | RGB 0–7：REPLACE、MODULATE、ADD、ADD_SIGNED、INTERPOLATE、SUBTRACT、DOT3_RGB、DOT3_RGBA；alpha 只用 0–5 |
| COMBINE source / operand | source 0–3：TEXTURE、CONSTANT、PRIMARY_COLOR、PREVIOUS；RGB operand 0–3：SRC_COLOR、ONE_MINUS_SRC_COLOR、SRC_ALPHA、ONE_MINUS_SRC_ALPHA；alpha operand 0 SRC_ALPHA、1 ONE_MINUS_SRC_ALPHA |

纹理的全部 mip 级必须按固定规则连续存放，各级偏移由硬件从第 0 级地址、log2 宽高和内部格式推导，排列规则如下：每纹素字节数 b 为 RGBA8888、RGB888 取 4（RGB888 的第 4 字节写 0），LA88、RGB565、RGBA4444、RGBA5551 取 2，L8、A8 取 1。每级按 64 B 块存放，块内为 BW×BH 个纹素：b=1 为 8×8，b=2 为 8×4，b=4 为 4×4。第 k 级尺寸 `w=max(1,W>>k)`、`h=max(1,H>>k)`，每行 `ceil(w/BW)` 块、共 `ceil(h/BH)` 行块，块按行优先排列；纹素 (x,y) 位于块 `(y/BH)*ceil(w/BW)+x/BW`，块内偏移 `((y%BH)*BW+x%BW)*b`。第 0 级从描述符地址开始，第 k+1 级紧接第 k 级之后。纹素字为小端：16 位格式按 uint16 读取，RGB565 为 [15:11] R、[10:5] G、[4:0] B，RGBA4444 为 [15:12] R、[11:8] G、[7:4] B、[3:0] A，RGBA5551 为 [15:11] R、[10:6] G、[5:1] B、[0] A，LA88 为 [15:8] L、[7:0] A；RGBA8888 按 uint32 为 [7:0] R、[15:8] G、[23:16] B、[31:24] A，RGB888 同样占 4 字节，[31:24] 写 0；L8、A8 为一个字节。驱动上传时负责从 GL 字节顺序转换。驱动必须按该规则分配内存，并负责单级重新上传。纹理 cache 必须以 DDR 地址作为身份，不得使用应用对象名或对象版本；内存内容改变后的旧行由 TEX_INVALIDATE 清除。

**目标描述符**（32 B，FRAME_BEGIN 引用）：w0 颜色基址、w1 深度基址、w2 模板基址（仅 D16+S8 使用）；w3[15:0] 颜色 pitch 字节数；w4[15:0] 深度 pitch、[31:16] 模板 pitch；w5[11:0] 宽、[23:12] 高、[24] 颜色格式（0 RGB565、1 RGBA8888）、[25] 深度模板格式（0 D16 加独立 S8、1 D24S8 打包）、[26]/[27]/[28] 载入 C/D/S、[29]/[30]/[31] 写出 C/D/S；w6 变换后顶点区域基址（128 B 对齐）；w7 bin 基址（64 B 对齐，不得为 0）。各区域容量由驱动按实际裁剪扩增和 draw 数分配，硬件不检查。颜色、深度、模板基址必须 64 B 对齐，三种 pitch 必须是 32 B 的倍数（每行起点落在 256 位 beat 边界上）；由驱动保证，硬件不检查。在 SoC 中使用时，驱动另按 edrv32-soc-spec 的 Surface 规则取 4 KiB 基址。目标按行存放，第 0 行在最上方，像素 (x,y) 位于 `基址+y*pitch+x*每像素字节数`。像素字布局（小端）：RGB565 为 [15:11] R、[10:5] G、[4:0] B；RGBA8888 为 [7:0] R、[15:8] G、[23:16] B、[31:24] A；D16 为 uint16；S8 为一个字节；D24S8 为 [23:0] D24、[31:24] S8。D24S8 只写出 D 或只写出 S 时，必须用 WSTRB 只写对应字节，不得改动另一字段；不载入的通道在 tile 内初值为 0。

**clear 记录**（32 B，按 32 B 对齐）：r0 清除颜色 RGBA8（R 在 [7:0]），像素侧按目标格式和 dither 转换；r1[23:0] 清除深度（目标深度格式的整数，D16 在 [15:0]）、[31:24] 清除模板值；r2[0]/[1]/[2] 清除 C/D/S、[6:3] RGBA 写 mask、[7] depth mask、[15:8] stencil write mask、[16] scissor 启用、[17] dither；r3[11:0] scissor x、[23:12] y；r4[11:0] 宽、[23:12] 高。

### 2.3 变换后顶点和 bin 格式

DDR 变换后记录必须保留 FP32 属性，不得改为 FP16。每个顶点必须有一份 64 B 主记录；启用双面光照的 draw 还必须有 32 B 扩展记录。是否使用扩展记录由 draw 状态决定，同一 draw 的全部顶点必须使用同一格式；不使用扩展记录的 draw 不得读写扩展数据。全部字段为小端，未启用的属性写 0，不参与 setup。

| 主记录字节 | 内容 |
|---|---|
| 0–7 | sx、sy，各 signed32 Q4 容器；有效屏幕精度至少 4 小数位 |
| 8–59 | 13×FP32，依次为 Z、1/w、s0/w、t0/w、q0/w、s1/w、t1/w、q1/w、R、G、B、A、fog |
| 60–63 | 保留，写 0 |

| 扩展记录字节 | 内容 |
|---|---|
| 0–15 | 背面 R、G、B、A，各 FP32 |
| 16–31 | 保留，写 0 |

主记录必须按 64 B 对齐。使用扩展记录的顶点必须占用按 128 B 对齐的 128 B 槽，主记录在偏移 0，扩展记录在偏移 64；只传输这 96 B，偏移 96–127 不读写。流量必须按实际格式计算，使用扩展记录的 draw 按 96 B 计算。同一帧槽内，每个输出记录地址只能写一次，槽退休后才能复用。

记录必须按以下规则分配，使 DDR 中的记录和列表内容确定：

- 顶点记录从目标描述符 w6 的顶点区基址开始，按顶点在索引缓存中未命中的顺序依次分配；使用扩展记录的 draw 开始时，分配位置先向上对齐到 128 B。变换后位于全部启用裁剪面内侧（距离都 ≥0）且 W>0 的顶点，变换完成时分配并写出记录；其他顶点不分配记录。
- 裁剪产生的记录从 FRAME_BEGIN word3 的裁剪记录区基址开始，按图元顺序、每个图元内按裁剪输出顺序依次分配，规则同上。裁后多边形里原本在内侧的顶点沿用其顶点记录；交点、以及 flat 裁剪图元的全部顶点使用新的裁剪记录。不同图元的交点不共享记录。
- 两个区都从 FRAME_BEGIN 开始重新计数，容量由驱动保证。setup 锚点必须从裁后顶点重算，不能依赖每 tile 改写顶点。

flat 着色时，未裁剪三角形必须按列表项中的 provoking 序号选择颜色。裁剪后的 flat 三角形必须使用独立的顶点记录，所有输出顶点的正面颜色和已启用的背面颜色都必须等于原图元 provoking 顶点的颜色；不得改写其他图元共用的记录。

bin 必须为每个 64×64 tile 按原 draw/图元顺序保存一串列表项，不得按材质重排。列表不保存三角形编号，也不使用源三角形索引表或段头。每项为三个小端 uint32，共 12 B：

| 字段 | 内容 |
|---|---|
| word0[26:0]、word1[26:0]、word2[26:0] | 记录地址除以 32 |
| word0[29:27] | 类型：0 三角形、1 线、2 点、3 状态、4 clear、5 矩形；其余编码保留 |
| word0[31:30] | 三角形 provoking 顶点序号 0–2；其他类型写 0 |
| word1[31:27]、word2[31:27] | 写 0 |

三角形使用三个顶点地址，线使用前两个，点使用第一个。状态和 clear 项的 word0 分别给出像素状态包和 clear 记录的地址。没有使用的地址字段写 0；像素状态包必须按 128 B 对齐，clear 记录必须按 32 B 对齐。矩形项的 word0 给出矩形记录地址（128 B 对齐，2.11）。

列表块为 64 B，按 64 B 对齐，存放最多 5 项（word0–14）。word15[25:0] 为下一块地址除以 64，0 表示结束；word15[28:26] 为有效项数 0–5，word15[31:29] 写 0。每个 tile 的首块必须位于 `bin基址+64×tile序号`，tile 序号按行优先计算，不另设首地址表；空 tile 也必须写有效项数为 0 的首块。后续块从首块区域之后按顺序分配，bin 基址不得为 0。硬件必须先分配下一块，再一次写出已满的 64 B 块；写出后不得回读或改写。FRAME_END 必须写出所有尾块，包括没有填满的块和空 tile 的首块。

每个 tile 必须记录当前帧槽最近写入的像素状态包地址，开始一个新的帧槽时为无效。图元的像素状态包地址不同时，必须先追加状态项，再追加图元项；只改变几何状态包不追加状态项。clear 必须按命令顺序追加到相交的 tile。

尾块缓冲必须支持最多 240 个 tile，共 15360 B，只需支持一个正在构建的帧槽。bank 映射、逐拍端口预约，以及顶点 cache 如何存放主记录和扩展记录 **[待定 G2-05]**；尾块缓冲初值为 8 个 32 位字 bank，每个 480 行。

### 2.4 顶点微码 ISA 与算术

每上下文必须有 32 个 vec4 FP32 寄存器；源必须支持 xyzw swizzle 和 negate，src0 还必须支持 absolute；目的写 mask 必须保留未写分量。src0 只能是 RF；src1、src2 可以是 RF 或 draw 常量（7 位索引、128 vec4），常量在 draw 期间不可变，直接作为指令源读取，没有 LOAD_CONST 指令。每条指令最多读取 3 个源，其中最多 2 个不同常量。驱动必须把可交换运算的常量放到 src1/src2，把需要 absolute 的源放到 src0。硬件必须互锁全部数据相关和写回冲突，结果必须与逐条串行执行逐位相同；驱动不需要为流水排程。

| 指令类 | 必须提供的语义 |
|---|---|
| LOAD_ATTR、STORE_VERTEX、END | 读属性、输出字段、等待本顶点所有输出完成 |
| MOV、ADD、MUL、FMA、MIN、MAX、SELECT | vec4、逐分量 mask；FMA 只在末尾舍入一次 |
| DP3、DP4 | 3/4 个逐级 FP32 乘积，平衡 FP32 加法树；DP3 第四乘积为 0，标量结果写 x，可 swizzle 广播 |
| RCP、RSQ、LOG2、EXP2 | 标量 SFU；pow 必须由 LOG2→MUL→EXP2 组成 |
| LOOP、ENDLOOP、LOAD_CONST_REL | 定次数灯循环、base+lamp_index×stride+field；初值计数 1..8、方向灯 stride2、完整灯 stride8；默认程序应完全展开 |

程序存储必须为 1024 行，每行为 64 位指令体。指令体（小端 uint64）：

| 位 | 字段 |
|---|---|
| [4:0] | opcode：0 END、1 MOV、2 ADD、3 MUL、4 FMA、5 MIN、6 MAX、7 SELECT、8 DP3、9 DP4、10 RCP、11 RSQ、12 LOG2、13 EXP2、14 LOAD_ATTR、15 STORE_VERTEX、16 LOOP、17 ENDLOOP、18 LOAD_CONST_REL，其余保留 |
| [9:5] | dst：RF 寄存器号；STORE_VERTEX 为输出槽 |
| [13:10] | 写 mask，[10] 为 x |
| [18:14] | src0 RF 寄存器号 |
| [26:19] | src0 swizzle：每个结果分量 2 位，[20:19] 为 x 分量取自的源分量 |
| [27]、[28] | src0 negate、absolute |
| [29] | src1 类型：0 RF、1 常量 |
| [36:30] | src1 索引（RF 只用 [34:30]） |
| [44:37] | src1 swizzle，格式同 src0 |
| [45] | src1 negate |
| [46]、[53:47]、[61:54]、[62] | src2 类型、索引、swizzle、negate，格式同 src1 |
| [63] | 写 0 |

| 指令 | 操作数 |
|---|---|
| ADD、MUL、MIN、MAX、DP3、DP4 | src0、src1 |
| FMA | src0*src1+src2，末尾舍入一次 |
| SELECT | src0 符号位为 0 选 src1，否则选 src2（2.4 特殊值规则） |
| MOV、RCP、RSQ、LOG2、EXP2 | 只用 src1；SFU 取 src1 的 x 分量并广播 |
| LOAD_ATTR | src1 索引 [2:0] 为属性号（0 position、1 normal、2 color、3 tex0、4 tex1、5 point size），类型位写 0 |
| STORE_VERTEX | 输出槽（0 position、1 color、2 back_color、3 tex0、4 tex1、5 fog、6 用户面距离、7 点大小）写入 src1；fog、用户面距离和点大小只取 x |
| LOOP | src1 索引 [2:0] 为次数−1（1–8 次）；不允许嵌套 |
| ENDLOOP、END | 无操作数 |
| LOAD_CONST_REL | 读常量 `src1索引+lamp_index×stride` 到 dst；stride 为 src2 索引 [3:0]；base 与 field 由驱动合并进 src1 索引 |

程序必须按状态加载，不能假设所有变体常驻。

FP32 基本运算必须按 IEEE 754 单精度 round-to-nearest-even 逐操作舍入；点积必须逐级舍入，不能以融合点积替代。非正规数必须按 IEEE 输入和输出，不得清零；±0 和 ±Inf 按 IEEE；任何 NaN 结果必须输出 0x7FC00000。MIN/MAX 必须按位模式的全序比较：负数的有序键为按位取反，非负数为最高位置 1，比较有序键，因此 −0 小于 +0，NaN 排在同号 Inf 之外。MIN/MAX 选中的值为 NaN 时属于 NaN 结果，输出 0x7FC00000。MOV 和 SELECT 只复制所选源（经源修饰后）的位模式，不改写 NaN。SELECT 必须只看条件的符号位：为 0 选第一源，为 1 选第二源，−0 选第二源。SFU 定义域按公开 GL 表达式处理；不得把研究脚本未覆盖范围声称为已验证。

SFU 必须采用小表：RCP64、RSQ64（均两次 Newton）、LOG49 双表和 EXP64 五阶残差，表存一块 DRM；setup 必须使用独立读口共享倒数种子。SFU 与 vec4 算术的延迟和发射间隔由实现决定，不影响结果。

顶点程序必须实现 MV/P、逆转置法线、NORMALIZE/RESCALE_NORMAL、方向/位置光、spot、衰减、ambient/diffuse/specular/emission、shininess 0..128、双面材质、两套完整纹理矩阵、用户面距离与雾。驱动可折叠不可变常量，但必须保持对应数值语义。

### 2.5 裁剪、投影、分块

三角形必须依次按 x+w、w−x、y+w、w−y、z+w、w−z 和启用的用户面距离裁剪；距离 ≥0 为内侧。交点每属性必须使用对称式 `(a*d_b−b*d_a)/(d_b−d_a)`；共享边两遍历方向必须得到相同结果。每条被裁边必须先算 `r=RCP(RN(d_b−d_a))` 一次，每属性再按 `RN(RN(RN(a*d_b)−RN(b*d_a))*r)` 计算，全部为 FP32 RNE 运算；结果为 ±0 时一律写 +0。交换 a、b 时分子和分母只变号，结果逐位不变。裁剪前必须保存 flat 的原图元 provoking color；每个面按如下顺序处理多边形：从边（最后一个点→第一个点）开始，依次处理每条边 a→b；a、b 跨越该面时先输出交点，b 在内侧时再输出 b。裁后多边形按扇形拆分为 (v0,vi,vi+1)，v0 为最后一个面输出的第一个点；线段只把在外侧的一端替换为交点。下一面的距离必须由交点的位置重新计算（x+w 为一次 FP32 ADD，w−x 为 ADD(w,−x)，其余同理），用户面距离作为属性插值。裁后仍有 W≤0 顶点的图元必须丢弃。线按同样规则裁剪两端；点只按中心判断，中心在外侧即丢弃。不得沿用 v0.6 的 W_NEAR/保护带代替标准六面。

透视除法后必须映射 `sx=16*(VPx+VPw*(X/W+1)/2)`，`sy=16*(VPy+VPh*(1−Y/W)/2)`，一次量化到 Q4；深度必须为 `near+(far−near)*(Z/W+1)/2`。计算顺序必须为：r=RCP(W)，x=X*r、y=Y*r、z=Z*r 各一次 FP32 MUL，`sx=FMA(x,8*VPw,16*VPx+8*VPw)`、`sy=FMA(y,−8*VPh,16*VPy+8*VPh)` 后按 RNE 转为 Q4 整数，`Zn=FMA(z,(far−near)/2,(far+near)/2)`；常数由几何包精确换算：`8*VPw`、`16*VPx+8*VPw` 等为整数精确转 FP32，`(far−near)/2=RN(far−near)*0.5`，`(far+near)/2=RN(far+near)*0.5`。投影后按 2.7 的有向面积剔除：面积为 0 的三角形必须丢弃，剔除面由几何包给出。驱动必须将 GL 左下坐标转换为内部左上坐标，front face 判定必须保持公开 API 定义。不得用饱和屏幕坐标制造边。

bin 必须覆盖裁后图元 bbox 与目标/scissor 相交的 64×64 tile，边界 tile 必须只写有效像素。bbox 按像素中心计算：`x0=ceil((min(sx)−8)/16)`、`x1=floor((max(sx)−8)/16)`，y 同理；与目标和启用的 scissor 求交后，tile 范围为 `x0>>6..x1>>6`、`y0>>6..y1>>6`，为空时不写列表项。aliased 点的 bbox 为其中心所在像素 `(floor(sx/16),floor(sy/16))`；smooth 点的 bbox 按中心 ±16（Q4）、线（aliased 与 smooth）按两端点 min/max 两轴各扩 16（Q4）后再按上式取像素中心范围；均再与目标和 scissor 求交。每个 tile 的列表项按图元顺序追加；当前块已有 5 项时再追加，必须先按顺序分配下一块，再写出已满的块。CLEAR 按 clear 记录的 scissor（未启用时为整个目标）求交后追加到 tile。索引缓存必须为 64 项、全相联、按插入先后替换（FIFO），只在未命中时插入，每条 DRAW 开始时清空；以输入索引识别（DRAW_ARRAYS 的索引为 first+i）。每项保存该顶点的全部顶点程序输出（裁剪需要）和顶点记录地址（若已分配）。查找按图元进行：先按输入位置把索引装配成图元，再对每个图元按装配后的顶点顺序（strip 奇数三角形为调换后的顺序）逐个查找，未命中时变换；相邻图元共用的顶点每个图元都查一次，被 FIFO 淘汰后重新变换并分配新记录。凑不成图元的尾部索引不查找、不变换；LINE_LOOP 的闭合段再次查找首索引。tile 顶点 cache 初值为 64 个顶点，用记录地址识别；帧槽复用时必须清除该槽对应的有效位。索引缓存每项的存储布局和 tile 顶点 cache 存放扩展记录的方式 **[待定 G2-05]**。跨 tile 的 setup 必须读取同一组裁后顶点并使用相同源锚点。

### 2.6 setup 与插值的精度规则

以下 R 表示最近舍入、恰好半数时远离零；它用于整数块浮点，与 FP32 RNE 分开。未写 R 的乘加必须完整扩展，不截断、不饱和、不回绕。N48(m,e) 必须把 `m*2^e` 舍入为 signed48 尾数与 signed10 指数，0 记 (0,0)；舍入进位必须重新规格化一次。

1. 面积必须由 Q4 屏幕坐标的精确整数边函数计算；正面积排序后，以 `anchor=(64*floor(min(sx)/1024),64*floor(min(sy)/1024))` 为规范源锚点。锚点不得随 tile/scissor 改变。
2. 面积倒数必须保留指数：`k=floor(log2(A))`，m 为 [1,2) Q31，64 项共享 RCP 种子转换 Q31，再做两次 `y=R(y*(2*2^31−R(m*y/2^31))/2^31)`；倒数物理值 `y*2^(−31−k)`。不得先把小 1/A 量化为固定 Q31。
3. 每属性顶点必须先 N48，再按三个顶点中**非零值**的最大指数对齐，得到 v0/v1/v2；零值不参与选择指数，对齐后仍为 0；三个值都为 0 时指数取 0。令 d1=v1−v0、d2=v2−v0；dx1/dy1、dx2/dy2 为相对顶点 Q4 差。分子 `nx=d1*dy2−d2*dy1`、`ny=dx1*d2−dx2*d1` 必须保留完整 signed82，再 N48；不得在相减前分别截去乘积低位。
4. gx/gy 必须分别为分子 N48（指数加 4，梯度单位为每像素）乘面积倒数再 N48。两个非零块浮点数相加必须以 `max(ea,eb)−3` 对齐、R 后相加再 N48；一个加数为 0 时，结果必须等于另一个加数，不得先对齐或舍入；两个都为 0 时结果为 (0,0)。乘法必须先完整积再 N48。
5. 在锚点像素中心求 `S=v0+gx*(16*ax+8−sx0)/16+gy*(16*ay+8−sy0)/16`，必须按先 x/y 局部乘积 N48、相加 N48、再加 v0 N48 的次序。S/gx/gy 必须在源锚点选同一指数 e：对三者中的**非零值**计算“指数＋尾数绝对值的位宽”，e 为其中最大值减 47；三者都为 0 时 e 取 0。再以 e 对三者做最近舍入，得到 signed48；舍入溢出时 e 加1后重新量化。
6. 每 tile 重建必须得到相同 `(S,gx,gy,e)`（Z、RGBA、雾随后按第 11 条转为定点）；tile 原点 `(tx,ty)` 必须只作整数 `S'=S+(tx−ax)*gx+(ty−ay)*gy`。S'、像素整数步进及送往透视归一化和量化的输入必须保留 signed62（v0.28 的 4096 viewport 加 64 像素锚点对齐，|T|<(1+2×4162)×2^47<2^61）；`tx−ax`、`ty−ay` 以 tile 为单位每轴 7 位无符号；gx/gy/e 不得逐 tile 重量化。平面只在片上在途存储，不得写 DDR 平面表。
7. 纹理坐标属性的像素值必须为 `T=S'+(x−tx)*gx+(y−ty)*gy`，物理值 `T*2^e`。逐行/逐 lane 增量计算必须与直接求值逐位相同。重定位和步进不得再舍入。helper 像素同样求值。
8. 深度、RGBA、fog 必须按屏幕线性规则插值；纹理必须独立处理 `s_j/w,t_j/w,q_j/w`，取 `s_j/q_j,t_j/q_j`。q0=q1=1 时可共用 1/w；必须保留一般两分母能力。
9. 透视后归一化算术初值沿用 v0.6 §2.13 第8–12条的18位幅值、signed10指数、3保护位对齐、倒数和每次 N 舍入位置，输入平面改为上述 T/e；Q8 UV 输出不得饱和。零值规则同第3–5条：选择对齐指数时不看零值，一个加数为 0 时结果等于另一个加数。像素处 q 平面为 0 时，该纹理单元的 s/q、t/q 输出 0；负分母按符号正常计算，不丢弃像素。输入为第7条的 T/e，不再经过 FP32。
10. LOD 必须在屏幕偶数对齐 2×2 组计算；覆盖组内四 helper 均参与，包括目标/scissor 外点。必须取四对相邻像素的 U/V 差绝对值最大值作为跨度，按 v0.6 Q16 差分和 Q8 log2 表定义计算。深度/颜色输出必须在指定输出点量化到目标位宽，输出比例 M：D16 为 65535，D24 为 2^24−1，RGBA8 为 255。三角形、线和点的 Z、RGBA、雾按第 11 条定点求值；矩形的常量 Z（2.11）必须把 FP32 精确值乘 M 后一次 R 再夹至 [0,M]。颜色的输出点和量化见 2.9：从该点的值一次 R 到目标位宽，不得在输出点之后再插入一次 8 位量化。

11. Z、RGBA、雾必须在得到 tile 原点平面 `(S',gx,gy,e)` 后转为每图元 Q16 定点平面：输出比例 M 为 RGBA 255、雾 4096、Z 2^D−1；对 X∈{S',gx,gy} 取 `P_X=R(X*M*2^(e+16))`（e+16≥0 时为精确左移），只保留低 W 位，W 为 RGBA 26、雾 31、Z 42。三角形启用 PolygonOffset 时 P_S 再加 `R(max(abs(gx),abs(gy))*2^e*M*factor*2^16)+R(units*2^16)`（两项分别舍入），factor、units 为像素包 w3、w4 的精确值。像素值 `T=P_S+(x−tx)*P_gx+(y−ty)*P_gy` 按 W 位回绕求和后作有符号数，输出为 `floor((T+2^15)/2^16)` 夹到 [0,M]；雾的输出即 Q12 雾因子。helper 像素不求这些值。与按第 6–7 条精确求和再一次 R 相比，只有离舍入点不到约 2^−10 LSB 的值可能差 1（模型实测约 0.02% 像素，设计记录 2026-12-03-gpu2-fixed-planes）。

setup 的乘法器数量、在途三角形数和暂存组织由实现决定，吞吐见第 7 节。能力必须容纳一般纹理投影和双面所需属性；11/16 属性仅是性能计费样本，不得删除完整 ES 属性。

### 2.7 光栅、点线和覆盖

像素中心必须为 `(16x+8,16y+8)`；边函数必须为 `(bx−ax)*(py−ay)−(by−ay)*(px−ax)`。正面积三角形三边均 >0，或 =0 且为 top-left 边时覆盖；top-left 必须为 by<ay 或 by=ay 且 bx>ax。面积0必须丢弃。共享边必须恰好覆盖一次。

并行 lane 只能改变服务率，不得改变 primitive 顺序。线必须采用 diamond-exit 和半开终点，strip 共享端点不得重复 blend/stencil；Z 沿屏幕线性、纹理沿线透视。点必须先按中心裁剪再展开，sprite 两单元 COORD_REPLACE 必须独立。smooth 点/线覆盖因子必须乘入 alpha，由专用 width1 覆盖发生器产生，不能用普通两三角矩形代替 diamond-exit。覆盖值按距离查表（G2-09，用户 2026-11-29 选定）：

- 点：dx、dy 为像素中心与点中心之差（1/16 像素整数），q=dx²+dy²；q<256 的像素为候选，覆盖 c=TP[q>>2]，TP 为 64 项 8 位表；q≥256 不产生片元。
- 线：主轴推进和半开终点与 aliased 线相同；在每个主轴位置上，取垂直距离平方 d²<1 像素² 的像素：d² 由该像素中心的边函数平方乘以 setup 用共享倒数单元求得的 1/线长² 得到（不求平方根），d² 以 1/64 向下取整得 k，覆盖 c=TL[k]（64 项 8 位表），d²≥1 不产生片元。精确运算顺序见附表 A。
- TP 按半径 0.5 圆盘、TL 按宽 1 线带与单位像素的方向平均重叠面积生成；表值、取样和运算顺序见附表 A，RTL 以常量表实现。
- 覆盖 c/255 在 2.9 第 1 步的位置乘入 alpha；c=0 不产生片元。smooth 点和线宽度只支持 1；aliased 点大于 1 时按 2.11 展开为矩形。

### 2.8 纹理、cache 与 LOD

内部纹理格式必须支持 A8、L8、LA88、RGB565、RGBA4444、RGBA5551、RGB8、RGBA8；base format 必须独立保留。按 ES 1.1.12 表 3.14，A 展开为 (0,0,0,A)，L 为 (L,L,L,1)，LA 为 (L,L,L,A)，RGB 为 (R,G,B,1)，RGBA 保持不变。低位宽颜色必须按位复制展开到8位，过滤必须作用于未预乘 RGBA。

每 mip 必须支持1×1起 POT 图像和完整级链；每级尺寸 max(1,base>>level)，border=0。REPEAT 必须在每一级按尺寸取模，CLAMP_TO_EDGE 必须在过滤 tap 寻址时夹边，MIRRORED_REPEAT（2.11）必须在每一级按 2 倍尺寸取模后镜像。MIN 六模式为 NEAREST、LINEAR 及其 NEAREST_MIPMAP_NEAREST、LINEAR_MIPMAP_NEAREST、NEAREST_MIPMAP_LINEAR、LINEAR_MIPMAP_LINEAR；MAG 为 NEAREST/LINEAR。

坐标必须先乘该级尺寸并转换至 Q8 纹素单位。nearest 必须取 floor(u)；linear 必须减半纹素，再按 Q8 小数生成四权重，以 R(sum/65536) 逐 RGBA 过滤。跨 mip linear 必须按 Q8 小数 R((a*(256−f)+b*f)/256)。mip-nearest 必须取最近级而非一律 floor。MIN/MAG 必须先用未夹至非负值的 λ 判定：MAG=LINEAR 且 MIN 为 NEAREST_MIPMAP_NEAREST 或 NEAREST_MIPMAP_LINEAR 时 c=0.5，否则 c=0；λ≤c 必须使用 level0 的 MAG，其余必须使用 MIN。精确 Q8 计算与 mip tie **[待定 G2-10]**，初值 mip-nearest 采用 ceil(λ+0.5)−1 并夹至合法级。两套一般 q 必须分别计算坐标和 LOD。

texture cache 必须只缓存 DDR texture 对象，默认64 KiB，可配128/192 KiB；不得继续使用旧版两半常驻纹理 RAM 语义。一个采样器必须先 texture0/env0，再 texture1/env1，disabled stage 必须跳过；反馈必须保存 PRIMARY/PREVIOUS 和阶段身份。cache refill/eviction 不得改变输出；更新同一纹理时，驱动必须先等待此前采样者退休，再改写内存并完成 BSP 一致性操作，然后提交 TEX_INVALIDATE，之后才能提交使用新内容的绘制。像素侧按列表顺序执行，FRAME_END 和 TEX_INVALIDATE 之间不得重排。只支持整个 cache 失效，不支持按地址范围失效。cache 的 line、组相联、bank 和 miss 处理由实现决定，必须满足第 7 节服务率。不得因 miss 或合法大纹理改用低质量纹理。

### 2.9 纹理环境、雾和像素运算

每 stage 必须支持 MODULATE/REPLACE/DECAL/BLEND/ADD/COMBINE，并依 base format 保留不参与的颜色/alpha。COMBINE 必须支持独立 RGB/alpha sources TEXTURE/CONSTANT/PRIMARY_COLOR/PREVIOUS、合法 operand 与反相、scale1/2/4；运算必须包括 REPLACE/MODULATE/ADD/ADD_SIGNED/INTERPOLATE/SUBTRACT、RGB DOT3_RGB/DOT3_RGBA。输入和输出都是 UNORM8。每个环境和 COMBINE 表达式必须按 ES §3.7.12 的精确值计算完整和，包括 scale，不得先舍入各乘积，再一次 R 到 UNORM8 并夹到 [0,255]；R 为最近舍入，恰好半数时远离零。operand 反相为精确的 255−x；ADD_SIGNED 的 0.5、DOT3 的 0.5 和 4 倍都按精确值参与完整和。单乘积的 MODULATE 等价于 R(a*b/255)。

颜色流水的量化点固定如下，与是否启用纹理、雾或混合无关：插值得到的 RGBA 先夹到 [0,1]，再按 R(c*255) 转为 UNORM8，作为 PRIMARY；env、雾、coverage 和 alpha test 都使用 UNORM8；BlendFunc 的源和目的都是 UNORM8（RGB565 目的值按位复制展开），两乘积之和保留精确值，一次 R 到目标位宽；不混合时，UNORM8 源值一次 R 到目标位宽（RGBA8888 不变，RGB565 为 R(c*31/255)、R(c*63/255)）。深度不经过这条流水，按 2.6 第10条从精确值量化。

令 C/A 为前一stage颜色/alpha，T/B 为纹理颜色/alpha，K 为环境常量；PRIMARY 必须为原插值颜色，stage0 的 PREVIOUS 必须为 PRIMARY。传统五种环境必须按base format更新实际通道（L/LA视为含RGB，A-only不含RGB）；COMBINE必须使用格式展开后的完整RGBA。结果必须夹至[0,1]。

| 环境 | RGB | alpha |
|---|---|---|
| REPLACE | 含RGB时T，否则C | 含alpha时B，否则A |
| MODULATE | 含RGB时C*T，否则C | 含alpha时A*B，否则A |
| ADD | 含RGB时C+T，否则C | 含alpha时A*B，否则A |
| BLEND | 含RGB时C*(1−T)+K*T，否则C | 含alpha时A*B，否则A |
| DECAL | RGB纹理为T，RGBA纹理为C*(1−B)+T*B | A；其他base format按ES规定的未定义语义，不额外承诺输出 |
| COMBINE | 按合法RGB source/operand构造a0/a1/a2再运算 | 按合法alpha source/operand构造b0/b1/b2再运算 |

COMBINE 的表达式必须分别为REPLACE=a0、MODULATE=a0*a1、ADD=a0+a1、ADD_SIGNED=a0+a1−0.5、INTERPOLATE=a0*a2+a1*(1−a2)、SUBTRACT=a0−a1；alpha同形。DOT3必须为4*sum((a0.rgb−0.5)*(a1.rgb−0.5))，广播至RGB；DOT3_RGBA还必须广播alpha并忽略独立alpha表达式。合法RGB operand必须支持SRC_COLOR/ONE_MINUS_SRC_COLOR/SRC_ALPHA/ONE_MINUS_SRC_ALPHA，alpha operand只取后两者；相应scale后必须夹取。

雾因子必须在顶点按 abs(ze) 计算并夹到[0,1]：LINEAR=(end−d)/(end−start)，EXP=exp(−density*d)，EXP2=exp(−(density*d)^2)。插值后必须在两纹理环境之后执行 `RGB=f*C+(1−f)*fogRGB`，alpha 不变。插值后的 f 按 2.6 第 11 条得到 Q12（1.0 为 4096，13 位），按 `R((f*C+(4096−f)*fogRGB)/4096)` 一次舍入。

像素必须按以下顺序串行等效：

1. coverage/scissor/目标范围；texture0/env0→texture1/env1→fog→smooth coverage alpha；coverage 乘 alpha 后一次 R。
2. alpha test（NEVER/LESS/EQUAL/LEQUAL/GREATER/NOTEQUAL/GEQUAL/ALWAYS）。alpha=0 不得无条件丢弃。
3. stencil test：`ref&readmask` 与 `stored&readmask` 比较；失败执行 sfail 并结束。
4. depth test（同8函数）；失败执行 zfail，通过执行 zpass。disabled depth 必须视为通过并禁止写深度；enabled 时 depth mask 控制写入。
5. stencil KEEP/ZERO/REPLACE/INCR/DECR/INVERT/INCR_WRAP/DECR_WRAP，INCR/DECR 必须饱和，INCR_WRAP/DECR_WRAP 按 8 位回绕；写入必须受 write mask 控制。
6. logic op 关闭时按合法源/目的 BlendFunc 相加、夹取；必须支持 ZERO/ONE、SRC/DST_COLOR及反相、SRC/DST_ALPHA及反相、源 SRC_ALPHA_SATURATE。源项和目的项两个乘积必须以完整精度相加后一次 R 再夹取，不得先舍入各乘积；SATURATE 的 RGB 因子为 min(As,1−Ad)，按 UNORM8 精确比较。无目标 alpha 时 Da=1，SATURATE 的 alpha 因子=1；不得沿用 v0.6 的因子集合替代缺失项。混合方程（2.11）为 SUBTRACT 时取源项−目的项、REVERSE_SUBTRACT 取目的项−源项，均以完整精度相减后一次 R 再夹到 [0,1]；MIN/MAX 逐通道取源值与目的值的最小/最大，不乘因子。
7. 转换至目标表示后执行16种 logic op：CLEAR/AND/AND_REVERSE/COPY/AND_INVERTED/NOOP/XOR/OR/NOR/EQUIV/INVERT/OR_REVERSE/COPY_INVERTED/OR_INVERTED/NAND/SET；logic 开启必须旁路 blend。dither 初值恒等，但 enable 必须保存/查询且默认开启。
8. RGBA 各通道 mask 合并旧存储值。RGB565 的 A mask 无写效果。连续同像素/同目标字的 RMW 必须保持上述顺序。

提前深度/模板测试：alpha test 关闭（或 alpha 函数为 ALWAYS）时，片元必须在纹理采样之前完成第 3～5 步的 stencil/depth 测试和写入；未通过的像素不得发起纹理采样，也不进入后续颜色步骤。可见结果必须与上面的串行顺序逐位一致。alpha test 开启时，深度和模板写入依赖纹理之后的 alpha，必须在 alpha test 之后按串行顺序执行；同一 tile 内从这种状态切回提前测试时，后面的片元必须等此前片元的深度和模板写入完成后再测试。

PolygonOffset 必须在深度比较前加 `max(abs(dz/dx),abs(dz/dy))*factor+r*units`；r 必须为 1/(2^D−1)，D 为目标深度位数。偏移量按 2.6 第 11 条以 Q16（斜率项和 units 项各一次 R）加到 Z 定点平面的起点，随像素输出一次 R，再夹到 [0,2^D−1]。clear 必须遵守 scissor、RGBA/depth/stencil mask，且必须保留未写通道。

### 2.10 tile load/store、ReadPixels 与可选功能

每一段（第5节）必须按命令顺序处理 tile；保留目标时必须 load 旧 C/D/S，clear 只可替代其实际覆盖且允许写入的位。store 必须写出后续提交需要的 C/D/S，不能仅写颜色而丢失后续使用的 D/S。RGB565/D16/S8 每像素5 B；完整保留的一段读写共10 B/像素。

ReadPixels/CopyTex/Finish 必须先使此前相关 tile 和最后写响应完成：驱动按第5节结束当前一段，并等 RETIRED_FRAME 到达该段的 frame_id。RGBA/UNSIGNED_BYTE 读回 RGB565 必须位复制展开且 alpha=255；pack alignment 必须支持1/2/4/8，按 GL 左下行序输出。驱动必须执行 BSP 一致性操作；Flush 只保证提交，Finish 必须等待此前全部工作退休。

后处理 AA 本轮不实现，DRAW_QUAD 由 DRAW_RECT（2.11）取代。对象运动/碰撞必须由驱动或应用执行。

### 2.11 屏幕矩形、2D GUI 和扩展字段

**矩形图元。** DRAW_RECT 的记录数组按 128 B 步长存放，每条记录 96 B（偏移 96–127 不读写），由驱动直接写成下表格式。几何侧只读取前 16 B 计算 bin，把记录地址原样写入类型 5 的列表项，不复制记录。aliased 点大小大于 1 时，几何侧按同一格式在裁剪记录区生成矩形记录（分配规则同 2.3）。矩形不剔除、不裁剪 Z，按目标和 scissor 求交后 bin。

| 字节 | 内容 |
|---|---|
| 0–15 | x0、y0、x1、y1，signed32 Q4；覆盖像素中心 (16x+8,16y+8) 满足 x0≤16x+8<x1、y0≤16y+8<y1 的像素 |
| 16–19 | Z，FP32 归一化窗口深度；按 2.6 第 10 条量化，不加 PolygonOffset |
| 20–23 | PRIMARY RGBA8（R 在 [7:0]），已量化 |
| 24–27 | [12:0] 雾因子 Q12；[13] 越界丢弃：纹理单元 0 的 level 0 坐标落在 [0,W)×[0,H) 之外的像素不产生片元；[31:14] 写 0 |
| 28–31 | 写 0 |
| 32–55 | 纹理单元 0：s0、t0、ds/dx、dt/dx、ds/dy、dt/dy，signed32 Q16.16，单位为 level 0 纹素 |
| 56–63 | 写 0 |
| 64–87 | 纹理单元 1，格式同上 |
| 88–95 | 写 0 |

令 xs=ceil((x0−8)/16)、ys=ceil((y0−8)/16) 为首个覆盖像素。像素 (x,y) 的坐标必须为 `s=s0+(x−xs)*ds/dx+(y−ys)*ds/dy`、`t=t0+(x−xs)*dt/dx+(y−ys)*dt/dy`，整数精确计算、不舍入；驱动必须保证每个覆盖像素的 s、t 落在 [−2^32, 2^32)（±65536 纹素），硬件按 33 位回绕计算，范围内结果与精确值相同；level k 的 Q8 纹素坐标为 s、t 算术右移 8+k 位，此后的 nearest/linear、wrap 和过滤按 2.8。整个矩形使用同一 LOD：跨度为 max(|ds/dx|,|dt/dx|,|ds/dy|,|dt/dy|)（Q16 纹素），按 2.6 第 10 条的 Q8 log2 表取 λ，MIN/MAG 判定同 2.8。矩形片元的 smooth 覆盖为 255，像素侧处理与三角形片元相同。

大于 1 的 aliased 点：点大小按 ES 1.1 §3.3 取整并夹到 [1,64]；覆盖方形和中心规则按 ES 1.1 §3.3；COORD_REPLACE 打开的单元按 point sprite 规则生成 s、t 的起点和每像素步进，关闭的单元取顶点的 s/q、t/q 作常量（步进为 0）；Z、PRIMARY、雾取顶点值。几何侧生成矩形记录的精确运算顺序在实现该路径前写入附表 B **[待定 G2-13]**。

**像素状态包扩展字（w16–w22）。** 未使用的位写 0。

| 字 | 字段 |
|---|---|
| w16、w17 | 纹理单元 0、1：[0] 线性存储；[1] R/B 交换（RGBA8888、RGB888 的纹素 B 在 [7:0]、R 在 [23:16]）；[2] S 轴、[3] T 轴 MIRRORED_REPEAT（置 1 时忽略 t0 的 wrap 位）；[13:8] COMBINE 交叉源，依次对应 RGB source0–2、alpha source0–2：置 1 时该 source 字段 0 表示 TEXTURE0、1 表示 TEXTURE1，取对应单元本像素的过滤结果（驱动保证该单元已启用） |
| w18、w19 | 线性存储纹理单元 0、1 的尺寸：[9:0] 宽−1、[19:10] 高−1（1–1024） |
| w20、w21 | 线性存储纹理单元 0、1 的行跨度字节数 [15:0]，4 的倍数 |
| w22 | [2:0] 混合方程：0 FUNC_ADD、1 FUNC_SUBTRACT、2 FUNC_REVERSE_SUBTRACT、3 MIN、4 MAX，RGB 与 alpha 相同 |

**线性存储纹理。** 线性单元只有 level 0：纹素 (x,y) 位于 `t1+y*pitch+x*b`（b 按 2.2），t1 为 4 B 对齐的基址，log2 宽高和 mip 级数字段不使用；两轴必须为 CLAMP_TO_EDGE，MIN 必须为 NEAREST 或 LINEAR，由驱动保证。cache 身份、TEX_INVALIDATE 规则与分块纹理相同。

**颜色目标 R/B 交换。** 目标描述符 w3[16] 为 1 时，RGBA8888 颜色目标按 B 在 [7:0]、R 在 [23:16] 存放（Linux XRGB8888/ARGB8888），load、store 和 clear 都按此转换；RGB565 目标忽略该位。

**COPY_RECT。** 源、目的地址、两个 pitch 和每行字节数必须是 2 的倍数，由驱动保证。像素侧在此前全部目标写响应返回后开始，按 memmove 语义复制：目的地址高于源地址且两区重叠时，行从下往上、行内从高地址往低地址处理，否则正序。拷贝的写响应全部返回后才处理像素侧队列的下一项。

## 3. 接口

标准 AXI256/APB 协议必须引用 edrv32-soc-spec §4.2/4.3，连接必须引用 gpu-soc-spec §3–6。下列所有总线端口处于 clk_gpu；AXI 地址32位、数据256位、WSTRB32位，ID宽度按 SoC AXI256 定义。

| 信号 | 方向 | 位宽 | 时钟域 | 说明 |
|---|---|---|---|---|
| clk_gpu_i/rst_gpu_n_i | in/in | 1/1 | gpu | 时钟、同步释放低有效复位 |
| s_apb_paddr_i/pwdata_i/prdata_o | in/in/out | 32/32/32 | gpu | 字节地址、写数据、读数据 |
| s_apb_psel_i/penable_i/pwrite_i | in | 各1 | gpu | APB 请求 |
| s_apb_pready_o/pslverr_o | out | 各1 | gpu | 本地寄存响应；不扩展错误集合 |
| m_axi_araddr_o/awaddr_o | out | 各32 | gpu | 读/写地址，经 X9 到 mem_xbar P3 |
| m_axi_arlen_o/awlen_o | out | 各8 | gpu | INCR 突发长度 |
| m_axi_arsize_o/awsize_o | out | 各3 | gpu | 初值5，即每beat32 B |
| m_axi_arburst_o/awburst_o | out | 各2 | gpu | 必须为 INCR |
| m_axi_arid_o/awid_o/rid_i/bid_i | out/out/in/in | SoC规定 | gpu | 事务身份 |
| m_axi_arvalid_o/arready_i、awvalid_o/awready_i | out/in | 各1 | gpu | 地址握手 |
| m_axi_rdata_i/rresp_i/rlast_i/rvalid_i/rready_o | in/in/in/in/out | 256/2/1/1/1 | gpu | 读响应 |
| m_axi_wdata_o/wstrb_o/wlast_o/wvalid_o/wready_i | out/out/out/out/in | 256/32/1/1/1 | gpu | 写数据 |
| m_axi_bresp_i/bvalid_i/bready_o | in/in/out | 2/1/1 | gpu | 写响应 |
| irq_o | out | 1 | gpu→sys | OR(IRQ_STAT & IRQ_EN)，X3→PLIC13 |

外部256位要求必须在 mem_xbar 边界满足，不能用内部窄打包口的峰值替代。内部按字段 bank 存储和传送，不要求所有记录用整宽流水总线。内部分为 G 几何、T tile 侧、P 命令/像素三包，包间接口见 docs/design/2026-11-29-gpu-v2-unit-interfaces.md 第 4 节（已冻结）。

## 4. 寄存器

公共寄存器必须沿用 edrv32-soc-spec §7.1；下列私有分配和 VERSION 已定稿。所有 RW 控制复位为0；数据 RAM 不复位。CTRL.SOFT_RST 必须使全部寄存器（含 CTRL.ENABLE、IRQ_EN/IRQ_STAT、ERR_CODE、DONE_COUNT、RETIRED_FRAME、FENCE_SEQ、PERF、槽状态）和命令侧控制状态回到硬件复位值，数据 RAM 不复位。IDLE 时几何和 tile 侧没有需要清除的状态（索引缓存每条 DRAW 清空、tile 顶点 cache 随槽复用清除、记录区随 FRAME_BEGIN 重新计数），SOFT_RST 不作用于它们；纹理 cache 有效位不受 SOFT_RST 影响，需要时驱动在下一条列表开头发 TEX_INVALIDATE。驱动只能在 STATUS.IDLE=1 时写 SOFT_RST（BUSY 时先 ABORT 等 IDLE），硬件不检查写入时机。

| 偏移 | 名称 | 访问 | 复位 | 位域/行为 |
|---|---|---|---|---|
| 0x000 | ID | RO | 0x0006_0200（初值） | TYPE=6、VERSION=0x0200 |
| 0x004–0x07C | 公共引擎寄存器 | 按SoC | 按SoC | CTRL/STATUS/IRQ/DESC/DOORBELL/DONE_COUNT/PERF 等按公共表，不重分配 |
| 0x100 | SLOT_STATUS | RO | 0 | [1:0] 槽0、[3:2] 槽1：0 FREE、1 BUILD、2 READY、3 RENDER |
| 0x104 | RETIRED_FRAME | RO | 0 | 最近完成的 FRAME_END 的 frame_id（目标最后 B 响应已返回） |
| 0x108 | FENCE_SEQ | RO | 0 | 最近完成的 FENCE 的序列号 |
| 0x10C | CAPS | RO | 参数值 | [0] 支持 RGBA8888 目标、[1] 支持 D24S8、[5:2] log2 MAX_TEXTURE_SIZE、[7:6] 纹理 cache：0 为 64、1 为 128、2 为 192 KiB、[8] 恒 1（DRAW_RECT、COPY_RECT、2.11 扩展字段）、[9] 恒 0；RGB565 和 D16+S8 总是支持 |
| 0x110 | LIST_STATUS | RO | 1 | [0] LIST_READY：为1时可以写 DOORBELL 提交下一条列表，规则见第5节 |

IRQ_STAT 沿用公共位：DONE 为一条列表完成，FRAME 为一条 FRAME_END 完成（RETIRED_FRAME 已更新），ERROR 见第6节；不设私有中断位。
PERF[0..15] 初值：busy、变换顶点、裁后非退化三角形、tile引用、通过像素、纹理miss、DDR读等待、DDR写等待、顶点周期、setup周期、光栅周期、纹理周期、load/store周期、输入cache miss、tile顶点cache miss、0。PERF 必须按 SoC 事件寄存一拍后计数、按位宽回绕；功能完成序号不得以 PERF 替代。

## 5. 行为与时序

槽必须按 FREE→BUILD→READY→RENDER→FREE 工作。FRAME_END 必须等待本槽几何/bin 写响应后才把槽置为 READY；像素侧必须只读 READY/RENDER 槽。N 像素读槽 A 时，N+1 几何可写槽 B；不得复制顶点/setup/纹理算术 lane。M-9 下 setup 属于 tile 消费侧，必须在像素处理前为每引用重建；不能沿用旧 M-7 把每源 setup 预写 DDR 的时序。

命令必须按列表顺序译码，按以下规则交给两侧：

- 几何命令按列表顺序交给几何侧。FRAME_END 同时交给几何侧（写出尾块）和像素侧队列，译码必须继续；像素侧按列表中的顺序执行，每条 FRAME_END 必须等到本槽为 READY 后才能开始处理 tile。像素侧队列最多保存两条 FRAME_END，每个帧槽一条；TEX_INVALIDATE 也按列表顺序进入像素侧队列。队列满时译码必须等待，几何侧继续执行；队列深度初值 4 项 **[待定 G2-08]**。
- 像素侧处理完一条 FRAME_END 指定的 tile 且最后一个目标 B 响应返回后，必须更新 RETIRED_FRAME、置 IRQ_STAT.FRAME，并把槽恢复为 FREE。
- 译码到 FRAME_BEGIN 时，如果指定的槽不是 FREE，必须停止译码并等待。几何侧已经接收的命令和像素侧的任务必须继续执行，不得等待译码。软件必须先提交会释放该槽的 FRAME_END，再提交复用该槽的 FRAME_BEGIN。
- 译码到 FENCE 时，必须等此前所有命令及其写响应完成，再发布序列号并继续译码。需要两帧重叠时，不要在两帧之间放 FENCE；软件通过 RETIRED_FRAME 判断一帧是否完成。

一帧画到一半需要读回或拷贝目标（ReadPixels、CopyTex(Sub)Image、Finish）时，驱动必须把这一帧分成多段，每段按普通帧处理：

- 每段占用一个帧槽一次，命令为 FRAME_BEGIN → 几何命令 → FRAME_END。读回前的一段必须写出后续还要用的 C/D/S；驱动等 RETIRED_FRAME 到达该段的 frame_id 后再读回。
- 后一段的 FRAME_BEGIN 设置为从 DDR 载入原内容。像素侧开始这一段的载入前，必须等此前全部写响应返回。普通帧只有一段。
- 不设单独的物化命令。

列表提交规则如下：

- 写 DOORBELL 时，GPU 必须锁存当时的 DESC_BASE 和 DESC_COUNT；此后改写这两个寄存器不影响已提交的列表。
- 上一条列表的命令全部译码后，即使它的几何或像素工作还没有完成，GPU 也必须能接收下一条列表，并在上一条列表之后按顺序译码。未完成的列表最多两条。
- LIST_READY 为1，当且仅当没有正在译码的列表，并且未完成的列表少于两条。驱动只有在 LIST_READY 为1时才能写 DOORBELL；LIST_READY 为0时写 DOORBELL 必须被忽略，不排队、不报错。
- 有未完成的列表时 STATUS.BUSY 为1；全部完成后 BUSY 为0、IDLE 为1。
- 每条列表的完成必须等待它自己的全部命令及其写响应完成，不等待后提交的列表；列表必须按提交顺序完成，后一条列表即使先做完，也必须等前一条完成。每完成一条列表，DONE_COUNT 加 1 并置 IRQ_STAT.DONE。DONE 是粘滞位，两条列表先后完成时软件可能只看到一次中断；软件用 DONE_COUNT 判断完成了几条列表，用 RETIRED_FRAME 判断哪一帧已完成。

帧完成必须在最后 tile 消费且目标最后 B 响应后发布；槽不得在几何完成时回收。每槽必须持有 bin、顶点、索引和状态版本，容量按实际裁剪扩增和 draw 数分配，平面表容量必须为0。命令和状态更新必须保持串行可见结果。双槽资源调度/同帧 setup 与像素的交叠 **[待定 G2-08]**。

顶点输入可在几何读完后释放；变换后顶点和状态必须保留到本槽消费结束。纹理更新/删除/复用前必须等待最后采样者退休，初值由驱动等待，不要求隐式复制。客户端数组必须在延迟执行期间快照或保持稳定。跨帧像素依赖必须按原 GL 顺序等待。

ABORT 必须停止取新命令，同时放弃全部未完成的列表（最多两条），等已发 AXI 事务完成后回 IDLE；目标内容不保证。复位只清控制状态，不定义数据 RAM 初始图像。

## 6. 错误处理

仅下表列出的命令执行边界错误必须上报；驱动必须负责 ES 参数错误，内部单元不得重复检查已保证的契约。错误编码已定稿。

| ERR_CODE | 错误 | 检测边界 | 上报/恢复 |
|---|---|---|---|
| 1 | 未定义 opcode（含配置关闭的可选命令） | 命令解码 | ERROR，停止取命令，排空已发事务；由软件 ABORT/重新提交恢复 |
| 2 | AXI 非 OKAY | 命令 DMA/读写完成边界 | ERROR，停止执行，已发事务必须完成；恢复同上 |

格式长度/程序容量/区域容量等检查尚未获架构定义，初值由合法命令契约保证；本草稿不增加越界、超时、校验和、watchdog 或自动降级路径。v0.6 TEX_LOAD/纹理 RAM 越界错误不适用于 DDR texture cache。

## 7. 性能与资源指标

所有指标在 clk_gpu=150 MHz、默认配置（64 KiB 纹理 cache、RGB565/D16/S8 目标）下测量，结构见微架构设计记录。

**单元吞吐**（输入/输出无背压、稳态、纹理 cache 命中）：

| 项 | 指标 | 条件 |
|---|---|---|
| 顶点 | ≥2.5M 顶点/s（≤60 拍/顶点） | D1：1 方向灯 + NORMALIZE + 两套纹理坐标，含投影和裁剪判定 |
| setup | ≥5M 次/s（≤30 拍/次） | 11 属性三角形，每 tile 引用重建 |
| 三角形像素 | 无纹理和单纹理双线性 1 像素/拍；双纹理或三线性 0.5 像素/拍 | 覆盖满的 2×2 组 |
| 矩形像素 | 无纹理或 NEAREST 2 像素/拍；LINEAR 1 像素/拍 | 单纹理；NEAREST 的条件为 |ds/dx|、|dt/dx| ≤ 1 纹素（相邻两像素的纹素不冲突 cache bank），否则可降到 1 像素/拍 |
| 像素后端 | 2 像素/拍，混合、深度、模板、logic 全开不降速 | |
| 提前剔除 | 被提前深度/模板测试剔除的像素 1 像素/拍，不占纹理采样 | alpha test 关闭，覆盖满的 2×2 组 |
| COPY_RECT | DDR 不受限时每拍读、写各 ≥16 B | |

**参考场景**（GPU 帧时间：从帧的第一条命令到最后一个目标写响应；RTL 仿真一次、上板一次）：

| 场景 | 内容 | 指标 |
|---|---|---|
| S1 3D 场景 | 640×360，约 2 万三角形/帧，单纹理双线性，重绘约 2.5 倍 | ≤16.7 ms |
| S2 GLQuake 级 | 640×360，约 5 千三角形/帧，两层纹理（基础纹理 + 光照贴图），重绘约 3 倍 | ≤16.7 ms；1280×720 下 ≤33.3 ms |
| S3 2D 精灵 | 640×360，整屏背景加 16×16 alpha 混合纹理矩形 ≥16000 个，或 8×8 ≥40000 个 | ≤16.7 ms |
| S4 3D + HUD | S1 加 ≥2000 个 HUD/粒子矩形 | ≤16.7 ms |
| S5 GUI | 1280×720 BGRX8888，整屏重画：填充、图片混合、A8 文字 | ≤16.7 ms |

场景的具体 fixture 和三角形数、重绘倍数等负载参数在真实场景实测后定稿 **[待定 G2-12]**。

**资源与时序**：PDS 2022.2 在 165 MHz（6.061 ns）约束下布线通过；整 GPU LUT 目标 ≤45k，各模块 LUT/FF/APM/DRM 预算见微架构设计记录。超出预算必须先给出守住预算的替代结构及其性能代价。

**配置参数**：TEXTURE_CACHE_KIB={64,128,192}、目标格式组合（是否支持 RGBA8888 颜色目标、D24S8）；其余固定。

## 8. 验证要点

必须按配套验证方案逐条覆盖 F01–F20、原生命令所有字段、顶点 ISA/SFU、六面+用户面、source48/整数重定位、top-left/diamond-exit、两纹理投影与cache、完整像素顺序、tile load/store、ReadPixels、双槽、APB/AXI及§6错误。RTL/Python必须逐位一致；Mesa帧比较必须使用验证方案规定的逐类容差。性能必须分单元稳态、DDR服务、首帧、跨帧间隔与整帧报告，不能互相替代。

## 附表 A：width1 smooth 覆盖常量与运算顺序（G-M07，Python v2 模型 0a42a0c99 定义）

- 坐标为内部左上原点 Q4，像素中心 P=(16x+8,16y+8)。
- 表生成：方向 θ∈[0,π/4] 取 1024 个等宽中点求平均；TP 对圆盘竖截面再作 1024 点横向中点积分，TL 把单位方形按带的两条边界裁成凸多边形后用鞋带公式求面积；最后一次 floor(255×平均面积+0.5)。TP[k]：半径 0.5 圆盘中心离像素中心 sqrt(k)/8 像素；TL[k]：宽 1 线带中心线离像素中心 sqrt(k/64) 像素。
- TP[0:16]=200,184,173,164,156,149,142,136,131,125,120,116,111,107,103,99
- TP[16:32]=95,92,88,85,82,78,75,73,70,67,64,62,59,57,54,52
- TP[32:48]=50,48,46,44,42,40,38,36,34,32,31,29,27,26,24,23
- TP[48:64]=21,20,19,18,16,15,14,13,12,11,10,9,8,7,6,6
- TL[0:16]=240,225,214,205,197,189,182,175,169,163,157,152,147,142,137,132
- TL[16:32]=128,123,119,115,111,107,103,99,96,92,89,85,82,79,76,73
- TL[32:48]=70,67,64,61,58,56,53,51,48,46,44,41,39,37,35,33
- TL[48:64]=31,29,27,25,24,22,20,19,17,16,14,13,12,11,9,8
- 点：q=(Px−sx)²+(Py−sy)²，全整数；q<256 取 c=TP[q>>2]，否则不产生片元。
- 线 setup：Δ=B−A（Q4），S=Δx²+Δy² 全整数；s=FP32_RNE(S×2^-8)，r=RCP(s)，每条非零长线一次；零长线不产生片元。
- 线像素：E=Δx×(Py−Ay)−Δy×(Px−Ax) 全整数；e=FP32_RNE(E×2^-8)，d2=MUL(MUL(e,e),r)，每个 MUL 独立 FP32 RNE。d2≥1 不产生片元；否则按尾数/指数整数移位求 k=floor(d2×64)（不经 RNE），c=TL[k]。
- 主轴位置与半开 diamond-exit 相同；c=0 不产生片元；env→雾之后 alpha=R(alpha×c/255)。属性沿线参数 t=((P−A)·Δ)/S，不夹取；Z/颜色/雾屏幕线性，纹理透视。

## 9. 待定事项

每个编号为一项定稿包；正文同编号的多个标记合并计数，共13项。初值为开发/评审输入，未经定稿不得宣称完整一致性通过。

| 编号 | 事项与推荐初值 | 定稿数据/时机 |
|---|---|---|
| G2-01 | 150MHz设计（探针165）、W256有效η=.55、GPU份额1.5GB/s | PDS小探针→整片P&R→板测 |
| G2-02 | 公开范围：viewport1280×720、point/line[1,1]、桌面函数集合见2.1 | API清单/点线模型完成、驱动Task前 |
| G2-03 | 已定稿（v0.15）：命令、状态包、目标描述符、clear 记录、私有寄存器、错误码和 AXI ID 宽度见 2.2、第3、4、6节；PROGRAM 行内排程控制和常量隔离归 G2-06，像素侧队列深度归 G2-08 | 用户2026-11-29确认 |
| G2-04 | 已确认：64B主记录和双面光照的32B扩展布局，保持FP32；顶点 cache 如何存放两种记录归G2-05 | 全ES状态字段枚举和跨tile逐位模型、bin RTL前 |
| G2-05 | 已确认：12B列表项直接存顶点地址，64B块存5项；待定：尾块缓冲bank和端口、顶点cache组织、真实流量 | 格式原型和实际DDR字节计数、bin RTL前 |
| G2-06 | 已定（v0.40）：程序行只有 64 位指令体，硬件互锁，CONSTANTS 等在途顶点完成后写入 | — |
| G2-07 | 已定（v0.16）：FP32特殊值、投影计算顺序、透视归一化零值和零分母、裁剪交点运算顺序；待定：SFU时序初值 | 数值模型和FP32/SFU探针；算术RTL前 |
| G2-08 | 已定（v0.40）：setup 与 tile 侧结构由实现决定，吞吐见第 7 节；像素侧队列深度初值 4 | — |
| G2-09 | 已定（v0.34）：width1 diamond-exit；smooth 点按 q、线按 d² 查 64 项表，表值和运算顺序见附表 A | — |
| G2-10 | MIN/MAG 门限与 mip tie 的精确 Q8 计算；cache 组织由实现决定 | 纹理 RTL 前 |
| G2-11 | 已定稿（v0.16）：env/COMBINE、BlendFunc、雾、coverage、输出转换和 PolygonOffset 的舍入位置 | 用户2026-11-29规则：无重大权衡，取推荐项 |
| G2-12 | 参考场景 S1–S5 的 fixture 与负载参数 | 场景实测后、性能验收前 |
| G2-13 | 大于 1 的 aliased 点展开为矩形记录的精确运算顺序（附表 B） | 点精灵路径实现前 |

## 10. 变更记录

| 日期 | 版本 | 内容 |
|---|---|---|
| 2026-11-27 | v0.1 | 按M-9推荐起草分块/W256/无平面表，沿用M-8 vec4与4池9在途算术；列出待定字段、验证及实施接口；未修改v0.6。协调者确认12上下文程序行宽按64位指令+待定控制、160有效位初值表述 |
| 2026-11-29 | v0.2 | 按探针实测延迟重算后，顶点上下文由12改为14，程序行176有效位（仍5 DRM）；setup由9在途/72 bank改为10在途/80 bank；SFU与DP延迟初值改为探针实现值；同步更新第7节的资源、吞吐和帧时间估算。150 MHz下≥5M次/s的目标不变。用户2026-11-29确认，依据 docs/design/2026-11-29-gpu-v2-probe-review.md |
| 2026-11-29 | v0.3 | 变换后顶点定为64 B主记录，需要时按draw状态增加32 B扩展记录，全部使用FP32；字节布局和存放方式仍待定。用户2026-11-29确认，依据 docs/design/2026-11-29-gpu-v2-contracts.md |
| 2026-11-29 | v0.4 | tile列表改为12 B项直接存三个顶点地址，每个64 B块存5项，取消源三角形编号、索引表和段头；定稿主记录和扩展记录的布局，一般q进入主记录，只有双面光照使用扩展；cache身份、BIN_SEAL、flat裁剪以及第7节的流量和帧时间同步更新。用户2026-11-29确认，依据 docs/design/2026-11-29-gpu-v2-contracts.md |
| 2026-11-29 | v0.5 | 2.6 第3～5条写明零值的处理：选择公共指数时不看零值，全部为零时指数取0；一个加数为零时，加法结果等于另一个加数。此前 N48 的 (0,0) 会抬高公共指数，使含零属性的插值出错。用户2026-11-29确认，依据 docs/debug/2026-11-29-gpu2-setup-zero-exponent.md |
| 2026-11-29 | v0.6 | 2.8 的 A 纹理展开由 (1,1,1,A) 改为 ES 1.1.12 表 3.14 规定的 (0,0,0,A)；只影响 COMBINE 读取 A 纹理的颜色，传统环境模式不变。用户2026-11-29确认 |
| 2026-11-29 | v0.7 | 几何和像素命令使用同一条列表：TILE_RENDER 进入最多两项的像素侧队列，FRAME_END 不阻塞译码，补充 FRAME_BEGIN 和 FENCE 的等待规则；删除 SLOT0_DESC/SLOT1_DESC。用户2026-11-29确认使用一条列表，依据 docs/design/2026-11-29-gpu-v2-contracts.md |
| 2026-11-29 | v0.8 | 增加列表提交规则：DOORBELL 锁存 DESC_BASE/DESC_COUNT；上一条列表译码完即可提交下一条，最多两条未完成；新增只读 LIST_READY，为0时 DOORBELL 写入忽略；每条列表的完成只等待自己的命令和写响应；ABORT 放弃全部未完成的列表。用户2026-11-29确认 3.1a 方案 A，依据 docs/design/2026-11-29-gpu-v2-contracts.md |
| 2026-11-29 | v0.9 | 一帧中途读回或拷贝目标时由驱动分段，每段按普通帧使用一个帧槽、只有一条 TILE_RENDER；后一段由 FRAME_BEGIN 的目标描述符指定从 DDR 载入原内容，载入前等此前全部写响应；删除 MATERIALIZE 命令和 MATERIALIZED_SEQ 寄存器，PERF 的物化周期改为 load/store 周期。用户2026-11-29确认 3.2 方案 A，依据 docs/design/2026-11-29-gpu-v2-contracts.md |
| 2026-11-29 | v0.10 | 状态分为几何状态包和固定 128 B、128 B 对齐的像素状态包：几何侧每个 draw 读一次几何包，tile 列表状态项只引用像素包，只改几何包时不追加状态项；STATE 命令给出两个地址；scissor、PolygonOffset、flat/双面属性选择归像素包，用户裁剪面、剔除和输出顶点格式归几何包；目标描述符只由 FRAME_BEGIN 给出。128 B 能否放下全部像素字段待逐位编码核对。用户2026-11-29确认 3.3 方案 A，依据 docs/design/2026-11-29-gpu-v2-contracts.md |
| 2026-11-29 | v0.11 | 纹理全部 mip 级连续存放，描述符只给第 0 级地址、宽高 log2 和级数，各级偏移和 pitch 由硬件推导；增加 TEX_INVALIDATE（初值 opcode 0x43），按列表顺序在像素侧清除整个纹理 cache 的有效位，写明驱动更新纹理的顺序。用户2026-11-29确认 3.4，依据 docs/design/2026-11-29-gpu-v2-contracts.md |
| 2026-11-29 | v0.12 | 删除纹理描述符和 cache 身份中的对象版本，cache 只以 DDR 地址为身份，旧数据由 TEX_INVALIDATE 清除。用户2026-11-29确认 |
| 2026-11-29 | v0.13 | 两条未完成的列表必须按提交顺序完成，DONE_COUNT 每完成一条列表加 1；软件用 DONE_COUNT 判断列表完成、RETIRED_FRAME 判断帧完成。用户2026-11-29确认 |
| 2026-11-29 | v0.14 | 写入逐位布局初值：32 B 命令头和各命令字段；BIN_SEAL、TILE_RENDER 并入 FRAME_END（写出尾块、按 tile 范围渲染、退休），slot 只在 FRAME_BEGIN 中给出；几何状态包 128 B，含 6 个输入属性的地址/stride/分量数、程序入口、剔除、viewport、DepthRange 和 bin 用的 scissor，程序和常量仍由 PROGRAM/CONSTANTS 装入；未启用数组用 stride 0 指向当前值；像素状态包、目标描述符和 clear 记录的逐位布局及枚举编码；私有寄存器改为 0x100–0x110，新增 FENCE_SEQ，FRAME_END 完成置 IRQ_STAT.FRAME。7 种图元改由硬件装配（F02），图元编码等于 GL 枚举值。没有重大性能/资源权衡的选择由协调者按用户2026-11-29的规则决定，依据 docs/design/2026-11-29-gpu-v2-encoding.md |
| 2026-11-29 | v0.15 | G2-03 定稿：v0.14 的命令、状态包、目标描述符、clear 记录、私有寄存器和错误码确认；AXI ID 宽度按 SoC AXI256 定义。用户2026-11-29确认 |
| 2026-11-29 | v0.16 | 数值规则：FP32 支持非正规数、NaN 统一为 0x7FC00000，MIN/MAX 按位模式全序、SELECT 只看符号位；投影按 RCP、MUL、折叠 FMA 后 RNE 到 Q4；透视归一化零值规则同 setup，q=0 输出 0；裁剪交点用每边一次 RCP 和逐级 FP32 的对称式；env/COMBINE 和 BlendFunc 完整求和后一次 R；雾因子 Q12 一次 R；coverage 一次 R；输出从精确值一次 R 到目标位宽；PolygonOffset r=1/(2^D−1) 与 Z 合并量化。没有重大性能/资源权衡，按用户2026-11-29的规则取推荐项，依据 docs/reports/2026-11-29-precision-gpu2-geometry.md、docs/reports/2026-11-29-precision-gpu2-pixel.md |
| 2026-11-29 | v0.17 | 纹理按 64 B 块存放（8 位纹素 8×8、16 位 8×4、32 位 4×4，RGB888 占 4 字节），各级紧接存放；双线性 2×2 读取多数落在一个 cache 行。没有重大性能/资源权衡，按用户2026-11-29的规则取推荐项 |
| 2026-11-29 | v0.18 | 写明目标像素字布局（RGB565、RGBA8888、D16、S8、D24S8 的位位置）、行序和地址公式；D24S8 单独写出 D 或 S 时用 WSTRB 只写对应字节。G-M03c 提出的歧义，按用户2026-11-29的规则取推荐项 |
| 2026-11-29 | v0.19 | 几何侧确定化规则：顶点记录按索引缓存未命中顺序分配，只为内侧且 W>0 的顶点写记录；裁剪记录另用 FRAME_BEGIN word3 的区域，按图元顺序分配；裁剪各面距离由交点位置重算，裁后 W≤0 丢弃，线、点的裁剪；投影常数由几何包精确换算，面积 0 丢弃；bin 的像素中心 bbox 公式和块分配时机；索引缓存 64 项全相联 FIFO、每条 DRAW 清空。没有重大性能/资源权衡，按用户2026-11-29的规则取推荐项 |
| 2026-11-29 | v0.20 | 颜色流水固定一个量化点：插值 RGBA 一律先 R 到 UNORM8 作为 PRIMARY，env/雾/coverage/alpha test 用 UNORM8，BlendFunc 两积之和一次 R 到目标位宽，不混合时 UNORM8 一次 R 到目标位宽；写明各纹理内部格式的纹素位布局（LA88 的 L 在高字节）。只用一条 8 位颜色流水，比按功能切换精确/8 位两条路径省硬件，565 输出最大误差由 0.5 增至约 0.56 LSB（docs/reports/2026-11-29-precision-gpu2-pixel.md），按用户2026-11-29的规则取推荐项 |
| 2026-11-29 | v0.21 | bin 中点的像素为 (floor(sx/16),floor(sy/16))，与 ES 宽度 1 的点所在像素一致。G-M02c 提出，按用户2026-11-29的规则取推荐项 |
| 2026-11-29 | v0.22 | 索引缓存按图元查找：每个图元按装配后的顶点顺序查找，共用顶点每个图元都查，尾部不足一个图元的索引不变换，LINE_LOOP 闭合段再查首索引。装配窗口不需要另存顶点输出，按用户2026-11-29的规则取推荐项（G-M02c 提出） |
| 2026-11-29 | v0.23 | 裁剪交点结果为 ±0 时统一为 +0：两乘积相等时 RNE 减法两个方向都得 +0，再乘正负 RCP 会得到不同符号的零，统一后共享边逐位相同。G-M02c 提出，按用户2026-11-29的规则取推荐项 |
| 2026-11-29 | v0.24 | 写明多边形逐面裁剪的输出顺序和扇形拆分的 v0，它们决定裁剪记录的分配顺序；与 G-M02c 模型（a1b83cece）一致 |
| 2026-11-29 | v0.25 | 写明 64 位顶点指令体：src0 只读 RF 并带 negate/absolute，src1/src2 可读 RF 或 7 位常量并带 negate；常量直接作源，无 LOAD_CONST；各指令的操作数、属性号、输出槽、LOOP 和 LOAD_CONST_REL 字段。依据：M-5 全部 14 种状态的 1136 条微码中，absolute 只用于第一个源，常量在第一个源时只有可交换的 ADD，每条最多 2 个不同常量，这样放进 64 位不增加指令。排程控制字段仍为 G2-06。按用户2026-11-29的规则取推荐项 |
| 2026-11-29 | v0.26 | G2-09：用户选定 smooth 点/线覆盖按距离查表（点用距离平方查 64 项表，线用垂直距离查 64 项表，结果乘入 alpha）；不采用 4×4 子采样计数和"smooth 等同 aliased"。表内容和运算顺序由 Python 模型定义后写入附表 |
| 2026-11-29 | v0.27 | 内部三包划分与包间接口冻结（用户确认分包；接口见 docs/design/2026-11-29-gpu-v2-unit-interfaces.md），对外端口不变 |
| 2026-11-29 | v0.28 | 硬件 viewport 宽高上限 4096：裁后同图元 Q4 坐标差 ≤ signed18，有向面积用两个 18×18 乘积精确计算（几何包 2 APM，不用 33×33） |
| 2026-11-29 | v0.29 | 写明 MIN/MAX 选中 NaN 时输出 0x7FC00000；MOV、SELECT 为按位复制、不改写 NaN（G-RG 发现模型与 2.4 不一致，模型和 C 模拟器同步修正） |
| 2026-11-29 | v0.30 | 2.6.6 内部累加由 signed60 改为 signed62，tile 相对差每轴 7 位（G-RT 用模型复现：v0.28 合法 4096 viewport 下 T 超过 signed61，截断/饱和后 LOD 错误；源 S/gx/gy signed48、指数 10、bank 和包间接口不变） |
| 2026-11-29 | v0.31 | 4 节写明 CTRL.SOFT_RST 等同控制复位（全部寄存器和有效位回复位值、数据 RAM 不复位），只在 IDLE 时使用（G-RP 提出，模型此前未定义） |
| 2026-11-29 | v0.32 | SOFT_RST 只作用于寄存器和命令侧控制状态，不加几何/tile 包的复位口；纹理 cache 由驱动按需 TEX_INVALIDATE（避免全包同步清除的高扇出网，接口第 4 节不变） |
| 2026-11-29 | v0.33 | 目标描述符写明 C/D/S 基址 64 B 对齐、pitch 32 B 倍数（G-RP 提出；行首对齐 beat，免去跨 beat 拼接；IP 不强制 SoC 的 4 KiB） |
| 2026-11-30 | v0.34 | G2-09 定稿：线覆盖改按 d²（只用共享 RCP、不求平方根）查 TL，TP/TL 表值与运算顺序写入附表 A；smooth 点与线的 bbox 扩 16 Q4（防止跨 tile 漏覆盖）。依据 G-M07（0a42a0c99，报告 docs/reports/2026-11-29-precision-gpu2-points-lines.md） |
| 2026-11-30 | v0.35 | 几何包 w12[17] 增加 POINT_SMOOTH 副本，供 bin 按 v0.34 扩展 smooth 点 bbox；G 不必为一位标志额外读取像素包（G-RG 提出） |
| 2026-12-03 | v0.41 | 用户 2026-12-03 选择定点：三角形/线/点的 Z、RGBA、雾在 tile 原点平面后转为每图元 Q16 定点（2.6 第 11 条，PolygonOffset 并入定点起点），纹理坐标保持块浮点；输出仅在舍入点附近约 0.02% 像素差 1 LSB；省去逐像素 62 位求和与可变位置量化。依据 docs/design/2026-12-03-gpu2-fixed-planes.md |
| 2026-12-03 | v0.44 | 2.11 写明矩形纹理坐标范围：驱动保证覆盖像素的 s、t 在 [−2^32, 2^32)，硬件按 33 位回绕计算（与精确值相同），免去起点处 60 位乘积；第 7 节矩形 NEAREST 2 像素/拍的条件为 |ds/dx|、|dt/dx| ≤ 1 纹素（缩小贴图时相邻像素可能冲突同一 cache bank）。无性能取舍，按用户 2026-11-29 的规则取推荐项 |
| 2026-12-03 | v0.43 | 用户 2026-12-03 批准提前深度/模板测试（2.9、第 7 节）：alpha test 关闭时深度/模板测试移到纹理采样之前，剔除的像素不占纹理采样。S2 在 1280×720 按重绘 3 倍估算需 36.9 ms，超过 33.3 ms；随机绘制顺序下约 22.5 ms。采用把像素后端的深度/模板测试前移的做法，不另存深度副本（DRM 不增加），随像素后端重写实现。依据 docs/design/2026-12-03-gpu2-early-depth.md |
| 2026-12-03 | v0.42 | 用户 2026-12-03 选择：PolygonOffset 的 Q16 偏移改为斜率项与 units 项分别舍入后相加（2.6 第 11 条、2.9），与一次舍入至多差 1 个 Q16 单位；省去约 125 位对齐加法与舍入移位（估计约 550 LUT）。依据 docs/design/2026-12-03-gpu2-fixed-planes.md |
| 2026-12-02 | v0.40 | 重写版（用户 2026-12-02 决定由 Claude 亲自重写全部 RTL，目标为保持性能下资源最少、时序最好）：第 7 节改为顶点 2.5M/s、setup 5M/s、三角形 1 像素/拍、矩形和像素后端 2 像素/拍，加参考场景 S1–S5（720p 目标 30 fps）；删除内部结构的强制条款（上下文数、setup 池、双光栅 lane、静态排程控制字、SFU II4、cache 组织），由微架构记录给出；范围定为 ES 1.1 + 2D GUI 加速，不做 ES 2.0：新增 DRAW_RECT（取代 DRAW_QUAD）、COPY_RECT、线性存储纹理、R/B 交换、MIRRORED_REPEAT、混合方程、stencil 回绕、COMBINE 交叉源（2.11）；纹理上限 1024，aliased 点 1–64；后处理 AA 本轮不做。依据：本会话的负载评估（上板视频 v1 实测与 GLQuake 级估算）和 docs/design/2026-12-02-gpu2-rewrite-microarch.md |
| 2026-11-30 | v0.36 | 用户决定 clk_gpu 设计频率由 200 MHz 改为 150 MHz（与 CPU 统一，探针约束 165 MHz）：性能指标本就按 150 MHz 定义；按 220 MHz 约束继续切逻辑、复制会让 FF 和拥塞一起上涨（卡 118 第 2 轮 143 MHz、卡 120 资源失控） |
