# GPU v2 RTL 分包和包间接口冻结（G-M01 补充）

| 项 | 内容 |
|---|---|
| 日期 | 2026-11-29 |
| 状态 | 已冻结（用户 2026-11-29 确认分包，并同意协调者评估后冻结接口） |
| 关联 | docs/spec/gpu-v2-spec.md v0.26；docs/design/2026-11-29-gpu-v2-contracts.md；docs/design/2026-11-27-gpu-v2-architecture.md 3.10（资源分配）；docs/design/2026-11-29-gpu-v2-probe-review.md（探针延迟） |

## 1. 背景和问题

规格已冻结 GPU 对外的 APB/AXI256 端口和全部 DDR 格式（命令、状态包、顶点记录、tile 列表、目标描述符、clear 记录），但内部单元之间没有接口。CLAUDE.md 11.4 要求并行开发前先冻结接口。用户 2026-11-29 确认按"一个 worker 负责一整块"合成三包（原计划 G-R01～R11）。本记录只冻结**包与包之间**的接口；包内单元接口由该包 worker 自行定义并写进本包报告，不跨包使用。

## 2. 约束

- 全部在 clk_gpu 单时钟域、同一同步释放复位；包间不跨时钟域。
- 优先级：性能＞频率＞面积；设计频率 200 MHz、保底 150 MHz（G2-01）。包间信号全部寄存输出，ready 只来自寄存状态（与 CPU 规则相同）。
- 包之间只传规格已定义的数据；DDR 格式不在包间重复打包。
- 每包对 Python v2 模型逐位一致；包级测试在包边界上比较（第 6 节）。

## 3. 三包划分

| 包 | 内容（原计划项） | 资源分配初值（架构 3.10 v2 默认，LUT/FF/APM/DRM） |
|---|---|---|
| G 几何 | 几何命令执行（STATE 几何包、PROGRAM、CONSTANTS、FRAME_BEGIN 取目标描述符、CLEAR 追加、DRAW_* 取数/索引 cache/图元装配）、顶点引擎 4 lane/14 context、SFU、裁剪/投影/剔除、bin（尾块缓冲、列表块与顶点记录写出）；R01/R02/R03/R05 | geometry 8500/6200/8/3 + bin_cache 1800/1600/0/8 + 读写 DMA 份额 |
| T tile 侧 | tile 列表遍历、顶点记录/像素状态包读取、setup（固定流水，两拍一属性，10 在途；2026-11-30 用户选 B①）、光栅（双 lane、三角形、width1 点线和 smooth 覆盖）、透视/LOD、纹理（cache、寻址、过滤）；R04/R06/R07/R08 | setup 13000/8000/30/7（B① 估算上界，PDS 实测后重定；原 4300/5400/32/2 未计全连接开关）+ raster 3300/4300/0/0 + perspective 5500/6000/12/1 + texture 7500/6200/76/1 + texture_ram 600/450/0/16 |
| P 命令/像素 | APB 寄存器、命令列表 DMA/译码、双槽与像素侧队列、tile 调度、env/COMBINE/雾/coverage alpha/全部像素运算、tile 缓冲 load/store/clear、AXI 仲裁与错误/ABORT、IRQ；R09/R10/R11 | command 650/700 + regs 1000/1000 + pixel 4400/4600/27/0 + target 500/650/0/5 + read/write DMA 2800/2100 + unpack 500/900 |

顶层 `edrv32_gpu2_top` 由 P 包 worker 连线（它拥有 AXI 和 APB 端口）。

## 4. 包间接口

所有流接口为 valid/ready，传输在 valid&&ready 的沿完成；payload 在 valid 为 1 且未被接收期间保持不变。

### 4.1 P→G 几何命令流

| 信号 | 位宽 | 说明 |
|---|---|---|
| gcmd_valid / gcmd_ready | 1/1 | |
| gcmd_data | 256 | 原样的 32 B 命令（规格 2.2 布局）。P 只转发 STATE、PROGRAM、CONSTANTS、FRAME_BEGIN、CLEAR、DRAW_*、FRAME_END，按列表顺序 |

G 自己经 G 的读口读取命令引用的负载（几何包、程序、常量、目标描述符、clear 记录、索引和属性数组）。FENCE、TEX_INVALIDATE 不送 G。

| G→P 状态 | 位宽 | 说明 |
|---|---|---|
| geom_slot_ready_valid / geom_slot_ready_slot | 1/1 | 单拍脉冲：该槽的 FRAME_END 尾块和此前全部几何写的 B 响应都已返回（规格 5：槽可置 READY） |
| geom_idle | 1 | 寄存电平：没有已接收未完成的命令，且全部写响应已返回；P 用于 FENCE |

### 4.2 P→T tile 任务流

| 信号 | 位宽 | 说明 |
|---|---|---|
| tjob_valid / tjob_ready | 1/1 | |
| tjob_kind | 1 | 0 tile、1 TEX_INVALIDATE（T 在此前全部 tile 的采样完成后清纹理 cache 有效位，再接收下一项） |
| tjob_tile_x / tjob_tile_y | 5/5 | tile 坐标 |
| tjob_bin_base | 32 | 本槽目标描述符 w7 |
| tjob_target_w / tjob_target_h | 12/12 | 目标描述符 w5 宽高（T 用于目标范围裁剪） |
| tjob_depth24 | 1 | 目标描述符 w5[25]：0 D16、1 D24（T 按此量化深度） |

P 按 FRAME_END 的 tile 范围、行优先顺序发出；tile 内容在 P 的 tile 缓冲完成 load 之前，P 用 frag_ready 反压 T，T 不需要知道 load。

### 4.3 T→P 片元流

| 信号 | 位宽 | 说明 |
|---|---|---|
| frag_valid / frag_ready | 1/1 | 每拍一项；一项含 2 个片元槽，对应规格第 7 节单纹理 2 pixel/拍 |
| frag_kind | 3 | 0 片元、1 像素状态、2 clear、3 tile 结束；其余保留 |
| frag_lane_valid | 2 | 片元项中两个槽各自有效；[0] 为较老的一个。同一项的两个片元必须属于同一图元，且位于同一行、同一个 x 偶数对齐的 2×1 对内：槽 k 的 frag_x[0]=k（两槽 x、y 的高位相同）。这样 P 的 tile 缓冲按 x 奇偶分两个 bank，每 bank 每拍一次读改写即可达到 2 pixel/拍；其他 kind 只用槽 0 |
以下片元字段每槽一份（×2）：

| 信号 | 位宽 | 说明 |
|---|---|---|
| 片元：frag_x / frag_y | 6/6 | tile 内坐标 |
| 片元：frag_depth | 24 | 已加 PolygonOffset、按目标深度格式量化并夹取的整数（D16 用低 16 位，规格 2.6 第 10 条、2.9） |
| 片元：frag_primary | 32 | PRIMARY RGBA8（已选正/背面颜色，已夹取并 R(c*255)） |
| 片元：frag_tex0 / frag_tex1 | 32/32 | 各纹理单元过滤后的 RGBA8，已按 base format 展开；单元禁用时为 0 |
| 片元：frag_fog | 13 | Q12 雾因子 |
| 片元：frag_coverage | 8 | smooth 覆盖 c（规格 2.7）；非 smooth 为 255；c=0 不发 |
| 像素状态：frag_addr | 32 | 像素状态包地址；P 自己读该 128 B 包取 env/雾/像素运算字段 |
| clear：frag_addr | 32 | clear 记录地址；P 自己读 32 B 记录并执行 |

- T 只发出目标范围和 scissor 内、覆盖的像素；helper 像素只在 T 内参与 LOD，不发出。
- 顺序：同一 tile 内按列表项顺序，同一图元内按 T 的光栅顺序；状态和 clear 项在列表中的位置保持不变。每个 tile 以一项"tile 结束"收尾，P 收到后开始 store（若需要）。
- 同像素连续 RMW 的顺序由 P 保证（规格 2.9 第 8 条）。
- 每槽片元 payload 共 6+6+24+32+32+32+13+8=153 位，一项两槽 306 位；状态/clear 的 frag_addr 复用槽 0 的 frag_primary 位段，由 frag_kind 区分。
- 双纹理或三线性时 T 按实际服务率发出，单槽项是正常情况。

### 4.4 P→G、P→T 控制

| 信号 | 位宽 | 说明 |
|---|---|---|
| gpu_stop | 1 | 寄存电平：ABORT 或 AXI 非 OKAY（规格 6）。G、T 停止接收新的流项、不再发新的总线请求，已发事务照常完成 |
| geom_quiet / tile_quiet | 1/1 | G、T→P 寄存电平：没有在途总线事务。P 等两者为 1 且自身空闲后回 IDLE（指执行侧无在途；公开 STATUS 仍按规格第 5 节的列表状态：ERR1/ERR2 后失败列表保持未完成、BUSY=1，ABORT 排空后才放弃列表回公开 IDLE） |

### 4.5 包到 P 的内部存储器口

每个口是 AXI256 的子集：INCR、size=5（32 B/beat）、len 0–15，地址按 32 B 对齐，无 ID（P 的仲裁器分配外部 ID 并保证每口读返回、写响应按该口的发出顺序）；rresp/bresp 原样返回。

| 口 | 方向 | 用途 |
|---|---|---|
| G 读口 | 读 | 命令负载、目标描述符、索引、属性数组 |
| G 写口 | 写 | 顶点/裁剪记录、列表块 |
| T 列表读口 | 读 | 列表块、顶点记录、像素状态包 |
| T 纹理读口 | 读 | 纹理 64 B line 填充 |
| P 内部口 | 读/写 | 命令列表、像素状态包、clear 记录、tile load/store |

仲裁优先级初值：tile store > tile load > T 纹理 > T 列表 > G 读 > G 写 > 命令列表，按事务轮转防止饿死；P worker 可按实测调整，写进报告。

### 4.6 物理端口命名（2026-11-29 补充，三包共同遵守）

- 三个包顶层的时钟和复位均为 `clk_i`、`rst_n_i`。
- 流接口信号名为上文的名字加方向后缀，例如 T 包的 `frag_valid_o`、P 包的 `frag_valid_i`；控制电平同理（`gpu_stop_i/_o`、`geom_quiet_o`、`geom_idle_o`、`geom_slot_ready_valid_o`、`geom_slot_ready_slot_o`）。
- 片元流两槽字段按槽打平，槽 0 在低位：`frag_x[11:0]`、`frag_y[11:0]`、`frag_depth[47:0]`、`frag_primary[63:0]`、`frag_tex0[63:0]`、`frag_tex1[63:0]`、`frag_fog[25:0]`、`frag_coverage[15:0]`，以及 `frag_kind[2:0]`、`frag_lane_valid[1:0]`。状态和 clear 的地址放在 `frag_primary[31:0]`，不另设 frag_addr 端口。
- 存储器口词干：G 读口 `grd_`、G 写口 `gwr_`、T 列表读口 `tlist_`、T 纹理读口 `ttex_`。读口信号为 `<词干>arvalid_o/arready_i/araddr_o[31:0]/arlen_o[3:0]`、`<词干>rvalid_i/rready_o/rdata_i[255:0]/rresp_i[1:0]/rlast_i`；写口为 `<词干>awvalid_o/awready_i/awaddr_o[31:0]/awlen_o[3:0]`、`<词干>wvalid_o/wready_i/wdata_o[255:0]/wstrb_o[31:0]/wlast_o`、`<词干>bvalid_i/bready_o/bresp_i[1:0]`。size=5、INCR 固定，不设端口。

### 4.7 性能计数事件（2026-11-29 补充）

规格第 4 节 PERF[0..15] 中，由 G、T 产生的事件经下列寄存输出送给 P。每个 PERF 编号占 4 位，表示本拍事件增量（0–15），按编号升序打平，低位为小编号。P 按 SoC 规则寄存一拍后累加。P 自己产生 PERF0/4/6/7/12，PERF15 恒 0。

| 信号 | 位宽 | 内容 |
|---|---|---|
| perf_geom_o（G→P） | 20 | PERF1 变换顶点、PERF2 裁后非退化三角形、PERF3 tile 引用、PERF8 顶点周期、PERF13 输入 cache miss |
| perf_tile_o（T→P） | 20 | PERF5 纹理 miss、PERF9 setup 周期、PERF10 光栅周期、PERF11 纹理周期、PERF14 tile 顶点 cache miss |

## 5. 由各包在本包内定稿的待定项（初值）

| 项 | 归属 | 初值 |
|---|---|---|
| G2-05 尾块缓冲 bank/端口、顶点 cache 组织 | G | 规格初值：8 个 32 位字 bank×480 行；2026-11-30 协调者批准 G 改为 4 个 64 位 bank×480 行（4 个 512×72 SDP），腾出的 DRM 用作输出 cache 和 bin metadata，G 合计 27 DRM；顶点 cache 组织由 G 定，报告真实命中率 |
| G2-06 排程控制布局、常量隔离 | G | 规格初值 14×8 控制位；CONSTANTS 等在途顶点全部完成后再写 |
| G2-08 setup 结构与时序 | T | 2026-11-30 用户决定 B①（build/grt/setup-restructure.md）：公共前端加属性平面固定流水，每属性 2 拍，中间值放固定地址 RF（7 DRM），没有运算口与 bank 之间的任意交叉开关；10 在途；11 属性每三角形 30 拍，16 属性 32 拍；数值和舍入点与模型逐位一致；报告 RTL 实测 512 引用的服务率、首包延迟和资源 |
| G2-10 纹理 cache | T | 64 KiB、4 bank、64 B line、4 路 FIFO 替换、同 line 在途 miss 合并 |
| 像素侧队列深度（G2-08） | P | 4 项 |
| setup 的 64 项 RCP 种子表 | T | T 内复制一份（与 SFU 同源常量），不跨包共享 SFU 读口（避免 G/T 端口耦合；面积为一张 64 项小表） |

## 6. 验证方式

- 每包 worker 自己写包内单元测试，并在包边界上用 Python v2 模型逐位比较：G 比较写出的顶点记录和列表块字节；T 以列表块/顶点记录/状态包为输入，比较片元流；P 以片元流为输入，比较目标字节、寄存器读值和 IRQ。边界期望由测试适配器调用 Python 模型函数生成，不修改模型。
- 整 GPU 由独立验证 worker（G-V01）用 Python/C 模型比较整帧，不读 RTL。
- 点和线的 Python 模型由单独的模型任务补齐（规格 2.7 G2-09 表内容），T 的点线部分在其后接入。

## 7. 决策

按第 3～6 节冻结。第 4 节为硬接口，包 worker 不得改动，需要改动时 ask；第 5 节初值由各包按实测定稿并写进报告。

数字的性质：各算术单元的延迟和单独布线频率是探针实测（FP32 212.1、SFU 214.5、setup 算术 249.8、bank 243.8 MHz）；顶点/setup 5M 次/s 是用实测延迟、假设 bank 无冲突的排程估算；帧时间是公式估算；资源分配额是架构 3.10 的估算（约 ±40%，未计整片 CLM 装箱）。这些都是目标，不是验收门槛：各包以 RTL 实测周期和 PDS 资源/时序报告，超出一成以上回到协调者。为了尽早拿到真实数字，每包完成后先做本包的独立 PDS 探针，不等整 GPU 集成。

## 8. 影响

- 规格：第 3 节加一句"内部包间接口见本记录"；不改对外端口。
- 实施方案：G-R01～R11 合并为 G-RG、G-RT、G-RP 三项，加点线模型 G-M07。

## 9. 状态

已冻结（2026-11-29）。
